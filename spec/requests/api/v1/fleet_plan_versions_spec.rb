require "rails_helper"

# V4-F4: Version History (Save Version of Live, list, read-only board, Compare with Live) and the shared bus order.
# Today is Tuesday 15/12/2026 09:00.
RSpec.describe "Plan versions and bus order" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:) }
  let(:date) { Date.new(2026, 12, 21) }
  let(:a) { [ 1.30, 103.80 ] }
  let(:b) { [ 1.30, 103.85 ] }
  let!(:f) do
    within_tenant(company) do
      pd1 = create(:vehicle, plate: "PD1001A", seats: 45)
      pd2 = create(:vehicle, plate: "PD2002B", seats: 45)
      pd3 = create(:vehicle, plate: "PD3003C", seats: 45)
      eric = create(:driver, name: "Eric Pang")
      tony = create(:driver, name: "Tony Tan")
      VehicleDriverSchedule.create!(vehicle: pd1, driver: eric, starts_on: Date.new(2026, 10, 1))
      VehicleDriverSchedule.create!(vehicle: pd2, driver: tony, starts_on: Date.new(2026, 10, 1))
      trip = lambda do |title, bus, start, finish|
        create(:trip, :weekdays, title:, start_time: start, end_time: finish, price: 100, price_basis: "trip",
                                 stops_attributes: [ { position: 0, name: "#{title} start", use: "pu", lat: a[0], lng: a[1] },
                                                     { position: 1, name: "#{title} end", use: "do", lat: b[0], lng: b[1] } ],
                                 vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus&.id } ])
      end
      t1 = trip.("Morning Run", pd1, "07:00", "08:00")
      t2 = trip.("Office Run", pd2, "07:30", "08:30")
      Occurrences::Sync.call(trips: [ t1, t2 ], routes: [], from: Date.new(2026, 12, 15))
      { pd1:, pd2:, pd3:, eric:, tony:, t1:, t2: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    sign_in_as(admin)
  end

  def t(&) = within_tenant(company, &)
  def key(trip) = "trip:#{trip.id}:run:0:slot:1"

  def sign_in_convoy_admin
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
  end

  def save_version(name: "Before January", **params)
    post api_v1_fleet_plan_versions_path, params: { name:, date: date.iso8601, **params }, as: :json
  end

  describe "Save Version of Live" do
    it "snapshots every fixed item on its bus and each own bus's default driver" do
      save_version
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(name: "Before January", date: "2026-12-21", auto: false, items_count: 2, drivers_count: 3, created_by: include(id: admin.id), draft: nil)
      version = t { FleetPlanVersion.find(json.dig(:data, :id)) }
      rows = t { version.items.index_by(&:item_key) }
      expect(rows[key(f[:t1])]).to have_attributes(vehicle_id: f[:pd1].id, title: "Morning Run", starts: 420, ends: 480)
      expect(rows[key(f[:t1])].monthly_price).to be > 0
      expect(t { version.drivers.to_h { [ it.vehicle_id, it.driver_id ] } }).to eq(f[:pd1].id => f[:eric].id, f[:pd2].id => f[:tony].id, f[:pd3].id => nil)
    end

    it "needs a name, a sane date and a company user" do
      save_version(name: " ")
      expect(json.dig(:error, :code)).to eq("name_required")
      save_version(date: "2099-01-01")
      expect(response).to have_http_status(:unprocessable_content)
      save_version(date: "nonsense")
      expect(json.dig(:error, :message)).to include("valid date")
      sign_in_convoy_admin
      save_version
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "list and view" do
    it "lists versions newest first, with the auto ones filterable, and shows a read-only board" do
      save_version(name: "First")
      first_id = json.dig(:data, :id)
      t { FleetPlan::SaveVersion.call(name: "Applied: Jan", date:, user: admin, auto: true) }
      save_version(name: "Second")

      get api_v1_fleet_plan_versions_path
      expect(json[:data].map { it[:name] }).to eq([ "Second", "Applied: Jan", "First" ])
      expect(json[:meta]).to include(count: 3)
      get api_v1_fleet_plan_versions_path, params: { auto: 1 }
      expect(json[:data].map { it[:name] }).to eq([ "Applied: Jan" ])

      get api_v1_fleet_plan_version_path(first_id)
      expect(response).to have_http_status(:ok), json.inspect
      data = json[:data]
      expect(data).to include(read_only: true)
      expect(data[:columns].map { it[:plate] }).to eq([ nil, "PD1001A", "PD2002B", "PD3003C" ])
      pd1 = data[:columns].find { it[:id] == f[:pd1].id }
      expect(pd1).to include(driver: include(name: "Eric Pang"), card_keys: [ key(f[:t1]) ], ownership: "own",
                                size: "b", size_label: "36–55 seats", ownership_type: "own", team: nil, below_break_even: nil)
      expect(data[:cards].map { it[:key] }).to contain_exactly(key(f[:t1]), key(f[:t2]))
      expect(data[:cards].first).to include(trip_id: f[:t1].id, start_hm: "07:00", end_hm: "08:00")
      expect(data[:totals]).to include(cards: 2, unassigned: 0)
    end

    it "is read only for a Convoy Admin and 404 for another company's version" do
      save_version
      id = json.dig(:data, :id)
      sign_in_convoy_admin
      get api_v1_fleet_plan_version_path(id)
      expect(response).to have_http_status(:ok)
      other = create(:company)
      sign_in_as(create(:user, :admin, company: other))
      get api_v1_fleet_plan_version_path(id)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "Compare with Live" do
    it "reports moves, added and removed trips, driver changes and revenue per bus since the version" do
      save_version
      id = json.dig(:data, :id)
      get compare_api_v1_fleet_plan_version_path(id)
      expect(json[:data][:counts]).to include(moved: 0, added: 0, removed: 0, drivers: 0, same: 2)
      expect(json[:data][:buses]).to eq([])

      t do
        f[:t1].vehicle_slots.find_by(slot_no: 1).update!(vehicle_id: f[:pd2].id)
        VehicleDriverSchedule.create!(vehicle: f[:pd3], driver: f[:eric], starts_on: Date.new(2026, 12, 18))
        extra = create(:trip, :weekdays, title: "New Run", start_time: "10:00", end_time: "11:00", price: 80, price_basis: "trip",
                                         stops_attributes: [ { position: 0, name: "N1", use: "pu", lat: a[0], lng: a[1] }, { position: 1, name: "N2", use: "do", lat: b[0], lng: b[1] } ],
                                         vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:pd3].id } ])
        Occurrences::Sync.call(trips: [ f[:t1], extra ], routes: [], from: Date.new(2026, 12, 15))
      end

      get compare_api_v1_fleet_plan_version_path(id)
      expect(response).to have_http_status(:ok), json.inspect
      data = json[:data]
      expect(data[:moved].map { it[:key] }).to eq([ key(f[:t1]) ])
      expect(data[:moved].first).to include(from: include(plate: "PD1001A"), to: include(plate: "PD2002B"), title: "Morning Run")
      expect(data[:added].map { it[:title] }).to eq([ "New Run" ])
      expect(data[:added].first).to include(to: include(plate: "PD3003C"))
      expect(data[:drivers]).to include(include(vehicle: { id: f[:pd3].id, plate: "PD3003C" }, from: nil, to: include(name: "Eric Pang")))
      by_plate = data[:buses].to_h { [ it.dig(:vehicle, :plate), it[:revenue_change].to_d ] }
      expect(by_plate["PD1001A"]).to be < 0
      expect(by_plate["PD2002B"]).to be > 0
      expect(by_plate["PD3003C"]).to be > 0
    end
  end

  describe "bus order" do
    def order(ids) = patch(api_v1_fleet_plan_order_path, params: { vehicle_ids: ids }, as: :json)
    def positions = t { FleetPlanVehicleGoal.pluck(:vehicle_id, :position).to_h }

    it "saves the manual order for everyone and the board follows it" do
      order([ f[:pd3].id, f[:pd1].id, f[:pd2].id ])
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data].map { it[:plate] }).to eq(%w[PD3003C PD1001A PD2002B])
      expect(positions).to eq(f[:pd3].id => 0, f[:pd1].id => 1, f[:pd2].id => 2)

      get api_v1_fleet_plan_board_path, params: { date: date.iso8601 }
      expect(json.dig(:data, :columns).filter_map { it[:plate] }).to eq(%w[PD3003C PD1001A PD2002B])

      sign_in_as(create(:user, :admin, company:))
      get api_v1_fleet_plan_board_path, params: { date: date.iso8601 }
      expect(json.dig(:data, :columns).filter_map { it[:plate] }).to eq(%w[PD3003C PD1001A PD2002B])
    end

    it "keeps other goals, puts unlisted ordered buses after the listed ones and renumbers" do
      t { FleetPlanVehicleGoal.create!(vehicle: f[:pd1], target: 9000, position: 0) }
      order([ f[:pd2].id ])
      expect(positions).to eq(f[:pd2].id => 0, f[:pd1].id => 1)
      expect(t { f[:pd1].reload.plan_goal.target }).to eq(9000)
    end

    it "refuses an empty list, a repeat, an unknown bus and a Convoy Admin" do
      order([])
      expect(response).to have_http_status(:unprocessable_content)
      order([ f[:pd1].id, f[:pd1].id ])
      expect(json.dig(:error, :message)).to eq("A bus is listed twice")
      order([ f[:pd1].id, 0 ])
      expect(json.dig(:error, :message)).to include("Bus not found")
      order([ "x" ])
      expect(response).to have_http_status(:unprocessable_content)
      expect(positions).to eq({})
      sign_in_convoy_admin
      order([ f[:pd1].id ])
      expect(response).to have_http_status(:forbidden)
    end
  end

  it "lists the Plan notices with source=plan" do
    get api_v1_bus_change_notices_path, params: { source: "plan", status: "all" }
    expect(response).to have_http_status(:ok)
    expect(json[:meta]).to include(source: "plan")
  end
end
