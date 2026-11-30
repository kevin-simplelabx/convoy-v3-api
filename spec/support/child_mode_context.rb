# The Tan Family of the child mode specs (WIP D3a / D3b): Ethan (rider E-1) on St. Stephen's AM 1 (Blk 412 Bedok North, 07:20)
# and PM 1 (home 14:30), Kara (K-9) on the same buses, Rachel (Mother, Admin) + David (Father) + Grandma; the bay; helpers
# to sign Ethan in (child_token), read Home, find runs, sweep, drive the morning run.
RSpec.shared_context "convoy app child mode" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:day) { Date.new(2026, 11, 3) }
  let!(:f) do
    within_tenant(company) do
      bus = create(:vehicle, plate: "SBA3546K", seats: 40, make: "Yutong", model: "ZK6107")
      spare = create(:vehicle, plate: "PC7475L", seats: 40)
      adha = create(:driver, name: "Adha bin Ali")
      keith = create(:driver, name: "Keith Lee")
      aunty = Attendant.create!(name: "Mdm Siti", phone: "+6591112222")
      school = School.create!(name: "St. Stephen's School", short_name: "SSS", lat: 1.3138, lng: 103.9283)
      year = AcademicYears::Create.call(school:, start_year: 2026, start_month: 1)
      year.terms.second.update!(starts_on: "2026-06-29", ends_on: "2026-11-19")
      %w[E-1 K-9].each { school.riders.create!(rid: it, name: it == "E-1" ? "Ethan Tan" : "Kara Lim", grade: "P4", postal: "460412", am: true, pm: true, source: "manual") }
      am = school.plans.create!(name: "AM", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
      route = am.routes.create!(number: 1, label: "AM 1", start_time: "07:00", end_time: "07:40", bus_type: "LARGE_40", seats: 40, attendant: aunty)
      stops = [ [ "Blk 11 Chai Chee", "07:00", 1.3270, 103.9230 ], [ "Blk 22 Bedok", "07:08", 1.3290, 103.9260 ],
                [ "Blk 412 Bedok North", "07:20", 1.3236, 103.9300 ], [ "Blk 99 Tampines", "07:28", 1.3400, 103.9500 ] ]
                .each_with_index.map { |(n, t, lat, lng), i| route.stops.create!(position: i, name: n, scheduled_time: t, lat:, lng:) }
      SchoolRouteRider.create!(school_route: route, stop: stops[2], rid: "E-1")
      SchoolRouteRider.create!(school_route: route, stop: stops[0], rid: "K-9")
      route.vehicle_changes.create!(vehicle: bus, effective_from: Date.new(2026, 10, 1))
      pm = school.plans.create!(name: "PM", session: "pm", effective_from: Date.new(2026, 10, 1), in_use: true)
      pm_route = pm.routes.create!(number: 1, label: "PM 1", start_time: "13:50", end_time: "14:40", bus_type: "LARGE_40", seats: 40)
      pm_stops = [ [ "Blk 412 Bedok North", "14:30" ], [ "Blk 11 Chai Chee", "14:38" ] ]
                 .each_with_index.map { |(n, t), i| pm_route.stops.create!(position: i, name: n, scheduled_time: t, lat: 1.3236, lng: 103.93) }
      SchoolRouteRider.create!(school_route: pm_route, stop: pm_stops[0], rid: "E-1")
      SchoolRouteRider.create!(school_route: pm_route, stop: pm_stops[1], rid: "K-9")
      pm_route.vehicle_changes.create!(vehicle: bus, effective_from: Date.new(2026, 10, 1))
      SchoolBusBay.create!(school:, name: "Gate 2 bus bay", where_to_wait: "Under the canopy by Gate 2")
      { school:, route:, pm_route:, stops:, bus:, spare:, adha:, keith: }
    end
  end
  let!(:rachel) { app_user(mobile: "9188 2045", name: %w[Rachel Tan]) }
  let!(:david) { app_user(mobile: "9177 3301", name: %w[David Tan]) }
  let!(:grandma) { app_user(mobile: "9650 1187", name: [ "Mei Ling", "Tan" ]) }
  let!(:home) do
    h = Household.create!(name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2", lat: 1.3236, lng: 103.93, created_by: rachel[0])
    h.members.create!(app_account: rachel[0], status: :active, admin: true, billing_contact: true, relationship: "Mother", invited_via: :creator, joined_at: 1.day.ago)
    h.members.create!(app_account: david[0], status: :active, relationship: "Father", invited_via: :manual, joined_at: 1.day.ago)
    h.members.create!(app_account: grandma[0], status: :active, relationship: "Grandparent", invited_via: :manual, joined_at: 1.day.ago)
    h
  end
  let!(:ethan) { home.dependants.create!(name: "Ethan Tan", birth_date: "2017-03-14", level: "P4", school_name: "St. Stephen's School") }
  let!(:family) do
    within_tenant(company) do
      fam = Family.create!(school: f[:school], household: home, code: "FAM-0001", name: "Tan Family")
      FamilyRider.create!(family: fam, school: f[:school], rid: "E-1", dependant: ethan)
      fam
    end
  end
  let(:token) { child_token }

  before do
    travel_to Time.zone.local(2026, 11, 3, 5, 0)
    within_tenant(company) { Occurrences::Sync.call(routes: [ f[:route], f[:pm_route] ]) }
  end

  def child_token
    post child_login_code_api_v1_convoy_app_household_path(ethan.id), headers: app_as(rachel[1]), as: :json
    qr = json[:data][:qr]
    integration_session.bearer_token = nil
    post api_v1_convoy_app_child_session_path, params: { code: qr, device_id: "ethan-phone", device_name: "iPhone 13", platform: "ios" }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data][:token]
  end

  def as_child(t = token) = { "Authorization" => "Bearer #{t}" }
  def child_get(path, t = token) = get(path, headers: as_child(t))
  def home_data(t = token)
    child_get(api_v1_convoy_app_child_home_path, t)
    expect(response).to have_http_status(:ok), response.body.truncate(600)
    json[:data]
  end
  def occ(route = f[:route], date = day) = within_tenant(company) { TripOccurrence.find_by!(school_route_id: route.id, date:) }
  def sweep = ConvoyApp::Alerts::Sweep.call
  def bell = ChildNotification.where(dependant_id: ethan.id).order(:id)

  def drive!(late: 0, position: [ 1.3290, 103.9260 ])
    within_tenant(company) do
      o = occ
      o.update!(started_at: day.in_time_zone.change(hour: 6, min: 55))
      [ 0, 1 ].each do |i|
        at = day.in_time_zone.change(hour: 7, min: i * 8) + late.minutes
        o.stop_events.create!(company_id: company.id, position: i, arrived_at: at, departed_at: at + 1.minute)
      end
      VehicleLivePosition.create!(vehicle: f[:bus], lat: position[0], lng: position[1], speed_kmh: 30, heading: 90, recorded_at: Time.current)
    end
  end

  def set_run(o, **cols) = within_tenant(company) { o.update_columns(**cols) } # rubocop:disable Rails/SkipsModelValidations
end
