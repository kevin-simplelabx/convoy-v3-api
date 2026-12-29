require "rails_helper"

# V9-F1: GET /map_zones, the light outlines for the map (Layers > URA Zones on Stop Library, Stop Assignment, Route
# Plans), cached long with an ETag, and the data.gov.sg credit line.
RSpec.describe "Map zones" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }

  def mz(**attrs)
    MapZone.create!({ level: "subzone", centre_lat: 1.3, centre_lng: 103.8, km2: 1, rings: [], outline: [ [ [ 0, 0 ] ] ],
                      min_lat: 0, max_lat: 2, min_lng: 103, max_lng: 104 }.merge(attrs))
  end

  describe "GET /map_zones" do
    before { Rails.cache.clear }

    it "lists every level's light outline, with the credit line, to any signed-in user" do
      mz(level: "region", code: "WR", name: "West Region", centre_lat: 1.35, centre_lng: 103.7, km2: 200)
      mz(level: "planning_area", code: "JW", name: "Jurong West", region_code: "WR", centre_lat: 1.34, centre_lng: 103.70, km2: 14)
      mz(level: "subzone", code: "JWSZ09", name: "Jurong West Central", planning_area_code: "JW", region_code: "WR",
         centre_lat: 1.34, centre_lng: 103.70, km2: 1.4, outline: [ [ [ 1.33, 103.69 ], [ 1.33, 103.71 ], [ 1.35, 103.71 ] ] ])

      sign_in_as(user)
      get api_v1_map_zones_path
      expect(response).to have_http_status(:ok)
      expect(json[:data].map { it[:code] }).to contain_exactly("WR", "JW", "JWSZ09")
      sz = json[:data].find { it[:code] == "JWSZ09" }
      expect(sz).to include(level: "subzone", name: "Jurong West Central", planning_area_code: "JW", region_code: "WR",
                            centre: [ 1.34, 103.70 ], km2: "1.4")
      expect(sz[:outline]).to eq([ [ [ 1.33, 103.69 ], [ 1.33, 103.71 ], [ 1.35, 103.71 ] ] ])
      expect(json[:meta]).to eq(count: 3, credit: "Zones: URA, data.gov.sg")
    end

    it "answers 304 for the same ETag, long cached and public" do
      mz(level: "region", code: "WR", name: "West Region")
      sign_in_as(user)

      get api_v1_map_zones_path
      expect(response.headers["Cache-Control"]).to include("public").and include("max-age=604800")
      etag = response.headers["ETag"]
      expect(etag).to be_present

      get api_v1_map_zones_path, headers: { "If-None-Match" => etag }
      expect(response).to have_http_status(:not_modified)

      mz(level: "region", code: "ER", name: "East Region")
      get api_v1_map_zones_path, headers: { "If-None-Match" => etag }
      expect(response).to have_http_status(:ok)
      expect(json[:data].size).to eq(2)
    end

    it "refuses an unsigned request" do
      get api_v1_map_zones_path
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
