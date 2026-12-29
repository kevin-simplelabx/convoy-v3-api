# GET /map_zones: the light outlines, for drawing (Stop Library, Stop Assignment, Route Plans maps). centre and km2
# let the map pick which zone keeps its name when two would overlap (the bigger zone wins).
class MapZoneBlueprint < ApplicationBlueprint
  fields :level, :code, :name, :planning_area_code, :region_code, :km2
  field(:centre) { |z| [ z.centre_lat, z.centre_lng ] }
  field(:outline) { |z| z.outline }
end
