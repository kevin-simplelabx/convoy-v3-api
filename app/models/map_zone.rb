# Map zones of all of Singapore (URA Master Plan 2019, data.gov.sg, Singapore Open Data Licence), one row per region
# (5), planning area (55) and subzone (332). A subzone's code names new Stop Library stops ("BDSZ03-0001"); codes
# already given never change. rings = full detail (5 decimals, ~1 m), for the point-in-zone lookup; outline = a
# lighter version (~9 m), for drawing on the map. Platform data, loaded by the seed.
# == Schema Information
#
# Table name: map_zones
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  centre_lat         :float            not null
#  centre_lng         :float            not null
#  code               :string           not null
#  km2                :decimal(8, 3)    not null
#  level              :string           not null
#  max_lat            :float            not null
#  max_lng            :float            not null
#  min_lat            :float            not null
#  min_lng            :float            not null
#  name               :string           not null
#  outline            :jsonb            not null
#  planning_area_code :string
#  region_code        :string
#  rings              :jsonb            not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#
# Indexes
#
#  index_map_zones_on_code                           (code) UNIQUE
#  index_map_zones_on_level                          (level)
#  index_map_zones_on_level_and_min_lat_and_max_lat  (level,min_lat,max_lat)
#
class MapZone < ApplicationRecord
  LEVELS = %w[region planning_area subzone].freeze
  CREDIT = "Zones: URA, data.gov.sg".freeze

  validates :level, inclusion: { in: LEVELS }

  scope :regions, -> { where(level: "region") }
  scope :planning_areas, -> { where(level: "planning_area") }
  scope :subzones, -> { where(level: "subzone") }

  # The subzone a point is in, or nil: bounding box first (cheap, 1–5 candidates), then the full-detail rings.
  # Geo.inside_rings? folds every ring with XOR, so a point inside a hole (11 subzones have more than one ring)
  # resolves correctly instead of being counted inside the outer zone.
  def self.at(lat, lng)
    return nil if lat.nil? || lng.nil?

    subzones.where("min_lat <= :lat AND max_lat >= :lat AND min_lng <= :lng AND max_lng >= :lng", lat: lat.to_f, lng: lng.to_f)
            .find { |z| Geo.inside_rings?([ lat, lng ], z.rings) }
  end

  # { subzone code => { code, name, planning_area name } }, for a Stop's `subzone` field (StopBlueprint).
  def self.subzone_index
    areas = planning_areas.pluck(:code, :name).to_h
    subzones.pluck(:code, :name, :planning_area_code).to_h { |c, n, pa| [ c, { code: c, name: n, planning_area: areas[pa] } ] }
  end

  # Loads the platform dataset (5 regions, 55 planning areas, 332 subzones) from db/seeds/files/map_zones.json.
  # Called by the seed; idempotent (upsert by code), so it is safe to run again.
  def self.sync!
    rows = JSON.parse(SeedFiles.open("map_zones.json").read).map { it.slice(*%w[level code name planning_area_code region_code
      centre_lat centre_lng km2 rings outline min_lat max_lat min_lng max_lng]) }
    upsert_all(rows, unique_by: :code)
  end
end
