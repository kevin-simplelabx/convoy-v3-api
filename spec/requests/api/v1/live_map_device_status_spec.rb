require "rails_helper"

# Live Map device status ring (V5-D2, Q11, R3): worked out when a position arrives and stored (moving / parked / idle / weak /
# alarm), Offline on read after 10 minutes; heading only when moving; a tracker wins over the phone; the phone's Approximate /
# mock / accuracy; the managed operator on the row; the 72 h map cut; drivers with no vehicle get a status too.
RSpec.describe "Live Map device status" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:now) { Time.zone.local(2026, 11, 2, 8, 20) }
  let!(:f) do
    within_tenant(company) do
      island = create(:operator, name: "Island Coaches")
      bus = create(:vehicle, plate: "SBA3546A")
      managed = create(:vehicle, plate: "SJA2277M", operator: island)
      tracker = TrackingDevice.create!(vehicle: bus, kind: "gps_tracker", name: "OTW GPS T-8 tracker")
      phone = TrackingDevice.create!(vehicle: bus, kind: "driver_app", name: "Google Pixel 7", identifier: "driver_app:1")
      managed_tracker = TrackingDevice.create!(vehicle: managed, kind: "gps_tracker", name: "OTW GPS T-8 tracker")
      { island:, bus:, managed:, tracker:, phone:, managed_tracker: }
    end
  end

  before do
    travel_to now
    sign_in_as(create(:user, company:, permissions: %w[plans]))
  end

  def ping(device, at: now - 5, lat: 1.30, lng: 103.85, **report)
    within_tenant(company) { Telematics::Ping.call(device: f[device], at:, lat:, lng:, **report) }
  end

  def row(plate = "SBA3546A")
    get api_v1_live_map_path
    json[:data].find { it[:plate] == plate }
  end

  def on_trip!
    within_tenant(company) do
      trip = create(:trip, start_time: "08:00", end_time: "09:00")
      TripOccurrence.create!(trip:, client: trip.client, date: now.to_date, start_time: 480, end_time: 540, starts_at: now.change(hour: 8),
                             ends_at: now.change(hour: 9), kind: "ad_hoc", trip_label: "TID000001", vehicle: f[:bus], run_key: "r1")
    end
  end

  it "gives each status from a tracker: moving with heading, idle / parked by ignition, alarm, offline after 10 minutes" do
    ping(:tracker, speed_kmh: 38, heading: 95)
    expect(row).to include(device_status: "moving", alarm_type: nil, device: { kind: "gps_tracker", name: "OTW GPS T-8 tracker", source: "tracker" })
    expect(row[:position]).to include(speed_kmh: 38, heading: 95)

    ping(:tracker, at: now - 4, speed_kmh: 0, heading: 95, acc: true)
    expect(row).to include(device_status: "idle")
    expect(row[:position][:heading]).to be_nil

    ping(:tracker, at: now - 3, speed_kmh: 0, acc: false)
    expect(row[:device_status]).to eq("parked")

    ping(:tracker, at: now - 2, speed_kmh: 70, alarm_type: "overspeed")
    expect(row).to include(device_status: "alarm", alarm_type: "overspeed")
    ping(:tracker, at: now - 1, speed_kmh: 0, alarm_type: "door_open")
    expect(row[:alarm_type]).to eq("other")

    travel_to now + 10.minutes
    expect(row).to include(device_status: "offline", state: "offline", alarm_type: nil, on_map: true)
    expect(json[:meta]).to include(offline_after_minutes: 10, map_cut_hours: 72)
  end

  it "without ignition: stopped on a trip is idle, else parked" do
    ping(:tracker, speed_kmh: 0)
    expect(row[:device_status]).to eq("parked")
    on_trip!
    ping(:tracker, at: now - 2, speed_kmh: 1)
    expect(row).to include(device_status: "idle", state: "on_trip")
  end

  it "shows Weak GPS for a 0,0 fix, keeping the last place, and leaves the point off the run" do
    occ = on_trip!
    ping(:tracker, at: now - 30, lat: 1.30, lng: 103.85, speed_kmh: 30)
    ping(:tracker, at: now - 5, lat: 0, lng: 0, speed_kmh: 0)
    expect(row).to include(device_status: "weak")
    expect(row[:position]).to include(lat: 1.30, lng: 103.85)
    expect(within_tenant(company) { occ.positions.count }).to eq(1)
  end

  it "lets a tracker win over the phone until the tracker has been quiet for 10 minutes" do
    ping(:tracker, at: now - 60, speed_kmh: 0, acc: false)
    ping(:phone, at: now - 5, speed_kmh: 40, accuracy_m: 8)
    expect(row).to include(device_status: "parked", device: include(source: "tracker"))

    travel_to now + 11.minutes
    ping(:phone, at: Time.current - 5, speed_kmh: 40, accuracy_m: 8)
    expect(row).to include(device_status: "moving", device: include(kind: "driver_app", source: "phone"))
    expect(row[:position][:accuracy_m]).to eq(8)

    ping(:tracker, at: Time.current - 2, speed_kmh: 0, acc: true)
    expect(row).to include(device_status: "idle", device: include(source: "tracker"))
  end

  it "gives the managed operator and drops a bus offline over 72 hours from the map, not from the list" do
    ping(:managed_tracker, at: now - 73.hours)
    r = row("SJA2277M")
    expect(r).to include(ownership: "managed", operator: { id: f[:island].id, name: "Island Coaches" }, device_status: "offline", on_map: false)
    expect(r[:position]).to be_present
    ping(:managed_tracker, at: now - 71.hours)
    expect(row("SJA2277M")[:on_map]).to be(true)
    expect(row[:operator]).to be_nil
  end

  describe "the phone (POST /driver/positions)" do
    let!(:kumar) do
      within_tenant(company) do
        create(:driver, name: "Kumar", phone: "+6591234567").tap { f[:bus].driver_schedules.create!(driver: it, starts_on: now.to_date - 30) }
      end
    end

    def send_points(*points)
      @token ||= driver_token("91234567")
      post api_v1_driver_app_positions_path, params: { points: points.map { { at: (now - 5).iso8601, lat: 1.30, lng: 103.85, **it } } },
                                             headers: as(@token), as: :json
      expect(response).to have_http_status(:ok), json.inspect
    end

    before { on_trip! }

    it "stores accuracy, Approximate and mock: weak; stopped on the trip: idle; no speed but moved 25 m: moving" do
      send_points({ speed_kmh: 0, accuracy_m: 12 })
      lp = -> { within_tenant(company) { f[:bus].reload.live_position } }
      expect(lp.call).to have_attributes(source: "phone", device_status: "idle", accuracy_m: 12, approximate: false, mock: false)

      send_points({ at: (now - 4).iso8601, speed_kmh: 0, accuracy_m: 150 })
      expect(lp.call.device_status).to eq("weak")
      send_points({ at: (now - 3).iso8601, speed_kmh: 30, approximate: true })
      expect(lp.call).to have_attributes(device_status: "weak", approximate: true)
      send_points({ at: (now - 2).iso8601, speed_kmh: 30, mock: true })
      expect(lp.call).to have_attributes(device_status: "weak", mock: true)

      send_points({ at: (now - 20).iso8601, speed_kmh: -1, accuracy_m: 5 }, { at: (now - 1).iso8601, lat: 1.3004, speed_kmh: -1, accuracy_m: 5 })
      expect(lp.call).to have_attributes(device_status: "moving", speed_kmh: nil)
    end
  end

  describe "drivers with no vehicle" do
    let!(:account) do
      within_tenant(company) { create(:driver, name: "Haziq Rahman", phone: "+6590077811") }
      DriverAccount.for_phone!("+6590077811").tap(&:link_memberships!).tap do
        it.shifts.create!(started_at: now - 2.hours, start_source: "manual")
      end
    end

    def remember(at, **point)
      DriverApp::Shift.remember(account.reload, { at:, lat: 1.30, lng: 103.85, gps_signal: "good", **point }, company:)
    end

    def driver_row = row && json[:drivers_without_vehicle].first

    it "is parked, moving or weak from the phone, offline after 20 minutes unless the phone says it is still here" do
      remember(now - 60, speed_kmh: 0, accuracy_m: 10)
      expect(driver_row).to include(device_status: "parked", source: "phone", heading: nil, accuracy_m: 10)
      remember(now - 30, speed_kmh: 20, heading: 180)
      expect(driver_row).to include(device_status: "moving", speed_kmh: 20, heading: 180)
      remember(now - 20, speed_kmh: 0, approximate: true)
      expect(driver_row[:device_status]).to eq("weak")

      travel_to now + 15.minutes # the idle phone's 15-minute gap: not offline yet
      expect(driver_row[:device_status]).to eq("weak")
      travel_to now + 20.minutes
      expect(driver_row[:device_status]).to eq("offline")
      DriverApp::Shift.still_here(account.reload, at: Time.current)
      expect(driver_row[:device_status]).to eq("weak")
    end
  end
end
