require "rails_helper"

# WIP 7: plans a confirmed bus request changed before ApplyChange worked their figures out again (`rake plans:stale_figures`).
RSpec.describe Plans::StaleFigures, type: :request do
  include_context "with bus request plans"

  around { |example| travel_to(Time.zone.local(2026, 11, 2, 9, 0)) { ActsAsTenant.with_tenant(company) { example.run } } }

  before do
    f[:year].terms.last.update!(starts_on: "2026-09-01", ends_on: "2026-12-18")
    f[:am].routes.each { it.update!(riders_count: it.riders.count, fill: (it.riders.count.to_f / it.student_seats).round(4), span_seconds: (it.end_time - it.start_time) * 60) }
    f[:am].update!(summary: Plans.summary(f[:am].reload, []))
  end

  def copy = f[:school].plans.where(session: "am").order(:effective_from).last

  it "lists a split's copy left as the code before 30/12 did, changes nothing until asked, then nothing is left" do
    Plans::ApplyChange.call(f[:school], { session: "AM", from: Date.new(2026, 11, 16), rid: "R5", op: "leave" })
    expect(described_class.call).to eq([])

    # As before e9de604 / 4d4d758 / 30/12: the original's Summary, the old fill, a span from before the times moved.
    am2 = copy.routes.find_by!(number: 2)
    am2.update_columns(riders_count: 2, fill: 0.6667, span_seconds: 1200)
    copy.update_columns(summary: f[:am].reload.summary)
    stale = copy.attributes.slice("summary")
    Occurrences::Sync.call(routes: [ am2.id ], from: Date.current)
    pax = -> { TripOccurrence.where(school_route_id: am2.id).where.not(status: "removed").distinct.pluck(:pax) }
    expect(pax.call).to eq([ 2 ])

    row = described_class.call.sole
    expect(row).to have_attributes(plan_id: copy.id, school: "Hill School")
    expect(row.what.first).to eq("AM 2: riders_count 2.0 → 1.0, fill 0.6667 → 0.3333, span_seconds 1200.0 → 2100.0")
    expect(row.what.last).to eq("Summary riders 5.0 → 4.0, assigned 5.0 → 4.0, avgFill 0.71 → 0.54")
    expect(copy.attributes.slice("summary")).to eq(stale)
    expect(am2.reload.fill.to_f).to eq(0.6667)

    expect(described_class.call(apply: true).size).to eq(1)
    expect(am2.reload).to have_attributes(riders_count: 1, fill: 0.3333, span_seconds: 2100)
    expect(pax.call).to eq([ 1 ])
    expect(copy.summary).to eq(JSON.parse(Plans.summary(copy, copy.unassigned).to_json))
    expect(described_class.call).to eq([])
  end

  it "keeps the engine's span while the route runs at the engine's times" do
    route = f[:am].routes.first
    route.update_columns(engine_route: { "startT" => route.start_time, "endT" => route.end_time }, span_seconds: 2400)
    SchoolPlanChange.create!(school_plan: f[:am], from_date: Date.new(2026, 11, 16), rid: "R5", op: "leave", text: "AM off the route", created_at: Time.current)
    f[:am].update!(summary: Plans.summary(f[:am].reload, []))
    expect(described_class.call).to eq([])
  end
end
