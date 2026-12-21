# OSRM over HTTP (ENV OSRM_URL, e.g. https://router.project-osrm.org): /route for one leg or a road line, /table for a block of legs.
# Raises Unavailable when OSRM cannot be reached or answers an error; a pair with no road between is nil / left out.
module Roads
  class Osrm
    Unavailable = Class.new(StandardError)

    def configured? = base.present?

    # { km:, seconds: } or nil when there is no road between the two points.
    def route(a, b)
      body = get("/route/v1/driving/#{coords([ a, b ])}", overview: "false", alternatives: "false", steps: "false")
      return if body["code"] == "NoRoute"

      leg = body["routes"]&.first
      raise Unavailable, "OSRM answered #{body['code']}" unless body["code"] == "Ok" && leg

      { km: (leg["distance"] / 1000.0).round(3), seconds: leg["duration"].round }
    end

    # The road line through the points in order (/route, overview=full): an encoded polyline (precision 5), or nil when
    # there is no road between them.
    def geometry(points)
      body = get("/route/v1/driving/#{coords(points)}", overview: "full", geometries: "polyline", alternatives: "false", steps: "false")
      return if body["code"] == "NoRoute"

      line = body["routes"]&.first&.dig("geometry")
      raise Unavailable, "OSRM answered #{body['code']}" unless body["code"] == "Ok" && line.is_a?(String)

      line
    end

    # [{ from:, to:, km:, seconds: }] for every source x destination OSRM found a road for (same point and no road left out).
    def table(sources, destinations)
      body = get("/table/v1/driving/#{coords(sources + destinations)}", sources: (0...sources.size).to_a.join(";"),
                 destinations: (sources.size...(sources.size + destinations.size)).to_a.join(";"), annotations: "duration,distance")
      raise Unavailable, "OSRM answered #{body['code']}" unless body["code"] == "Ok" && body["durations"] && body["distances"]

      sources.each_with_index.flat_map do |a, i|
        destinations.each_with_index.filter_map do |b, j|
          d = body["distances"][i][j]
          t = body["durations"][i][j]
          { from: a, to: b, km: (d / 1000.0).round(3), seconds: t.round } if d && t && a != b
        end
      end
    end

    private

    def base = ENV["OSRM_URL"].to_s.chomp("/")

    def coords(points) = points.map { |lat, lng| "#{lng},#{lat}" }.join(";")

    def get(path, params)
      res = connection.get(path, params)
      body = JSON.parse(res.body)
      return body if res.success? || body["code"] == "NoRoute"

      raise Unavailable, "OSRM answered #{res.status}"
    rescue Faraday::Error, JSON::ParserError => e
      raise Unavailable, e.message
    end

    def connection = @connection ||= Faraday.new(url: base, request: { open_timeout: 2, timeout: 10 })
  end
end
