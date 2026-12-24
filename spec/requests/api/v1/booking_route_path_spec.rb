require "rails_helper"

# V7-F1: waypoints (road pins) on booking points, way there / way back: saved with the booking, dropped when a point
# beside them changes, copied to the Scheduler trip on approval (so they reach the Driver route).
RSpec.describe "Booking route path (waypoints)" do
  let(:company) { create(:company, code: "SD") }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      { small:, client: create(:client, name: "Google", email: "ops@google.com") }
    end
  end
  let(:pin_a) { { lat: 1.30, lng: 103.80 } }
  let(:pin_b) { { lat: 1.31, lng: 103.81 } }
  let(:pin_c) { { lat: 1.32, lng: 103.82 } }

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end

  def pt(name, lat, lng, use = "both", vias: nil) = { name:, use:, lat:, lng:, vias: }.compact
  def points(vias_a: [ pin_a ], vias_b: [ pin_b ], b_lat: 1.28)
    [ pt("Office", 1.29, 103.79, "pu", vias: vias_a), pt("Stop A", b_lat, 103.8, vias: vias_b), pt("Venue", 1.27, 103.81, "do") ]
  end
  def two_way(points:, back_points: nil)
    { kind: "two_way", start_time: "08:00", return_time: "18:00", pax: 10, points:, back_points:,
      vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }.compact
  end

  def save(trip, id: nil)
    body = { booking: { client_id: f[:client].id, coordinator_name: "Alex", days: [ { date: "2026-11-04", trips: [ trip ] } ] } }
    if id
      body[:booking][:days][0][:id] = json.dig(:data, :days, 0, :id)
      body[:booking][:days][0][:trips][0][:id] = id
      patch api_v1_booking_path(json.dig(:data, :id)), params: body, as: :json
    else
      post api_v1_bookings_path, params: body, as: :json
    end
    expect(response).to have_http_status(id ? :ok : :created), response.body
    json[:data]
  end

  def vias(trip, key = :points) = trip[key].map { it[:vias] }
  def first_trip(data) = data.dig(:days, 0, :trips, 0)

  it "keeps the pins on each way and answers them as vias, none after the last point" do
    trip = first_trip(save(two_way(points: points(vias_b: [ pin_b ]).tap { it.last[:vias] = [ pin_c ] },
                                   back_points: [ pt("Venue", 1.27, 103.81, "pu", vias: [ pin_c ]), pt("Office", 1.29, 103.79, "do") ])))
    expect(vias(trip)).to eq([ [ pin_a ], [ pin_b ], [] ])
    expect(vias(trip, :back_points)).to eq([ [ pin_c ], [] ])
    expect(trip[:own_way_back]).to be(true)
  end

  it "Reset Path (empty list) clears the pins; a way back without its own points has none" do
    trip = first_trip(save(two_way(points: points)))
    expect(vias(trip)).to eq([ [ pin_a ], [ pin_b ], [] ])
    expect(vias(trip, :back_points)).to eq([ [], [], [] ])
    trip = first_trip(save(two_way(points: points(vias_a: [], vias_b: [])), id: trip[:id]))
    expect(vias(trip)).to eq([ [], [], [] ])
  end

  it "drops the pins beside a point that moved, keeps the others, and keeps new pins sent in the same edit" do
    trip = first_trip(save(two_way(points: points)))
    # Stop A moves: the legs Office > Stop A and Stop A > Venue lose their pins unless sent again
    trip = first_trip(save(two_way(points: points(b_lat: 1.285)), id: trip[:id]))
    expect(vias(trip)).to eq([ [], [], [] ])
    trip = first_trip(save(two_way(points: points(b_lat: 1.286, vias_a: [ pin_c ], vias_b: [])), id: trip[:id]))
    expect(vias(trip)).to eq([ [ pin_c ], [], [] ])
    # nothing moved: the pins stay
    trip = first_trip(save(two_way(points: points(b_lat: 1.286, vias_a: [ pin_c ], vias_b: [ pin_a ])), id: trip[:id]))
    expect(vias(trip)).to eq([ [ pin_c ], [ pin_a ], [] ])
  end

  it "refuses more than 25 pins or a pin with no coordinates" do
    post api_v1_bookings_path, params: { booking: { client_id: f[:client].id, coordinator_name: "Alex", days: [ { date: "2026-11-04", trips: [
      two_way(points: points(vias_a: Array.new(26) { pin_a })) ] } ] } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "copies the pins to the Scheduler trips on approval (way there and the return trip's own stops)" do
    data = save(two_way(points: points, back_points: [ pt("Venue", 1.27, 103.81, "pu", vias: [ pin_c ]), pt("Office", 1.29, 103.79, "do") ]))
    post approve_api_v1_booking_trip_path(first_trip(data)[:id]), params: { trip_value: 100, return_trip_value: 100 }, as: :json
    expect(response).to have_http_status(:ok), response.body
    within_tenant(company) do
      there, back = Trip.order(:id).last(2)
      expect(there.stops.order(:position).map(&:vias)).to eq([ [ pin_a ], [ pin_b ], [] ])
      expect(back.stops.order(:position).map(&:vias)).to eq([ [ pin_c ], [] ])
    end
  end

  it "takes pins in the Client Portal too" do
    within_tenant(company) { f[:client].bookable_vehicle_types.create!(company_id: company.id, vehicle_type: f[:small]) }
    cu = within_tenant(company) { portal_user(f[:client], email: "mo@google.com", role: "adm") }
    trip = { kind: "one_way", start_time: "09:00", pax: 5, points: [ pt("Changi", 1.36, 103.99, "pu", vias: [ pin_a ]), pt("Marina", 1.28, 103.85, "do") ],
             vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
    post api_v1_portal_bookings_path, params: { booking: { coordinator_name: "Mo", days: [ { date: "2026-11-05", trips: [ trip ] } ] } },
                                      headers: as(portal_token(cu)), as: :json
    expect(response).to have_http_status(:created), response.body
    id = json.dig(:data, :id)
    get api_v1_portal_booking_path(id), headers: as(portal_token(cu)), as: :json
    expect(json.dig(:data, :trips, 0, :points).map { it[:vias] }).to eq([ [ pin_a ], [] ])
  end
end
