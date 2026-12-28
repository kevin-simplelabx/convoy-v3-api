require "rails_helper"

# V4-B4: shuttle label, ad hoc stop times, one route colour, operator budget.
RSpec.describe "Trip form fixes (V4-B4)" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      hup = create(:operator, name: "Hup Seng")
      { own: create(:vehicle, plate: "PD3318K"), managed: create(:vehicle, plate: "PC7475L", operator: hup), hup:,
        client: create(:client, name: "Google"), type: create(:vehicle_type) }
    end
  end

  def stops(*times)
    names = %w[Labrador Alexandra MBC]
    times.each_with_index.map do |t, i|
      { position: i, name: names[i], use: i.zero? ? "pu" : (i == times.size - 1 ? "do" : "both"), scheduled_time: t }
    end
  end

  def ad_hoc(**attrs)
    { kind: "ad_hoc", client_id: f[:client].id, starts_on: "2026-11-04", start_time: "08:00", end_time: "09:00", pax: 10,
      stops_attributes: stops(nil, nil), vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:managed].id } ] }.merge(attrs)
  end

  def shuttle(**attrs)
    { kind: "corporate_shuttle", client_id: f[:client].id, route_label: "F", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ],
      end_mode: "never", pax: 30, stops_attributes: stops(nil, nil), vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      runs_attributes: [ { direction: 1, position: 0, times: %w[07:30 08:00], slots_attributes: [ { slot_no: 1, vehicle_id: f[:managed].id } ] } ] }.merge(attrs)
  end

  def save(trip)
    post api_v1_trips_path, params: { trip: }, as: :json
    json
  end

  def runs(trip_id, date = "2026-11-04")
    get api_v1_occurrences_path, params: { trip_id:, date: }
    json[:data]
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 6, 0)
    sign_in_as(create(:user, company:))
  end

  describe "Corporate Shuttle label and passengers" do
    it "names the shuttle after its Route Label when Trip Name is blank, keeps a Trip Name given, and has no passengers" do
      save(shuttle)
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(title: "F", route_label: "F", pax: 0)

      save(shuttle(title: "MBC Campus Shuttle", route_label: "N"))
      expect(json[:data]).to include(title: "MBC Campus Shuttle", route_label: "N", pax: 0)
    end

    it "refuses a shuttle without a Route Label (new or edited)" do
      save(shuttle(route_label: "  "))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Enter the Route Label: it is the sign on the bus")

      id = save(shuttle)[:data][:id]
      patch api_v1_trip_path(id), params: { trip: { route_label: "" } }, as: :json
      expect(json.dig(:error, :message)).to eq("Enter the Route Label: it is the sign on the bus")
    end

    it "finds a shuttle by its Route Label" do
      save(shuttle(title: "Campus Shuttle", route_label: "WEN LS"))
      get api_v1_trips_path, params: { q: "wen ls" }
      expect(json[:data].pluck(:title)).to eq([ "Campus Shuttle" ])
    end
  end

  describe "Ad Hoc / Charter stop times" do
    it "starts at the pick-up's time and ends at the drop-off's time" do
      save(ad_hoc(start_time: "07:00", end_time: "07:30", stops_attributes: stops("08:15", nil, "09:05")))
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(start_time: "08:15", end_time: "09:05")
      expect(runs(json.dig(:data, :id)).first[:route_stops].pluck(:time)).to eq([ "08:15", nil, "09:05" ])
    end

    it "changes nothing without stop times" do
      save(ad_hoc)
      expect(json[:data]).to include(start_time: "08:00", end_time: "09:00")
    end

    it "carries past midnight when a time goes back 12 hours or more" do
      save(ad_hoc(start_time: "23:40", end_time: "00:30", stops_attributes: stops("23:40", "23:55", "00:20")))
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(start_time: "23:40", end_time: "00:20", ends_next_day: true)
    end

    it "allows a pick-up time with no drop-off time: the end stays from end_time" do
      save(ad_hoc(start_time: "07:00", end_time: "09:30", stops_attributes: stops("08:15", nil, nil)))
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(start_time: "08:15", end_time: "09:30")

      save(ad_hoc(start_time: "07:00", end_time: "09:30", stops_attributes: stops("08:15", "08:40", nil)))
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(start_time: "08:15", end_time: "09:30")
    end

    it "still checks the order of the times given and that the end differs from the start" do
      save(ad_hoc(end_time: "09:30", stops_attributes: stops("08:15", "08:00", nil)))
      expect(response).to have_http_status(:unprocessable_content)

      save(ad_hoc(end_time: "08:15", stops_attributes: stops("08:15", nil, nil)))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("The trip starts and ends at 8:15\u00a0AM")
    end

    it "refuses times that go back in plain words; a pick-up with no time takes the start (V8-C2)" do
      save(ad_hoc(stops_attributes: stops("08:00", "08:30", "08:10")))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Stop 3 is at 8:10\u00a0AM, not after stop 2 at 8:30\u00a0AM. Change one of the times")

      save(ad_hoc(stops_attributes: stops(nil, "08:30", "09:00")))
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(start_time: "08:00", end_time: "09:00", end_source: "set")
    end
  end

  describe "one route colour" do
    it "drops the old colour from the trip and gives shuttle runs the route colour" do
      save(shuttle(route_color: "#D93025", color: "#3267D6"))
      expect(json[:data]).not_to have_key(:color)
      expect(within_tenant(company) { Trip.find(json.dig(:data, :id)).color }).to be_nil
      expect(runs(json.dig(:data, :id)).first[:color]).to eq("#D93025")

      id = save(ad_hoc)[:data][:id]
      expect(runs(id).first[:color]).to be_nil
    end
  end

  describe "operator budget" do
    it "puts a per run budget on runs on an operator bus, as before" do
      id = save(shuttle(operator_cost: 120))[:data][:id]
      expect(json[:data]).to include(operator_cost: "120.0", operator_cost_basis: "run")
      expect(runs(id).first).to include(operator_id: f[:hup].id, operator_cost: "120.0")
    end

    it "only pre-fills a per day or per month budget: runs get no cost until pay is agreed" do
      id = save(shuttle(operator_cost: 3000, operator_cost_basis: "month"))[:data][:id]
      occ = runs(id).first
      expect(occ).to include(operator_id: f[:hup].id, operator_cost: nil)

      get api_v1_trip_assignments_path(id)
      expect(json.dig(:data, :budget)).to eq(amount: "3000.0", basis: "month")

      get move_preview_api_v1_occurrence_path(occ[:id]), params: { vehicle_id: f[:managed].id }
      expect(json.dig(:data, :cost)).to eq(amount: "3000.0", basis: "month", source: "trip")

      post api_v1_trip_assignments_path(id), params: { effective_from: "2026-11-02", slots: [ "d1r0|1" ], assignee: "operator",
                                                       operator_id: f[:hup].id, vehicle_id: f[:managed].id, pay_amount: 3300, pay_basis: "month" }, as: :json
      expect(response).to have_http_status(:created), json.inspect
      # Agreed pay wins: S$3,300 a month over November's 21 weekdays.
      expect(runs(id).first[:operator_cost]).to eq("157.14")
      get move_preview_api_v1_occurrence_path(occ[:id]), params: { vehicle_id: f[:managed].id }
      expect(json.dig(:data, :cost)).to eq(amount: "3300.0", basis: "month", source: "agreed")
    end

    it "sets the basis by kind: per trip, per hour for a Disposal priced per hour; a shuttle picks run, day or month" do
      save(ad_hoc(operator_cost: 150, operator_cost_basis: "month"))
      expect(json[:data]).to include(operator_cost_basis: "trip")
      expect(runs(json.dig(:data, :id)).first[:operator_cost]).to eq("150.0")

      id = save(ad_hoc(kind: "disposal", hours: 4, hourly_rate: true, operator_cost: 40))[:data][:id]
      expect(json[:data]).to include(operator_cost_basis: "hour")
      expect(runs(id).first[:operator_cost]).to eq("160.0") # S$40 an hour x 4 hours

      save(shuttle(operator_cost: 100, operator_cost_basis: "hour"))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("per run, per day or per month")
    end
  end

  describe "Main Contractor + Customer (V6-D2)" do
    let(:contractor) { within_tenant(company) { create(:client, name: "Eastern Coaches", kind: :transport_company) } }
    let(:customer) { within_tenant(company) { create(:client, name: "DBS") } }
    let(:contact) { { service_for: "Mapletree", contractor_contact_name: "Ann", contractor_contact_phone: "+6591234567", require_contractor_app: true } }

    it "refuses subcontracted with a client that is not a transport company" do
      save(ad_hoc(client_id: customer.id, subcontracted: true))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :details).keys).to include(:subcontracted)

      save(shuttle(client_id: contractor.id, subcontracted: true))
      expect(json[:data]).to include(subcontracted: false)
    end

    it "keeps the customer, contact and app on a sub-contracted trip" do
      save(ad_hoc(client_id: contractor.id, **contact))
      expect(json[:data]).to include(subcontracted: true, service_for: "Mapletree", contractor_contact_name: "Ann", require_contractor_app: true)
    end

    it "clears them when the trip is ours, and clears the site when it turns back to us" do
      save(ad_hoc(client_id: customer.id, **contact))
      expect(json[:data]).to include(subcontracted: false, service_for: nil, contractor_contact_name: nil, contractor_contact_phone: nil, require_contractor_app: false)

      site = within_tenant(company) { contractor.sites.create!(name: "Eastern HQ") }
      id = save(ad_hoc(client_id: contractor.id, client_site_id: site.id))[:data][:id]
      patch api_v1_trip_path(id), params: { trip: { client_id: customer.id, subcontracted: false, lock_version: json[:data][:lock_version] } }, as: :json
      expect(json[:data]).to include(subcontracted: false, client_site_id: nil)
    end

    it "does not re-check a saved trip that was not changed (Q20)" do
      id = save(ad_hoc(client_id: contractor.id))[:data][:id]
      within_tenant(company) { Trip.find(id).update_columns(subcontracted: false) }
      patch api_v1_trip_path(id), params: { trip: { title: "Renamed", lock_version: within_tenant(company) { Trip.find(id).lock_version } } }, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe "Main contractor's own app (V5-F2)" do
    let(:contractor) { within_tenant(company) { create(:client, name: "Eastern Coaches", kind: :transport_company) } }
    let(:own) { { require_contractor_app: true, contractor_app_name: " Eastern Own ", contractor_app_android: "sg.eastern.own", contractor_app_ios: "id7654321" } }

    it "saves the typed app on a sub-contracted trip that requires it, with the formats checked" do
      save(ad_hoc(client_id: contractor.id, **own))
      expect(json[:data]).to include(subcontracted: true, partner_app_id: nil, contractor_app_name: "Eastern Own", contractor_app_android: "sg.eastern.own", contractor_app_ios: "7654321")

      save(ad_hoc(client_id: contractor.id, **own, contractor_app_android: "nodots", contractor_app_ios: "12345"))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :details).keys).to include(:contractor_app_android, :contractor_app_ios)
    end

    it "drops the typed app when the trip does not require it or is not sub-contracted" do
      save(ad_hoc(client_id: contractor.id, **own, require_contractor_app: false))
      expect(json[:data]).to include(contractor_app_name: nil, contractor_app_android: nil, contractor_app_ios: nil)

      save(ad_hoc(**own))
      expect(json[:data]).to include(subcontracted: false, contractor_app_name: nil, contractor_app_ios: nil)
    end
  end
end
