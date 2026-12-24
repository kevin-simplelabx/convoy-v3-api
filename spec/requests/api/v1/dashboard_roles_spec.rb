require "rails_helper"

# Dashboard by role (V7-C2): each card needs one of its permissions, roles start from the preset (or the company's own
# version), View As locks the cards the viewer may not see and never works out their figures, and the 10 new cards read
# the company's records.
RSpec.describe "Dashboard by role" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:) }

  before { travel_to Time.zone.local(2026, 11, 2, 8, 30) }

  def widgets = json.dig(:data, :widgets)
  def cards = json.dig(:data, :pages).flat_map { |p| p[:items].map { it[:widget] } }

  it "starts each role from its preset and answers only the cards the role may see" do
    sign_in_as(create(:user, company:, permissions: %w[dash hr]))
    get api_v1_dashboard_layout_path
    expect(json[:data]).to include(role: { id: "hradmin", name: "HR Admin", as: false }, period: "month", follows_role: true, role_saved: false)
    expect(cards).to eq(%w[pay payset away duty noshow])
    get api_v1_dashboard_path
    expect(widgets.keys.map(&:to_s)).to match_array(%w[otp today util clotp duty away noshow pay payset])

    sign_in_as(create(:user, company:, permissions: %w[dash finance finview])) # Finance alone no longer sees vehicle money
    get api_v1_dashboard_path
    expect(widgets.keys.map(&:to_s)).to include("cinv", "opp", "clrisk")
    expect(widgets.keys.map(&:to_s)).not_to include("rev", "profit", "topbot", "loans", "coll") # coll: no school yet

    sign_in_as(create(:user, company:, permissions: %w[dash library vehicles])) # own mix: every card, work first
    get api_v1_dashboard_layout_path
    expect(json.dig(:data, :role, :id)).to eq("custom")
    expect(cards.first(4)).to eq(%w[alerts unas bkreq late])
    expect(cards).not_to include("libreq") # no school
  end

  it "lets people who manage users view a role, with the cards they may not see locked and never worked out" do
    viewer = create(:user, company:, permissions: %w[dash users vehicles])
    sign_in_as(viewer)
    get api_v1_dashboard_roles_path
    expect(json[:data].pluck(:id)).to eq(%w[opsmgr planner opsexec libmgr fleet finmgr finops hradmin viewer])

    expect_any_instance_of(Dashboard::Widgets).not_to receive(:pay) # rubocop:disable RSpec/AnyInstance
    expect_any_instance_of(Dashboard::Widgets).not_to receive(:payset) # rubocop:disable RSpec/AnyInstance
    get api_v1_dashboard_path, params: { as_role: "hradmin" }
    expect(json.dig(:data, :role)).to eq(id: "hradmin", name: "HR Admin", as: true)
    expect(widgets[:pay]).to eq(locked: true)
    expect(widgets[:payset]).to eq(locked: true)
    expect(widgets[:away]).to include(available: true, count: 0)
    expect(widgets).not_to have_key(:bkreq) # the viewer's card, but not the role's

    get api_v1_dashboard_role_path("hradmin")
    expect(json.dig(:data, :pages, 0, :items).to_h { [ it[:widget], it[:locked] ] }).to eq("pay" => true, "payset" => true, "away" => false, "duty" => false, "noshow" => false)
    get api_v1_dashboard_widgets_path, params: { as_role: "hradmin" }
    expect(json.dig(:data, :widgets).find { it[:key] == "pay" }).to include(locked: true, can_open: false)

    get api_v1_dashboard_path, params: { as_role: "admin" }
    expect(json.dig(:error, :code)).to eq("unknown_role")

    sign_in_as(create(:user, company:, permissions: %w[dash vehicles]))
    get api_v1_dashboard_path, params: { as_role: "hradmin" }
    expect(response).to have_http_status(:forbidden)
    get api_v1_dashboard_roles_path
    expect(response).to have_http_status(:forbidden)
  end

  it "saves a company's own start for a role; a person's own layout wins and Reset goes back to the role" do
    sign_in_as(admin)
    put api_v1_dashboard_role_path("opsmgr"), as: :json, params: {
      period: "d7", pages: [ { name: "Mine", items: [ { widget: "bkreq", x: 0, y: 0, cols: 2, rows: 2 }, { widget: "profit", x: 2, y: 0, cols: 4, rows: 3 } ] } ]
    }
    expect(json[:data]).to include(saved: true, period: "d7", updated_by: admin.shown_name)
    expect(cards).to eq(%w[bkreq]) # an Operations Manager has no Vehicle Financials

    ops = create(:user, company:, permissions: %w[dash schools plans planview vehicles finview])
    sign_in_as(ops)
    get api_v1_dashboard_layout_path
    expect(json[:data]).to include(role: { id: "opsmgr", name: "Operations Manager", as: false }, period: "d7", role_saved: true, follows_role: true)
    expect(cards).to eq(%w[bkreq])
    patch api_v1_dashboard_layout_path, params: { period: "today", page: 0 }, as: :json # period only: cards keep following the role
    expect(json[:data]).to include(period: "today", follows_role: true)
    put api_v1_dashboard_role_path("opsmgr"), params: { period: "d7", pages: [] }, as: :json
    expect(response).to have_http_status(:forbidden) # needs the Users permission

    put api_v1_dashboard_layout_path, params: { pages: [ { name: "Me", items: [ { widget: "late", x: 0, y: 0, cols: 2, rows: 2 } ] } ] }, as: :json
    expect(json[:data]).to include(saved: true, follows_role: false)
    expect(cards).to eq(%w[late])
    delete api_v1_dashboard_layout_path
    expect(json[:data]).to include(saved: false, follows_role: true, period: "d7")
    expect(cards).to eq(%w[bkreq])

    sign_in_as(admin)
    delete api_v1_dashboard_role_path("opsmgr")
    expect(json[:data]).to include(saved: false, period: "today")
    expect(cards.first(3)).to eq(%w[alerts unas bkreq])

    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get api_v1_dashboard_role_path("opsmgr")
    expect(response).to have_http_status(:ok)
    put api_v1_dashboard_role_path("opsmgr"), params: { period: "d7", pages: [ { name: "X", items: [] } ] }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it "works out the new cards from the company's records" do
    f = within_tenant(company) do
      bus = create(:vehicle, plate: "PC7475L")
      client = create(:client, name: "Google")
      booking = lambda do |number, status|
        b = Booking.create!(client:, number:, coordinator_name: "Rachel Tan", source: "portal")
        day = b.days.create!(date: Date.new(2026, 11, 5))
        BookingTrip.new(booking: b, day:, kind: "ow", start_time: 480, status:).save!(validate: false)
        b
      end
      ready = booking.("SD1", "pending")
      booking.("SD2", "awaiting_ack")
      booking.("SD3", "approved")
      school = School.create!(name: "St. Stephen's School")
      Stop.new(code: "TM01-0001", subzone_code: "TM01", name: "Blk 101 Tampines", library_status: "pending", owner_school: school,
               requested_at: Time.current).save!(validate: false)
      plan = SchoolPlan.create!(school:, name: "AM Plan", session: "am", effective_from: Date.new(2026, 10, 1),
                                unassigned: [ { "gid" => "g1", "riders" => %w[r1 r2], "n" => 2 } ])
      SchoolRoute.new(plan:, number: 1, label: "R1", start_time: 420, end_time: 480, riders_count: 12, vias: []).save!(validate: false)
      shop = Workshop.create!(name: "Ah Huat Motor Works")
      MaintenanceVisit.create!(vehicle: bus, workshop: shop, date: Date.new(2026, 11, 9), kind: "service", work_to_do: "Oil change\nTyres", start_time: "10:00", end_time: "12:00")
      MaintenanceVisit.create!(vehicle: bus, workshop: shop, date: Date.new(2026, 10, 20), kind: "repair", start_time: "10:00", end_time: "12:00")
      FuelAlert.create!(vehicle: bus, key: "eff:1", kind: "eff", message: "Uses 30% more than usual", date: Date.new(2026, 11, 1))
      FuelAlert.create!(vehicle: bus, key: "eff:2", kind: "eff", message: "Checked", date: Date.new(2026, 11, 1), status: "checked")
      tan = create(:driver, name: "Tony Tan")
      lim = create(:driver, name: "Lim Boon Huat")
      DriverTimeOff.create!(driver: tan, kind: "medical", starts_on: Date.new(2026, 11, 2), ends_on: Date.new(2026, 11, 2), start_time: "09:00", end_time: "11:00")
      trip = create(:trip, client:, title: "Shuttle")
      [ [ tan, 0, nil ], [ tan, 1, Time.zone.local(2026, 10, 6, 9) ], [ lim, 0, nil ] ].each_with_index do |(drv, i, issue), n|
        date = Date.new(2026, 10, 5 + i)
        TripOccurrence.create!(trip:, client:, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8), ends_at: date.in_time_zone.change(hour: 9),
                               kind: "ad_hoc", trip_label: "P#{n}", vehicle: bus, driver: drv, price: 100, run_key: "p#{n}", slot_no: n + 1, status: "completed",
                               issue_raised_at: issue, issue_reason: issue && "Late")
      end
      DriverPayMonth.create!(driver: lim, month: Date.new(2026, 10, 1), total: 100, confirmed_at: Time.current)
      plan_rates = PayRatePlan.create!(name: "Standard")
      basic = PayScheme.create!(name: "Basic + Trips", rate_plan: plan_rates, is_default: true)
      DriverPayScheme.create!(driver: lim, pay_scheme: basic, starts_on: Date.new(2026, 11, 1))
      ClientInvoice.create!(client:, status: "issued", total: 250, number: "INV-1", bill_to_name: "Google Asia", issued_on: Date.new(2026, 10, 1), due_on: Date.new(2026, 10, 31))
      ClientInvoice.create!(client:, status: "issued", total: 80, number: "INV-2", bill_to_name: "Google Asia", issued_on: Date.new(2026, 11, 1), due_on: Date.new(2026, 12, 1))
      ClientInvoice.create!(client:, status: "draft", total: 10, bill_to_name: "Google Asia")
      { ready:, school:, tan:, lim:, basic: }
    end
    sign_in_as(admin)
    get api_v1_dashboard_path, params: { period: "today" }

    expect(widgets[:bkreq]).to include(count: 1, to_approve: 1, cancellations: 0, client_to_acknowledge: 1)
    expect(widgets[:bkreq][:list]).to eq([ { booking_id: f[:ready].id, number: "SD1", customer: "Google", first_day: "2026-11-05", kind: "approve" } ])
    expect(widgets[:schreq]).to include(available: true, count: 0, list: [])
    expect(widgets[:schplan]).to include(routes: 1, without_bus: 1, not_on_route: 2, schools_without_plan: 0)
    expect(widgets[:schplan][:by_school].sole).to include(school: { id: f[:school].id, name: "St. Stephen's School" }, sessions: [ "AM" ], riders: 12, badge: "needs_bus")
    expect(widgets[:libreq]).to include(count: 1)
    expect(widgets[:libreq][:list].sole).to include(code: "TM01-0001", school: "St. Stephen's School")
    expect(widgets[:maint]).to include(count: 1, to_record: 1)
    expect(widgets[:maint][:list].sole).to include(plate: "PC7475L", date: "2026-11-09", work: "Oil change", in_days: 7, workshop: "Ah Huat Motor Works")
    expect(widgets[:fuel]).to include(count: 1, spent_this_month: "0.0")
    expect(widgets[:fuel][:list].sole).to include(plate: "PC7475L", message: "Uses 30% more than usual")
    expect(widgets[:away]).to include(count: 1, today: 1)
    expect(widgets[:away][:list].sole).to include(name: "Tony Tan", away_today: true, label: "Time Off | Medical Appointment")
    expect(widgets[:pay]).to include(count: 1, month: "2026-10", held: 1, held_this_month: 0)
    expect(widgets[:pay][:list]).to eq([ { driver_id: f[:tan].id, name: "Tony Tan", runs: 2, held: 1, status: "held" } ])
    expect(widgets[:payset]).to include(count: 1, drivers: 2, default_scheme: { id: f[:basic].id, name: "Basic + Trips" })
    expect(widgets[:payset][:list]).to eq([ { driver_id: f[:tan].id, name: "Tony Tan", plate: nil } ])
    expect(widgets[:cinv]).to include(overdue: "250.0", overdue_invoices: 1, unpaid: "330.0", unpaid_invoices: 2, drafts: 1, in_log: 0)
    expect(widgets[:cinv][:list].sole).to include(number: "INV-1", client: "Google Asia", due_on: "2026-10-31", balance: "250.0")
  end
end
