require "rails_helper"

RSpec.describe "Scheduler trip search" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[vehicles]) }
  let!(:d) do
    within_tenant(company) do
      bus = create(:vehicle, plate: "PC8841T", make: "Toyota", model: "Coaster", seats: 23)
      spare = create(:vehicle, plate: "SPARE9Z", make: "Hino", model: "Liesse")
      driver = create(:driver, name: "Siti Nurhaliza")
      bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 10, 1))
      { bus:, spare:, client: create(:client, name: "Google Asia"), type: create(:vehicle_type) }
    end
  end

  def base_trip(**extra)
    {
      kind: "ad_hoc", client_id: d[:client].id, starts_on: "2026-11-02", days: [], start_time: "08:00", end_time: "09:00",
      stops_attributes: [ { position: 0, name: "Raffles Place", use: "pu" }, { position: 1, name: "Changi Business Park", use: "do" } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: d[:type].id, count: 1 } ], vehicle_slots_attributes: []
    }.merge(extra)
  end

  def create_trip(**extra)
    post api_v1_trips_path, params: { trip: base_trip(**extra) }, as: :json
    expect(response).to have_http_status(:created)
  end

  def search(q, date: "2026-11-02", **extra)
    get trip_search_api_v1_scheduler_path, params: { q:, date:, **extra }
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 6, 0)
    sign_in_as(user)
    create_trip(title: "Morning Commute", starts_on: "2026-10-26", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
                vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: d[:bus].id } ])
    create_trip(title: "Offsite Dinner", start_time: "18:00", end_time: "19:00",
                stops_attributes: [ { position: 0, name: "Orchard", use: "pu" }, { position: 1, name: "Sentosa Cove", use: "do" } ])
  end

  it "finds the day's trip first, then the repeating trip once on its nearest other day" do
    search("morning")
    expect(response).to have_http_status(:ok)
    expect(json.dig(:data, :day).size).to eq(1)
    expect(json.dig(:data, :day, 0)).to include(title: "Morning Commute", start_time: "08:00", plate: "PC8841T", client_name: "Google Asia")
    expect(json.dig(:data, :day, 0, :driver, :name)).to eq("Siti Nurhaliza")
    expect(json.dig(:data, :day, 0, :sub)).to eq("#{json.dig(:data, :day, 0, :trip_label)} | Google Asia")
    expect(json.dig(:data, :other).pluck(:date)).to eq(%w[2026-11-03])
    expect(json.dig(:data, :vehicle_ids)).to eq([ d[:bus].id ])
    expect(json.dig(:data, :occurrence_ids)).to eq([ json.dig(:data, :day, 0, :occurrence_id) ])
    expect(json[:meta]).to include(day_total: 1, other_total: 1)
  end

  it "looks back when there is nothing ahead" do
    search("morning", date: "2027-04-01")
    expect(json.dig(:data, :day)).to eq([])
    expect(json.dig(:data, :other)).to eq([])

    search("morning", date: (Occurrences::Sync.horizon + 10).iso8601)
    expect(json.dig(:data, :other, 0, :date)).to be <= Occurrences::Sync.horizon.iso8601
    expect(json.dig(:data, :other).size).to eq(1)
  end

  it "needs every word, across stops, client, plate, model and driver" do
    [ "sentosa google", "orchard", "raffles coaster", "siti changi", "pc88 toyota coaster" ].each do |q|
      search(q)
      expect(json[:meta][:day_total]).to eq(1), q
    end
    search("sentosa siti")
    expect(json.dig(:data, :day)).to eq([])
    expect(json.dig(:data, :other)).to eq([])
  end

  it "ignores spaces and dashes in a Trip ID" do
    search("dinner")
    label = json.dig(:data, :day, 0, :trip_label)
    search("#{label[0, 3]} #{label[3, 3]}-#{label[6..]}")
    expect(json.dig(:data, :day).pluck(:trip_label)).to eq([ label ])
  end

  it "finds the End Customer and the flight, and lists trips with no bus as unassigned" do
    create_trip(title: "Arrival", kind: "airport_transfer", airport_direction: "arrival", wait_minutes: 30, flight_number: "SQ 317",
                service_for: nil)
    search("sq317")
    expect(json.dig(:data, :day).pluck(:title)).to eq(%w[Arrival])
    expect(json.dig(:data, :unassigned_ids)).to eq(json.dig(:data, :occurrence_ids))
    expect(json.dig(:data, :vehicle_ids)).to eq([])

    within_tenant(company) do
      customer = create(:client, name: "Shopee", managed: false, main_contractor: create(:client, name: "Eastern Coaches", kind: :transport_company))
      trip = Trip.find_by!(title: "Arrival")
      trip.update_columns(service_for: "Shopee")
      TripParty.new(trip:, client: customer, role: "end_customer", position: 1).save!(validate: false) # V7-R1: the End Customer row
    end
    search("shopee")
    expect(json.dig(:data, :day, 0, :sub)).to end_with("| Google Asia for Shopee")
  end

  it "keeps a bus that matches without a trip in vehicle_ids" do
    search("liesse")
    expect(json.dig(:data, :day)).to eq([])
    expect(json.dig(:data, :vehicle_ids)).to eq([ d[:spare].id ])
  end

  it "finds School Bus runs by school and stop" do
    create_school_route
    search("tampines primary")
    expect(json.dig(:data, :day, 0)).to include(kind: "school_route", title: "TPS R1")
    search("blk 201")
    expect(json.dig(:data, :day).size).to eq(1)
  end

  it "caps the day's rows and counts the rest, over a week too" do
    10.times { create_trip(title: "Gala #{it}") }
    search("gala")
    expect(json.dig(:data, :day).size).to eq(8)
    expect(json[:meta][:day_total]).to eq(10)
    expect(json.dig(:data, :occurrence_ids).size).to eq(10)

    search("morning", to: "2026-11-06")
    expect(json[:meta]).to include(day_total: 5, to: "2026-11-06")
  end

  it "returns nothing under two characters and treats % as text" do
    [ "m", " - ", "" ].each do |q|
      search(q)
      expect(json.dig(:data, :day)).to eq([])
      expect(json[:meta][:day_total]).to eq(0)
    end
    search("%%")
    expect(json[:meta][:day_total]).to eq(0)
  end

  it "refuses a bad date or range" do
    search("morning", date: "soon")
    expect(response).to have_http_status(:unprocessable_content)
    search("morning", to: "2027-01-30")
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "needs the Vehicles permission and never shows another company's trips" do
    other = create(:company)
    outsider = create(:user, :admin, company: other)
    sign_in_as(outsider)
    search("morning")
    expect(json.dig(:data, :day)).to eq([])
    expect(json.dig(:data, :other)).to eq([])

    sign_in_as(create(:user, company:, role: "member", permissions: []))
    search("morning")
    expect(response).to have_http_status(:forbidden)
  end

  def create_school_route
    within_tenant(company) do
      school = School.create!(name: "Tampines Primary School", short_name: "TPS", client: d[:client])
      plan = SchoolPlan.create!(school:, name: "AM Plan", session: "am", effective_from: Date.new(2026, 11, 1))
      route = SchoolRoute.create!(plan:, number: 1, label: "R1", start_time: 390, end_time: 435)
      route.stops.create!(position: 0, name: "Blk 201 Tampines", scheduled_time: 390)
      TripOccurrence.create!(school_route: route, client: d[:client], kind: "school_route", trip_label: route.title,
                             date: Date.new(2026, 11, 2), start_time: 390, end_time: 435,
                             starts_at: Time.zone.local(2026, 11, 2, 6, 30), ends_at: Time.zone.local(2026, 11, 2, 7, 15))
    end
  end
end
