require "rails_helper"

# Map lookups for the screens (the OneMap token stays on the server): a postal code and a place search.
RSpec.describe "Geo" do
  let(:company) { create(:company) }

  before { sign_in_as(create(:user, company:)) }

  it "needs a signed-in user" do
    reset!
    get api_v1_geo_postal_path("238801")
    expect(response).to have_http_status(:unauthorized)
  end

  describe "GET /geo/postal/:code" do
    it "answers the point of a postal code" do
      fake_one_map.add("238801", 1.3009, 103.8397, "313 Orchard Road")
      get api_v1_geo_postal_path("238801")
      expect(response.parsed_body["data"]).to include("lat" => 1.3009, "lng" => 103.8397, "address" => "313 Orchard Road")
    end

    it "answers 404 not_found for a code OneMap does not know" do
      get api_v1_geo_postal_path("999999")
      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body.dig("error", "code")).to eq("not_found")
    end

    it "answers 503 geo_unavailable when OneMap cannot be reached" do
      fake_one_map.down = true
      get api_v1_geo_postal_path("238801")
      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body.dig("error", "code")).to eq("geo_unavailable")
    end
  end

  describe "GET /geo/search" do
    it "answers the places OneMap finds" do
      fake_one_map.add("238801", 1.3009, 103.8397, "313 Orchard Road")
      get api_v1_geo_search_path, params: { q: "orchard" }
      expect(response.parsed_body["data"]).to eq([ { "lat" => 1.3009, "lng" => 103.8397, "address" => "313 Orchard Road" } ])
      expect(response.parsed_body["meta"]).to eq("source" => "onemap")
    end

    it "falls back to Photon when OneMap cannot be reached" do
      fake_one_map.down = true
      photon = instance_double(Geo::Photon, search_text: [ { lat: 1.3, lng: 103.8, address: "Loron 1" } ])
      Geo::Photon.client = photon
      get api_v1_geo_search_path, params: { q: "loron" }
      expect(response.parsed_body["data"].first["address"]).to eq("Loron 1")
      expect(response.parsed_body["meta"]).to eq("source" => "photon")
    ensure
      Geo::Photon.client = nil
    end

    it "asks for at least 2 characters" do
      get api_v1_geo_search_path, params: { q: "l" }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
