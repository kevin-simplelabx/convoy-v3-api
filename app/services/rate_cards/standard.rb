# The starting card of the Rate Cards page (New Rate Card, and the seed): Weekend and PH (first, so it is used where Night
# runs into it), Off Peak, Peak and Night for the company's vehicle types. Rates grow with the bus: +S$25 a trip and +S$15 an hour
# for every 10 seats of its body above 13, and a VIP layout costs 40% more than its body size (prototype rcStd).
# Distance bands, stop fees and disposal per km are filled in but switched off (they step by seats only, rcVtK).
module RateCards
  class Standard
    WEEKDAYS = %w[mon tue wed thu fri].freeze

    # Params for RateCards::Form / Save (the same shape the page sends). base = Off Peak trip rate.
    def self.params(name: "New Rate Card", description: "", base: 55, types: VehicleType.enabled_for(ActsAsTenant.current_tenant).order(:seats))
      new(types, base).params(name, description)
    end

    def initialize(types, base)
      @types = types.to_a
      @base = base
    end

    def params(name, description)
      {
        name:, description:, vehicle_type_ids: @types.map(&:id),
        wait_free_minutes: 10, wait_fee: 15, wait_block_minutes: 15, meet_and_greet: false, meet_and_greet_fee: 0,
        distance_pricing: false, stop_fees: false, disposal_mode: "hourly", disposal_free_km: 0,
        periods: [
          period("Weekend and PH", %w[sat sun ph], [ %w[00:00 23:59] ], 3, 15),
          period("Off Peak", WEEKDAYS, [ %w[07:00 19:00] ], 0, 0),
          period("Peak", WEEKDAYS, [ %w[05:00 07:00], %w[19:00 21:00] ], 1, 10),
          period("Night", WEEKDAYS + [ "sun" ], [ %w[21:00 05:00] ], 2, 20)
        ],
        checked_overlaps: [ { used_position: 0, other_position: 3 } ],
        distance_bands: [
          { up_to_km: 20, per_km: false, amounts: by_type { 0 } },
          { up_to_km: 40, per_km: false, amounts: by_type { |k| (25 + (k * 10)).round } },
          { up_to_km: nil, per_km: false, amounts: by_type { |k| (50 + (k * 15)).round } }
        ],
        stop_fee_amounts: by_type { |k| (10 + (k * 4)).round },
        disposal_km_amounts: by_type { |k| (1 + (k * 0.4)).round(2) }
      }
    end

    private

    def period(name, days, ranges, col, add)
      trip = @base + add
      { name:, days:, col:, ranges: ranges.map { |a, b| { starts_at: a, ends_at: b } },
        rates: @types.map { |t| { vehicle_type_id: t.id, trip_rate: rate(t, trip, 25), hourly_rate: rate(t, trip - 10, 15) } } }
    end

    def by_type = @types.map { |t| { vehicle_type_id: t.id, amount: yield(step(t)) } }
    def step(type) = [ (type.seats - 13) / 10.0, 0 ].max

    def rate(type, base, per_step)
      body_step = [ (type.body - 13) / 10.0, 0 ].max
      ((base + (body_step * per_step)) * (type.vip ? 1.4 : 1)).round
    end
  end
end
