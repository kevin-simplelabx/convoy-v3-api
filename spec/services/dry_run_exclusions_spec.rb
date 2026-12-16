require "rails_helper"

# V4-D1 (Q5, Q6): a Dry Run is a real bus on the road but never money, clients or riders. One example per module that
# leaves it out. Each dry run row below carries a price, driver pay and operator cost as if one had leaked in, and its
# trip keeps a client (New Trip > Dry Run allows one for reference), so only the kind keeps it out.
# Today is Thursday 05/11/2026 10:00; the runs were on Tuesday 03/11.
RSpec.describe "Dry runs left out of money, clients and riders" do
  include PortalHelpers

  let(:company) { create(:company) }
  let(:day) { Date.new(2026, 11, 3) }
  let(:now) { Time.zone.local(2026, 11, 5, 10, 0) }
  let!(:f) do
    within_tenant(company) do
      client = create(:client, name: "Google")
      own = create(:vehicle, plate: "PD997M")
      managed = create(:vehicle, plate: "PC7475L", operator: create(:operator, name: "Hup Seng"))
      driver = create(:driver, name: "Eric Pang")
      paid = create(:trip, client:, title: "MBC Charter", starts_on: day, price: 100)
      dry = create(:trip, kind: :dry_run, client:, title: "Dry Run: MBC Charter", starts_on: day)
      { client:, own:, managed:, driver:, paid:, dry:, admin: create(:user, :admin, company:) }
    end
  end

  before { travel_to now }

  def run(trip, date: day, hour: 8, **attrs)
    TripOccurrence.create!(trip:, client: f[:client], date:, start_time: hour * 60, end_time: (hour + 1) * 60,
                           starts_at: date.in_time_zone.change(hour:), ends_at: date.in_time_zone.change(hour: hour + 1), kind: trip.kind,
                           trip_label: trip.decorate.trip_id, run_key: "r#{trip.id}", price: 100, trip_value: 30, **attrs)
  end

  # The same completed run on the paid trip and on the dry run: { paid:, dry: }.
  def both(**attrs)
    within_tenant(company) { { paid: run(f[:paid], status: "completed", **attrs), dry: run(f[:dry], status: "completed", **attrs) } }
  end

  it "Client Invoices / Invoice Log: never billed" do
    r = both(vehicle: f[:own])
    within_tenant(company) do
      billed = ClientInvoices::Billable.call(month: day, today: now.to_date).flat_map(&:bill).map(&:id)
      expect(billed).to include(r[:paid].id)
      expect(billed).not_to include(r[:dry].id)
    end
  end

  it "Operator Payments: never paid to the operator" do
    r = both(vehicle: f[:managed], operator: f[:managed].operator, operator_cost: 80)
    within_tenant(company) do
      refs = OperatorPay::Due.call(now:).map(&:ref)
      expect(refs).to include("run:#{r[:paid].id}:#{day}")
      expect(refs).not_to include("run:#{r[:dry].id}:#{day}")
    end
  end

  it "driver pay (Pay::DriverMonth, so trip targets and volume too): not one of the driver's runs" do
    r = both(vehicle: f[:own], driver: f[:driver])
    within_tenant(company) do
      runs = Pay::DriverMonth.call(driver: f[:driver], month: day, now:).runs.map { it.occurrence.id }
      expect(runs).to eq([ r[:paid].id ])
    end
  end

  it "on-time / attendance bonuses (Pay::Reliability): not counted" do
    within_tenant(company) do
      run(f[:paid], vehicle: f[:own], driver: f[:driver])
      run(f[:dry], vehicle: f[:own], driver: f[:driver], started_at: day.in_time_zone.change(hour: 8))
      bonus = instance_double(PayBonus, reliability_otp?: false, starts_on: day.beginning_of_month, ends_on: nil, excluded_periods: [])
      expect(Pay::Reliability.call(driver: f[:driver], month: day, bonus:, now:)).to eq(0.0)
    end
  end

  it "Vehicle P&L: no revenue line" do
    both(vehicle: f[:own])
    within_tenant(company) do
      lines = Finance::VehiclePl.call(vehicles: [ f[:own] ], from: day, to: day, today: now.to_date).dig(f[:own].id, day.beginning_of_month)
      revenue = lines.select { it[:kind] == "revenue" }
      expect(revenue.sum { it[:amount] }).to eq(100)
      expect(revenue.map { it[:category] }).not_to include(a_string_matching(/Dry Run/))
    end
  end

  it "Dashboard revenue: not counted" do
    both(vehicle: f[:own])
    within_tenant(company) do
      expect(Dashboard::Widgets.new(user: f[:admin], period: "month", now:).send(:rev)[:value]).to eq(100)
    end
  end

  it "Ops Control: no late / not started / no-show alerts, but still on the board" do
    within_tenant(company) do
      today = now.to_date
      paid = run(f[:paid], date: today, hour: 10, vehicle: f[:own], driver: f[:driver])
      dry = run(f[:dry], date: today, hour: 10, vehicle: f[:own], driver: f[:driver])
      late = now + 5.minutes
      checks = [ paid, dry ].to_h { [ it.kind, OpsControl::Check.new(it, now: late, session: nil, last_seen: nil) ] }
      expect(checks["ad_hoc"].hits.map(&:kind)).to include("start", "miss")
      expect(checks["dry_run"].hits).to be_empty
      expect(OpsControl.runs(late).pluck(:id)).to include(dry.id)
    end
  end

  it "Client Portal: not on the client's map" do
    within_tenant(company) do
      today = now.to_date
      run(f[:dry], date: today, hour: 11, vehicle: f[:own])
      user = portal_user(f[:client], email: "ann@google.com", role: "adm")
      map = Portal::Map.new(client_user: user, now:)
      ids = Portal::Map::ACTIVITIES.keys.flat_map { map.call(activity: it)[:runs] }.map { it[:id] }
      expect(ids).to be_empty
    end
  end

  it "Convoy App: not one of the employer's routes" do
    within_tenant(company) do
      shuttle = create(:trip, client: f[:client], title: "Staff Shuttle")
      shuttle.update_columns(kind: "corporate_shuttle") # rubocop:disable Rails/SkipsModelValidations
      expect(ConvoyApp::Shuttles.trips_of([ f[:client].id ], now.to_date).map(&:id)).to eq([ shuttle.id ])
    end
  end
end
