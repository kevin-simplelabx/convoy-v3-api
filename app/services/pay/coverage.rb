# HR > Rate Plans > Coverage: the period that pays each half hour (at its middle) of Mon..Sun and PH, the gaps where no
# period pays (jobs there are paid S$0) and the periods whose rates are still empty.
module Pay
  class Coverage < ApplicationService
    def initialize(plan:)
      @plan = plan
      @priority = plan.period_priority
    end

    def call
      rows = PeriodPriority::DAYS.map { |day| { day:, cells: Array.new(48) { |c| @priority.used_on(day, (c * 30) + 15)&.id } } }
      { rows:, periods: @plan.periods.map { |p| { id: p.id, name: p.name } }, gaps: RatePeriods::Summary.gaps(@priority), empty_rates: }
    end

    private

    # [{ period, vehicle_type }] where a picked type has no per-trip rate.
    def empty_rates
      types = @plan.vehicle_types.to_a
      @plan.periods.flat_map do |p|
        types.filter_map { |t| { period: p.name, vehicle_type: t.name } if p.rates.find { |r| r.vehicle_type_id == t.id }&.per_trip.nil? }
      end
    end
  end
end
