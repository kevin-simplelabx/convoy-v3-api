# The fares of children in one school's Bus Fares table (one instance per table: the tiers and their fares are read once).
# - One place: the tier of the straight-line distance from the school (Geo.fare_km), or the zone of the postal sector or
#   drawn area; the 2-way, 1-way, AM or PM fare by the sessions ridden and the table's Trip Fares.
# - A 2-way rider picked up at one place and dropped off at another (V9-E4), by the table's `different_stops`: the higher
#   2-way fare (default), half of each 2-way fare added up (each half to the cent), or two 1-way fares added up; the higher
#   2-way fare when a fare it needs is missing. AM and PM priced separately: the AM fare of the pick-up place plus the PM
#   fare of the drop-off place. 1-way only tables: the higher of the two.
# - The CCA bus, when the school charges it per billing period (one annual fee, or one per tier): shared over the bills equally or by
#   their CCA days, with the school's own price for a rider who only takes the morning or the afternoon bus. Charged per ride it is
#   not a fare: rides are booked and paid one by one (CcaRides).
module SchoolFares
  class Calculator
    # tier_index: the tier Extra Charges follow (of two places: the one with the higher fare); indexes: a tier per place.
    # std / small / sizes[]: { annual:, periods: [per bill] }, and when two fares are added up { parts: [[per bill], [per bill]],
    # how: half_each | two_one_way | am_pm }.
    # rule: the table's rule when there are two places, else nil. cca: the CCA bus on each bill, on top of the fare (nil = none).
    Fare = Data.define(:tier_index, :indexes, :label, :std, :small, :sizes, :rule, :cca) do
      def initialize(cca: nil, **) = super
    end

    HOW = { "half_each" => "Half of each fare", "two_one_way" => "Two 1-way trips", "am_pm" => "Morning and afternoon fares" }.freeze

    # A fare for one bill: amount = fare + cca (nil without the CCA bus; 0 when it starts after this bill). places: what each place
    # costs; parts: the two amounts of the fare added up (nil when the higher fare applies).
    Quote = Data.define(:amount, :fare, :cca, :unit, :km, :tier_index, :label, :parts, :how, :rule, :places) do
      # How two places are charged, in the Convoy App's words; nil with one place.
      def rule_text
        return unless rule
        return "Different morning and afternoon stops: the higher fare applies" unless parts

        "#{HOW[how]}: #{parts.map { "S$#{format('%.2f', it)}" }.join(' + ')}"
      end
    end

    attr_reader :table, :school

    def initialize(table, school, periods: nil)
      @table = table
      @school = school
      @periods = periods
    end

    def periods = @periods ||= FareTables.periods(table.academic_year, table)
    def rows = @rows ||= FareTables::Calc.call(table, periods)
    def tiers = @tiers ||= table.tiers.includes(:areas).to_a

    # The bill a date falls in; between two bills (June holidays) the next one; the first without a date or after the last bill.
    def period_index(on) = (on && periods.index { it[:ends_on] && on <= it[:ends_on] }) || 0

    # The tier of a place. Without a match (a home not on the map, outside every zone): the last tier, as bills charge it;
    # strict (a quote) → nil, so a person enters the fare.
    def tier_index(place, strict: false)
      last = strict ? nil : tiers.size - 1
      return zone_index(place) || last if table.zones?
      return last unless place.lat && school.lat

      d = km(place)
      tiers.index { it.max_km && d <= it.max_km.to_f } || (tiers.size - 1)
    end

    def km(place) = (Geo.fare_km([ school.lat, school.lng ], [ place.lat, place.lng ]) if place.lat && school.lat)

    # A child's fare on every bill for each bus column, or nil when the table has none for them (the school pays per bus).
    # different_stops: the rule agreed with the parent, else the table's. agreed: the fare agreed instead of the table's
    # (RiderPlaces::Agreed): that amount on every bill the table charges, whatever the bus size; the CCA fee comes on top
    # only when the offer says it was not part of the amount.
    # cca: takes the CCA bus, from cca_from on.
    def fare(pickup:, dropoff:, sessions:, different_stops: nil, agreed: nil, cca: false, cca_from: nil, strict: false)
      child = table_fare(pickup:, dropoff:, sessions:, different_stops:, strict:) or return
      agreed = nil unless agreed&.fits?(table)
      child = child.with(cca: cca_fee(child.tier_index, sessions, from: cca_from)) if cca && (agreed.nil? || agreed.adds_cca?)
      return child unless agreed

      periods = child.std[:periods].map { it.to_d.zero? ? it : agreed.amount }
      child.with(std: { annual: periods.sum(0.to_d), periods: }, small: nil, sizes: [])
    end

    # The CCA bus on every bill for a rider of a tier; nil when it is not charged per billing period.
    def cca_fee(tier_index, sessions, from: nil)
      return unless table.cca_on && table.cca_per == "period"

      annual = cca_annual(tier_index, sessions)
      days = periods.map { it[:cca_days].to_i }
      fees = FareTables::Calc.new(table, periods).fdist(annual, table.cca_split == "days" && days.sum.positive? ? days : days.map { 1 })
      fees.zip(periods).map { |fee, p| from && p[:ends_on] && p[:ends_on] < from ? 0.to_d : fee } if annual.positive?
    end

    # The fare of the bill the start falls in, for the App estimate and a request's quote; nil when a person has to enter it.
    def quote(pickup:, dropoff:, sessions:, on:, year: table.academic_year, cca: false, cca_from: nil, agreed: nil)
      f = fare(pickup:, dropoff:, sessions:, cca:, cca_from:, agreed:, strict: true) or return
      k = period_index(on)
      parts = f.std[:parts]&.map { it[k] }
      used = f.rule ? [ [ "am", pickup ], [ "pm", dropoff ] ] : [ [ sessions.first, sessions.include?("am") ? pickup : dropoff ] ]
      base = f.std[:periods][k]
      Quote.new(amount: base + (f.cca ? f.cca[k] : 0), fare: base, cca: f.cca && f.cca[k], unit: SchoolFares.unit(table, year), km: km(used.first.last), tier_index: f.tier_index, label: f.label, parts:,
                how: f.std[:how], rule: f.rule,
                places: used.zip(f.indexes).map { |(session, place), i| place_json(session, place, i, k) })
    end

    private

    # The annual fee, by the school's rule for a rider with one regular session: an extra %, an extra amount, or a fee of its own.
    def cca_annual(tier_index, sessions)
      annual = (table.cca_price == "tier" ? tiers[tier_index].cca_fare : table.cca_fixed).to_d
      only = sessions.first if sessions.size == 1
      return annual unless only && table[:"cca_#{only}_on"]

      extra = table[:"cca_#{only}_amount"].to_d
      case table[:"cca_#{only}_type"]
      when "fixed" then extra
      when "flat" then annual + extra
      else annual * (1 + (extra / 100))
      end
    end

    def table_fare(pickup:, dropoff:, sessions:, different_stops:, strict:)
      return if table.per_bus? || tiers.empty? || sessions.empty?

      two = sessions.include?("am") && sessions.include?("pm")
      return split(pickup, dropoff, different_stops || table.different_stops, strict) if two && !pickup.same?(dropoff)

      i = tier_index(sessions.include?("am") ? pickup : dropoff, strict:) or return
      row = rows[i]
      std = pick(row[:std], sessions) or return
      Fare.new(tier_index: i, indexes: [ i ], label: row[:label], std:, small: pick(row[:small], sessions),
               sizes: row[:sizes].map { pick(it[:fares], sessions) }, rule: nil)
    end

    def place_json(session, place, index, k)
      std = rows[index][:std]
      { session: session.upcase, address: place.address, postal: place.postal, km: km(place), tier: index + 1, label: rows[index][:label],
        fares: std.transform_values { it[:periods][k] } }
    end

    def zone_index(place)
      sector = place.postal.to_s[0, 2]
      tiers.index { |t| t.sectors.include?(sector) || (place.lat && in_area?([ place.lat.to_f, place.lng.to_f ], t.areas)) }
    end

    # Inside a drawn outline of the zone and in none of its cut-outs.
    def in_area?(point, areas)
      add, sub = areas.partition { !it.exclude }
      add.any? { Geo.inside?(point, it.latlngs) } && sub.none? { Geo.inside?(point, it.latlngs) }
    end

    # The fare of a column (std, small, a size) for the sessions ridden from one place.
    def pick(column, sessions)
      return unless column

      two = sessions.include?("am") && sessions.include?("pm")
      case table.trip
      when "one" then column[:one]
      when "ampm" then two ? column[:two] : column[sessions.include?("am") ? :am : :pm]
      else two ? column[:two] : (column[:one] || column[:two])
      end
    end

    def split(pickup, dropoff, rule, strict)
      a, b = [ pickup, dropoff ].map { tier_index(it, strict:) }
      return unless a && b

      ra, rb = rows.values_at(a, b)
      std = combine(ra[:std], rb[:std], rule)
      main = %i[two one].find { ra[:std][it] }
      Fare.new(tier_index: ra[:std][main][:annual] >= rb[:std][main][:annual] ? a : b, indexes: [ a, b ],
               label: a == b ? ra[:label] : "#{ra[:label]} and #{rb[:label]}", std:, small: combine(ra[:small], rb[:small], rule),
               sizes: ra[:sizes].zip(rb[:sizes]).map { |x, y| combine(x[:fares], y[:fares], rule) }, rule:)
    end

    # The fare of a column for a child picked up at the place of fares a and dropped off at the place of fares b.
    def combine(a, b, rule)
      return unless a && b
      return add(a[:am], b[:pm], "am_pm") if table.trip == "ampm"
      return higher(a[:one], b[:one]) if table.trip == "one"
      return add(a[:one], b[:one], rule) if rule == "two_one_way" && [ a, b ].all? { it.dig(:one, :annual).to_d.positive? }
      return add(half(a[:two]), half(b[:two]), rule) if rule == "half_each" && [ a, b ].all? { it[:two][:annual].positive? }

      higher(a[:two], b[:two])
    end

    def higher(a, b) = a[:annual] >= b[:annual] ? a : b
    def half(f) = { periods: f[:periods].map { (it / 2).round(2) } }

    def add(a, b, how)
      periods = a[:periods].zip(b[:periods]).map(&:sum)
      { annual: periods.sum(0.to_d), periods:, parts: [ a[:periods], b[:periods] ], how: }
    end
  end
end
