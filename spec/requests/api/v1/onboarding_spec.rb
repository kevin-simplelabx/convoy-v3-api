require "rails_helper"

# New company onboarding (V4-A5): the tour flag, the Get Started checklist (every step worked out from the company's data),
# Hide / Show per user, and the sample pay (needs hr, adds nothing twice).
RSpec.describe "Onboarding" do
  let(:company) { create(:company, started_empty: true) }
  let(:admin) { create(:user, :admin, company:, permissions: User::PERMISSIONS) }
  let(:today) { Time.zone.today }

  def state
    get api_v1_onboarding_path
    expect(response).to have_http_status(:ok)
    json[:data]
  end

  def steps(data = state) = data.dig(:checklist, :steps).to_h { |s| [ s[:key], s[:done] ] }

  def own_vehicle = within_tenant(company) { create(:vehicle) }

  def own_driver(**) = within_tenant(company) { create(:driver, **) }

  def make_trip = within_tenant(company) { create(:trip, starts_on: today + 1) }

  def make_run(trip, vehicle: nil, date: today + 1, status: "scheduled")
    within_tenant(company) do
      TripOccurrence.create!(trip:, client: trip.client, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8),
                             ends_at: date.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "T#{date.jd}", run_key: "r#{date.jd}", vehicle:, status:)
    end
  end

  before { sign_in_as(admin) }

  it "starts a new company with every step open, the checklist showing and the tour to start" do
    data = state
    expect(data).to include(tour_done: false, tour_auto: true, all_done: false)
    expect(data[:checklist]).to include(show: true, hidden: false, done_count: 0, total: 6)
    expect(data[:checklist][:steps].pluck(:key)).to eq(%w[vehicle pay driver default_driver trip trip_on_bus])
    expect(steps.values).to all(be(false))
  end

  it "does not show the checklist by itself for an established company" do
    company.update!(started_empty: false)
    expect(state[:checklist]).to include(show: false, hidden: false)
    expect(state[:tour_auto]).to be(false)
  end

  it "ticks vehicle for an own vehicle only (an operator's bus does not count) and not for a removed one" do
    operator = within_tenant(company) { create(:operator, name: "Sub Co") }
    within_tenant(company) { create(:vehicle, operator:) }
    expect(steps["vehicle"]).to be(false)
    vehicle = own_vehicle
    expect(steps["vehicle"]).to be(true)
    vehicle.discard
    expect(steps["vehicle"]).to be(false)
  end

  it "ticks driver for an invited or joined driver, not a declined one" do
    own_driver(status: :declined)
    expect(steps["driver"]).to be(false)
    own_driver(status: :pending)
    expect(steps["driver"]).to be(true)
  end

  it "ticks pay for a pay scheme, and for a driver given a scheme (even when the scheme is later removed)" do
    create(:vehicle_type, seats: 13) unless VehicleType.exists?
    scheme = Pay::Samples.call(company:, user: admin)[:scheme]
    expect(steps["pay"]).to be(true)

    driver = own_driver
    within_tenant(company) do
      DriverPayScheme.new(company_id: company.id, driver:, pay_scheme: scheme, starts_on: today).save!(validate: false)
      scheme.discard
    end
    expect(steps["pay"]).to be(true)
  end

  it "ticks pay once the company runs trips with its own drivers and buses" do
    own_vehicle
    own_driver
    expect(steps["pay"]).to be(false)
    make_trip
    expect(steps["pay"]).to be(true)
  end

  it "ticks default_driver for a vehicle default driver entry with a driver, not a removal" do
    vehicle = own_vehicle
    driver = own_driver
    within_tenant(company) { vehicle.driver_schedules.create!(starts_on: today, start_time: 0, driver: nil) }
    expect(steps["default_driver"]).to be(false)
    within_tenant(company) { vehicle.driver_schedules.create!(starts_on: today + 1, start_time: 0, driver:) }
    expect(steps["default_driver"]).to be(true)
  end

  it "ticks trip for a trip" do
    make_trip
    expect(steps).to include("trip" => true, "trip_on_bus" => false)
  end

  it "ticks trip_on_bus for a run with a bus in the last 30 or next 60 days, not for one without a bus, outside the window or cancelled" do
    vehicle = own_vehicle
    trip = make_trip
    make_run(trip, date: today)
    make_run(trip, vehicle:, date: today + 61)
    make_run(trip, vehicle:, date: today - 31)
    make_run(trip, vehicle:, date: today + 1, status: "cancelled")
    expect(steps["trip_on_bus"]).to be(false)

    make_run(trip, vehicle:, date: today - 30)
    expect(steps["trip_on_bus"]).to be(true)
  end

  it "ticks trip_on_bus for a run on the last day of the window" do
    make_run(make_trip, vehicle: own_vehicle, date: today + 60)
    expect(steps["trip_on_bus"]).to be(true)
  end

  it "says all done and stops showing the card when every step is done" do
    vehicle = own_vehicle
    driver = own_driver
    within_tenant(company) { vehicle.driver_schedules.create!(starts_on: today, start_time: 0, driver:) }
    trip = make_trip
    make_run(trip, vehicle:)
    post api_v1_onboarding_pay_samples_path
    data = state
    expect(steps(data).values).to all(be(true))
    expect(data).to include(all_done: true)
    expect(data[:checklist]).to include(show: false, done_count: 6)
  end

  it "marks the tour done for the whole company, once" do
    post api_v1_onboarding_tour_done_path
    expect(response).to have_http_status(:ok)
    expect(json.dig(:data, :tour_done)).to be(true)
    first = company.reload.tour_done_at
    expect(first).to be_present
    post api_v1_onboarding_tour_done_path
    expect(company.reload.tour_done_at).to eq(first)

    sign_in_as(create(:user, company:, permissions: []))
    expect(state).to include(tour_done: true, tour_auto: false)
  end

  it "hides the checklist for this user only and brings it back with show" do
    other = create(:user, company:, permissions: [])
    post api_v1_onboarding_hide_path
    expect(json[:data][:checklist]).to include(show: false, hidden: true)
    expect(admin.reload.get_started_hidden_at).to be_present

    sign_in_as(other)
    expect(state[:checklist]).to include(show: true, hidden: false)

    sign_in_as(admin)
    post api_v1_onboarding_reveal_path
    expect(json[:data][:checklist]).to include(show: true, hidden: false)
    expect(admin.reload.get_started_hidden_at).to be_nil
  end

  it "keeps another company's records out of the checklist" do
    other = create(:company)
    within_tenant(other) { create(:vehicle) }
    within_tenant(other) { create(:driver) }
    expect(steps.values).to all(be(false))
  end

  describe "Convoy Admin viewing a company" do
    let(:convoy_admin) { create(:user, :convoy_admin) }

    before do
      sign_in_as(convoy_admin)
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
    end

    it "never gets the card or the tour, and cannot change anything" do
      data = state
      expect(data[:checklist]).to include(show: false)
      expect(data[:tour_auto]).to be(false)
      %i[api_v1_onboarding_tour_done_path api_v1_onboarding_hide_path api_v1_onboarding_reveal_path api_v1_onboarding_pay_samples_path].each do |r|
        post public_send(r)
        expect(response).to have_http_status(:forbidden), r.to_s
      end
      expect(company.reload.tour_done_at).to be_nil
    end
  end

  describe "pay samples" do
    before do
      create(:vehicle_type, seats: 13) unless VehicleType.exists?
    end

    it "needs the hr permission" do
      sign_in_as(create(:user, company:, permissions: %w[finance]))
      post api_v1_onboarding_pay_samples_path
      expect(response).to have_http_status(:forbidden)
      expect(within_tenant(company) { PayScheme.count }).to eq(0)
    end

    it "copies the sample rate plan and pay scheme (default) into the company and ticks pay" do
      post api_v1_onboarding_pay_samples_path
      expect(response).to have_http_status(:created)
      expect(json.dig(:data, :samples)).to include(created: %w[rate_plan scheme], rate_plan: hash_including(name: "Standard"), scheme: hash_including(name: "Basic + Trips"))
      expect(steps(json[:data])["pay"]).to be(true)

      within_tenant(company) do
        plan = PayRatePlan.kept.find_by!(name: "Standard")
        expect(plan.periods.pluck(:name)).to eq([ "Off Peak", "Peak", "Night", "Weekend and PH" ])
        expect(plan.vehicle_types.count).to eq(VehicleType.enabled_for(company).count)
        expect(plan.periods.find_by!(name: "Weekend and PH")).to have_attributes(takes_priority: true, days: %w[sat sun ph])
        expect(plan.periods.find_by!(name: "Weekend and PH").rates.first.per_trip).to eq(Pay::Samples.base_rate(plan.vehicle_types.first.seats).first + 4)
        expect(plan).not_to be_locked
        scheme = PayScheme.kept.find_by!(name: "Basic + Trips")
        expect(scheme).to have_attributes(is_default: true, pay_rate_plan_id: plan.id, basic_salary: 500, guaranteed_amount: 2200)
        expect(scheme.route_bands.count).to eq(3)
        expect(scheme.volume_tiers.count).to eq(2)
        expect(scheme.target_tiers.count).to eq(2)
        expect(scheme).not_to be_locked
      end
    end

    it "adds nothing the second time" do
      post api_v1_onboarding_pay_samples_path
      expect { post api_v1_onboarding_pay_samples_path }.not_to(change { within_tenant(company) { [ PayRatePlan.count, PayScheme.count, PayRatePeriod.count ] } })
      expect(response).to have_http_status(:ok)
      expect(json.dig(:data, :samples, :created)).to eq([])
    end

    it "leaves the company's own plan and scheme with those names alone, and does not take the default" do
      within_tenant(company) do
        plan = PayRatePlans::Save.call(plan: PayRatePlan.new, user: admin,
                                       params: { name: "standard", vehicle_type_ids: [ VehicleType.first.id ], periods: [ { name: "All", days: %w[mon], ranges: [ { start_time: "00:00", end_time: "23:59" } ] } ] })
        PaySchemes::Save.call(scheme: PayScheme.new, user: admin, params: { name: "Mine", is_default: true, pay_rate_plan_id: plan.id })
      end
      post api_v1_onboarding_pay_samples_path
      expect(json.dig(:data, :samples, :created)).to eq([ "scheme" ])
      within_tenant(company) do
        expect(PayRatePlan.kept.count).to eq(1)
        expect(PayScheme.kept.find_by!(name: "Mine")).to be_is_default
        expect(PayScheme.kept.find_by!(name: "Basic + Trips")).not_to be_is_default
      end
    end
  end
end
