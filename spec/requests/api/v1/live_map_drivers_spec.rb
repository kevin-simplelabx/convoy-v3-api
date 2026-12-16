require "rails_helper"

# Live Map › On Shift, No Vehicle (V4-A4): the company's drivers on shift with no bus and no run on the road, with the place
# the Driver app sent (under this company), the phone model and "on shift since"; the search filters them; another company, a
# driver working for another company, an old place and a driver with a bus are never listed.
RSpec.describe "Live Map drivers without a vehicle" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:other) { create(:company, name: "Eastern Coaches") }
  let(:now) { Time.zone.local(2026, 11, 2, 9, 0) }
  let(:ops) { create(:user, company:, permissions: %w[plans]) }

  def member_in(co, name, phone, on: true, place: 1.minute.ago, under: co)
    member = within_tenant(co) { create(:driver, name:, phone:) }
    account = DriverAccount.for_phone!(phone).tap(&:link_memberships!)
    account.shift_events.create!(on_shift: true, at: now - 2.hours, source: "manual") if on
    account.update_columns(on_shift: on, shift_changed_at: now - 2.hours) # rubocop:disable Rails/SkipsModelValidations
    account.create_location!(lat: 1.30, lng: 103.85, gps_signal: "good", recorded_at: place, company_id: under.id) if place
    [ member, account ]
  end

  def drivers
    sign_in_as(ops)
    get api_v1_live_map_path, params: { q: @q }.compact
    expect(response).to have_http_status(:ok)
    json[:drivers_without_vehicle]
  end

  before { travel_to now }

  it "lists a driver on shift with no vehicle: name, phone, since, phone model, place and stale" do
    _, account = member_in(company, "Haziq Rahman", "+6590077811")
    jwt = account.jwts.create!(jti: SecureRandom.uuid, exp: 1.day.from_now, last_used_at: now)
    DriverDevice.create!(driver_account: account, driver_jwt: jwt, platform: "ios", push_token: "t1", model: "iPhone 15")
    rows = drivers
    expect(rows.size).to eq(1)
    expect(rows.first).to include(name: "Haziq Rahman", phone: "+6590077811", kind: "driver", device_model: "iPhone 15", lat: 1.30, lng: 103.85, stale: false)
    expect(Time.zone.parse(rows.first[:on_shift_since])).to eq(now - 2.hours)
    expect(Time.zone.parse(rows.first[:recorded_at])).to eq(now - 1.minute)
  end

  it "leaves device_model empty until the app sends it, and marks a place older than 5 minutes stale" do
    member_in(company, "Haziq Rahman", "+6590077811", place: 6.minutes.ago)
    expect(drivers.first).to include(device_model: nil, stale: true)
  end

  it "leaves out a driver with a default vehicle, off shift, an old place, no place or a run on the road" do
    with_bus, = member_in(company, "Has Bus", "+6590000001")
    within_tenant(company) { create(:vehicle).driver_schedules.create!(driver: with_bus, starts_on: now.to_date - 5) }
    member_in(company, "Off Shift", "+6590000002", on: false)
    member_in(company, "Old Place", "+6590000003", place: 13.hours.ago)
    member_in(company, "No Place", "+6590000004", place: nil)
    busy, = member_in(company, "On The Road", "+6590000005")
    within_tenant(company) do
      trip = create(:trip, start_time: "08:30", end_time: "09:30", starts_on: now.to_date)
      TripOccurrence.create!(trip:, client: trip.client, date: now.to_date, start_time: 510, end_time: 570, starts_at: now.change(hour: 8, min: 30),
                             ends_at: now.change(hour: 9, min: 30), kind: "ad_hoc", trip_label: "TID1", driver: busy, run_key: "r", started_at: now - 20.minutes)
    end
    member_in(company, "Free", "+6590000006")
    expect(drivers.map { it[:name] }).to eq([ "Free" ])
  end

  it "filters by q on name or phone" do
    member_in(company, "Haziq Rahman", "+6590077811")
    member_in(company, "Siti Aminah", "+6590077822")
    @q = "haz"
    expect(drivers.map { it[:name] }).to eq([ "Haziq Rahman" ])
    @q = "7822"
    expect(drivers.map { it[:name] }).to eq([ "Siti Aminah" ])
  end

  it "does not show another company's drivers" do
    member_in(other, "Eastern Driver", "+6590077833")
    expect(drivers).to eq([])
  end

  it "shows a driver of two companies only where the place was reported" do
    within_tenant(company) { create(:driver, name: "Both Ways", phone: "+6590077844") }
    within_tenant(other) { create(:driver, name: "Both Ways", phone: "+6590077844") }
    account = DriverAccount.for_phone!("+6590077844").tap(&:link_memberships!)
    account.update_columns(on_shift: true, shift_changed_at: now - 1.hour) # rubocop:disable Rails/SkipsModelValidations
    account.create_location!(lat: 1.3, lng: 103.8, recorded_at: 1.minute.ago, company_id: other.id)
    expect(drivers).to eq([]) # working at Eastern Coaches
    account.location.update!(company_id: company.id)
    expect(drivers.map { it[:name] }).to eq([ "Both Ways" ])
    sign_in_as(create(:user, company: other, permissions: %w[plans]))
    get api_v1_live_map_path
    expect(json[:drivers_without_vehicle]).to eq([])
  end

  it "needs the vehicles or plans permission" do
    sign_in_as(create(:user, company:, permissions: %w[finance]))
    get api_v1_live_map_path
    expect(response).to have_http_status(:forbidden)
  end

  describe "from the Driver app" do
    let(:token) { driver_token("90077811") }

    before { within_tenant(company) { create(:driver, name: "Haziq", phone: "+6590077811") } }

    it "keeps the place under the picked company when on shift with no bus, and Switch Company moves it away" do
      post api_v1_driver_app_positions_path, params: { points: [ { at: now.iso8601, lat: 1.28, lng: 103.86, accuracy_m: 10 } ] }, headers: as(token), as: :json
      expect(json.dig(:data, :vehicle)).to be_nil
      expect(DriverAccount.find_by!(phone: "+6590077811").location.company_id).to eq(company.id)
      expect(drivers.map { it[:name] }).to eq([ "Haziq" ])
      expect { DriverApp::PickMembership.call(jwt: DriverAccount.find_by!(phone: "+6590077811").jwts.first, member: nil) }
        .to change { DriverLocation.pick(:company_id) }.from(company.id).to(nil)
      expect(drivers).to eq([])
    end

    it "saves the phone model from PUT /driver/device and keeps it when a later call leaves it out" do
      put api_v1_driver_app_device_path, params: { device: { platform: "ios", push_token: "fcm-1", model: "  iPhone 15 " } }, headers: as(token), as: :json
      expect(response).to have_http_status(:no_content)
      expect(DriverDevice.pick(:model)).to eq("iPhone 15")
      put api_v1_driver_app_device_path, params: { device: { platform: "ios", push_token: "fcm-1" } }, headers: as(token), as: :json
      expect(DriverDevice.pick(:model)).to eq("iPhone 15") # a later call without it keeps what the app sent
    end
  end
end
