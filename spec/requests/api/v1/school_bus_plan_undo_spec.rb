require "rails_helper"

# School Bus › Route Plans › Undo / Redo on the server (V8-F1): every change answers meta.step; undo / redo the step the
# FE holds put the plan back (routes, stops, riders, bus, cover bus, prices, lock, dates, Delete Plan, Run Routing,
# Route Again), each audited as a change; 409 stale for a step that is not the latest, someone else's, or a plan
# changed elsewhere; adopt clears the steps; comments are never undone; view-only users cannot.
RSpec.describe "School Bus route plan undo / redo" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let!(:school) { school_with_stops(company) }
  let(:user) { create(:user, company:, permissions: %w[plans finance]) }
  let(:plan_id) { within_tenant(company) { SchoolPlan.last.id } }
  let(:points) { within_tenant(company) { Stop.order(:code).map { it.points.first.id } } }
  let(:run_step) { @run_step }

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
    perform_enqueued_jobs { post api_v1_school_routing_runs_path(school), params: { session: "am" } }
    get api_v1_routing_run_path(json.dig(:data, :id))
    @run_step = json.dig(:data, :step)
  end

  def routes = json.dig(:data, :routes).index_by { |r| r[:label] }
  def layout = json.dig(:data, :routes).map { |r| [ r[:id], r[:label], r[:locked], r[:bus_type], r[:stops].map { |s| [ s[:name], s[:time], s[:riders] ] } ] }
  def step = json.dig(:meta, :step)
  def undo!(id) = post(undo_api_v1_plan_path(plan_id), params: { step: id }, as: :json)
  def redo!(id) = post(redo_api_v1_plan_path(plan_id), params: { step: id }, as: :json)

  it "undoes and redoes stop, lock and bus size changes in order, and a new change clears Redo" do
    expect(run_step).to include(plan_id:, label: "Run Routing", undone: false)
    get api_v1_plan_path(plan_id)
    original = layout
    am1, am2 = json.dig(:data, :routes).map { |r| r[:id] }

    put stops_api_v1_route_path(am1), params: { stops: [ { stop_point_id: points[0], riders: %w[R10 R12] }, { stop_point_id: points[2], riders: %w[R30 R31 R32] },
                                                          { stop_point_id: points[1], riders: %w[R20 R21 R22] } ], step_label: "Add stops to AM 1" }, as: :json
    stops_step = step
    expect(stops_step).to include(label: "Add stops to AM 1", undone: false)
    edited = layout
    edited_unassigned = json.dig(:data, :unassigned)
    patch api_v1_route_path(am2), params: { route: { bus_type: "SMALL_13" } }
    size_step = step
    expect(size_step[:label]).to eq("Change bus size on AM 2")
    patch api_v1_route_path(am1), params: { route: { locked: true } }
    lock_step = step
    expect(lock_step[:label]).to eq("Lock or unlock AM 1")
    patch api_v1_route_path(am1), params: { route: { locked: true } } # nothing changes: no step
    expect(step).to be_nil

    undo!(stops_step[:id]) # not the latest
    expect(response).to have_http_status(:conflict)
    expect(json[:error]).to include(code: "stale", message: "Undo or redo the latest change first")

    undo!(lock_step[:id])
    expect(json[:meta]).to eq(step: lock_step.merge(undone: true), message: "Undone: Lock or unlock AM 1")
    expect(routes["AM 1"][:locked]).to be(false)
    undo!(size_step[:id])
    expect(routes["AM 2"]).to include(bus_type: "MEDIUM_23")
    expect(layout).to eq(edited)
    undo!(stops_step[:id])
    expect(layout).to eq(original)
    expect(json.dig(:data, :unassigned)).to eq([])
    expect(json.dig(:data, :summary)).to include(assigned: 12, unassigned: 0)

    redo!(lock_step[:id]) # redo goes first-undone-last
    expect(json[:error]).to include(code: "stale")
    redo!(stops_step[:id])
    expect(json[:meta][:message]).to eq("Redone: Add stops to AM 1")
    expect(layout).to eq(edited)
    expect(json.dig(:data, :unassigned)).to eq(edited_unassigned)

    patch api_v1_route_path(am1), params: { route: { hidden: true } } # a new change: Redo is gone
    expect(step[:label]).to eq("Hide or show AM 1")
    redo!(size_step[:id])
    expect(json[:error]).to include(code: "stale", message: "This change can no longer be undone. The plan was adopted, scheduled or changed by a bus request since")

    within_tenant(company) do
      audit = SchoolPlan.find(plan_id).audits.where(comment: "Redo Add stops to AM 1").sole
      expect(audit.user).to eq(user)
      expect(SchoolRoute.find(am1).audits.where(comment: "Undo Lock or unlock AM 1")).to exist
    end
  end

  it "undoes a deleted route, the bus, cover bus and price of a route with their ids" do
    get api_v1_plan_path(plan_id)
    original = layout
    am2 = json.dig(:data, :routes, 1, :id)
    bus = within_tenant(company) { create(:vehicle, plate: "PD6604E") }
    cover = within_tenant(company) { create(:vehicle, plate: "PD1125G") }

    post vehicle_api_v1_route_path(am2), params: { vehicle_id: bus.id, from: "2026-11-02" }
    bus_step = step
    expect(bus_step[:label]).to eq("Change bus on AM 2")
    post replacements_api_v1_route_path(am2), params: { vehicle_id: cover.id, from: "2026-11-05", to: "2026-11-06" }
    cover_step = step
    expect(cover_step[:label]).to eq("Change cover bus on AM 2")
    post prices_api_v1_route_path(am2), params: { effective_from: "2026-11-01", mode: "fixed", monthly: 3000 }
    price_step = step
    expect(price_step[:label]).to eq("Change price of AM 2")
    delete api_v1_route_path(am2)
    delete_step = step
    expect(routes.keys).to eq([ "AM 1" ])

    undo!(delete_step[:id])
    expect(layout).to eq(original) # same route id, stops, riders
    within_tenant(company) do
      route = SchoolRoute.find(am2)
      expect([ route.vehicle_changes.map(&:vehicle_id), route.replacements.map(&:vehicle_id), route.prices.map(&:monthly) ]).to eq([ [ bus.id ], [ cover.id ], [ 3000 ] ])
    end
    undo!(price_step[:id])
    undo!(cover_step[:id])
    undo!(bus_step[:id])
    expect(response).to have_http_status(:ok)
    within_tenant(company) do
      route = SchoolRoute.find(am2)
      expect([ route.vehicle_changes.count, route.replacements.count, route.prices.count ]).to eq([ 0, 0, 0 ])
    end
    redo!(bus_step[:id])
    within_tenant(company) { expect(SchoolRoute.find(am2).vehicle_changes.sole.vehicle_id).to eq(bus.id) }
  end

  it "undoes Delete Plan, plan dates and Run Routing; comments stay" do
    patch api_v1_plan_path(plan_id), params: { plan: { effective_from: "2026-11-09" } }
    dates_step = step
    expect(dates_step[:label]).to eq("Change plan dates")
    post comments_api_v1_plan_path(plan_id), params: { body: "Check AM 2" }
    delete api_v1_plan_path(plan_id)
    expect(json).to match(data: { id: plan_id, deleted: true }, meta: { step: include(label: "Delete plan") })
    delete_step = step
    get api_v1_school_plans_path(school)
    expect(json[:data]).to eq([])
    get api_v1_plan_path(plan_id)
    expect(response).to have_http_status(:not_found)

    undo!(delete_step[:id])
    expect(json[:data]).to include(id: plan_id, deleted: false, effective_from: "2026-11-09")
    expect(json.dig(:data, :comments).map { it[:body] }).to eq([ "Check AM 2" ])
    undo!(dates_step[:id])
    expect(json[:data]).to include(effective_from: "2026-11-02")
    undo!(run_step[:id]) # Run Routing undone: the new plan is deleted
    expect(json[:data]).to include(deleted: true)
    get api_v1_school_plans_path(school)
    expect(json[:data]).to eq([])
    redo!(run_step[:id])
    expect(json[:data]).to include(deleted: false)
    get api_v1_school_plans_path(school)
    expect(json[:data].map { it[:id] }).to eq([ plan_id ])
  end

  it "undoes Route Again and Draw Routes" do
    get api_v1_plan_path(plan_id)
    original = layout
    am1 = json.dig(:data, :routes, 0, :id)
    patch api_v1_route_path(am1), params: { route: { locked: true } }
    perform_enqueued_jobs { post api_v1_plan_route_again_path(plan_id), params: { fleet: { MEDIUM_23: 3 } }, as: :json }
    get api_v1_routing_run_path(json.dig(:data, :id))
    again = json.dig(:data, :step)
    expect(again).to include(label: "Route Again", plan_id:)
    undo!(again[:id])
    expect(layout).to eq(original.map { |r| r[0] == am1 ? r.dup.tap { it[2] = true } : r })
    within_tenant(company) { expect(SchoolPlan.find(plan_id).routing_run.kind).to eq("new") }

    post api_v1_school_plans_path(school), params: { session: "pm" }
    drawn = json[:data][:id]
    expect(step).to include(plan_id: drawn, label: "Create manual plan")
    post undo_api_v1_plan_path(drawn), params: { step: step[:id] }, as: :json
    expect(json[:data]).to include(id: drawn, deleted: true)
  end

  it "answers 409 stale for a step someone else made a change after, or a plan changed elsewhere" do
    get api_v1_plan_path(plan_id)
    am1, am2 = json.dig(:data, :routes).map { |r| r[:id] }
    patch api_v1_route_path(am1), params: { route: { locked: true } }
    mine = step

    colleague = create(:user, company:, permissions: %w[plans], name: "Mei Ling")
    sign_in_as(colleague)
    undo!(mine[:id])
    expect(json[:error]).to include(code: "stale", message: "Only #{user.shown_name} can undo it")
    patch api_v1_route_path(am2), params: { route: { hidden: true } }
    sign_in_as(user)
    undo!(mine[:id])
    expect(response).to have_http_status(:conflict)
    expect(json[:error]).to include(code: "stale", message: "#{colleague.shown_name} changed this plan after this step. Reload to see the latest")
    expect(json.dig(:error, :details)).to include(reason: "newer", by: colleague.shown_name)

    patch api_v1_route_path(am1), params: { route: { locked: false } }
    mine = step
    within_tenant(company) { SchoolRoute.find(am1).update!(hidden: true) } # e.g. the Scheduler or a request, outside the steps
    undo!(mine[:id])
    expect(json[:error]).to include(code: "stale", details: { reason: "changed" })
  end

  it "clears the steps when the plan is adopted; view-only users cannot undo" do
    get api_v1_plan_path(plan_id)
    am1 = json.dig(:data, :routes, 0, :id)
    patch api_v1_route_path(am1), params: { route: { locked: true } }
    lock = step
    post adopt_api_v1_plan_path(plan_id), params: { from: "2026-11-02" }
    undo!(lock[:id])
    expect(json[:error]).to include(code: "stale", details: { reason: "gone" })

    sign_in_as(create(:user, company:, permissions: []))
    undo!(lock[:id])
    expect(response).to have_http_status(:forbidden)
  end

  it "undoes run charges of an adopted plan, and a charge moved to its run goes back where it was" do
    year = within_tenant(company) do
      y = AcademicYears::Create.call(school:, start_year: 2026, start_month: 1)
      AcademicYears::SaveCalendar.call(y, { operating_days: [ 1, 2, 3, 4, 5 ], structure: "semester", period_count: 2, cca_same_as_terms: true,
                                            terms: [ { starts_on: "2026-01-05", ends_on: "2026-05-29" }, { starts_on: "2026-06-29", ends_on: "2026-11-27" } ] }, user: nil)
      y
    end
    put api_v1_academic_year_fares_path(year), params: { payer: "bus", cycle: "month", months: [ 11 ], bill_to: { name: "SSS Finance", email: "fin@sss.edu.sg" },
                                                         bus_rates: [ { bus_type: "MEDIUM_23", rate: 1500 } ] }, as: :json
    post adopt_api_v1_plan_path(plan_id), params: { from: "2026-11-02" }
    am1, am2 = within_tenant(company) { SchoolPlan.find(plan_id).routes.map(&:id) }
    post charges_api_v1_route_path(am1), params: { starts_on: "2026-11-20", kind: "amt", value: 150, reason: "Long route" }
    add = step
    expect(add).to include(label: "Change run charges of AM 1")
    charge = json.dig(:data, 0, :id)
    within_tenant(company) { RouteCharge.find(charge).update!(status: "check") } # as carried by an adoption
    undo!(add[:id])
    expect(json[:error]).to include(code: "stale", details: { reason: "changed" }) # changed outside the steps
    within_tenant(company) { RouteCharge.find(charge).update!(status: "ok") }
    undo!(add[:id])
    within_tenant(company) { expect(RouteCharge.exists?(charge)).to be(false) }
    redo!(add[:id])
    within_tenant(company) { expect(RouteCharge.find(charge).school_route_id).to eq(am1) }

    patch api_v1_route_charge_path(charge), params: { school_route_id: am2 }
    move = step
    expect(move[:label]).to eq("Change run charges of AM 2")
    undo!(move[:id])
    within_tenant(company) { expect(RouteCharge.find(charge).school_route_id).to eq(am1) }
  end

  it "keeps the last 50 steps of a plan and purges deleted plans after 7 days" do
    within_tenant(company) do
      plan = SchoolPlan.find(plan_id)
      route = plan.routes.first
      52.times { |i| Plans::Steps.record(plan, "Lock or unlock AM 1", user:) { route.update!(locked: i.even?) } }
      expect(plan.steps.pluck(:seq)).to eq((4..53).to_a)

      Plans::Destroy.call(plan)
      travel 8.days
      Plans::Purge.call
      expect(SchoolPlan.with_discarded.exists?(plan_id)).to be(false)
      expect(SchoolPlanStep.where(school_plan_id: plan_id)).not_to exist
    end
  end
end
