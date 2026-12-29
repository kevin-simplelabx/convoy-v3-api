# The final quote suggestion for a bus request (Convoy OS reqBase): the school's Bus Fares at the place(s) the child is
# picked up and dropped off (SchoolFares::Calculator), for the bill the start date falls in; else the estimate the parent
# saw (nil when there is none, so staff type the fare).
module BusRequests
  module Fare
    # The Bus Fares tables of a school, each read once, and which riders who move take the CCA bus: one per list of requests.
    class Book
      def initialize(school, reqs = [])
        @school = school
        @riders = reqs.select { %w[adr svc].include?(it.kind) }.filter_map(&:school_rider).uniq
        @tables = {}
        @calculators = {}
      end

      def table(year) = @tables.fetch(year&.id) { @tables[year&.id] = SchoolFares.table_for(@school, year) }
      def calculator(year) = (t = table(year)) && (@calculators[t.id] ||= SchoolFares::Calculator.new(t, @school))
      # A change of address keeps the CCA bus the rider has; the other requests say it themselves.
      def cca?(req)
        return req.cca if req.kind != "adr" || req.cca || req.school_rider.nil?

        places(req)[:cca]
      end

      # The fare agreed for a rider whose request only adds or drops the CCA bus: all but the CCA bus stays.
      def agreed(req)
        return unless req.kind == "svc" && req.school_rider && Sessions.wanted(req).empty?

        agreed = places(req)[:agreed]
        agreed if agreed&.fits?(table(req.academic_year))
      end

      def places(req)
        @places ||= {}
        @places.merge!(SchoolFares::RiderPlaces.call(@riders | [ req.school_rider ], on: Date.current)) unless @places.key?(req.school_rider_id)
        @places[req.school_rider_id]
      end

      def unit(year) = SchoolFares.unit(table(year), year)

      def school_pays?(year) = SchoolFares.school_pays?(@school, year, table: table(year))
    end

    module_function

    # { amount: (suggested), cca_amount: (the CCA bus in it, nil = not known), unit:, km:, tier:, text: } and quote:
    # (SchoolFares::Calculator::Quote) when Bus Fares gave a fare. The amount is that fare, or what was agreed with the parent when
    # only the CCA bus changes.
    # on: the start date when it is not the one on the request.
    def base(req, book: Book.new(req.school), on: nil)
      year = req.academic_year
      table = book.table(year)
      ask = { **SchoolFares.places_of(req), on: on || req.start_on || req.effective_on, year:, cca: book.cca?(req), cca_from: req.cca_from }
      q = table && book.calculator(year).quote(**ask)
      return estimate(req, table, year).merge(cca_amount: book.cca?(req) ? nil : 0.to_d) unless q

      agreed = book.agreed(req)
      kept = agreed&.without_cca && book.calculator(year).quote(**ask, agreed: agreed.without_cca)
      { amount: (kept || q).amount, cca_amount: q.cca.to_d, unit: q.unit, km: q.km, tier: q.tier_index + 1, quote: q, text: [ agreed_text(agreed, kept), text(req, table, q) ].compact.join(". ") }
    end

    def agreed_text(agreed, kept)
      return unless agreed
      return "Agreed fare now S$#{format('%.2f', agreed.amount)}: check if it has the CCA bus in it" unless kept

      "Agreed fare S$#{format('%.2f', kept.fare)}#{" + CCA bus S$#{format('%.2f', kept.cca)}, S$#{format('%.2f', kept.amount)} a #{kept.unit}" if kept.cca&.positive?}"
    end

    # The billing period the start date falls in (between two of them, the next), for the first invoice.
    def first_period(req, book: Book.new(req.school))
      table = book.table(req.academic_year)
      calc = table && book.calculator(req.academic_year)
      p = calc && calc.periods[calc.period_index(req.start_on)]
      return { label: p[:label], starts_on: p[:starts_on] } if p && table.academic_year_id == req.academic_year_id

      d = req.start_on || Date.current
      { label: "#{FareTables::MONTHS[d.month - 1]} #{d.year}", starts_on: d.beginning_of_month }
    end

    # What a request changes in money, for its row: current (what they pay now; a new child: what the app showed), new (the offer,
    # else what would be offered), the difference and the unit. Amounts are nil when not known.
    def change(req, book: Book.new(req.school))
      current = req.kind == "new" ? req.estimate : req.current_fare
      open = OPEN_FARE.include?(req.live_status)
      new = if req.kind == "stop" then nil
      elsif req.offer then req.offer.amount
      elsif open then base(req, book:)[:amount]
      else req.estimate
      end
      { current:, new:, difference: current && new && (new - current).round(2), unit: req.offer&.unit || book.unit(req.academic_year), accepted: req.accepted_offer&.accepted_amount }
    end

    def estimate(req, table, year)
      amount = req.estimate.to_d
      { amount: amount.positive? ? amount.round(2) : nil, unit: SchoolFares.unit(table, year), km: nil, tier: nil, quote: nil,
        text: "#{why_not(req, table)}, #{amount.positive? ? 'so this is the estimate the parent saw' : 'so enter the fare'}" }
    end

    def why_not(req, table)
      return "No saved Bus Fares table" if table.nil?
      return "The school pays by bus" if table.per_bus?
      return "The address is not on the map" unless SchoolFares.places_of(req).values_at(:pickup, :dropoff).all?(&:located?)

      table.zones? ? "The address is outside the fare zones" : "The school is not on the map"
    end

    def text(req, table, quote)
      year = req.academic_year
      other = table.academic_year_id == year&.id ? "" : " (AY #{year&.key} has no saved fares yet)"
      one_way = SchoolFares.places_of(req)[:sessions].size == 1
      where = [ ("#{quote.km} km from school" if quote.km), quote.label, ("one way" if one_way), quote.rule_text,
                ("S$#{format('%.2f', quote.fare)} + CCA bus S$#{format('%.2f', quote.cca)}" if quote.cca&.positive?) ].compact.join(", ")
      "Bus Fares AY #{table.academic_year.key}#{other}: #{where}, S$#{format('%.2f', quote.amount)} a #{quote.unit}"
    end
  end
end
