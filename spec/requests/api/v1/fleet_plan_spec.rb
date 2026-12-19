require "rails_helper"

# V4-F1: Plan (Trips > Plan) settings, goals per bus, where a driver parks the bus, bus depots and the company depot.
# Today is Tuesday 15/12/2026. Any company user reads and writes (like the Scheduler); a Convoy Admin only reads.
RSpec.describe "Plan settings, goals, parking and depots" do
  let(:company) { create(:company) }
  let(:member) { create(:user, company:) } # no permissions at all
  let!(:f) do
    within_tenant(company) do
      { bus: create(:vehicle, plate: "PD3318K", seats: 13), big: create(:vehicle, plate: "PE1290S", seats: 45),
        theirs: create(:vehicle, plate: "PC7475L", operator: create(:operator)), eric: create(:driver, name: "Eric Pang") }
    end
  end

  before do
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    sign_in_as(member)
  end

  def fixed(line) = json.dig(:data, :fixed).find { it[:line] == line }
  def rate(energy) = json.dig(:data, :rates).find { it[:energy] == energy }

  describe "settings" do
    it "are made with the defaults on the first read" do
      get api_v1_fleet_plan_settings_path
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(target_small: "7500.0", target_big: "10000.0", stretch_pct: "20.0", small_max_seats: 15, can_edit: true,
                                     depot: { address: nil, lat: nil, lng: nil, pinned: false })
      expect(fixed("instalment")).to include(label: "Instalment", per: "month", small: "3200.0", big: "0.0", source: "standard", records_available: true)
      expect(fixed("insurance")).to include(per: "year", small: "2000.0")
      expect(fixed("gps")).to include(records_available: false)
      expect(json.dig(:data, :fixed).map { it[:line] }).to eq(%w[instalment insurance road_tax parking inspection gps washing])
      expect(rate("diesel")).to include(small: { energy: "0.35", maintenance: "0.08" }, big: { energy: "0.6", maintenance: "0.12" })
      expect(rate("hybrid")).to include(small: { energy: "0.26", maintenance: "0.08" }, big: { energy: "0.45", maintenance: "0.12" })
      expect(rate("electric")).to include(label: "Electric", small: { energy: "0.12", maintenance: "0.05" }, big: { energy: "0.25", maintenance: "0.08" })
      get api_v1_fleet_plan_settings_path
      expect(within_tenant(company) { [ FleetPlanSetting.count, FleetPlanFixedLine.count, FleetPlanRate.count ] }).to eq([ 1, 7, 3 ])
    end

    it "change only what is sent" do
      patch api_v1_fleet_plan_settings_path, params: {
        target_small: 8000, stretch_pct: 25,
        fixed: { instalment: { big: 4500, source: "records" }, parking: { small: 150 } },
        rates: { diesel: { big: { energy: 0.7 } }, electric: { small: { maintenance: 0.06 } } }
      }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(target_small: "8000.0", target_big: "10000.0", stretch_pct: "25.0")
      expect(fixed("instalment")).to include(small: "3200.0", big: "4500.0", source: "records")
      expect(fixed("parking")).to include(small: "150.0", big: "0.0", source: "standard")
      expect(rate("diesel")).to include(small: { energy: "0.35", maintenance: "0.08" }, big: { energy: "0.7", maintenance: "0.12" })
      expect(rate("electric")[:small]).to eq(energy: "0.12", maintenance: "0.06")
      get api_v1_fleet_plan_settings_path
      expect(fixed("instalment")).to include(big: "4500.0")
    end

    it "keep the shared fixed costs as an ordered list: replaced as a whole, blank rows dropped, a negative amount refused" do
      get api_v1_fleet_plan_settings_path
      expect(json[:data]).to include(shared: [], shared_total: "0.0")
      patch api_v1_fleet_plan_settings_path, params: { shared: [ { name: "Office rent", amount: 6000 }, { name: "Software", amount: 800 } ] }, as: :json
      expect(json.dig(:data, :shared).map { it[:name] }).to eq([ "Office rent", "Software" ])
      patch api_v1_fleet_plan_settings_path, params: { target_small: 8000 }, as: :json
      expect(json.dig(:data, :shared).size).to eq(2)
      patch api_v1_fleet_plan_settings_path, params: { shared: [ { name: "Ops staff", amount: 9000 }, { name: " ", amount: "" } ] }, as: :json
      expect(json.dig(:data, :shared).map { it.slice(:name, :amount) }).to eq([ { name: "Ops staff", amount: "9000.0" } ])
      patch api_v1_fleet_plan_settings_path, params: { shared: [ { name: "Bad", amount: -5 } ] }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      get api_v1_fleet_plan_settings_path
      expect(json.dig(:data, :shared).map { it[:name] }).to eq([ "Ops staff" ])
      patch api_v1_fleet_plan_settings_path, params: { shared: [] }, as: :json
      expect(json.dig(:data, :shared)).to eq([])
    end

    it "refuse a negative figure, an unknown line or energy, and Standard-only lines taking records, changing nothing" do
      patch api_v1_fleet_plan_settings_path, params: { target_small: 9000, stretch_pct: -1 }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch api_v1_fleet_plan_settings_path, params: { target_small: 9000, fixed: { gps: { source: "records" } } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("not kept in Vehicle Financials")
      patch api_v1_fleet_plan_settings_path, params: { fixed: { bonus: { small: 1 } } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch api_v1_fleet_plan_settings_path, params: { rates: { steam: { small: { energy: 1 } } } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch api_v1_fleet_plan_settings_path, params: { fixed: { insurance: { source: "other" } } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch api_v1_fleet_plan_settings_path, params: { rates: { diesel: { small: { energy: -0.1 } } } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      get api_v1_fleet_plan_settings_path
      expect(json[:data]).to include(target_small: "7500.0")
    end

    it "keep the company depot with its pin on the company, and drop the pin when the address is cleared" do
      patch api_v1_fleet_plan_settings_path, params: { depot: { address: "12 Tuas Avenue 8", lat: 1.2994, lng: 103.6358 } }, as: :json
      expect(json.dig(:data, :depot)).to eq(address: "12 Tuas Avenue 8", lat: "1.2994", lng: "103.6358", pinned: true)
      expect(company.reload).to have_attributes(depot_address: "12 Tuas Avenue 8", depot_lat: 1.2994.to_d)
      patch api_v1_fleet_plan_settings_path, params: { depot: { address: "" } }, as: :json
      expect(json.dig(:data, :depot)).to eq(address: nil, lat: nil, lng: nil, pinned: false)
      patch api_v1_fleet_plan_settings_path, params: { depot: { address: "Typed, no pin" } }, as: :json
      expect(json.dig(:data, :depot)).to include(address: "Typed, no pin", pinned: false)
      patch api_v1_fleet_plan_settings_path, params: { depot: { address: "Pin without address", lat: 1.3 } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "share the company depot with Company Settings: a new address there drops the old pin" do
      company.update!(depot_address: "Old depot", depot_lat: 1.3, depot_lng: 103.6)
      patch api_v1_company_path(company), params: { company: { depot_address: "New depot" } }, as: :json
      owner = create(:user, :admin, company:, permissions: %w[users])
      sign_in_as(owner)
      patch api_v1_company_path(company), params: { company: { depot_address: "New depot" } }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(depot_address: "New depot", depot_lat: nil, depot_lng: nil)
      patch api_v1_company_path(company), params: { company: { depot_address: "Newer depot", depot_lat: 1.31, depot_lng: 103.61 } }, as: :json
      expect(json[:data]).to include(depot_address: "Newer depot", depot_lat: "1.31", depot_lng: "103.61")
    end

    it "are shown to a Convoy Admin who cannot change them" do
      sign_in_as(create(:user, :convoy_admin))
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get api_v1_fleet_plan_settings_path
      expect(response).to have_http_status(:ok)
      expect(json.dig(:data, :can_edit)).to be(false)
      patch api_v1_fleet_plan_settings_path, params: { target_small: 1 }, as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "need a sign-in" do
      reset!
      get api_v1_fleet_plan_settings_path
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "goals of a bus" do
    it "show the size defaults, with the fixed standard and its parts" do
      get api_v1_fleet_plan_vehicle_goals_path(f[:bus])
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(plate: "PD3318K", seats: 13, size: "small", target: "7500.0", stretch: "9000.0", stretch_pct: "20.0",
                                     own: { target: nil, stretch_pct: nil, fixed_monthly: nil, position: nil })
      expect(json.dig(:data, :fixed)).to include(total: "3416.67", own: false)
      expect(json.dig(:data, :fixed, :parts).map { [ it[:line], it[:source] ] }).to eq([ %w[instalment standard], %w[insurance standard], %w[road_tax standard] ])
      get api_v1_fleet_plan_vehicle_goals_path(f[:big])
      expect(json[:data]).to include(size: "big", target: "10000.0", stretch: "12000.0")
      expect(json.dig(:data, :fixed, :total)).to eq("0.0")
    end

    it "save a target, a stretch % and a fixed total of the bus; the stretch amount is worked out" do
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { target: 8000, stretch_pct: 25, fixed_monthly: 3900 }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(target: "8000.0", stretch: "10000.0", stretch_pct: "25.0", own: { target: "8000.0", stretch_pct: "25.0", fixed_monthly: "3900.0", position: nil })
      expect(json.dig(:data, :fixed)).to include(total: "3900.0", own: true)
      expect(json.dig(:data, :fixed, :parts)).to eq([ { line: "bus", label: "This bus", amount: "3900.0", source: "own" } ])
    end

    it "clear a value with null or an empty string, and remove the row when nothing is left" do
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { target: 8000, position: 2 }, as: :json
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { target: "" }, as: :json
      expect(json[:data]).to include(target: "7500.0", own: { target: nil, stretch_pct: nil, fixed_monthly: nil, position: 2 })
      expect(within_tenant(company) { FleetPlanVehicleGoal.count }).to eq(1)
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { position: nil }, as: :json
      expect(within_tenant(company) { FleetPlanVehicleGoal.count }).to eq(0)
      expect(json.dig(:data, :own, :position)).to be_nil
    end

    it "refuse negative figures, and only change what is sent" do
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { target: -5 }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { target: 8000, stretch_pct: 30 }, as: :json
      patch api_v1_fleet_plan_vehicle_goals_path(f[:bus]), params: { stretch_pct: 10 }, as: :json
      expect(json[:data]).to include(target: "8000.0", stretch: "8800.0")
    end

    it "take a rented bus's rental as its instalment, and a line set to take records from the bus's records" do
      rented = within_tenant(company) { create(:vehicle, plate: "PD6604E", seats: 40, ownership_type: "rental").tap { it.create_rental!(company_id: company.id, rental_company: "Lion City", monthly_price: 3500, starts_on: Date.new(2026, 9, 10)) } }
      patch api_v1_fleet_plan_settings_path, params: { fixed: { instalment: { big: 5000 }, parking: { big: 100, source: "records" } } }, as: :json
      within_tenant(company) { VehicleFinanceEntry.create!(vehicle: rented, company_id: company.id, kind: "cost", category: "Parking and ERP", entry_on: Date.new(2026, 11, 3), amount: 300, note: "n") }
      get api_v1_fleet_plan_vehicle_goals_path(rented)
      parts = json.dig(:data, :fixed, :parts).to_h { [ it[:line], [ it[:amount], it[:source], it[:label] ] ] }
      expect(parts).to eq("instalment" => [ "3500.0", "rental", "Rental" ], "parking" => [ "100.0", "records", "Parking" ])
    end

    it "are for kept buses only, and a Convoy Admin cannot save" do
      get api_v1_fleet_plan_vehicle_goals_path(0)
      expect(response).to have_http_status(:not_found)
      within_tenant(company) { f[:bus].discard }
      get api_v1_fleet_plan_vehicle_goals_path(f[:bus])
      expect(response).to have_http_status(:not_found)
      sign_in_as(create(:user, :convoy_admin))
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get api_v1_fleet_plan_vehicle_goals_path(f[:big])
      expect(json.dig(:data, :can_edit)).to be(false)
      patch api_v1_fleet_plan_vehicle_goals_path(f[:big]), params: { target: 1 }, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "where a driver parks the bus" do
    def park(**attrs) = post(api_v1_driver_parkings_path(f[:eric]), params: { address: "Blk 412 Bedok North Ave 2 car park", lat: 1.3268, lng: 103.9345, starts_on: "2026-01-01", **attrs }, as: :json)

    it "has no history at first" do
      get api_v1_driver_parkings_path(f[:eric])
      expect(response).to have_http_status(:ok)
      expect(json).to include(data: [], meta: { current_id: nil })
    end

    it "keeps a history: current, upcoming and past with the day each one ends" do
      park
      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(address: "Blk 412 Bedok North Ave 2 car park", lat: "1.3268", lng: "103.9345", pinned: true, starts_on: "2026-01-01", status: "current")
      expect(json[:data][:created_by]).to include(id: member.id)
      expect(json[:meta]).to eq(replaced: false)
      park(address: "Tampines St 81 car park", starts_on: "2026-09-01")
      park(address: "Pasir Ris car park", starts_on: "2027-01-04")
      get api_v1_driver_parkings_path(f[:eric])
      rows = json[:data].map { it.slice(:address, :starts_on, :ends_on, :status) }
      expect(rows).to eq([
        { address: "Blk 412 Bedok North Ave 2 car park", starts_on: "2026-01-01", ends_on: "2026-08-31", status: "past" },
        { address: "Tampines St 81 car park", starts_on: "2026-09-01", ends_on: "2027-01-03", status: "current" },
        { address: "Pasir Ris car park", starts_on: "2027-01-04", ends_on: nil, status: "upcoming" }
      ])
      expect(json.dig(:meta, :current_id)).to eq(json[:data][1][:id])
    end

    it "replaces the entry on the same date (nothing is added or deleted) and keeps the change in the audit" do
      park
      park(address: "Bedok Reservoir Rd car park", lat: nil, lng: nil)
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(address: "Bedok Reservoir Rd car park", lat: nil, lng: nil, pinned: false)
      expect(json[:meta]).to eq(replaced: true)
      get api_v1_driver_parkings_path(f[:eric])
      expect(json[:data].size).to eq(1)
      audit = within_tenant(company) { DriverParking.last.audits.last }
      expect(audit.audited_changes["address"]).to eq([ "Blk 412 Bedok North Ave 2 car park", "Bedok Reservoir Rd car park" ])
    end

    it "saves a place with no map pin, and refuses a pin with one coordinate, a blank address, a missing or too old date" do
      park(lat: nil, lng: nil)
      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(pinned: false)
      park(lat: 1.3, lng: nil, starts_on: "2026-02-01")
      expect(response).to have_http_status(:unprocessable_content)
      park(lat: 95, lng: 103, starts_on: "2026-02-01")
      expect(response).to have_http_status(:unprocessable_content)
      park(address: " ", starts_on: "2026-02-01")
      expect(response).to have_http_status(:unprocessable_content)
      park(starts_on: "2024-01-01")
      expect(response).to have_http_status(:unprocessable_content)
      post api_v1_driver_parkings_path(f[:eric]), params: { address: "x" }, as: :json
      expect(response).to have_http_status(:bad_request)
    end

    it "is one driver's own, and a Convoy Admin only reads" do
      park
      other = within_tenant(company) { create(:driver, name: "Frankie Ho") }
      get api_v1_driver_parkings_path(other)
      expect(json[:data]).to eq([])
      get api_v1_driver_parkings_path(0)
      expect(response).to have_http_status(:not_found)
      sign_in_as(create(:user, :convoy_admin))
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get api_v1_driver_parkings_path(f[:eric])
      expect(json[:data].size).to eq(1)
      park(starts_on: "2026-05-01")
      expect(response).to have_http_status(:forbidden)
    end

    it "is not shared between companies" do
      park
      other_company = create(:company)
      stranger = within_tenant(other_company) { create(:driver, name: "Stranger") }
      get api_v1_driver_parkings_path(stranger)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "a bus depot" do
    def depot(vehicle = f[:bus], **attrs) = post(api_v1_vehicle_depots_path(vehicle), params: { address: "Sengkang East Way car park", lat: 1.3915, lng: 103.8958, starts_on: "2026-01-01", **attrs }, as: :json)

    it "tells where the bus parks today: nowhere, the company depot, its depot, or where its driver parks" do
      get api_v1_vehicle_depots_path(f[:bus])
      expect(json).to include(data: [], meta: { current_id: nil, home: nil })
      patch api_v1_fleet_plan_settings_path, params: { depot: { address: "Tuas depot", lat: 1.3, lng: 103.6 } }, as: :json
      get api_v1_vehicle_depots_path(f[:bus])
      expect(json.dig(:meta, :home)).to include(source: "company", label: "Company depot", address: "Tuas depot", pinned: true)
      depot
      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(address: "Sengkang East Way car park", pinned: true, status: "current")
      expect(json.dig(:meta, :home)).to include(source: "vehicle", label: "Depot", address: "Sengkang East Way car park")
      post api_v1_driver_parkings_path(f[:eric]), params: { address: "Bedok car park", lat: 1.33, lng: 103.93, starts_on: "2026-01-01" }, as: :json
      within_tenant(company) { f[:bus].driver_schedules.create!(driver: f[:eric], starts_on: "2026-12-01") }
      get api_v1_vehicle_depots_path(f[:bus])
      expect(json.dig(:meta, :home)).to include(source: "driver", who: "Eric Pang", label: "Eric Pang's parking", address: "Bedok car park", driver_id: f[:eric].id)
      get api_v1_vehicle_depots_path(f[:bus]), params: { date: "2026-11-30" }
      expect(json.dig(:meta, :home)).to include(source: "vehicle")
    end

    it "keeps a history and replaces the same date, like a driver's parking" do
      depot
      depot(address: "Ang Mo Kio Ave 6 car park", starts_on: "2026-11-01")
      depot(address: "AMK Ave 6 Blk 410 car park", starts_on: "2026-11-01", lat: nil, lng: nil)
      expect(json[:meta]).to include(replaced: true)
      get api_v1_vehicle_depots_path(f[:bus])
      expect(json[:data].map { it.slice(:address, :ends_on, :status, :pinned) }).to eq([
        { address: "Sengkang East Way car park", ends_on: "2026-10-31", status: "past", pinned: true },
        { address: "AMK Ave 6 Blk 410 car park", ends_on: nil, status: "current", pinned: false }
      ])
    end

    it "is for our own buses: an operator's bus has none" do
      depot(f[:theirs])
      expect(response).to have_http_status(:not_found)
      get api_v1_vehicle_depots_path(f[:theirs])
      expect(response).to have_http_status(:not_found)
    end

    it "refuses a date that is not a date" do
      get api_v1_vehicle_depots_path(f[:bus]), params: { date: "tomorrow" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "a Convoy Admin only reads" do
      sign_in_as(create(:user, :convoy_admin))
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get api_v1_vehicle_depots_path(f[:bus])
      expect(response).to have_http_status(:ok)
      depot
      expect(response).to have_http_status(:forbidden)
    end
  end
end
