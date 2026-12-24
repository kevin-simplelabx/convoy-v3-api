require "rails_helper"

# A bus with no company can't be paid; naming it an existing company moves everything not yet in a payment batch,
# started runs included.
RSpec.describe "Naming the company of an external vehicle" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:, permissions: %w[finance]) }
  let!(:data) do
    within_tenant(company) do
      known = create(:operator, name: "Kallang Bus", kind: :external, payment_method: nil, paynow_uen: "201912345K")
      unnamed = create(:operator, name: "Company Not Known (PA1X)", name_unknown: true, kind: :external, payment_method: nil, paynow_uen: "201912345K")
      bus = create(:vehicle, plate: "PA1X", operator: unnamed)
      trip = create(:trip, title: "Charter")
      run = lambda do |date, **attrs|
        TripOccurrence.create!({ trip:, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8), ends_at: date.in_time_zone.change(hour: 9),
                                 kind: "ad_hoc", trip_label: "T-#{date.day}", vehicle: bus, operator: unnamed, operator_cost: 95, run_key: "k#{date.day}" }.merge(attrs))
      end
      batched = run.call(Date.new(2026, 10, 1))
      batch = OperatorPayBatch.create!(number: "PB-2026-000009", pay_date: Date.new(2026, 11, 10), created_by: user)
      line = batch.batch_operators.create!(operator: unnamed)
      line.lines.create!(ref: "run:#{batched.id}:#{batched.date}", source: "trip", description: "Charter", item_on: batched.date, amount: 95)
      item = OperatorPayItem.create!(operator: unnamed, description: "Waiting time", item_on: Date.new(2026, 10, 20), amount: 40)
      { known:, unnamed:, bus:, batched:, started: run.call(Date.new(2026, 10, 20)), item: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end

  def name_it(name = "kallang bus")
    post external_api_v1_vehicles_path, params: { plate: "PA1X", vehicle_id: data[:bus].id, company: { name: } }, as: :json
  end

  it "holds payment until named" do
    get api_v1_finance_operator_pay_requests_path
    group = json[:data].first
    expect(group[:pays_by]).to eq(method: "Not set", to: "Add the company name in External Vehicles", warn: true)
    expect(group[:items].pluck(:ready, :why).uniq).to eq([ [ false, "Add the company name in External Vehicles" ] ])
    post api_v1_finance_operator_pay_approve_path, params: { refs: group[:items].pluck(:ref), pay_date: "2026-11-10" }, as: :json
    expect(json.dig(:error, :message)).to include("Add the company name in External Vehicles")
  end

  it "moves the unbatched runs and items to the company, leaving batched ones" do
    name_it
    expect(response).to have_http_status(:created), json.inspect
    within_tenant(company) do
      expect(TripOccurrence.find_by!(id: data[:started].id).operator_id).to eq(data[:known].id)
      expect(TripOccurrence.find_by!(id: data[:batched].id).operator_id).to eq(data[:unnamed].id)
      expect(data[:item].reload.operator_id).to eq(data[:known].id)
      expect(data[:unnamed].reload).to be_discarded
    end
  end

  it "moves them too when the bus is moved to an operator from the vehicle record" do
    patch api_v1_vehicle_path(data[:bus].id), params: { vehicle: { operator_id: data[:known].id } }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(within_tenant(company) { TripOccurrence.find_by!(id: data[:started].id).operator_id }).to eq(data[:known].id)
  end
end
