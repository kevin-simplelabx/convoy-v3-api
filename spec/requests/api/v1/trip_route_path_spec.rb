require "rails_helper"

# V7-R6: road pins sit on the stop they follow (trip_stops.path_after), read and written as vias: [{ lat, lng }].
RSpec.describe "Trip route path (waypoints on the stop)" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[vehicles]) }
  let!(:setup) do
    within_tenant(company) { { client: create(:client), type: create(:vehicle_type, seats: 23) } }
  end
  let(:pin_west) { { lat: 1.28, lng: 103.80 } }
  let(:pin_mid) { { lat: 1.27, lng: 103.81 } }
  let(:pin_east) { { lat: 1.26, lng: 103.82 } }

  before { sign_in_as(user) }

  def create_trip
    post api_v1_trips_path, params: { trip: {
      kind: "ad_hoc", client_id: setup[:client].id, starts_on: "2026-11-02", start_time: "08:00", end_time: "09:15", pax: 20,
      stops_attributes: [
        { position: 0, name: "A", use: "pu", lat: 1.29, lng: 103.79, vias: [ pin_west ] },
        { position: 1, name: "B", use: "both", lat: 1.275, lng: 103.805, vias: [ pin_mid ] },
        { position: 2, name: "C", use: "both", lat: 1.265, lng: 103.815, vias: [ pin_east ] },
        { position: 3, name: "D", use: "do", lat: 1.25, lng: 103.83, vias: [ pin_west ] }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: setup[:type].id, count: 1 } ]
    } }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  def vias_by_name = json.dig(:data, :stops).to_h { [ it[:name], it[:vias] ] }

  it "keeps the pins on each stop and drops any after the last stop" do
    trip = create_trip
    expect(trip[:stops].map { it[:vias] }).to eq([ [ pin_west ], [ pin_mid ], [ pin_east ], [] ])
    expect(trip).not_to have_key(:route_vias)
    expect(within_tenant(company) { TripStop.find_by!(line_id: trip.dig(:stops, 0, :id)).path_after }).to eq([ [ 1.28.to_d, 103.8.to_d ] ])
  end

  it "clears the pins of the stop moved and of the stop before it, keeps the rest" do
    trip = create_trip
    ids = trip[:stops].pluck(:id)
    # the FE sends every stop with its pins as they were
    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [
      { id: ids[0], vias: [ pin_west ] }, { id: ids[1], vias: [ pin_mid ] }, { id: ids[2], lat: 1.2655, lng: 103.8155, vias: [ pin_east ] }
    ] } }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(vias_by_name).to eq("A" => [ pin_west ], "B" => [], "C" => [], "D" => [])
  end

  it "keeps new pins sent for a moved stop in the same edit" do
    trip = create_trip
    ids = trip[:stops].pluck(:id)
    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [ { id: ids[1], lat: 1.276, lng: 103.806, vias: [ pin_east ] } ] } }, as: :json
    expect(vias_by_name).to eq("A" => [], "B" => [ pin_east ], "C" => [ pin_east ], "D" => [])
  end

  it "clears the leg a stop is added to, removed from or reordered in" do
    trip = create_trip
    ids = trip[:stops].pluck(:id)
    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [
      { id: ids[1], position: 1 }, { position: 2, name: "B2", use: "both", lat: 1.27, lng: 103.81, vias: [ pin_west ] },
      { id: ids[2], position: 3 }, { id: ids[3], position: 4 }
    ] } }, as: :json
    expect(vias_by_name).to eq("A" => [ pin_west ], "B" => [], "B2" => [ pin_west ], "C" => [ pin_east ], "D" => [])

    b2 = json.dig(:data, :stops).find { it[:name] == "B2" }[:id]
    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [ { id: b2, _destroy: true } ] } }, as: :json
    expect(vias_by_name).to eq("A" => [ pin_west ], "B" => [], "C" => [ pin_east ], "D" => [])

    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [ { id: ids[0], position: 1 }, { id: ids[1], position: 0 } ] } }, as: :json
    expect(json.dig(:data, :stops).map { [ it[:name], it[:vias] ] }).to eq([ [ "B", [] ], [ "A", [] ], [ "C", [ pin_east ] ], [ "D", [] ] ])
  end

  it "resets a path with an empty list, takes a multipart list and leaves pins alone on other edits" do
    trip = create_trip
    ids = trip[:stops].pluck(:id)
    patch api_v1_trip_path(trip[:id]), params: { trip: { pax: 12 } }, as: :json
    expect(vias_by_name["A"]).to eq([ pin_west ])

    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [ { id: ids[0], vias: [] } ] } }, as: :json
    expect(vias_by_name["A"]).to eq([])

    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: { "0" => { id: ids[0], vias: { "0" => { lat: "1.28", lng: "103.8" } } } } } }
    expect(vias_by_name["A"]).to eq([ pin_west ])
  end

  it "refuses pins off the map or more than 25 between two stops" do
    trip = create_trip
    ids = trip[:stops].pluck(:id)
    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [ { id: ids[0], vias: [ { lat: 95, lng: 103.8 } ] } ] } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    patch api_v1_trip_path(trip[:id]), params: { trip: { stops_attributes: [ { id: ids[0], vias: [ pin_west ] * 26 } ] } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end
end
