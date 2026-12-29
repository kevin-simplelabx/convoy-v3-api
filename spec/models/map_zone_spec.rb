require "rails_helper"

RSpec.describe MapZone do
  # The real row for a west-side subzone, from the same file the seed loads (db/seeds/files/map_zones.json): before
  # this task only the 32 subzones in the east and north-east had data, so a west-side point found nothing.
  def load_real_zone(code)
    row = JSON.parse(Rails.root.join("db/seeds/files/map_zones.json").read).find { it["code"] == code } or raise "#{code} not found"
    described_class.create!(row.slice(*%w[level code name planning_area_code region_code centre_lat centre_lng km2 rings outline
      min_lat max_lat min_lng max_lng]))
  end

  # A minimal zone with the defaults the schema needs, for the rings / lookup tests (level + code + name are given by the caller).
  def mz(**attrs)
    described_class.create!({ level: "subzone", centre_lat: 1.3, centre_lng: 103.8, km2: 1, rings: [], outline: [],
                              min_lat: 0, max_lat: 2, min_lng: 103, max_lng: 104 }.merge(attrs))
  end

  describe ".at" do
    it "finds the subzone of a west-side point (Jurong West Central), which used to have no subzone at all" do
      zone = load_real_zone("JWSZ09")
      expect(zone.region_code).to eq("WR")

      found = described_class.at(zone.centre_lat, zone.centre_lng)
      expect(found&.code).to eq("JWSZ09")
    end

    it "returns nil for a point outside every loaded zone" do
      load_real_zone("JWSZ09")
      expect(described_class.at(1.1, 103.6)).to be_nil
    end

    it "returns nil for a nil lat or lng" do
      expect(described_class.at(nil, 103.8)).to be_nil
      expect(described_class.at(1.3, nil)).to be_nil
    end

    it "resolves a point inside a hole to the zone that actually sits there, not the outer zone (the old rings.any? bug)" do
      outer = [ [ 1.30, 103.80 ], [ 1.30, 103.84 ], [ 1.34, 103.84 ], [ 1.34, 103.80 ] ]
      hole = [ [ 1.315, 103.815 ], [ 1.315, 103.825 ], [ 1.325, 103.825 ], [ 1.325, 103.815 ] ]
      mz(code: "OUTSZ01", name: "Outer", rings: [ outer, hole ], outline: [ outer, hole ],
         min_lat: 1.30, max_lat: 1.34, min_lng: 103.80, max_lng: 103.84, centre_lat: 1.32, centre_lng: 103.82)
      mz(code: "INSZ01", name: "Inner (enclave)", rings: [ hole ], outline: [ hole ],
         min_lat: 1.315, max_lat: 1.325, min_lng: 103.815, max_lng: 103.825, centre_lat: 1.32, centre_lng: 103.82)

      # Inside the hole: must resolve to the enclave, never to the outer zone.
      expect(described_class.at(1.32, 103.82)&.code).to eq("INSZ01")
      # Inside the outer ring but outside the hole: resolves to the outer zone.
      expect(described_class.at(1.305, 103.805)&.code).to eq("OUTSZ01")
    end
  end

  describe ".subzone_index" do
    it "keys by subzone code, with the planning area's name (not its code)" do
      mz(level: "planning_area", code: "BD", name: "Bedok")
      mz(level: "subzone", code: "BDSZ03", name: "Bedok North", planning_area_code: "BD")

      expect(described_class.subzone_index).to eq("BDSZ03" => { code: "BDSZ03", name: "Bedok North", planning_area: "Bedok" })
    end
  end
end
