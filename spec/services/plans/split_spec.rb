require "rails_helper"

# A route plan split on a date (Plans::ApplyChange, user 2026-12-29): the cover buses, single-run covers, Route Charges and runs of its
# routes go on without a gap, a duplicate or a second charge; Plans::SplitLosses lists what splits before that lost.
RSpec.describe "Plans split on a date", type: :request do
  include_context "with bus request plans"

  let(:d16) { Date.new(2026, 11, 16) }
  let(:regular) { create(:vehicle, plate: "PC1111A") }
  let(:spare) { create(:vehicle, plate: "PC2222B", operator: create(:operator, name: "Lion Coaches")) }
  let(:route) { f[:am].routes.first }

  around { |example| travel_to(Time.zone.local(2026, 11, 2, 9, 0)) { ActsAsTenant.with_tenant(company) { example.run } } }

  before do
    f[:year].terms.last.update!(starts_on: "2026-09-01", ends_on: "2026-12-18")
    regular.driver_schedules.create!(driver: create(:driver, name: "Ahmad"), starts_on: Date.new(2026, 1, 1))
    route.vehicle_changes.create!(vehicle: regular, effective_from: Date.new(2026, 10, 1))
  end

  def sync = Occurrences::Sync.call(routes: SchoolRoute.pluck(:id), from: Date.new(2026, 11, 2))
  def split(date = d16, rid: "R5") = Plans::ApplyChange.call(f[:school], { session: "AM", from: date, rid:, op: "leave" }).tap { sync }
  def versions = SchoolRoute.joins(:plan).where(number: 1, school_plans: { session: "am" }).order("school_plans.effective_from").to_a
  def runs = TripOccurrence.where(school_route_id: versions.map(&:id)).where.not(status: %w[removed skipped]).order(:date).to_a
  def cover!(from: "2026-11-10", to: "2026-11-30", **attrs) = route.replacements.create!(vehicle: spare, starts_on: from, ends_on: to, arranged_by: "us", daily_rate: 120, reason: "Workshop", **attrs)
  def losses = Plans::SplitLosses.call.map { [ it.route, it.kind, it.from.iso8601, it.to&.iso8601, it.days, it.amount ] }

  it "keeps a cover bus across the date unbroken: one run a day on it, the same pay, no gap and no overlap" do
    cover!
    cover!(from: "2026-12-07", to: "2026-12-08")
    sync
    pay = -> { SchoolPay::Cost.new(f[:school], Date.new(2026, 11, 1)).call[:auto].transform_values { |l| l.sum { it[:sign] * it[:amount] } } }
    before = { runs: runs.map { [ it.id, it.date, it.vehicle_id ] }, pay: pay.call }
    split
    split(Date.new(2026, 11, 23), rid: "R4")
    expect({ runs: runs.map { [ it.id, it.date, it.vehicle_id ] }, pay: pay.call }).to eq(before)
    expect(before[:runs].select { it[2] == spare.id }.map { it[1] }).to eq((Date.new(2026, 11, 10)..Date.new(2026, 11, 30)).select(&:on_weekday?) + [ Date.new(2026, 12, 7), Date.new(2026, 12, 8) ])
    expect(versions.map { |r| r.replacements.map { [ it.starts_on.day, it.ends_on.day, it.daily_rate ] } }).to eq([ [ [ 10, 15, 120 ] ], [ [ 16, 22, 120 ] ], [ [ 23, 30, 120 ], [ 7, 8, 120 ] ] ])
    expect(losses).to eq([])
  end

  it "keeps what was changed by hand on a run: its bus, its time, a cancel and the cover of one run" do
    sync
    moved, cancelled, covered = [ 17, 18, 19 ].map { |day| runs.find { it.date.day == day } }
    Occurrences::Edit.new(moved, user).shift_today!("06:50")
    Occurrences::Edit.new(cancelled, user).cancel!
    Replacement.new(kind: "veh", vehicle: spare, arranged_by: "operator").tap { it.attach_run(covered) }.save!
    sync
    split
    expect(moved.reload).to have_attributes(school_route_id: versions.last.id, start_time_hm: "06:50", status: "scheduled")
    expect(cancelled.reload.status).to eq("cancelled")
    expect(covered.reload.vehicle_id).to eq(spare.id)
    expect(runs.map(&:date)).to eq(runs.map(&:date).uniq)
    expect(Occurrences::Verify.call.grep(/AM 1/)).to eq([])
  end

  it "does not make a run again that was driven on the day of the split" do
    sync
    travel_to Time.zone.local(2026, 11, 16, 9, 0) # the morning run is over
    split
    expect(runs.select { it.date == d16 }.map(&:school_route_id)).to eq([ versions.first.id ])
    expect(runs.find { it.date == d16 + 1 }.school_route_id).to eq(versions.last.id)
  end

  it "keeps a Route Charge: the same school bill, each day charged once" do
    f[:year].build_fare_table(payer: "bus", basis: "distance", trip: "both", cycle: "month", months: (1..12).to_a, distribution: "equal", bus_count: "plan").tap do |t|
      t.bus_rates.build(bus_type: "MEDIUM_23", rate: 1500)
      t.save!
    end
    SchoolSetup.lock!(school: f[:school], year: f[:year], section: :fares, user:)
    route.update!(bus_type: "MEDIUM_23")
    charge = ->(on, value, **a) { RouteCharge.create!(school: f[:school], school_route: route, starts_on: on, kind: "amt", value:, reason: "Long route", **a) }
    charge.("2026-10-01", 90, status: "check")
    charge.("2026-11-24", 200)
    bill = -> { SchoolBills::Draft.call(AcademicYear.find(f[:year].id), 10)[:bills].sum { it[:amount] } }
    before = bill.call
    expect(before).to be > 1500
    split
    expect(bill.call).to eq(before)
    expect(versions.map { |r| r.charges.map { [ it.starts_on.iso8601, it.value ] } }).to eq([ [ [ "2026-10-01", 90 ] ], [ [ "2026-10-01", 90 ], [ "2026-11-24", 200 ] ] ])
    expect(RouteCharge.to_check.count).to eq(1)
    expect(losses).to eq([])
  end

  it "works the copy's fill and Summary out again from its routes (WIP 7: a reseed found them stale)" do
    f[:am].routes.each { it.update!(riders_count: it.riders.count, fill: (it.riders.count.to_f / it.student_seats).round(4), span_seconds: (it.end_time - it.start_time) * 60) }
    f[:am].update!(summary: Plans.summary(f[:am].reload, []))
    split
    copy = versions.last.plan.reload
    expect(copy).not_to eq(f[:am])
    expect(copy.routes.map { [ it.number, it.riders_count, it.fill.to_f ] }).to eq([ [ 1, 3, 0.75 ], [ 2, 1, 0.3333 ] ])
    expect(copy.summary).to eq(JSON.parse(Plans.summary(copy, copy.unassigned).to_json))
    expect(copy.summary["avgFill"]).not_to eq(f[:am].reload.summary["avgFill"])
  end

  it "lists what a split before this lost, with days and amount, and nothing that was put back" do
    cover = cover!
    RouteCharge.create!(school: f[:school], school_route: route, starts_on: "2026-10-01", kind: "amt", value: 90, reason: "Long route")
    sync
    one = runs.find { it.date.day == 18 }
    Occurrences::Edit.new(one, user).cancel!
    allow(Plans::CarryRoute).to receive(:call)
    split
    expect(losses).to eq([ [ "AM 1", "cover_bus", "2026-11-16", "2026-11-30", 11, 1320 ], [ "AM 1", "route_charge", "2026-11-16", nil, nil, 90 ], [ "AM 1", "run_change", "2026-11-18", "2026-11-18", 1, nil ] ])
    versions.last.replacements.create!(cover.attributes.except("id", "school_route_id").merge("starts_on" => "2026-11-20"))
    expect(losses.first).to eq([ "AM 1", "cover_bus", "2026-11-16", "2026-11-19", 4, 480 ])
  end
end
