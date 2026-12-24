require "rails_helper"

# V8-D3: a School Run picks up and drops off the bus attendant (at the first / last stop or somewhere else) and has
# standby like other trips, in the order picked. Legs of V8-R1; the Driver app side is V8-D4.
RSpec.describe "School Run bus attendant and standby" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      siti = Attendant.create!(name: "Mdm Siti", phone: "+6591112222")
      siti.create_usual_pickup!(name: "Blk 139 Tampines St 11", address: "139 Tampines St 11", lat: 1.3459, lng: 103.9441, notes_split: true,
                                note: "Void deck", attendant_note: "Wait at the letterboxes", street_view_url: "none")
      siti.usual_pickup.photos.create!(file: fixture_file_upload("photo.png", "image/png"))
      { client: create(:client, name: "Eastern Coaches", kind: :transport_company), type: create(:vehicle_type, seats: 13),
        bus: create(:vehicle, plate: "PD3318K"), cal: create(:calendar, kind: :school), siti:,
        rosnah: Attendant.create!(name: "Mdm Rosnah", phone: "+6591113333") }
    end
  end
  let(:pickup_else) { { attendant_id: f[:siti].id, at: "else", from_usual: true, time: "06:15" } }
  let(:dropoff_else) { { attendant_id: f[:siti].id, at: "else", name: "Bedok MRT Exit A", lat: 1.3240, lng: 103.9300, notes_split: false, note: "Bus stop" } }

  before do
    travel_to Time.zone.local(2026, 11, 2, 6, 0)
    sign_in_as(create(:user, company:))
  end

  def school_run(**attrs)
    { kind: "school_run", direction: "to_school", client_id: f[:client].id, starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      calendar_id: f[:cal].id, price: 2100, price_basis: "month", start_time: "06:40", end_time: "07:20",
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ],
      stops_attributes: [
        { position: 0, name: "Blk 443A Bedok", use: "pu", scheduled_time: "06:40", lat: 1.3300, lng: 103.9300,
          students_attributes: [ { name: "Lim Jia Hui", class_name: "P3", phone: "9123 4567" } ] },
        { position: 1, name: "Red Swastika School", use: "do", scheduled_time: "07:20", lat: 1.3290, lng: 103.9370 }
      ] }.merge(attrs)
  end

  def save(trip_id: nil, **attrs)
    if trip_id
      patch api_v1_trip_path(trip_id), params: { trip: attrs }, as: :json
    else
      post api_v1_trips_path, params: { trip: school_run(**attrs) }, as: :json
    end
    json
  end


  it "saves the pick-up from the attendant's usual point, the drop-off with an estimated time, and standby first when asked" do
    save(attendant_pickup_attributes: pickup_else, attendant_dropoff_attributes: dropoff_else, before_order: "standby_first",
         standby_attributes: { location: "Bedok bus bay", lat: 1.3320, lng: 103.9330, minutes: 10 })
    expect(response).to have_http_status(:created), json.inspect
    data = json[:data]
    expect(data).to include(start_time: "06:40", end_time: "07:20", before_order: "standby_first")
    expect(data[:attendant_pickup]).to include(attendant_name: "Mdm Siti", attendant_phone: "+65 9111 2222", at: "else", time: "06:15",
                                               name: "Blk 139 Tampines St 11", note: "Void deck", attendant_note: "Wait at the letterboxes",
                                               notes_split: true, street_view_url: "none", position: 1)
    expect(data.dig(:attendant_pickup, :photos).size).to eq(1)
    expect(data[:attendant_dropoff]).to include(time: nil, time_estimated: a_string_matching(/\A07:2\d\z/), note: "Bus stop", attendant_note: "Bus stop")
    expect(data[:standby]).to include(location: "Bedok bus bay", minutes: 10)

    within_tenant(company) do
      occ = TripOccurrence.find_by!(trip_id: data[:id], date: Date.new(2026, 11, 2))
      expect(Occurrences::Legs.for(occ).transform_values { it.map(&:kind) }).to eq(before: %w[standby attendant_pickup], after: %w[attendant_dropoff])
      expect(Occurrences::Standby.for(occ)).to have_attributes(report_time: "06:30")
      expect(f[:siti].reload.usual_pickup.note).to eq("Void deck") # the trip never changes the profile
    end

    # a typed time wins; the estimate goes
    save(trip_id: data[:id], attendant_dropoff_attributes: { time: "07:40" }, before_order: "attendant_first")
    expect(json[:data][:attendant_dropoff]).to include(time: "07:40", time_estimated: nil)
    expect(json[:data][:before_order]).to eq("attendant_first")
  end

  it "keeps no place or time at the stop, and needs the drop-off with a pick-up and the place somewhere else" do
    save(attendant_pickup_attributes: { attendant_id: f[:siti].id, at: "else" })
    expect(json).to have_error_field("attendant_dropoff_attributes", code: "required",
                                                                     message: "Pick Up Bus Attendant is on, so the drop-off is needed too. Turn on Drop Off Bus Attendant")
    expect(json).to have_error_field("attendant_pickup_attributes.name", message: "Enter where the bus picks up Mdm Siti, or pick At the First Stop")

    save(attendant_pickup_attributes: { at: "stop" }, attendant_dropoff_attributes: { at: "stop" })
    expect(json).to have_error_field("attendant_pickup_attributes.attendant_id", code: "required",
                                                                                 message: "Pick Up Bus Attendant is on, but nobody is picked. Pick the bus attendant, or turn it off")
    expect(json).to have_error_field("attendant_dropoff_attributes.attendant_id", message: "Drop Off Bus Attendant is on, but nobody is picked. Pick the bus attendant")

    save(attendant_pickup_attributes: { attendant_id: f[:siti].id, at: "stop", name: "ignored", time: "06:00" },
         attendant_dropoff_attributes: { attendant_id: f[:rosnah].id, at: "stop" })
    expect(response).to have_http_status(:created), json.inspect
    expect(json.dig(:data, :attendant_pickup)).to include(at: "stop", name: nil, time: nil, attendant_name: "Mdm Siti")
    expect(json.dig(:data, :attendant_dropoff)).to include(attendant_name: "Mdm Rosnah", time_estimated: nil)

    # a drop-off alone is fine (the attendant came by herself)
    id = json.dig(:data, :id)
    save(trip_id: id, attendant_pickup_attributes: { _destroy: true })
    expect(json.dig(:data, :attendant_pickup)).to be_nil

    # deleting the attendant keeps the trip's copy
    within_tenant(company) { f[:rosnah].discard! }
    get api_v1_trip_path(id)
    expect(json.dig(:data, :attendant_dropoff)).to include(attendant_name: "Mdm Rosnah", attendant_phone: "+65 9111 3333")
  end

  it "refuses attendant legs on a trip that is not a School Run" do
    post api_v1_trips_path, params: { trip: school_run(kind: "ad_hoc", direction: nil, days: nil, end_mode: nil, calendar_id: nil, price_basis: nil,
                                                       attendant_dropoff_attributes: dropoff_else) }, as: :json
    expect(json).to have_error_field("attendant_pickup_attributes", code: "school_run_only")
  end
end
