# What a child pays for the School Bus, worked out in one place (V9-R5) for every reader: the Convoy App estimates, the
# quote and the change of a bus request, Family Bills, the School Dashboard and the Plan Estimate. SchoolFares::Calculator
# reads one Bus Fares table; SchoolFares::RiderPlaces says where a rider is picked up and dropped off. The fares of the
# table itself (every tier × kind × bill) stay in FareTables::Calc.
module SchoolFares
  # The same place = the same postal code, or this close.
  SAME_PLACE_M = 50

  # A pick-up or drop-off place: anything with a postal code and a point (a rider, a home, a typed address).
  Place = Data.define(:postal, :lat, :lng, :address) do
    def self.of(x, prefix: nil)
      return x if x.nil? || x.is_a?(Place)

      get = x.is_a?(Hash) ? ->(k) { x[k] } : ->(k) { x.respond_to?(:"#{prefix}#{k}") ? x.public_send(:"#{prefix}#{k}") : nil }
      new(postal: get.(:postal).to_s.gsub(/\D/, "").presence, lat: get.(:lat)&.to_f, lng: get.(:lng)&.to_f, address: get.(:address))
    end

    def located? = !lat.nil?
    def point = [ lat, lng ]

    def same?(other)
      return true if self == other || (postal && postal == other.postal)

      located? && other.located? && Geo.metres(point, other.point) <= SAME_PLACE_M
    end
  end

  module_function

  # The Bus Fares a year's fares come from: its own locked table, else the latest locked one before it, else the latest.
  def table_for(school, year)
    return unless year

    list = school.academic_years.includes(fare_table: %i[tiers academic_year], setup_locks: []).select { it.fare_table&.locked? }
    list.find { it.id == year.id }&.fare_table || list.select { it.starts_on <= year.starts_on }.max_by(&:starts_on)&.fare_table ||
      list.max_by(&:starts_on)&.fare_table
  end

  # The school pays for the bus (per student or per bus): the parent has no fare to accept and no first invoice.
  def school_pays?(school, year, table: table_for(school, year)) = !table.nil? && table.payer != "parents"

  # "month", or the year's own word for a term.
  def unit(table, year) = table.nil? || table.cycle == "month" ? "month" : (year&.period_label || "term").downcase

  # { pickup:, dropoff:, sessions: } of a bus request, for its fare: a different drop-off point (dropoff_*), or a change of
  # address that moves one session only (stay_* = the place of the other session, which the child keeps using).
  def places_of(req)
    main = Place.of(req)
    sessions = [ ("am" if req.am), ("pm" if req.pm) ].compact
    if req.stays?
      stay = Place.of(req, prefix: "stay_")
      return { pickup: req.am ? main : stay, dropoff: req.pm ? main : stay, sessions: %w[am pm] }
    end

    { pickup: main, dropoff: req.dropoff_postal ? Place.of(req, prefix: "dropoff_") : main, sessions: }
  end
end
