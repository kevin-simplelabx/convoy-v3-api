require "rails_helper"

# Driver shift log as periods (V5-A1, Q1 / Q1b): the Driver app sends each change (event ids make a retry harmless, the
# reminder is its own source), Account > Shift History by day (past midnight split, open shift to now), Fleet > Drivers
# Shift Log only inside the company's membership, and the driver's shift on the Ops Overview rows.
RSpec.describe "Driver shift log" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:day) { Date.new(2026, 12, 16) }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar", phone: "+6591234567", joined_at: Time.zone.local(2026, 12, 14, 12, 0))
      bus = create(:vehicle, plate: "PD3318K")
      bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      trip = create(:trip, start_time: "08:00", end_time: "09:00", starts_on: day)
      occ = TripOccurrence.create!(trip:, client: trip.client, date: day, start_time: 480, end_time: 540, starts_at: day.in_time_zone.change(hour: 8),
                                   ends_at: day.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "TID000001", vehicle: bus, driver: kumar, run_key: "r")
      { kumar:, occ: }
    end
  end
  let(:account) { DriverAccount.find_by!(phone: "+6591234567") }
  let(:token) { driver_token("91234567") }
  let(:t) { ->(d, hm) { Time.zone.parse("2026-12-#{d} #{hm}") } }

  before { travel_to Time.zone.local(2026, 12, 16, 7, 50) }

  def put_shift(on, at, **extra)
    put api_v1_driver_app_shift_path, params: { on:, at: at.iso8601, **extra }, headers: as(token), as: :json
    json
  end

  def history(**params)
    get api_v1_driver_app_shifts_path, params:, headers: as(token)
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  it "keeps periods, ignores a retried event id and a change older than the last one, logs the reminder" do
    token
    data = put_shift(true, t.(15, "05:52"), event_id: "e1")[:data]
    expect([ data[:on], Time.zone.parse(data[:since]) ]).to eq([ true, t.(15, "05:52") ])
    put_shift(false, t.(15, "14:40"), event_id: "e2", source: "reminder")
    put_shift(true, t.(15, "05:52"), event_id: "e1") # the queue sent it again
    put_shift(true, t.(15, "13:00"), event_id: "e3") # older than the last change
    expect(account.shifts.count).to eq(1)
    expect(account.shifts.first).to have_attributes(start_source: "manual", end_source: "reminder", start_company_id: company.id)

    put api_v1_driver_app_shift_path, params: { on: false, source: "trip_start" }, headers: as(token), as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "lists days with periods: past midnight split onto the next day, an open shift to now" do
    token
    account.shifts.create!(started_at: t.(14, "15:30"), ended_at: t.(15, "01:10"), start_source: "manual", end_source: "manual")
    account.shifts.create!(started_at: t.(15, "05:52"), ended_at: t.(15, "14:40"), start_source: "manual", end_source: "manual")
    account.shifts.create!(started_at: t.(16, "06:12"), start_source: "trip_start")

    data = history
    expect(data[:now][:on]).to be(true)
    expect(data[:days].map { [ it[:date], it[:total_minutes] ] }).to eq([ [ "2026-12-16", 98 ], [ "2026-12-15", 70 + 528 ], [ "2026-12-14", 510 ] ])
    expect(data[:days][0][:periods].first).to include(to: nil, started_by: "trip_start")
    expect(data[:days][1][:periods].first).to include(continued: true, started_by: nil, ended_by: "manual")
    expect(data[:days][2][:periods].first).to include(continues: true, ended_by: nil)
    expect(history(from: "2026-12-15", to: "2026-12-15")[:days].map { it[:date] }).to eq([ "2026-12-15" ])

    get api_v1_driver_app_shifts_path, params: { from: "2026-12-16", to: "2026-12-15" }, headers: as(token)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "shows Convoy OS only the membership window, and the run only when it is the company's" do
    token
    account.shifts.create!(started_at: t.(13, "06:00"), ended_at: t.(13, "14:00"), start_source: "manual", end_source: "manual") # before joining
    account.shifts.create!(started_at: t.(14, "06:00"), ended_at: t.(14, "15:00"), start_source: "manual", end_source: "manual") # joined at 12:00
    put_shift(false, t.(16, "07:00"))
    post start_api_v1_driver_app_run_path(f[:occ].id), params: { client_id: SecureRandom.uuid }, headers: as(token), as: :json
    expect(response).to have_http_status(:ok), json.inspect

    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    get api_v1_driver_shifts_path(f[:kumar])
    data = json[:data]
    expect(data[:now]).to include(on: true)
    expect(data[:days].map { [ it[:date], it[:total_minutes] ] }).to eq([ [ "2026-12-16", 0 ], [ "2026-12-14", 180 ] ])
    expect(data[:days][0][:periods].first).to include(started_by: "trip_start", trip: { id: f[:occ].id, date: "2026-12-16", trip_label: "TID000001" })
    expect(data[:days][1][:periods].first).to include(started_by: nil, trip: nil) # clipped at joining

    travel 1.hour
    other = create(:company, name: "Eastern Coaches")
    other_driver = within_tenant(other) { create(:driver, phone: "+6591234567", joined_at: t.(16, "08:00")) }
    sign_in_as(create(:user, company: other, permissions: %w[vehicles]))
    get api_v1_driver_shifts_path(other_driver)
    expect(json.dig(:data, :days, 0, :periods, 0)).to include(trip: nil, started_by: nil)
    expect(json.dig(:data, :now)).to include(on: true, since: nil) # went on before joining
  end

  it "puts the driver's shift on the Ops Overview rows" do
    token
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    get api_v1_ops_control_path, params: { tab: "all" }
    expect(json.dig(:data, :rows).first[:driver]).to include(name: "Kumar", shift: { on: true, since: nil })

    put_shift(false, t.(16, "07:40"))
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    get api_v1_ops_control_path, params: { tab: "all" }
    expect(json.dig(:data, :rows).first.dig(:driver, :shift)).to include(on: false)
  end
end
