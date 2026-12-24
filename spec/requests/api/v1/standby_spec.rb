require "rails_helper"

# Convoy OS › Standby Area and Reporting Time (V2 27/11/2026, task B7): Where Does the Bus Wait? At the First Pick-up Point
# (only the minutes) or Somewhere Else (a place), on the trip form, the Way Back tab and the bookings form (Save, Approve);
# the drawer's Standby Area row per run (shuttle ticks, each run's first stop).
RSpec.describe "Standby Area" do
  let(:company) { create(:company, code: "SD") }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      { client: create(:client, name: "Google"), type: small, bus: create(:vehicle, plate: "PC8841T") }
    end
  end
  let(:base) do
    { kind: "ad_hoc", client_id: f[:client].id, starts_on: "2026-11-04", start_time: "08:00", end_time: "09:00", price: 100, pax: 10,
      stops_attributes: [ { position: 0, name: "Labrador Park MRT", use: "pu", lat: 1.2722, lng: 103.8025 },
                          { position: 1, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7993 } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ] }
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end


  def drawer(trip_id, key = nil)
    occ = within_tenant(company) { TripOccurrence.where(trip_id:).order(:start_time).to_a.find { key.nil? || it.run_key&.include?(key) } }
    get api_v1_occurrence_path(occ.id)
    json.dig(:data, :standby)
  end

  it "saves At the First Pick-up Point on a trip and its return, and asks for a place otherwise" do
    post api_v1_trips_path, params: { trip: base.merge(standby_attributes: { minutes: 10 }) }, as: :json
    expect(json.dig(:error, :message)).to eq("Standby is on, but there is no place for it. Enter the standby location, or turn standby off")

    back = { start_time: "17:00", end_time: "18:00", standby_attributes: { same: true, minutes: 20 },
             stops_attributes: [ { position: 0, name: "Mapletree Business City", use: "pu" }, { position: 1, name: "Labrador Park MRT", use: "do" } ] }
    post api_v1_trips_path, params: { trip: base, return_trip: back.merge(standby_attributes: { same: false, minutes: 10 }) }, as: :json
    expect(json.dig(:error, :message)).to eq("Standby is on for the way back, but there is no place for it. Enter it on the Way Back tab, or turn it off")
    post api_v1_trips_path, params: { trip: base.merge(standby_attributes: { same: true, minutes: 15, location: "Old place", lat: 1.3, lng: 103.8 }),
                                      return_trip: back }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    expect(json.dig(:data, :standby)).to include(same: true, at_first_point: true, location: nil, lat: nil, minutes: 15, report_time: "07:45")
    expect(json.dig(:meta, :return_trip, :standby)).to include(same: true, minutes: 20, report_time: "16:40")
    out_id = json.dig(:data, :id)
    expect(drawer(out_id)).to include(needed: true, same: true, at_first_point: true, report_time: "07:45", pickup_time: "08:00",
                                      first_point: "Labrador Park MRT", arrived_at: nil)

    # Back to Somewhere Else: the place is required again.
    standby_id = json.dig(:data, :standby, :id) || within_tenant(company) { Trip.find(out_id).standby.id }
    patch api_v1_trip_path(out_id), params: { trip: { standby_attributes: { id: standby_id, same: false, location: "Bus bay", minutes: 10 } } }, as: :json
    expect(json.dig(:data, :standby)).to include(same: false, at_first_point: false, location: "Bus bay")
  end

  it "resolves the standby per shuttle run: each run's first stop, Not needed for this run, at least one run ticked" do
    shuttle = {
      kind: "corporate_shuttle", client_id: f[:client].id, route_label: "MBC", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      vehicles_count: 1, shuttle_return: true, price_by: "run", price_per: "vehicle", price_basis: "trip", trip_value: 1,
      stops_attributes: [ { position: 0, name: "Labrador Park MRT", use: "pu" }, { position: 1, name: "Mapletree Business City", use: "do" } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      standby_attributes: { same: true, minutes: 10 },
      runs_attributes: [
        { direction: 1, position: 0, times: %w[07:30 07:55], slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ] },
        { direction: 1, position: 1, times: %w[08:30 08:50], slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ] },
        { direction: 2, position: 0, times: %w[18:00 18:25], standby_needed: false }
      ],
      price_table: [ { row: "all", col: "all", amount: 50 } ]
    }
    post api_v1_trips_path, params: { trip: shuttle.merge(runs_attributes: shuttle[:runs_attributes].map { it.merge(standby_needed: false) }) }, as: :json
    expect(json.dig(:error, :message)).to eq("Tick at least one run that needs standby, or turn off Standby Area")

    post api_v1_trips_path, params: { trip: shuttle }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    id = json.dig(:data, :id)
    expect(drawer(id, "d1r1")).to include(needed: true, report_time: "08:20", pickup_time: "08:30")
    expect(drawer(id, "d2r0")).to eq(needed: false, same: true)
  end

  it "keeps At the First Pick-up Point on both ways of a booking and copies it to the Scheduler trips on Approve" do
    trip = { kind: "two_way", start_time: "08:00", return_time: "18:00", pax: 8,
             points: [ { name: "Office", use: "pu" }, { name: "Venue", use: "do" } ], vehicles: [ { vehicle_type_id: f[:type].id, count: 1 } ],
             standby: { same: true, minutes: 15 }, return_standby: { same: false, location: "", minutes: 10 } }
    booking = { client_id: f[:client].id, coordinator_name: "Alex", coordinator_email: "alex@google.com", coordinator_phone: "+6596783393" }
    post api_v1_bookings_path, params: { booking: booking.merge(days: [ { date: "2026-11-04", trips: [ trip ] } ]) }, as: :json
    expect(json.dig(:error, :message)).to eq("04/11/2026: enter the standby area for the return, or turn it off")

    # R20: the way back's At the First Pick-up Point needs no place either.
    post api_v1_bookings_path, params: { booking: booking.merge(days: [ { date: "2026-11-04", trips: [ trip.merge(return_standby: { same: true, minutes: 5 }) ] } ]) },
                               as: :json
    expect(response).to have_http_status(:created), json.inspect
    bt = json.dig(:data, :days, 0, :trips, 0)
    expect(bt[:standby]).to eq(same: true, location: nil, minutes: 15, lat: nil, lng: nil, address: nil, note: nil, place: nil, address_by_hand: false)
    expect(bt[:return_standby]).to include(same: true, minutes: 5)

    post approve_api_v1_booking_trip_path(bt[:id]), params: { trip_value: 1, return_trip_value: 1 }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    within_tenant(company) do
      out, back = BookingTrip.find(bt[:id]).scheduler_trips.sort_by { it.is_return ? 1 : 0 }
      expect(out.standby).to have_attributes(same: true, minutes: 15, location: nil)
      expect(back.standby).to have_attributes(same: true, minutes: 5)
    end
  end
end
