# Where riders are picked up and dropped off on a day, the fare agreed for them and the CCA bus: what their fare is worked out from.
#   { rider id => { pickup:, dropoff:, different_stops:, agreed:, cca:, cca_from: } }
# A rider record keeps one address; a second place is known from the rider's latest confirmed request (a new service with
# another drop-off, or a move of one session only). It counts only when the parent's fare was agreed with it
# (bus_request_fare_offers.different_stops, the rule used then), so fares agreed before the rule existed stay as they were;
# and only while the record still has one of the two addresses (an address edited since wins).
# agreed (V9-E2): the fare of the latest confirmed offer (new service, change of address or service) when it is not what Bus
# Fares said then: billed until the next offer. An offer at the Bus Fares amount = the table again.
# cca: takes the CCA bus (billed when the school charges it per billing period): CCA days on the rider record, or a request that
# asked for it and is not on the record yet (BusRequests::Link and RiderSync put it there). cca_from: not before this date.
module SchoolFares
  class RiderPlaces < ApplicationService
    # amount a bill; month: agreed per month (else per term). It is only used while the school bills the same way. cca_amount: the part
    # that is the CCA bus, as the offer recorded it: 0 = the fee comes on top once the child takes it, nil = not known.
    Agreed = Data.define(:amount, :month, :cca_amount) do
      def initialize(amount:, month:, cca_amount: nil) = super
      def fits?(table) = table.nil? || month == (table.cycle == "month")
      def adds_cca? = !cca_amount.nil? && cca_amount.zero?
      # When only the CCA bus is added or dropped, the rest of what was agreed stays; nil when the offer did not record it.
      def without_cca = (with(amount: amount - cca_amount, cca_amount: 0.to_d) if cca_amount && amount > cca_amount)
    end

    def self.of(rider, on: Date.current) = call([ rider ], on:)[rider.id]

    def initialize(riders, on:)
      @riders = riders
      @on = on
    end

    def call
      requests = confirmed
      @riders.to_h do |rider|
        home = Place.of(rider)
        mine = requests[rider.id] || []
        places = agreed_places(mine.reverse.find { it.kind != "svc" }, home) || { pickup: home, dropoff: home, different_stops: nil }
        service = mine.reverse.find { it.kind != "adr" }
        [ rider.id, places.merge(agreed: agreed_fare(mine.reverse.find(&:offer)), cca: cca?(rider, service), cca_from: service&.cca_from) ]
      end
    end

    private

    # { rider id => [requests in force on the day, the latest last] }
    def confirmed
      BusRequest.where(school_rider_id: @riders.map(&:id), kind: %w[new adr svc], status: "Active").includes(:offer)
                .select { (d = date(it)).nil? || d <= @on }.group_by(&:school_rider_id)
                .transform_values { |list| list.sort_by { [ date(it) || Date.new(0), it.submitted_at, it.id ] } }
    end

    def date(req) = req.kind == "new" ? req.start_on : req.effective_on

    def agreed_places(req, home)
      rule = req&.offer&.different_stops or return
      places = SchoolFares.places_of(req).slice(:pickup, :dropoff)
      return unless places.values.any? { it.same?(home) }

      places.merge(different_stops: rule)
    end

    def agreed_fare(req)
      offer = req&.offer
      Agreed.new(amount: offer.amount, month: offer.unit.nil? || offer.unit == "month", cca_amount: offer.cca_amount) if offer && offer.amount != offer.base
    end

    def cca?(rider, req)
      record = rider.cca_days.any?
      return record if req.nil? || req.rider_patched_on
      return req.cca == !!req.old_cca ? record : req.cca if req.kind == "svc"

      req.renew ? (req.source == "app" ? req.cca : record) : record || req.cca
    end
  end
end
