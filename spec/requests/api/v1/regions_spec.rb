require "rails_helper"

# Regions (V5-A3): Convoy Admin switches Open (keep one open), the Driver app reads the list with no sign-in, and a closed
# region refuses log-in and sign-up codes (`region_closed`).
RSpec.describe "Regions" do
  let(:admin) { create(:user, :convoy_admin, name: "Convoy Admin") }

  def sign_up_code(country) = post(code_api_v1_driver_app_session_path, params: { phone: "+65 9123 4567", country: }, as: :json)

  it "lists the regions with counts and the last change" do
    create(:company, country: "SG")
    DriverAccount.create!(phone: "+6591234567", country: "SG")
    DriverAccount.create!(phone: "+60123456789", country: "MY")
    sign_in_as(admin)

    get api_v1_regions_path
    expect(json[:data].pluck(:code)).to eq(%w[SG TW MY TH HK])
    expect(json[:data].first).to include(name: "Singapore", open: true, drivers: 1, companies: 1)
    expect(json[:data].find { it[:code] == "MY" }).to include(open: false, drivers: 1, companies: 0)
    expect(json[:meta]).to include(count: 5, last_change: nil)

    patch api_v1_region_path("my"), params: { open: true }, as: :json
    expect(json[:data]).to include(code: "MY", open: true, changed_by: "Convoy Admin")
    expect(json.dig(:meta, :last_change)).to include(region: "MY", by: "Convoy Admin")
  end

  it "keeps at least one region open" do
    sign_in_as(admin)
    patch api_v1_region_path("SG"), params: { open: false }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "last_open", message: "Keep at least one region open")
    expect(Country.find("SG")).to be_open

    patch api_v1_region_path("TW"), params: { open: true }, as: :json
    patch api_v1_region_path("SG"), params: { open: false }, as: :json
    expect(json[:data]).to include(code: "SG", open: false)
    patch api_v1_region_path("XX"), params: { open: true }, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "is for Convoy Admin only" do
    sign_in_as(create(:user, :owner, company: create(:company)))
    get api_v1_regions_path
    expect(response).to have_http_status(:forbidden)
    patch api_v1_region_path("MY"), params: { open: true }, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(Country.find("MY")).not_to be_open
  end

  it "lets the Driver app read the list with no sign-in" do
    get api_v1_driver_regions_path
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to eq([ { code: "SG", name: "Singapore", open: true, phone_prefix: "+65" },
                                { code: "TW", name: "Taiwan", open: false, phone_prefix: "+886" },
                                { code: "MY", name: "Malaysia", open: false, phone_prefix: "+60" },
                                { code: "TH", name: "Thailand", open: false, phone_prefix: "+66" },
                                { code: "HK", name: "Hong Kong", open: false, phone_prefix: "+852" } ])
    expect(response.headers["Cache-Control"]).to include("public")
  end

  it "refuses log-in and sign-up codes for a closed region" do
    sign_up_code("MY")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "region_closed", message: "Malaysia is not open yet. Pick another region")

    post api_v1_driver_app_session_path, params: { phone: "+65 9123 4567", code: "123456", device_id: "p1", country: "TW" }, as: :json
    expect(json.dig(:error, :code)).to eq("region_closed")
    expect(DriverAccount.where(phone: "+6591234567")).to be_empty

    sign_up_code("VN")
    expect(json.dig(:error, :message)).to eq("Pick your region to continue")

    Country.find("MY").update!(open: true)
    sign_up_code("my")
    expect(response).to have_http_status(:ok)
  end

  it "keeps companies and driver accounts inside the region list" do
    expect(build(:company, country: "VN")).not_to be_valid
    expect(DriverAccount.new(phone: "+6591234567", country: "VN")).not_to be_valid
    expect { DriverAccount.new(phone: "+6591234567", country: "VN").save!(validate: false) }.to raise_error(ActiveRecord::InvalidForeignKey)
  end
end
