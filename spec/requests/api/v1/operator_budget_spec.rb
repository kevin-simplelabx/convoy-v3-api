require "rails_helper"

# V7-G3: Operator Budget per trip / day / month on recurring trips, one way or both ways, spread to the runs.
RSpec.describe "Operator budget (V7-G3)" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      hup = create(:operator, name: "Hup Seng")
      { own: create(:vehicle, plate: "PD3318K"), managed: create(:vehicle, plate: "PC7475L", operator: hup), hup:,
        client: create(:client, name: "Google"), type: create(:vehicle_type) }
    end
  end
  let(:weekdays) { { days: [ 1, 2, 3, 4, 5 ], end_mode: "never" } }

  def stops(from, to)
    [ { position: 0, name: from, use: "pu" }, { position: 1, name: to, use: "do" } ]
  end

  def ad_hoc(**attrs)
    { kind: "ad_hoc", client_id: f[:client].id, starts_on: "2026-11-02", start_time: "08:00", end_time: "09:00", pax: 10,
      stops_attributes: stops("Labrador", "MBC"), vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:managed].id } ] }.merge(attrs)
  end

  def shuttle(**attrs)
    { kind: "corporate_shuttle", client_id: f[:client].id, route_label: "F", starts_on: "2026-11-02", **weekdays,
      shuttle_return: true, stops_attributes: stops("Labrador", "MBC"), vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      runs_attributes: [ { direction: 1, position: 0, times: %w[07:30 08:00], slots_attributes: [ { slot_no: 1, vehicle_id: f[:managed].id } ] } ] }.merge(attrs)
  end

  def save(trip, **extra)
    post api_v1_trips_path, params: { trip:, **extra }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  def two_way(**attrs)
    save(ad_hoc(**attrs), return_trip: { start_time: "18:00", end_time: "19:00", stops_attributes: stops("MBC", "Labrador") })
  end

  def run(trip_id, date = "2026-11-04")
    get api_v1_occurrences_path, params: { trip_id:, date: }
    json[:data].first
  end

  def budget(trip_id)
    get api_v1_trip_assignments_path(trip_id)
    json.dig(:data, :budget)
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 6, 0)
    sign_in_as(create(:user, company:))
  end

  it "puts a per day budget on each run of a one way recurring trip" do
    data = save(ad_hoc(**weekdays, operator_cost: 200, operator_cost_basis: "day"))
    expect(data).to include(operator_cost: "200.0", operator_cost_basis: "day", operator_cost_way: "one")
    expect(run(data[:id])).to include(operator_id: f[:hup].id, operator_cost: "200.0")
  end

  it "shares a per month budget over the run days of the first full month, halved when it covers both ways of a two-way trip" do
    data = two_way(**weekdays, operator_cost: 6300, operator_cost_basis: "month", operator_cost_way: "both")
    ret = data.dig(:pair, :id)
    # The trip starts on 2 November, so the first full month is December (23 weekdays, no holidays set up): 6300 / 23 / 2.
    expect(run(data[:id])[:operator_cost]).to eq("136.96")
    expect(run(ret)).to include(operator_cost: "136.96")
    expect(run(data[:id], "2026-12-02")[:operator_cost]).to eq("136.96")
    expect(budget(data[:id])).to eq(amount: "3150.0", basis: "month")

    get api_v1_trip_path(ret)
    expect(json[:data]).to include(operator_cost: "6300.0", operator_cost_basis: "month", operator_cost_way: "both")
  end

  it "uses a whole month even when the trip ends inside it" do
    data = save(ad_hoc(starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: "2026-12-04",
                       operator_cost: 2200, operator_cost_basis: "month"))
    expect(run(data[:id])[:operator_cost]).to eq("95.65") # 23 weekdays in December (no holidays set up), not the 4 before it ends
  end

  it "gives each way the whole amount when it covers one way, and half a per trip budget for both ways" do
    one = two_way(operator_cost: 150)
    expect(one).to include(operator_cost_way: "one")
    expect(run(one.dig(:pair, :id), "2026-11-02")[:operator_cost]).to eq("150.0")

    both = two_way(operator_cost: 150, operator_cost_way: "both")
    expect(run(both[:id], "2026-11-02")[:operator_cost]).to eq("75.0")
    expect(budget(both[:id])).to eq(amount: "75.0", basis: "trip")
  end

  it "ignores both ways on a trip with no return, and keeps a one-off per trip" do
    data = save(ad_hoc(operator_cost: 150, operator_cost_basis: "day", operator_cost_way: "both"))
    expect(data).to include(operator_cost_basis: "trip")
    expect(run(data[:id], "2026-11-02")[:operator_cost]).to eq("150.0")
  end

  it "keeps a Disposal priced per hour per hour, whatever the way" do
    data = save(ad_hoc(kind: "disposal", hours: 4, hourly_rate: true, operator_cost: 40, operator_cost_way: "both", **weekdays))
    expect(data).to include(operator_cost_basis: "hour")
    expect(run(data[:id])[:operator_cost]).to eq("160.0")
  end

  it "works the cost out again when the budget changes, and when a run is put on an operator bus" do
    data = save(ad_hoc(**weekdays, operator_cost: 2100, operator_cost_basis: "month", vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:own].id } ]))
    expect(run(data[:id])[:operator_cost]).to be_nil

    post move_api_v1_occurrence_path(run(data[:id])[:id]), params: { vehicle_id: f[:managed].id, scope: "one", notice: "dont_send" }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(run(data[:id])[:operator_cost]).to eq("91.3")

    patch api_v1_trip_path(data[:id]), params: { trip: { operator_cost: 210, operator_cost_basis: "day",
                                                         vehicle_slots_attributes: [ { id: data[:vehicle_slots].first[:id], slot_no: 1, vehicle_id: f[:managed].id } ] } }, as: :json
    expect(run(data[:id], "2026-11-05")[:operator_cost]).to eq("210.0")
  end

  describe "Corporate Shuttle" do
    it "covers both ways unless told otherwise, and doubles a one way day budget for agreed pay" do
      both = save(shuttle(operator_cost: 300, operator_cost_basis: "day"))
      expect(both).to include(operator_cost_way: "both")
      expect(budget(both[:id])).to eq(amount: "300.0", basis: "day")
      expect(run(both[:id])[:operator_cost]).to be_nil

      one = save(shuttle(operator_cost: 300, operator_cost_basis: "day", operator_cost_way: "one"))
      expect(one).to include(operator_cost_way: "one")
      expect(budget(one[:id])).to eq(amount: "600.0", basis: "day")
    end

    it "leaves a per run budget as it is" do
      data = save(shuttle(operator_cost: 120, operator_cost_way: "one"))
      expect(run(data[:id])[:operator_cost]).to eq("120.0")
      expect(budget(data[:id])).to eq(amount: "120.0", basis: "run")
    end
  end

  it "refuses a way it does not know" do
    post api_v1_trips_path, params: { trip: ad_hoc(operator_cost: 10, operator_cost_way: "twice") }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end
end
