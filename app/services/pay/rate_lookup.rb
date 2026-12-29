# Which period of a rate plan pays a moment (PeriodPriority), and its rate for a vehicle type.
module Pay
  class RateLookup
    # holidays: a Set of public holiday dates.
    def initialize(plan, holidays: Set.new)
      # The order reads the times of every period, whoever loaded the plan.
      ActiveRecord::Associations::Preloader.new(records: [ plan ], associations: { periods: :ranges }).call
      @priority = plan.period_priority
      @holidays = holidays
    end

    def period(date, minutes) = @priority.used(date, minutes) { @holidays.include?(it) }

    # { period:, per_trip:, per_hour: } for a vehicle type at a moment; missing rates are 0.
    def rate(date, minutes, vehicle_type_id)
      p = period(date, minutes)
      r = p&.rates&.find { |x| x.vehicle_type_id == vehicle_type_id }
      { period: p, per_trip: r&.per_trip.to_d, per_hour: r&.per_hour.to_d }
    end
  end
end
