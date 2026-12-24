# The source of road times for the trip form (V8-C3). One provider is picked by ENV ROAD_TIME_PROVIDER (default "osrm");
# a traffic provider (TomTom / HERE / Google Routes, backlog) is a new class here, so the endpoint and the FE stay the same.
# A provider answers estimate(pins, depart_at:) for pins [[lat, lng], ...] in order:
#   { legs: [{ minutes:, km:, straight_line: }], polyline: String | nil, traffic: false }
# A traffic provider also sets traffic: true and minutes_clear on each leg ("usual traffic" text only when traffic is true).
module Roads
  module Provider
    PROVIDERS = { "osrm" => "Roads::Provider::Osrm" }.freeze

    def self.current
      name = ENV.fetch("ROAD_TIME_PROVIDER", "osrm").to_s.downcase
      PROVIDERS.fetch(name) { PROVIDERS["osrm"] }.constantize.new
    end
  end
end
