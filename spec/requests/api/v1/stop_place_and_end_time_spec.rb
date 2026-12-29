require "rails_helper"

# V8-R3 / C1: every place keeps its exact spot apart from the place picked (Reset Pin), address_by_hand, and one note for
# the driver and riders unless split. V8-C2: Ad Hoc / Charter stop times (stop 1 = Start, the set drop-off time is the
# end, order check) and where the end time came from.
RSpec.describe "Stop place, notes and end time (V8-R3, C1, C2)" do
  let(:company) { create(:company, code: "SD") }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      { small:, client: create(:client, name: "Google", email: "ops@google.com") }
    end
  end
  let(:mbc) { { name: "Mapletree Business City", lat: 1.2747, lng: 103.7993, address: "70 Pasir Panjang Road" } }

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end

  def stop(i, name, **attrs) = { position: i, name:, use: %w[pu both do][[ i, 2 ].min] }.merge(attrs)

  def ad_hoc(**attrs)
    { kind: "ad_hoc", client_id: f[:client].id, title: "Offsite", starts_on: "2026-11-04", start_time: "08:00", end_time: "09:00", pax: 5,
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:small].id, count: 1 } ],
      stops_attributes: [ stop(0, "Office"), stop(1, "Venue") ] }.merge(attrs)
  end

  def create_trip(trip)
    post api_v1_trips_path, params: { trip: }, as: :json
    json[:data]
  end

  def update_trip(id, trip)
    lock = within_tenant(company) { Trip.find(id).lock_version }
    patch api_v1_trip_path(id), params: { trip: trip.merge(lock_version: lock) }, as: :json
    json[:data]
  end

  def stops_of(id) = within_tenant(company) { Trip.find(id).stops.order(:position).to_a }

  describe "place fields (C1)" do
    it "keeps the name, the exact spot and the place picked apart; answers place, address_by_hand, notes_split" do
      data = create_trip(ad_hoc(stops_attributes: [
        stop(0, "Tower 3 Taxi Stand", lat: 1.2749, lng: 103.7989, address: "70 Pasir Panjang Road", place: mbc, driver_note: "By the taxi stand"),
        stop(1, "Venue", lat: 1.28, lng: 103.85, address: "Side gate, 1 Venue Road", address_by_hand: true)
      ]))
      expect(response).to have_http_status(:created), json.inspect
      first = data[:stops].first
      expect(first).to include(name: "Tower 3 Taxi Stand", lat: "1.2749", place: mbc, address_by_hand: false, notes_split: true)
      expect(data[:stops].last).to include(address_by_hand: true, place: nil)
      expect(stops_of(data[:id]).first.pin_moved?).to be(true)

      # Rename only: the pin and the place stay (the form sends them as they are)
      sent = data[:stops].map { it.slice(:id, :position, :name, :use, :lat, :lng, :address, :address_by_hand, :place) }
      sent[0][:name] = "Google Tower 3"
      data = update_trip(data[:id], stops_attributes: sent)
      expect(data[:stops].first).to include(name: "Google Tower 3", lat: "1.2749", place: mbc)

      # Reset Pin: the spot goes back to the place picked
      sent[0].merge!(lat: mbc[:lat], lng: mbc[:lng])
      update_trip(data[:id], stops_attributes: sent)
      expect(stops_of(data[:id]).first.pin_moved?).to be(false)
    end

    it "refuses half a pin or half a place" do
      create_trip(ad_hoc(stops_attributes: [ stop(0, "Office", lat: 1.3), stop(1, "Venue", place: { name: "Venue", lat: 1.3 }) ]))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to have_error_field("stops_attributes[0].lat")
      expect(json).to have_error_field("stops_attributes[1].place")
    end

    it "gives the standby area the same fields; At the First Pick-up Point drops them" do
      data = create_trip(ad_hoc(standby_attributes: { location: "Bus Bay", minutes: 10, lat: 1.2752, lng: 103.7987, place: mbc, address_by_hand: true,
                                                      address: "Bay 2" }))
      expect(response).to have_http_status(:created), json.inspect
      trip = within_tenant(company) { Trip.find(data[:id]) }
      expect(within_tenant(company) { TripStandbyBlueprint.render_as_hash(trip.standby) }).to include(place: mbc, address_by_hand: true, location: "Bus Bay")

      update_trip(data[:id], standby_attributes: { id: trip.standby.id, same: true })
      expect(within_tenant(company) { trip.standby.reload.slice(:place_name, :place_lat, :address_by_hand, :lat) })
        .to eq("place_name" => nil, "place_lat" => nil, "address_by_hand" => false, "lat" => nil)
    end
  end

  describe "one note or two (C1)" do
    it "one note saves the same text for the driver and riders; split keeps two" do
      data = create_trip(ad_hoc(stops_attributes: [ stop(0, "Office", notes_split: false, driver_note: "Lobby B"),
                                                    stop(1, "Venue", notes_split: true, driver_note: "Gate 4512", rider_note: "Meet at the lobby") ]))
      expect(data[:stops].map { it.slice(:driver_note, :rider_note, :notes_split) }).to eq([
        { driver_note: "Lobby B", rider_note: "Lobby B", notes_split: false },
        { driver_note: "Gate 4512", rider_note: "Meet at the lobby", notes_split: true }
      ])

      # Different notes turned off (after the form asked): one note for both
      data = update_trip(data[:id], stops_attributes: [ { id: data[:stops][1][:id], notes_split: false, driver_note: "Gate 4512", rider_note: "Meet at the lobby" } ])
      expect(data[:stops][1].slice(:driver_note, :rider_note, :notes_split)).to eq(driver_note: "Gate 4512", rider_note: "Gate 4512", notes_split: false)
    end

    it "never gives riders a driver's note by itself (a form that does not send notes_split)" do
      data = create_trip(ad_hoc(stops_attributes: [ stop(0, "Office", driver_note: "Gate code 1234"), stop(1, "Venue", driver_note: "Same", rider_note: "Same") ]))
      expect(data[:stops].map { it.slice(:rider_note, :notes_split) }).to eq([ { rider_note: nil, notes_split: true }, { rider_note: "Same", notes_split: false } ])

      # On a one-note stop the driver's note is the one note; a different riders' note splits it
      id = data[:stops][1][:id]
      data = update_trip(data[:id], stops_attributes: [ { id:, driver_note: "Lobby" } ])
      expect(data[:stops][1].slice(:driver_note, :rider_note, :notes_split)).to eq(driver_note: "Lobby", rider_note: "Lobby", notes_split: false)
      data = update_trip(data[:id], stops_attributes: [ { id:, rider_note: "Wave at the driver" } ])
      expect(data[:stops][1].slice(:driver_note, :rider_note, :notes_split)).to eq(driver_note: "Lobby", rider_note: "Wave at the driver", notes_split: true)
    end

    it "the data step splits stops whose notes differ, twice the same" do
      require Rails.root.join("db/migrate/20261225160000_add_place_fields.rb")
      id = create_trip(ad_hoc(stops_attributes: [ stop(0, "Office", driver_note: "Gate", rider_note: "Gate"), stop(1, "Venue", driver_note: "Code 1") ]))[:id]
      within_tenant(company) { TripStop.where(trip_id: id).update_all(notes_split: false) } # rubocop:disable Rails/SkipsModelValidations
      2.times { ActiveRecord::Migration.suppress_messages { AddPlaceFields.new.migrate(:up) } }
      expect(stops_of(id).map(&:notes_split)).to eq([ false, true ])
    end
  end

  describe "booking points (C1)" do
    def booking(points)
      { booking: { client_id: f[:client].id, coordinator_name: "Alex",
                   days: [ { date: "2026-11-04", trips: [ { kind: "one_way", start_time: "08:00", pax: 5, points:,
                                                            standby: { location: "Bus Bay", minutes: 15, lat: 1.2752, lng: 103.7987, place: mbc, address: "Bay 2" },
                                                            vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] } ] } ] } }
    end

    it "keeps the spot and the place picked, and approval copies them to the stops (the booking's note stays the driver's)" do
      post api_v1_bookings_path, params: booking([
        { name: "Tower 3", use: "pu", lat: 1.2749, lng: 103.7989, place: mbc, address_by_hand: true, address: "Tower 3, 70 Pasir Panjang Road", note: "Gate code 1234" },
        { name: "Venue", use: "do", lat: 1.28, lng: 103.85 }
      ]), as: :json
      expect(response).to have_http_status(:created), response.body
      trip = json.dig(:data, :days, 0, :trips, 0)
      expect(trip[:points].first).to include(place: mbc, address_by_hand: true)
      expect(trip[:standby]).to include(place: mbc, address: "Bay 2")

      post approve_api_v1_booking_trip_path(trip[:id]), params: { trip_value: 100 }, as: :json
      expect(response).to have_http_status(:ok), response.body
      within_tenant(company) do
        made = Trip.order(:id).last
        first = made.stops.order(:position).first
        expect(first.slice(:lat, :lng, :place_name, :address_by_hand, :address, :driver_note, :rider_note, :notes_split).transform_values { it.is_a?(BigDecimal) ? it.to_f : it })
          .to eq("lat" => 1.2749, "lng" => 103.7989, "place_name" => mbc[:name], "address_by_hand" => true, "address" => "Tower 3, 70 Pasir Panjang Road",
                 "driver_note" => "Gate code 1234", "rider_note" => nil, "notes_split" => true)
        expect(made.standby.slice(:place_name, :address)).to eq("place_name" => mbc[:name], "address" => "Bay 2")
        expect(made.end_source).to eq("guess")
      end
    end

    it "a form that sends only names keeps the spot the office set (never looked up again by its name)" do
      within_tenant(company) do
        trip = BookingTrip.new(kind: "one_way")
        old = [ BookingTripPoint.new(leg: "out", position: 0, name: "Tower 3", lat: 1.2749, lng: 103.7989, place_name: mbc[:name], place_lat: mbc[:lat],
                                     place_lng: mbc[:lng], address: "Tower 3"),
                BookingTripPoint.new(leg: "out", position: 1, name: "Venue", lat: 1.28, lng: 103.85) ]
        Bookings::TripBuilder.call(trip, { kind: "one_way", points: [ { name: "tower 3" }, { name: "Marina Bay Sands" } ] }, old_points: old)
        first, last = trip.points
        expect([ first.pin, first.place_name, first.address ]).to eq([ [ 1.2749, 103.7989 ], mbc[:name], "Tower 3" ])
        expect(last.pin).to be_nil
      end
    end
  end

  describe "end time and stop times (C2)" do
    it "stop 1 is the start: each fills the other" do
      data = create_trip(ad_hoc(start_time: "07:45", stop_times_set: true, stops_attributes: [ stop(0, "Office"), stop(1, "Mid"), stop(2, "Venue") ]))
      expect(response).to have_http_status(:created), json.inspect
      expect(data[:stops].first[:scheduled_time]).to eq("07:45")
      expect(data).to include(stop_times_set: true, end_source: nil, end_time: "09:00")

      ids = data[:stops].pluck(:id)
      data = update_trip(data[:id], start_time: "08:10")
      expect(data[:stops].first[:scheduled_time]).to eq("08:10")
      data = update_trip(data[:id], stops_attributes: [ { id: ids[0], scheduled_time: "08:20" } ])
      expect(data[:start_time]).to eq("08:20")
    end

    it "the drop-off time set is the end and wins over the end time sent; middle stops may be empty" do
      data = create_trip(ad_hoc(end_time: "09:30", end_source: "guess", stop_times_set: true,
                                stops_attributes: [ stop(0, "Office", scheduled_time: "08:00"), stop(1, "Mid"), stop(2, "Venue", scheduled_time: "08:49") ]))
      expect(response).to have_http_status(:created), json.inspect
      expect(data).to include(start_time: "08:00", end_time: "08:49", end_source: "set")
      within_tenant(company) { expect(TripOccurrence.find_by!(trip_id: data[:id]).end_time).to eq(8 * 60 + 49) }

      # The drop-off time cleared: the form's own source is kept, a left-over "set" goes
      ids = data[:stops].pluck(:id)
      data = update_trip(data[:id], end_time: "09:15", stops_attributes: [ { id: ids[2], scheduled_time: nil } ])
      expect(data).to include(end_time: "09:15", end_source: nil)
      data = update_trip(data[:id], end_time: "09:20", end_source: "road")
      expect(data).to include(end_time: "09:20", end_source: "road")
    end

    it "refuses end_source set without a drop-off time, and a bad source" do
      create_trip(ad_hoc(end_source: "set"))
      expect(json).to have_error_field("end_source", code: "drop_off_time_needed")
      create_trip(ad_hoc(end_source: "traffic"))
      expect(json).to have_error_field("end_source", code: "not_in_list")
    end

    it "checks the order on the stop's time, a time equal to the one before included" do
      create_trip(ad_hoc(stop_times_set: true, stops_attributes: [ stop(0, "Office", scheduled_time: "08:00"), stop(1, "Mid", scheduled_time: "07:50"),
                                                                   stop(2, "Venue", scheduled_time: "09:00") ]))
      expect(json).to have_error_field("stops_attributes[1].scheduled_time", code: "stop_time_order",
                                                                             message: "Stop 2 is at 7:50\u00a0AM, not after stop 1 at 8:00\u00a0AM. Change one of the times").first

      create_trip(ad_hoc(stop_times_set: true, stops_attributes: [ stop(0, "Office", scheduled_time: "08:00"), stop(1, "Mid"), stop(2, "Venue", scheduled_time: "08:00") ]))
      expect(json).to have_error_field("stops_attributes[2].scheduled_time", message: "Stop 3 is at 8:00 AM, not after stop 1 at 8:00 AM. Change one of the times")
    end

    it "a time more than 12 h earlier is the next day" do
      data = create_trip(ad_hoc(start_time: "23:30", stop_times_set: true,
                                stops_attributes: [ stop(0, "Office", scheduled_time: "23:30"), stop(1, "Venue", scheduled_time: "00:15") ]))
      expect(response).to have_http_status(:created), json.inspect
      expect(data).to include(end_time: "00:15", ends_next_day: true, end_source: "set")
    end

    it "stop times off clears them; an older form that sends times turns them on; other kinds have none" do
      data = create_trip(ad_hoc(stops_attributes: [ stop(0, "Office", scheduled_time: "08:00"), stop(1, "Venue", scheduled_time: "08:40") ]))
      expect(data).to include(stop_times_set: true, end_time: "08:40", end_source: "set")
      data = update_trip(data[:id], stop_times_set: false, end_time: "09:10", end_source: "road")
      expect(data[:stops].pluck(:scheduled_time)).to eq([ nil, nil ])
      expect(data).to include(stop_times_set: false, end_time: "09:10", end_source: "road")

      disposal = create_trip(ad_hoc(kind: "disposal", hours: 3, end_source: "road", stop_times_set: true))
      expect(response).to have_http_status(:created), json.inspect
      expect(disposal).to include(stop_times_set: false, end_source: nil)
    end
  end
end
