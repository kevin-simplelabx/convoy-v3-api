# Clear-road times and the road line from OSRM (through Roads, answers kept in road_legs). No traffic: depart_at is not used.
module Roads
  module Provider
    class Osrm
      NAME = "osrm".freeze

      def estimate(pins, depart_at: nil) # rubocop:disable Lint/UnusedMethodArgument
        legs = pins.each_cons(2).map { |a, b| [ a, b ] }
        rows = Roads.legs(legs).map { { minutes: it[:min], km: it[:km], straight_line: it[:straight_line] } }
        polyline = rows.any? && rows.none? { it[:straight_line] } ? Roads.geometry(pins) : nil
        { legs: rows, polyline:, traffic: false }
      end
    end
  end
end
