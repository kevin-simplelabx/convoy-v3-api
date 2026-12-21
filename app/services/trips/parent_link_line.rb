# The road line a Parent Tracking Link shows (V6-D1, Q17 b): OSRM's road through the trip's stops and road pins in travel
# order, kept on the link with a digest of those points and asked again only when they change. Never the stop points
# themselves (they are homes): when OSRM is down or finds no road the link has no line, and the next read asks again.
module Trips
  class ParentLinkLine < ApplicationService
    def initialize(link)
      @link = link
    end

    # The encoded polyline (precision 5) or nil.
    def call
      pts = points
      digest = Digest::SHA256.hexdigest(pts.to_json)
      return @link.route_line if @link.route_line_digest == digest

      line = Roads.geometry(pts)
      @link.update_columns(route_line: line, route_line_digest: line && digest, updated_at: Time.current)
      line
    end

    private

    # Pins in travel order: each stop, then the road pins after it. Points with no pin are left out.
    def points
      trip = @link.trip
      direction = @link.trip_run&.direction || 1
      vias = trip.route_vias.select { it.direction == direction }.group_by(&:from_position)
      trip.stops_in(direction).flat_map do |s|
        [ [ s.lat, s.lng ], *Array(vias[s.position]).map { [ it.lat, it.lng ] } ]
      end.filter_map { |lat, lng| [ lat.to_f.round(5), lng.to_f.round(5) ] if lat && lng }
    end
  end
end
