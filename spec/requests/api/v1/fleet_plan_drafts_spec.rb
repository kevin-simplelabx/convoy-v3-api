require "rails_helper"

# V4-F3: Plan drafts (moves, driver changes, Live changed since this draft, compare, apply) and approvals.
# Today is Tuesday 15/12/2026 09:00; drafts take effect on Monday 21/12 (within 7 days: the notice "ask" rule).
RSpec.describe "Plan drafts" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:) }
  let(:date) { Date.new(2026, 12, 21) }
  let(:a) { [ 1.30, 103.80 ] }
  let(:b) { [ 1.30, 103.85 ] }
  let!(:f) do
    within_tenant(company) do
      shah = create(:operator, name: "Shah Fauzi")
      pd1 = create(:vehicle, plate: "PD1001A", seats: 45)
      pd2 = create(:vehicle, plate: "PD2002B", seats: 45)
      pc3 = create(:vehicle, plate: "PC3003C", seats: 45, operator: shah)
      eric = create(:driver, name: "Eric Pang")
      tony = create(:driver, name: "Tony Tan")
      VehicleDriverSchedule.create!(vehicle: pd1, driver: eric, starts_on: Date.new(2026, 10, 1))
      VehicleDriverSchedule.create!(vehicle: pd2, driver: tony, starts_on: Date.new(2026, 10, 1))
      trip = lambda do |title, bus, start, finish, **attrs|
        create(:trip, :weekdays, title:, start_time: start, end_time: finish, price: 100, price_basis: "trip",
                                 stops_attributes: [ { position: 0, name: "#{title} start", use: "pu", lat: a[0], lng: a[1] },
                                                     { position: 1, name: "#{title} end", use: "do", lat: b[0], lng: b[1] } ],
                                 vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus&.id } ], **attrs)
      end
      t1 = trip.("Morning Run", pd1, "07:00", "08:00")
      t2 = trip.("Office Run", pd2, "07:30", "08:30")
      t3 = trip.("Evening Run", pd1, "18:00", "19:00")
      school = School.create!(name: "St. Stephen's School")
      plan = school.plans.create!(name: "AM Plan", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
      route = plan.routes.create!(number: 1, label: "AM 1", start_time: "06:00", end_time: "06:50", bus_type: "MEDIUM_23", riders_count: 20)
      route.stops.create!(position: 0, name: "Bedok Mall", lat: 1.325, lng: 103.93)
      route.vehicle_changes.create!(vehicle: pd2, effective_from: Date.new(2026, 10, 1))
      Occurrences::Sync.call(trips: [ t1, t2, t3 ], routes: [ route ], from: Date.new(2026, 12, 15))
      { pd1:, pd2:, pc3:, eric:, tony:, t1:, t2:, t3:, route: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    sign_in_as(admin)
  end

  def key(trip) = "trip:#{trip.id}:run:0:slot:1"
  def route_key = "route:#{f[:route].id}"
  def card(k) = json.dig(:data, :cards).find { it[:key] == k }
  def column(vehicle) = json.dig(:data, :columns).find { it[:id] == vehicle&.id }

  def start_draft(name: "January changes")
    post api_v1_fleet_plan_drafts_path, params: { name:, effective_from: date.iso8601, note: "New term" }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    t { FleetPlanDraft.find(json.dig(:data, :id)) }
  end

  def t(&) = within_tenant(company, &)
  def version_of(draft) = t { draft.reload.lock_version }

  def move(draft, k, vehicle, lock_version: version_of(draft))
    patch move_item_api_v1_fleet_plan_draft_path(draft, key: k), params: { vehicle_id: vehicle&.id, lock_version: }, as: :json
  end

  def runs_on(trip, day = date) = within_tenant(company) { TripOccurrence.where(trip:, date: day, part: 1).to_a }

  it "starts a draft from Live on its date, moves cards (a move back is no change), checks lock_version and answers the board" do
    draft = start_draft
    expect(json[:data]).to include(name: "January changes", effective_from: "2026-12-21", status: "draft", moves_count: 0, created_by: include(id: admin.id))
    expect(t { draft.items.pluck(:item_key) }).to contain_exactly(key(f[:t1]), key(f[:t2]), key(f[:t3]), route_key)

    move(draft, key(f[:t1]), f[:pd2])
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :draft)).to include(id: draft.id, changes_count: 1, live_changed_count: 0)
    expect(card(key(f[:t1]))).to include(vehicle_id: f[:pd2].id, moved: true, live_vehicle: { id: f[:pd1].id, plate: "PD1001A" })
    expect(column(f[:pd2])[:card_keys]).to include(key(f[:t1]))
    expect(column(f[:pd2])[:clashes]).to eq([ [ key(f[:t1]), key(f[:t2]) ] ])

    move(draft, key(f[:t1]), f[:pd2], lock_version: 0)
    expect(response).to have_http_status(:conflict)

    move(draft, key(f[:t1]), f[:pd1])
    expect(json.dig(:data, :draft, :changes_count)).to eq(0)
    expect(t { draft.items.find_by(item_key: key(f[:t1])) }).to have_attributes(moved: false, vehicle_id: nil)

    move(draft, key(f[:t3]), nil)
    expect(card(key(f[:t3]))).to include(vehicle_id: nil, moved: true)

    move(draft, "trip:0:run:0:slot:1", f[:pd2])
    expect(json.dig(:error, :code)).to eq("not_in_live")

    get api_v1_fleet_plan_board_path, params: { draft_id: draft.id, date: "2026-12-28" }
    expect(json.dig(:data, :date)).to eq("2026-12-21")
    expect(card(key(f[:t3]))).to include(moved: true)
  end

  it "changes default drivers; a driver taken from another bus leaves it with none" do
    draft = start_draft
    patch driver_api_v1_fleet_plan_draft_path(draft, vehicle_id: f[:pd2].id), params: { driver_id: f[:eric].id, lock_version: version_of(draft) }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(column(f[:pd2])).to include(driver: include(name: "Eric Pang"), driver_changed: true)
    expect(column(f[:pd1])).to include(driver: nil, driver_changed: true)
    expect(json.dig(:data, :draft, :driver_changes_count)).to eq(2)

    patch driver_api_v1_fleet_plan_draft_path(draft, vehicle_id: f[:pc3].id), params: { driver_id: f[:eric].id }, as: :json
    expect(json.dig(:error, :message)).to match(a_string_ending_with("Only your own buses have a default driver"))

    # back to the driver the bus has: no change
    patch driver_api_v1_fleet_plan_draft_path(draft, vehicle_id: f[:pd2].id), params: { driver_id: f[:tony].id }, as: :json
    expect(t { draft.drivers.count }).to eq(0)
  end

  it "compares with Live: moves with approval and notice rule, operator pay hint, drivers, revenue per bus, warnings" do
    draft = start_draft
    move(draft, key(f[:t3]), f[:pc3])
    move(draft, route_key, f[:pd1])
    get compare_api_v1_fleet_plan_draft_path(draft)
    expect(response).to have_http_status(:ok), json.inspect
    data = json[:data]
    evening = data[:moves].find { it[:key] == key(f[:t3]) }
    expect(evening).to include(from: include(plate: "PD1001A"), to: include(plate: "PC3003C", ownership: "operator"), approval: "mgr", you_approve: true,
                               operator_pay: { agreed: nil, budget: nil })
    expect(evening[:notice]).to include(window: "ask", audience_text: "Driver and client")
    expect(data[:send_later_default]).to be_present
    expect(data[:send_hours].first).to eq(data[:send_later_default])
    expect(data[:moves].find { it[:key] == route_key }).to include(approval: "sb", operator_pay: nil, notice: include(window: "ask", audience: %w[driver parents]))
    expect(data[:buses].find { it.dig(:vehicle, :plate) == "PC3003C" }[:revenue_change].to_d).to be_positive
    expect(data[:counts]).to include(changes: 2, written_now: 2, waiting: 0)
    expect(data[:warnings]).to include(confirm: false, clashes: [], unassigned: [])
  end

  it "applies: assignments from the date (with operator pay), the route's bus, default drivers, notices, a version; then it is read only" do
    draft = start_draft
    post apply_api_v1_fleet_plan_draft_path(draft), as: :json
    expect(json.dig(:error, :code)).to eq("no_changes")

    move(draft, key(f[:t3]), f[:pc3])
    move(draft, route_key, f[:pd1])
    move(draft, key(f[:t1]), f[:pd2]) # clashes with Office Run on PD2002B
    patch driver_api_v1_fleet_plan_draft_path(draft, vehicle_id: f[:pd2].id), params: { driver_id: f[:eric].id }, as: :json

    post apply_api_v1_fleet_plan_draft_path(draft), params: { notice: "keep_pending", pay: { key(f[:t3]) => "85" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "confirm", details: { clashes: 1, unassigned: 0 })

    move(draft, key(f[:t1]), f[:pd1])
    # the driver schedule's runs are refreshed by OccurrenceDriverJob after the commit
    perform_enqueued_jobs(only: OccurrenceDriverJob) do
      post apply_api_v1_fleet_plan_draft_path(draft), params: { notice: "keep_pending", pay: { key(f[:t3]) => "85" }, lock_version: version_of(draft) }, as: :json
    end
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(status: "applied", applied_by: include(id: admin.id))
    expect(json[:meta]).to include(written: 2, waiting: 0, drivers: 2, notices: { sent: 0, pending: 2, not_sent: 0 })

    within_tenant(company) do
      a3 = f[:t3].assignments.sole
      expect(a3).to have_attributes(effective_from: date, assignee: "operator", vehicle_id: f[:pc3].id, pay_amount: 85, pay_basis: "run", fleet_plan_draft_id: draft.id)
      expect(f[:route].vehicle_changes.find_by(effective_from: date)).to have_attributes(vehicle_id: f[:pd1].id, fleet_plan_draft_id: draft.id)
      expect(VehicleDriverSchedule.where(starts_on: date).pluck(:vehicle_id, :driver_id)).to contain_exactly([ f[:pd2].id, f[:eric].id ], [ f[:pd1].id, nil ])
      notices = BusChangeNotice.where(fleet_plan_draft_id: draft.id)
      expect(notices.pluck(:source, :status, :school_route_id).map(&:first).uniq).to eq([ "plan" ])
      expect(notices.find_by(trip: f[:t3])).to have_attributes(status: "pending", to_vehicle_id: f[:pc3].id, audience: %w[driver client], occurrence_date: date)
      expect(notices.find_by(school_route: f[:route]).message).to end_with("Changed in Plan")
      version = FleetPlanVersion.find(json.dig(:meta, :version_id))
      expect(version).to have_attributes(auto: true, date:, name: "Applied: January changes", fleet_plan_draft_id: draft.id)
      expect(version.items.find_by(item_key: key(f[:t3])).vehicle_id).to eq(f[:pc3].id)
      expect(version.drivers.find_by(vehicle: f[:pd2]).driver_id).to eq(f[:eric].id)
      # earlier dates keep the old bus; from the date the runs are on the new one
      expect(runs_on(f[:t3], date - 3).map(&:vehicle_id)).to eq([ f[:pd1].id ])
      expect(runs_on(f[:t3]).map { [ it.vehicle_id, it.operator_cost ] }).to eq([ [ f[:pc3].id, 85 ] ])
    end
    expect(within_tenant(company) { Occurrences::Verify.call }).to be_empty

    move(draft, key(f[:t1]), f[:pd2])
    expect(json.dig(:error, :code)).to eq("applied")
    delete api_v1_fleet_plan_draft_path(draft)
    expect(json.dig(:error, :code)).to eq("applied")
  end

  it "keeps what the person applying may not approve as requests; approvers decide from the draft's date" do
    member = create(:user, company:, permissions: %w[vehicles])
    planner = create(:user, company:, permissions: %w[schools plans planview])
    manager = create(:user, company:, permissions: User::ROLE_PRESETS.find { it[:id] == "opsmgr" }[:permissions])
    sign_in_as(member)
    draft = start_draft
    move(draft, key(f[:t3]), f[:pd2])
    move(draft, route_key, f[:pd1])
    post apply_api_v1_fleet_plan_draft_path(draft), params: { force: true }, as: :json
    expect(json[:meta]).to include(written: 0, waiting: 2)
    expect(runs_on(f[:t3]).map(&:vehicle_id)).to eq([ f[:pd1].id ])
    expect(t { f[:t3].assignments.to_a }).to be_empty

    get api_v1_fleet_plan_requests_path, params: { mine: 1 }
    expect(json[:data]).to be_empty
    expect(json[:meta]).to include(waiting_for_you: 0, approver_kinds: [], counts: { pending: 2 })

    sign_in_as(planner)
    get api_v1_trip_notifications_path
    expect(json.dig(:meta, :plan_requests_waiting)).to eq(1)
    get api_v1_fleet_plan_requests_path, params: { mine: 1 }
    sb = json[:data].sole
    expect(sb).to include(kind: "sb", kind_label: "School Bus admin", title: f[:route].title, can_decide: true, draft: { id: draft.id, name: "January changes" })
    mgr = t { FleetPlanRequest.find_by!(kind: "mgr") }
    post approve_api_v1_fleet_plan_request_path(mgr), as: :json
    expect(response).to have_http_status(:forbidden)

    post approve_api_v1_fleet_plan_request_path(sb[:id]), params: { note: "OK for term 1" }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(status: "approved", decided_by: include(id: planner.id), note: "OK for term 1")
    expect(json[:meta]).to include(written: true, notices: include(pending: 1))
    within_tenant(company) { expect(f[:route].vehicle_changes.find_by(effective_from: date).vehicle_id).to eq(f[:pd1].id) }
    post approve_api_v1_fleet_plan_request_path(sb[:id]), as: :json
    expect(json.dig(:error, :code)).to eq("decided")

    sign_in_as(manager)
    post decline_api_v1_fleet_plan_request_path(mgr), params: { note: "Not this term" }, as: :json
    expect(json[:data]).to include(status: "declined", note: "Not this term")
    expect(runs_on(f[:t3]).map(&:vehicle_id)).to eq([ f[:pd1].id ])
  end

  it "approves from today when the draft's date has passed, and notes an item no longer in Live" do
    member = create(:user, company:, permissions: %w[vehicles])
    sign_in_as(member)
    draft = start_draft
    move(draft, key(f[:t3]), f[:pd2])
    move(draft, key(f[:t1]), f[:pd2])
    post apply_api_v1_fleet_plan_draft_path(draft), params: { force: true }, as: :json
    t3, t1 = %w[t3 t1].map { |name| t { FleetPlanRequest.find_by!(item_key: key(f[name.to_sym])) } }
    within_tenant(company) { f[:t1].discard! }

    travel_to Time.zone.local(2026, 12, 23, 9, 0)
    sign_in_as(admin)
    post approve_api_v1_fleet_plan_request_path(t3), params: { notice: "dont_send" }, as: :json
    expect(json[:data][:note]).to eq("Written from #{company.format_date(Date.new(2026, 12, 23))}")
    within_tenant(company) { expect(f[:t3].assignments.sole.effective_from).to eq(Date.new(2026, 12, 23)) }
    post approve_api_v1_fleet_plan_request_path(t1), as: :json
    expect(json[:data]).to include(status: "approved")
    expect(json[:data][:note]).to start_with("No longer in Live")
    expect(json[:meta][:written]).to be(false)
  end

  it "lists Live changes since the draft with where they came from; Keep My Plan, Take Live, Add to Draft, Noted" do
    draft = start_draft
    move(draft, key(f[:t1]), f[:pd2])
    travel 1.minute
    dispatcher = create(:user, company:, name: "Rachel Tan")
    within_tenant(company) do
      occ = runs_on(f[:t1]).sole
      Occurrences::Move.call(occurrence: occ, vehicle: f[:pc3], scope: "later", user: dispatcher, notice: "dont_send")
      Occurrences::Move.call(occurrence: runs_on(f[:t3]).sole, vehicle: f[:pd2], scope: "later", user: dispatcher, notice: "dont_send")
      f[:t2].discard!
      create(:trip, :weekdays, title: "New Contract", start_time: "12:00", end_time: "13:00", price: 50, price_basis: "trip",
                               stops_attributes: [ { position: 0, name: "X", use: "pu" }, { position: 1, name: "Y", use: "do" } ],
                               vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:pd1].id } ])
    end

    get live_changes_api_v1_fleet_plan_draft_path(start_draft(name: "Fresh"))
    expect(json[:meta]).to eq(count: 0, counts: { moved: 0, added: 0, removed: 0 })

    get api_v1_fleet_plan_board_path, params: { draft_id: draft.id }
    expect(json.dig(:data, :draft, :live_changed_count)).to eq(4)

    get live_changes_api_v1_fleet_plan_draft_path(draft)
    expect(response).to have_http_status(:ok), json.inspect
    rows = json[:data].index_by { it[:key] }
    expect(json.dig(:meta, :counts)).to eq(moved: 2, added: 1, removed: 1)
    expect(rows[key(f[:t1])]).to include(change: "moved", base_vehicle: include(plate: "PD1001A"), live_vehicle: include(plate: "PC3003C"),
                                         draft_vehicle: include(plate: "PD2002B"), origin: include(from: "scheduler", by: { id: dispatcher.id, name: "Rachel Tan" }))
    expect(rows[key(f[:t2])]).to include(change: "removed", title: "Office Run")
    added = json[:data].find { it[:change] == "added" }

    review = lambda do |k, decision|
      post review_api_v1_fleet_plan_draft_path(draft, key: k), params: { decision:, lock_version: version_of(draft) }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
    end
    review.(key(f[:t1]), "keep")
    expect(card(key(f[:t1]))).to include(vehicle_id: f[:pd2].id, moved: true, live_vehicle: include(plate: "PC3003C"))
    review.(key(f[:t3]), "take")
    expect(card(key(f[:t3]))).to include(vehicle_id: f[:pd2].id, moved: false)
    review.(added[:key], "add")
    review.(key(f[:t2]), "noted")
    expect(json.dig(:data, :draft, :live_changed_count)).to eq(0)

    post review_api_v1_fleet_plan_draft_path(draft, key: key(f[:t3])), params: { decision: "take" }, as: :json
    expect(json.dig(:error, :code)).to eq("not_listed")
  end

  it "names a change written by another draft as Plan" do
    first = start_draft(name: "Term 1")
    second = start_draft(name: "Term 1 drivers")
    travel 1.minute
    move(first, key(f[:t3]), f[:pd2])
    post apply_api_v1_fleet_plan_draft_path(first), params: { force: true }, as: :json
    get live_changes_api_v1_fleet_plan_draft_path(second)
    expect(json[:data].sole).to include(key: key(f[:t3]), origin: include(from: "plan", draft: { id: first.id, name: "Term 1" }, by: include(id: admin.id)))
  end

  it "edits (a new date takes a new base, moves kept), copies a draft, deletes, lists; a Convoy Admin reads only" do
    draft = start_draft
    move(draft, key(f[:t3]), f[:pd2])
    before = version_of(draft)
    patch api_v1_fleet_plan_draft_path(draft), params: { name: "February changes", effective_from: "2026-12-22", lock_version: before }, as: :json
    expect(json[:data]).to include(name: "February changes", effective_from: "2026-12-22", moves_count: 1, lock_version: before + 1)
    patch api_v1_fleet_plan_draft_path(draft), params: { effective_from: "2026-12-01" }, as: :json
    expect(json.dig(:error, :message)).to eq("Pick the date it takes effect, from today on")

    post api_v1_fleet_plan_drafts_path, params: { name: " ", effective_from: "2026-12-22" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "name_required", message: "Give the draft a name")
    post api_v1_fleet_plan_drafts_path, params: { effective_from: "2026-12-22" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)

    post api_v1_fleet_plan_drafts_path, params: { name: "Copy", effective_from: "2026-12-22", copy_from_id: draft.id }, as: :json
    expect(json[:data]).to include(moves_count: 1)
    copy = json.dig(:data, :id)

    get api_v1_fleet_plan_drafts_path
    expect(json[:data].map { it[:name] }).to eq([ "Copy", "February changes" ])
    delete api_v1_fleet_plan_draft_path(copy)
    expect(response).to have_http_status(:no_content)

    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get compare_api_v1_fleet_plan_draft_path(draft)
    expect(response).to have_http_status(:ok)
    move(draft, key(f[:t1]), f[:pd2])
    expect(response).to have_http_status(:forbidden)
    post api_v1_fleet_plan_drafts_path, params: { name: "X", effective_from: "2026-12-22" }, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
