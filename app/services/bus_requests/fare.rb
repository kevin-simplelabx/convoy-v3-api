# The final quote suggestion for a bus request (Convoy OS reqBase): the school's Bus Fares at the place(s) the child is
# picked up and dropped off (SchoolFares::Calculator), for the bill the start date falls in; else the estimate the parent
# saw (nil when there is none, so staff type the fare).
module BusRequests
  module Fare
    module_function

    # { amount:, unit:, km:, tier:, text: } and quote: (SchoolFares::Calculator::Quote) when Bus Fares gave the amount.
    def base(req)
      year = req.academic_year
      table = SchoolFares.table_for(req.school, year)
      q = table && SchoolFares::Calculator.new(table, req.school).quote(**SchoolFares.places_of(req), on: req.start_on || req.effective_on, year:)
      return estimate(req, table, year) unless q

      { amount: q.amount, unit: q.unit, km: q.km, tier: q.tier_index + 1, quote: q, text: text(req, table, q) }
    end

    # The billing period the start date falls in, for the first invoice.
    def first_period(req)
      table = SchoolFares.table_for(req.school, req.academic_year)
      list = table ? FareTables.periods(table.academic_year, table) : []
      p = list.find { req.start_on && it[:starts_on] && it[:starts_on] <= req.start_on && req.start_on <= it[:ends_on] } || list.first
      return { label: p[:label], starts_on: p[:starts_on] } if p && table.academic_year_id == req.academic_year_id

      d = req.start_on || Date.current
      { label: "#{FareTables::MONTHS[d.month - 1]} #{d.year}", starts_on: d.beginning_of_month }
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
      where = [ ("#{quote.km} km from school" if quote.km), quote.label, ("one way" if one_way), quote.rule_text ].compact.join(", ")
      "Bus Fares AY #{table.academic_year.key}#{other}: #{where}, S$#{format('%.2f', quote.amount)} a #{quote.unit}"
    end
  end
end
