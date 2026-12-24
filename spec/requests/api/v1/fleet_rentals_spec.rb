require "rails_helper"

# V4-B1: rental buses. Vehicles > Add / Edit Vehicle (Ownership: Owned | Rental, the agreement read by Claude), operator
# buses refuse it, and Vehicle Financials gets a "Rental (auto)" line prorated by days.
RSpec.describe "Fleet rental vehicles" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:, permissions: %w[vehfin]) }
  let!(:hup) { within_tenant(company) { create(:operator, name: "Hup Seng") } }

  before do
    travel_to Time.zone.local(2026, 11, 20, 9, 0)
    sign_in_as(user)
  end

  def agreement_read(**attrs)
    within_tenant(company) do
      DocumentRead.new({ kind: "rental_agreement", input_text: "agreement", status: "done", user:,
                         result: { plate: "PE7001K", rental_company: "Lion City Rentals", monthly_price: "3200.00", starts_on: "2026-09-10" } }.merge(attrs))
                  .tap { |r| r.save!(validate: false) }
    end
  end

  def rent(plate: "PE7001K", **rental)
    post api_v1_vehicles_path, params: { vehicle: { plate:, seats: 40, ownership_type: "rental" }, rental: }, as: :json
  end

  it "adds a rental bus with its terms" do
    rent(rental_company: "Lion City Rentals", monthly_price: 3200, starts_on: "2026-09-10")
    expect(response).to have_http_status(:created)
    expect(json[:data]).to include(ownership: "own", ownership_type: "rental")
    expect(json.dig(:data, :rental)).to include(rental_company: "Lion City Rentals", monthly_price: "3200.0") # create answers the record
    get api_v1_vehicle_path(json.dig(:data, :id))
    expect(json.dig(:data, :rental)).to include(rental_company: "Lion City Rentals", monthly_price: "3200.0", starts_on: "2026-09-10", ends_on: nil, agreement: nil)
  end

  it "needs the rental details, and an end date after the start" do
    rent(rental_company: "", monthly_price: 3200)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details)).to include("rental.rental_company": [ "Rental company can't be blank" ], "rental.starts_on": [ "Start date can't be blank" ])
    expect(within_tenant(company) { Vehicle.where(plate: "PE7001K").count }).to eq(0)
    rent(rental_company: "Lion City", monthly_price: 3200, starts_on: "2026-09-10", ends_on: "2026-09-01")
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "keeps the agreement file (5 MB, PDF or photo) and fills only the empty fields from the reading" do
    read = agreement_read
    post api_v1_vehicles_path, params: { vehicle: { plate: "PE7001K", ownership_type: "rental" }, rental: { monthly_price: 3500 }, document_read_id: read.id }, as: :json
    expect(response).to have_http_status(:created)
    id = json.dig(:data, :id)
    get api_v1_vehicle_path(id)
    expect(json.dig(:data, :rental)).to include(rental_company: "Lion City Rentals", monthly_price: "3500.0", starts_on: "2026-09-10", document_read_id: read.id)

    patch api_v1_vehicle_path(id), params: { vehicle: { seats: 41 }, rental: { agreement: fixture_file_upload("sample.pdf", "application/pdf") } }
    expect(response).to have_http_status(:ok)
    expect(json.dig(:data, :rental, :agreement)).to include(name: "sample.pdf") # update answers the record
    get api_v1_vehicle_path(id)
    expect(json.dig(:data, :rental, :agreement)).to include(name: "sample.pdf", content_type: "application/pdf")

    patch api_v1_vehicle_path(id), params: { rental: { agreement: fixture_file_upload("logo.svg", "image/svg+xml") } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "checks the reading is a finished agreement for this plate" do
    rent(rental_company: "X", monthly_price: 1, starts_on: "2026-09-10", plate: "PE9999Z")
    id = json.dig(:data, :id)
    patch api_v1_vehicle_path(id), params: { rental: {}, document_read_id: agreement_read.id }, as: :json
    expect(json.dig(:error, :message)).to eq("This agreement is for PE7001K, not PE9999Z. Use Anyway or Remove File first")
    patch api_v1_vehicle_path(id), params: { rental: {}, document_read_id: agreement_read(kind: "log_card").id }, as: :json
    expect(json.dig(:error, :message)).to eq("That file was read as a log card, not a rental agreement. Upload the right file")
    patch api_v1_vehicle_path(id), params: { rental: {}, document_read_id: agreement_read(status: "pending").id }, as: :json
    expect(json.dig(:error, :message)).to eq("The agreement is still being read. Wait a moment, then save again")
    patch api_v1_vehicle_path(id), params: { rental: {}, document_read_id: agreement_read(status: "failed").id }, as: :json
    expect(json[:error]).to include(code: "read_failed", message: "The agreement could not be read. Remove the file or try another one")
    patch api_v1_vehicle_path(id), params: { rental: {}, document_read_id: agreement_read.id, use_anyway: true }, as: :json
    expect(response).to have_http_status(:ok)
  end

  it "drops the rental when the bus becomes Owned" do
    rent(rental_company: "Lion City", monthly_price: 3200, starts_on: "2026-09-10")
    id = json.dig(:data, :id)
    patch api_v1_vehicle_path(id), params: { vehicle: { ownership_type: "owned" } }, as: :json
    expect(json[:data]).to include(ownership_type: "owned")
    expect(within_tenant(company) { VehicleRental.where(vehicle_id: id).count }).to eq(0)
  end

  it "refuses ownership and rental on an operator's bus, and needs the operator on Operator Vehicles > Add" do
    post api_v1_vehicles_path, params: { vehicle: { plate: "PC1X", operator_id: hup.id, ownership_type: "rental" }, rental: { rental_company: "X", monthly_price: 1, starts_on: "2026-09-10" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    post api_v1_vehicles_path, params: { vehicle: { plate: "PC1X", operator_id: hup.id }, operator_vehicle: true }, as: :json
    expect(response).to have_http_status(:created)
    expect(json.dig(:data, :ownership_type)).to eq("owned")
    post api_v1_vehicles_path, params: { vehicle: { plate: "PC2Y" }, operator_vehicle: true }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to eq("Pick the operator this bus belongs to")
    expect(json.dig(:error, :details)).to eq(operator_id: [ "Pick the operator this bus belongs to" ])
    patch api_v1_vehicle_path(json_id_of("PC1X")), params: { vehicle: { ownership_type: "rental" }, rental: { rental_company: "X", monthly_price: 1, starts_on: "2026-09-10" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  def json_id_of(plate) = within_tenant(company) { Vehicle.find_by!(plate:).id }

  describe "Vehicle Financials" do
    let(:bus) do
      within_tenant(company) do
        create(:vehicle, plate: "PE7001K", ownership_type: "rental").tap do |v|
          v.create_rental!(rental_company: "Lion City", monthly_price: 3100, starts_on: Date.new(2026, 9, 10), ends_on: Date.new(2026, 11, 5))
        end
      end
    end

    def categories(month, basis: "profit")
      get api_v1_finance_vehicle_pl_path(bus), params: { month:, basis: }
      json.dig(:data, :categories).to_h { [ it[:category], it[:amount] ] }
    end

    it "prorates a partial first and last month by days" do
      expect(categories("2026-08")).to eq({})
      expect(categories("2026-09")).to eq("Rental (auto)" => "2170.0") # 21 of 30 days
      expect(categories("2026-10")).to eq("Rental (auto)" => "3100.0")
      expect(categories("2026-11")).to eq("Rental (auto)" => "516.67") # 5 of 30 days
    end

    it "charges the whole current month while the rental has no end date, and has no loan lines" do
      within_tenant(company) { bus.rental.update!(ends_on: nil) }
      within_tenant(company) { bus.create_financial!(company_id: company.id, funding: "cash", purchase_price: 90_000, bought_on: Date.new(2026, 9, 1)) }
      expect(categories("2026-11", basis: "cash")).to eq("Rental (auto)" => "3100.0")
      expect(categories("2026-09", basis: "profit")).to eq("Rental (auto)" => "2170.0")
      get api_v1_finance_vehicle_pl_path(bus), params: { month: "2026-11" }
      expect(json.dig(:data, :categories, 0, :children)).to eq([ { name: "Lion City", amount: "3100.0", children: [] } ])
    end

    it "does not take a purchase or loan for a rental bus" do
      patch api_v1_finance_vehicle_path(bus), params: { financial: { funding: "cash", purchase_price: 1 } }, as: :json
      expect(json.dig(:error, :message)).to eq("PE7001K is a rental bus, so it has no purchase or loan. Enter its rent on the Rental line instead")
    end
  end
end
