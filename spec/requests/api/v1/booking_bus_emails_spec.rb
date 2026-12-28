require "rails_helper"

# Bus Details (E17) and the E11 that follows it (V8-B4, Q10; Bookings::BusEmails): once per run, 24 hours before the
# pick-up (BookingBusDetailsJob) or at once when the bus is assigned later; after it, a bus / driver change emails the
# booker by itself. Logged in booking_email_deliveries (V8-R4).
RSpec.describe "Booking bus emails" do
  include ActiveJob::TestHelper

  let(:company) { create(:company, code: "SD", name: "SimpleDrive", ops_email: "ops@simpledrive.sg") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy", email: "amy@simpledrive.sg") }
  let!(:f) do
    within_tenant(company) do
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      google = create(:client, name: "Google")
      tower = google.sites.create!(company_id: company.id, name: "Tower A")
      kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      siti = create(:driver, name: "Siti", phone: "+6598765432")
      a = create(:vehicle, plate: "PD3318K")
      b = create(:vehicle, plate: "PD4472H")
      a.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      b.driver_schedules.create!(driver: siti, starts_on: Date.new(2026, 10, 1))
      { small:, tower:, a:, b:, mo: portal_user(google, email: "mo@google.com", role: "member", sites: [ tower ], name: "Mei Lin Ong") }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  around { |ex| perform_enqueued_jobs { ex.run } }

  def mails = ActionMailer::Base.deliveries.select { it.to == [ "mo@google.com" ] }
  def text(mail) = mail.text_part.body.to_s
  def log = within_tenant(company) { BookingEmailDelivery.where(kind: %w[e11 e17]).order(:id).pluck(:kind, :occurrence_date) }

  # A confirmed booking trip on `date` at 09:00 and its one run (no bus yet).
  def confirmed_run(date)
    trip = { kind: "one_way", start_time: "09:00", pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
             vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
    post api_v1_portal_bookings_path, params: { booking: { client_site_id: f[:tower].id, coordinator_name: "Mei Lin Ong", days: [ { date:, trips: [ trip ] } ] } },
                                      headers: as(portal_token(f[:mo])), as: :json
    expect(response).to have_http_status(:created), response.body
    @booking = json[:data]
    within_tenant(company) do
      Bookings::Approve.call(trip: Booking.find(@booking[:id]).trips.first, user: staff, trip_value: 1)
      TripOccurrence.joins(:trip).find_by!(trips: { booking_trip_id: @booking[:trips].first[:id] })
    end
  end

  def move(run, vehicle) = within_tenant(company) { Occurrences::Move.call(occurrence: run.reload, vehicle:, scope: "one", user: staff) }
  def job = within_tenant(company) { BookingBusDetailsJob.perform_now }

  it "sends Bus Details at once when the bus is assigned within 24 hours, then E11 on a later bus change" do
    run = confirmed_run("2026-11-03")
    ActionMailer::Base.deliveries.clear

    move(run, f[:a])
    bus = mails.sole
    expect(bus.subject).to eq("Your bus on 3 Nov 2026, 9:00 AM")
    expect(bus[:from].to_s).to eq("SimpleDrive via Convoy <no-reply@convoy.sg>")
    expect(text(bus)).to include("Hi Mei Lin Ong", "Bus: PD3318K", "Driver: Kumar, +65 9123 4567", "Date: 3 Nov 2026", "Pickup Time: 9:00\u00a0AM",
                                 "From: Changi", "To: Marina", "Booking ID: #{@booking[:code]}",
                                 "Follow the Bus: https://convoy.sg/booking/#{@booking[:code]}", "https://convoy.sg/view/#{@booking[:view_code]}",
                                 "https://app.convoy.sg/bookings/add?code=#{@booking[:code]}")
    expect(log).to eq([ [ "e17", run.date ] ])

    job
    expect(mails.size).to eq(1) # once per run

    move(run, f[:b])
    change = mails.last
    expect(mails.size).to eq(2)
    expect(change.subject).to start_with("Change of driver / vehicle for ").and end_with("on 3 Nov 2026")
    expect(text(change)).to include("New Driver: Siti (+65 9876 5432), was Kumar", "New Vehicle: PD4472H, was PD3318K")
    expect(log).to eq([ [ "e17", run.date ], [ "e11", run.date ] ])
  end

  it "sends Bus Details from the job 24 hours before the pick-up, never twice, and no E11 before it" do
    run = confirmed_run("2026-11-05")
    move(run, f[:a])
    ActionMailer::Base.deliveries.clear

    travel_to Time.zone.local(2026, 11, 4, 8, 0)
    job
    move(run, f[:b]) # 25 hours before: no Bus Details yet, so no E11 either
    expect(mails).to be_empty

    travel_to Time.zone.local(2026, 11, 4, 9, 0)
    job
    expect(mails.sole.subject).to eq("Your bus on 5 Nov 2026, 9:00 AM")
    expect(text(mails.sole)).to include("Bus: PD4472H", "Driver: Siti, +65 9876 5432")
    job
    expect(mails.size).to eq(1)
    expect(log).to eq([ [ "e17", run.date ] ])
  end

  it "skips a cancelled run" do
    run = confirmed_run("2026-11-03")
    within_tenant(company) { Occurrences::Edit.new(run.reload, staff).cancel! }
    ActionMailer::Base.deliveries.clear
    move(run, f[:a])
    job
    expect(mails).to be_empty
    expect(log).to be_empty
  end

  it "sends nothing for a booking made in Convoy OS (no booker)" do
    run = confirmed_run("2026-11-03")
    within_tenant(company) { Booking.find(@booking[:id]).update_columns(source: "console") }
    ActionMailer::Base.deliveries.clear
    move(run, f[:a])
    job
    expect(mails).to be_empty
    expect(log).to be_empty
  end
end
