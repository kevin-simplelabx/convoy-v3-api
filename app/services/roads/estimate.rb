# One call for the trip form (V8-C3): the road line AND the time of the same stops, so a line is never shown with a guess.
# points: [{ lat:, lng: } | nil] in stop order (nil / no pin = a stop not on the map yet); depart_at: ISO 8601 (kept for a
# traffic provider). The road time is the legs between the pinned stops; each stop without a pin adds MISSING_STOP_MINUTES
# and is listed in `missing` (its index in points), so the FE text ("+ 15 min for stop 2, not on the map yet") and the time agree.
#   { polyline:, minutes:, minutes_road:, extra_minutes:, missing: [index], legs: [{ from:, to:, minutes:, km: }],
#     source: "osrm" | "straight_line", traffic: false }
# polyline is null when there is no road line to draw (under 2 pins, OSRM down, no road). source is "straight_line" when any
# leg is the straight line at 30 km/h (OSRM down or no road): the time is then a rough one.
module Roads
  class Estimate < ApplicationService
    MISSING_STOP_MINUTES = 15
    MAX_POINTS = 50

    def initialize(points:, depart_at: nil, provider: Roads::Provider.current)
      @points = points
      @depart_at = depart_at
      @provider = provider
    end

    def call
      raise Error.new("Send the stops as a list", code: "invalid", field: "points") unless @points.is_a?(Array)
      raise Error.new("Send at most #{MAX_POINTS} stops", code: "too_many_points", field: "points") if @points.size > MAX_POINTS

      pins = @points.map { pin(it) }
      depart = parse_depart_at
      indexes = pins.each_index.select { pins[it] }
      missing = pins.each_index.reject { pins[it] }
      answer = indexes.size >= 2 ? @provider.estimate(indexes.map { pins[it] }, depart_at: depart) : { legs: [], polyline: nil, traffic: false }
      legs = answer[:legs].each_with_index.map { |leg, i| { from: indexes[i], to: indexes[i + 1], minutes: leg[:minutes], km: leg[:km] } }
      road = answer[:legs].sum { it[:minutes] }.ceil
      extra = missing.size * MISSING_STOP_MINUTES
      { polyline: answer[:polyline], minutes: road + extra, minutes_road: road, extra_minutes: extra, missing:, legs:,
        source: answer[:legs].any? { it[:straight_line] } ? "straight_line" : source_name, traffic: answer[:traffic] }
    end

    private

    def source_name = @provider.class.const_get(:NAME)

    # [lat, lng], or nil for no pin. A point with a wrong value is the user's error, not a missing pin.
    def pin(point)
      return if point.blank?

      lat, lng = point.respond_to?(:to_unsafe_h) ? point.to_unsafe_h.values_at("lat", "lng") : point.to_h.values_at("lat", "lng")
      return if lat.blank? && lng.blank?

      lat = Float(lat, exception: false)
      lng = Float(lng, exception: false)
      unless lat&.between?(-90, 90) && lng&.between?(-180, 180)
        raise Error.new("A stop needs a latitude and a longitude", code: "invalid", field: "points")
      end

      [ lat, lng ]
    end

    def parse_depart_at
      return if @depart_at.blank?

      Time.iso8601(@depart_at.to_s)
    rescue ArgumentError
      raise Error.new("depart_at must be a date and time such as 2026-12-30T08:00:00+08:00", code: "invalid", field: "depart_at")
    end
  end
end
