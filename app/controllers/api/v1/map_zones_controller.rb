# The map zones of all of Singapore (5 regions, 55 planning areas, 332 subzones), light outlines for drawing (Layers
# > URA Zones on Stop Library, Stop Assignment and Route Plans). Same for every company, so this is cached long with
# an ETag; refreshed only by a new seed (a new URA Master Plan).
#   GET /map_zones → { data: [{ level, code, name, planning_area_code, region_code, centre: [lat, lng], km2, outline }],
#                       meta: { count, credit } }
module Api
  module V1
    class MapZonesController < BaseController
      def index
        authorize MapZone

        return unless stale?(etag: [ MapZone.maximum(:updated_at), MapZone.count ], public: true)

        expires_in 7.days, public: true
        render json: { data: zones, meta: { count: zones.size, credit: MapZone::CREDIT } }
      end

      private

      def zones
        @zones ||= Rails.cache.fetch([ "map_zones", MapZone.maximum(:updated_at), MapZone.count ]) do
          MapZoneBlueprint.render_as_hash(MapZone.order(:level, :code))
        end
      end
    end
  end
end
