require "rails_helper"

# V5-C2: Plan > Unconfirmed Trips. Today is Tuesday 15/12/2026; the board shows Monday 21/12 (and Saturday 26/12 for "every day").
RSpec.describe "Plan unconfirmed trips" do
  let(:company) { create(:company) }
  let(:member) { create(:user, company:) }
  let(:date) { "2026-12-21" }
  let!(:f) do
    within_tenant(company) do
      pd1 = create(:vehicle, plate: "PD1001A", seats: 13)
      pd2 = create(:vehicle, plate: "PD2002B", seats: 45)
      pd3 = create(:vehicle, plate: "PD3003C", seats: 45)
      client = create(:client, name: "Mapletree")
      trip = create(:trip, :weekdays, title: "Morning Run", start_time: "07:00", end_time: "08:00", price: 100, price_basis: "trip",
                                      stops_attributes: [ { position: 0, name: "A", use: "pu", lat: 1.30, lng: 103.80 }, { position: 1, name: "B", use: "do", lat: 1.30, lng: 103.85 } ],
                                      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: pd1.id } ])
      { pd1:, pd2:, pd3:, client:, trip: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    sign_in_as(member)
  end

  def add(**attrs)
    post api_v1_fleet_plan_unconfirmed_trips_path, params: { title: "Quote", start_time: "09:00", end_time: "10:00", days: [ 1, 2, 3, 4, 5 ], **attrs }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  def board(day = date, **params)
    get api_v1_fleet_plan_board_path, params: { date: day, **params }
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def card(data, key) = data[:cards].find { it[:key] == key }
  def column(data, vehicle) = data[:columns].find { it[:id] == vehicle&.id }

  it "adds, lists, edits and deletes; title or client, end after start, own bus and client; lock_version" do
    post api_v1_fleet_plan_unconfirmed_trips_path, params: { start_time: "09:00", end_time: "10:00" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to include("Give it a name or a client")
    post api_v1_fleet_plan_unconfirmed_trips_path, params: { title: "X", start_time: "10:00", end_time: "09:00" }, as: :json
    expect(json.dig(:error, :message)).to include("The end time must be after the start time")
    post api_v1_fleet_plan_unconfirmed_trips_path, params: { title: "X", start_time: "09:00", end_time: "10:00", days: [ 7 ] }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    archived = within_tenant(company) { create(:vehicle, plate: "PX9", seats: 13).tap(&:discard!) }
    post api_v1_fleet_plan_unconfirmed_trips_path, params: { title: "X", start_time: "09:00", end_time: "10:00", vehicle_id: archived.id }, as: :json
    expect(json.dig(:error, :message)).to eq("That bus is no longer in use. Pick another bus")

    p = add(title: "", client_id: f[:client].id, kind: "", from_text: " Changi  Business Park ", to_text: "Tampines", seats: "", monthly_price: "4500",
            vehicle_id: f[:pd2].id, note: "Waiting for the client\nsecond line")
    expect(p).to include(title: nil, client_name: "Mapletree", client: { id: f[:client].id, name: "Mapletree" }, title_shown: "Mapletree",
                         kind: "corporate_shuttle", start_time_hm: "09:00", end_time_hm: "10:00", start_time: 540, days: [ 1, 2, 3, 4, 5 ],
                         from_text: "Changi Business Park", seats: 0, monthly_price: "4500.0", runs_month: 22, every_day: false,
                         vehicle: include(plate: "PD2002B"), created_by: include(id: member.id), key: "p|#{p[:id]}", lock_version: 0)

    get api_v1_fleet_plan_unconfirmed_trips_path
    expect(json[:data].map { it[:id] }).to eq([ p[:id] ])

    patch api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { title: "Mapletree AM", days: [], lock_version: 0 }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(title_shown: "Mapletree AM", days: [], every_day: true, runs_month: 22, lock_version: 1)
    patch api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { seats: 10, lock_version: 0 }, as: :json
    expect(response).to have_http_status(:conflict)

    delete api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { lock_version: 1 }, as: :json
    expect(response).to have_http_status(:no_content)
    expect(within_tenant(company) { FleetPlanUnconfirmedTrip.count }).to eq(0)
  end

  it "shows them on the board: runs on its weekdays (none = every day), money, clashes, the shared-cost divisor; not in the trip counts" do
    patch api_v1_fleet_plan_settings_path, params: { shared: [ { name: "Office rent", amount: 6000 } ] }, as: :json
    clash = add(title: "Overlap", start_time: "07:30", end_time: "08:30", vehicle_id: f[:pd1].id, seats: 20, monthly_price: 1000)
    daily = add(title: "", client_name: "Google", kind: "ad_hoc", start_time: "09:00", end_time: "09:05", days: [], vehicle_id: f[:pd2].id, monthly_price: 3000)
    unassigned = add(title: "Floating", start_time: "12:00", end_time: "13:00", days: [ 3 ])

    data = board
    expect(card(data, "p|#{clash[:id]}")).to include(source: "unconfirmed", kind: "unconfirmed", trip_kind: "corporate_shuttle", unconfirmed_trip_id: clash[:id],
                                                     title: "Overlap", start_hm: "07:30", end_hm: "08:30", vehicle_id: f[:pd1].id, revenue_month: "1000.0",
                                                     runs_month: 22, seats_needed: 20, seats_over: true, clash: true, trip_km: nil, from_point: nil, moved: false)
    expect(card(data, "p|#{daily[:id]}")).to include(client: "Google", title: "Google", trip_kind: "ad_hoc", end_hm: "09:15", runs_month: 22)
    expect(card(data, "p|#{unassigned[:id]}")).to be_nil # Wednesdays only

    pd1 = column(data, f[:pd1])
    expect(pd1[:clashes]).to eq([ [ "trip:#{f[:trip].id}:run:0:slot:1", "p|#{clash[:id]}" ] ])
    expect(pd1[:money][:revenue].to_d).to eq((100 * 23) + 1000)
    pd2 = column(data, f[:pd2])
    expect(pd2).to include(idle: false)
    expect(pd2[:money]).to include(revenue: "3000.0")
    # PD1001A (trip) and PD2002B (unconfirmed only) run that day; PD3003C is idle
    expect(pd2.dig(:money, :shared, :lines, 0)).to include(split_over: 2, amount: "3000.0")
    expect(column(data, f[:pd3])).to include(idle: true)
    expect(data[:totals]).to include(trips: 1, unconfirmed: 2, unconfirmed_revenue: "4000.0", clashes: 1)

    saturday = board("2026-12-26")
    expect(saturday[:cards].map { it[:key] }).to eq([ "p|#{daily[:id]}" ])
    wednesday = board("2026-12-23")
    expect(card(wednesday, "p|#{unassigned[:id]}")).to include(vehicle_id: nil)
    expect(column(wednesday, nil)[:card_keys]).to include("p|#{unassigned[:id]}")
  end

  it "moves by PATCH vehicle_id on Live and every draft at once; never a draft move, a version, Compare or Apply; ranked by Best Bus" do
    p = add(vehicle_id: f[:pd2].id)
    key = "p|#{p[:id]}"
    post api_v1_fleet_plan_drafts_path, params: { name: "January", effective_from: date }, as: :json
    draft = json[:data]

    patch api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { vehicle_id: f[:pd3].id }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(card(board, key)).to include(vehicle_id: f[:pd3].id)
    in_draft = board(nil, draft_id: draft[:id])
    expect(card(in_draft, key)).to include(vehicle_id: f[:pd3].id, moved: false)
    expect(in_draft[:draft]).to include(changes_count: 0, live_changed_count: 0)

    patch api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { vehicle_id: nil }, as: :json
    expect(card(board, key)).to include(vehicle_id: nil)

    patch "/api/v1/fleet_plan/drafts/#{draft[:id]}/items/#{CGI.escape(key)}", params: { vehicle_id: f[:pd1].id, lock_version: draft[:lock_version] }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("unconfirmed_trip")

    get api_v1_fleet_plan_board_fit_path, params: { date:, key:, draft_id: draft[:id] }
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :buses).find { it[:plate] == "PD1001A" }).to include(verdict: "unk")

    get compare_api_v1_fleet_plan_draft_path(draft[:id])
    expect(json.to_s).not_to include(key)

    post api_v1_fleet_plan_versions_path, params: { name: "Before", date: }, as: :json
    version = json[:data]
    expect(within_tenant(company) { FleetPlanVersionItem.where(fleet_plan_version_id: version[:id]).pluck(:item_key) }).to eq([ "trip:#{f[:trip].id}:run:0:slot:1" ])
    get api_v1_fleet_plan_version_path(version[:id])
    expect(json.dig(:data, :cards).map { it[:key] }).not_to include(key)

    # Apply writes the trip move only; the unconfirmed trip stays where it is and never reaches the Scheduler
    patch "/api/v1/fleet_plan/drafts/#{draft[:id]}/items/#{CGI.escape("trip:#{f[:trip].id}:run:0:slot:1")}", params: { vehicle_id: f[:pd3].id, lock_version: draft[:lock_version] }, as: :json
    post apply_api_v1_fleet_plan_draft_path(draft[:id]), params: { notice: "keep_pending" }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:meta][:written] + json[:meta][:waiting]).to eq(1)
    expect(within_tenant(company) { FleetPlanUnconfirmedTrip.find(p[:id]).vehicle_id }).to be_nil
    expect(within_tenant(company) { Trip.count }).to eq(1)
  end

  it "Convert to Trip: the form filled in; the trip's create deletes the unconfirmed trip, a refused trip keeps it" do
    type = VehicleType.find_by(seats: 13) || create(:vehicle_type, seats: 13)
    p = add(title: "Airport Quote", client_name: "mapletree", kind: "ad_hoc", start_time: "06:00", end_time: "07:30", days: [ 2 ], from_text: "Changi T3",
            to_text: "MBS", seats: 12, monthly_price: 2500, vehicle_id: f[:pd1].id, note: "Quote sent")
    get trip_form_api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { date: "2027-01-05" }
    expect(response).to have_http_status(:ok), json.inspect
    form = json[:data]
    expect(form).to include(fleet_plan_unconfirmed_trip_id: p[:id], client_name: "mapletree", recurring: false)
    expect(form[:trip]).to include(kind: "ad_hoc", title: "Airport Quote", client_id: f[:client].id, starts_on: "2027-01-05", start_time: "06:00", end_time: "07:30",
                                   days: [], pax: 12, notes: "Quote sent", price: "2500.0", price_basis: "month",
                                   vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:pd1].id } ],
                                   vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ])
    expect(form[:trip][:stops_attributes].map { it.slice(:name, :use) }).to eq([ { name: "Changi T3", use: "pu" }, { name: "MBS", use: "do" } ])

    shuttle = add(title: "Shuttle Quote", days: [])
    get trip_form_api_v1_fleet_plan_unconfirmed_trip_path(shuttle[:id])
    expect(json.dig(:data, :trip)).to include(days: [ 1, 2, 3, 4, 5 ], client_id: nil, starts_on: "2026-12-15")
    expect(json.dig(:data, :trip)).not_to have_key(:price)

    post api_v1_trips_path, params: { trip: form[:trip].merge(client_id: nil), fleet_plan_unconfirmed_trip_id: p[:id] }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(within_tenant(company) { FleetPlanUnconfirmedTrip.exists?(p[:id]) }).to be(true)

    post api_v1_trips_path, params: { trip: form[:trip], fleet_plan_unconfirmed_trip_id: p[:id] }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    expect(json.dig(:data, :title)).to eq("Airport Quote")
    expect(within_tenant(company) { FleetPlanUnconfirmedTrip.exists?(p[:id]) }).to be(false)
  end

  it "lets a Convoy Admin read only" do
    p = add
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get api_v1_fleet_plan_unconfirmed_trips_path
    expect(json[:data].size).to eq(1)
    expect(card(board, "p|#{p[:id]}")).to be_present
    post api_v1_fleet_plan_unconfirmed_trips_path, params: { title: "X", start_time: "09:00", end_time: "10:00" }, as: :json
    expect(response).to have_http_status(:forbidden)
    patch api_v1_fleet_plan_unconfirmed_trip_path(p[:id]), params: { vehicle_id: f[:pd1].id }, as: :json
    expect(response).to have_http_status(:forbidden)
    delete api_v1_fleet_plan_unconfirmed_trip_path(p[:id])
    expect(response).to have_http_status(:forbidden)
    get trip_form_api_v1_fleet_plan_unconfirmed_trip_path(p[:id])
    expect(response).to have_http_status(:forbidden)
  end
end
