# Where riders are picked up and dropped off on a day, for their fare: { rider id => { pickup:, dropoff:, different_stops: } }.
# A rider record keeps one address; a second place is known from the rider's latest confirmed request (a new service with
# another drop-off, or a move of one session only). It counts only when the parent's fare was agreed with it
# (bus_request_fare_offers.different_stops, the rule used then), so fares agreed before the rule existed stay as they were;
# and only while the record still has one of the two addresses (an address edited since wins).
module SchoolFares
  class RiderPlaces < ApplicationService
    def self.of(rider, on: Date.current) = call([ rider ], on:)[rider.id]

    def initialize(riders, on:)
      @riders = riders
      @on = on
    end

    def call
      requests = latest
      @riders.to_h do |rider|
        home = Place.of(rider)
        [ rider.id, agreed(requests[rider.id], home) || { pickup: home, dropoff: home, different_stops: nil } ]
      end
    end

    private

    def latest
      BusRequest.where(school_rider_id: @riders.map(&:id), kind: %w[new adr], status: "Active").includes(:offer)
                .select { (d = date(it)).nil? || d <= @on }.group_by(&:school_rider_id)
                .transform_values { |list| list.max_by { [ date(it) || Date.new(0), it.submitted_at, it.id ] } }
    end

    def date(req) = req.kind == "adr" ? req.effective_on : req.start_on

    def agreed(req, home)
      rule = req&.offer&.different_stops or return
      places = SchoolFares.places_of(req).slice(:pickup, :dropoff)
      return unless places.values.any? { it.same?(home) }

      places.merge(different_stops: rule)
    end
  end
end
