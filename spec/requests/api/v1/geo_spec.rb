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

  describe "GET /geo/reverse" do
    it "answers the place at a position" do
      fake_one_map.add("238801", 1.3009, 103.8397, "313 Orchard Road")
      get api_v1_geo_reverse_path, params: { lat: 1.3009, lng: 103.8397 }
      expect(response.parsed_body["data"]).to include("address" => "313 Orchard Road")
      expect(response.parsed_body["meta"]).to eq("source" => "onemap")
    end

    it "answers null data when no building is near" do
      get api_v1_geo_reverse_path, params: { lat: 1.2, lng: 103.7 }
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["data"]).to be_nil
    end

    it "asks for numbers" do
      get api_v1_geo_reverse_path, params: { lat: "x", lng: 103.7 }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "falls back to Photon when OneMap cannot be reached" do
      fake_one_map.down = true
      Geo::Photon.client = instance_double(Geo::Photon, reverse: { lat: 1.3, lng: 103.8, address: "2 Orchard Turn", name: "ION", postal: nil })
      get api_v1_geo_reverse_path, params: { lat: 1.3, lng: 103.8 }
      expect(response.parsed_body["meta"]).to eq("source" => "photon")
    ensure
      Geo::Photon.client = nil
    end
  end

  it "limits the places of a search" do
    %w[238801 238802 238803].each { fake_one_map.add(it, 1.3, 103.8, "Orchard #{it}") }
    get api_v1_geo_search_path, params: { q: "orchard", limit: 2 }
    expect(response.parsed_body["data"].size).to eq(2)
  end
end
