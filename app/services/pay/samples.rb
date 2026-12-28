# HR sample pay for a new company (Get Started > Use the Samples): the rate plan "Standard" and the pay scheme "Basic + Trips",
# saved as the company's own (unlocked, ready to change). Same figures as the prototype's samples and the SimpleDrive seed.
# A name the company already has is left alone, so calling it again adds nothing.
# The HR pages (Rate Plans / Pay Schemes empty states) use .add_rate_plan / .add_scheme instead: each click adds one more part,
# named "Standard (Sample N)" when the name is taken.
module Pay
  class Samples < ApplicationService
    PLAN = "Standard".freeze
    SCHEME = "Basic + Trips".freeze
    WEEKDAYS = %w[mon tue wed thu fri].freeze
    # In order of priority: name, days, time ranges, colour, extra on top of the base rate
    PERIODS = [
      [ "Weekend and PH", %w[sat sun ph], [ %w[00:00 23:59] ], 3, 4 ],
      [ "Off Peak", WEEKDAYS, [ %w[07:00 19:00] ], 0, 0 ],
      [ "Peak", WEEKDAYS, [ %w[05:00 07:00], %w[19:00 21:00] ], 1, 2 ],
      [ "Night", WEEKDAYS + [ "sun" ], [ %w[21:00 05:00] ], 2, 3 ]
    ].freeze
    # Weekend and PH is used where Night runs into it.
    CHECKED = [ { used_position: 0, other_position: 3 } ].freeze

    def initialize(company:, user:)
      @company = company
      @user = user
    end

    # { rate_plan: PayRatePlan, scheme: PayScheme, created: %w[rate_plan scheme] (what was added now) }
    def call
      ActsAsTenant.with_tenant(@company) do
        PayScheme.transaction do
          created = []
          plan = find(PayRatePlan, PLAN)
          created << "rate_plan" unless plan
          plan ||= create_plan
          scheme = find(PayScheme, SCHEME)
          created << "scheme" unless scheme
          scheme ||= create_scheme(plan)
          { rate_plan: plan, scheme:, created: }
        end
      end
    end

    # HR > Rate Plans > Use the Sample: adds the sample plan (a new one each time).
    def self.add_rate_plan(company:, user:) = new(company:, user:).add_rate_plan

    # HR > Pay Schemes > Use the Sample: adds the sample scheme on the first rate plan (the sample plan is added first when
    # there is none). It becomes the default only when the company has no default.
    def self.add_scheme(company:, user:) = new(company:, user:).add_scheme

    def add_rate_plan
      with_tenant do
        create_plan(unused_name(PayRatePlan, PLAN), "Added the sample rate plan")
      end
    end

    def add_scheme
      with_tenant do
        plan = PayRatePlan.kept.order(:id).first || create_plan(unused_name(PayRatePlan, PLAN), "Added the sample rate plan")
        create_scheme(plan, unused_name(PayScheme, SCHEME), "Added the sample pay scheme")
      end
    end

    # Rate by seats (per trip, per hour), as in the SimpleDrive seed.
    def self.base_rate(seats)
      case seats
      when ..6 then [ 12, 8 ]
      when ..13 then [ 14, 10 ]
      when ..23 then [ 16, 12 ]
      when ..29 then [ 18, 14 ]
      else [ 22, 16 ]
      end
    end

    private

    def with_tenant(&) = ActsAsTenant.with_tenant(@company) { PayScheme.transaction(&) }

    # "Standard" when free, else "Standard (Sample N)" with N = parts the company has + 1 (next number up while taken).
    def unused_name(model, base)
      return base unless find(model, base)

      n = model.kept.count + 1
      n += 1 while find(model, "#{base} (Sample #{n})")
      "#{base} (Sample #{n})"
    end

    def find(model, name) = model.kept.find_by("LOWER(name) = ?", name.downcase)

    def types = @types ||= VehicleType.enabled_for(@company).to_a

    def create_plan(name = PLAN, note = "Added from the Get Started checklist")
      raise Error.new("Add a vehicle type first. The sample rate plan needs at least one vehicle type to apply to", code: "no_vehicle_type") if types.empty?

      params = { name:, description: "Weekday, peak, night and weekend rates", vehicle_type_ids: types.map(&:id),
                 checked_overlaps: CHECKED,
                 periods: PERIODS.map do |name, days, ranges, col, add|
                   { name:, days:, col:, ranges: ranges.map { |from, to| { start_time: from, end_time: to } },
                     rates: types.map { |t| rate_for(t, add) } }
                 end }
      PayRatePlans::Save.call(plan: PayRatePlan.new, params:, user: @user).tap { |p| p.log_audit!(note) }
    end

    def rate_for(type, add)
      trip, hour = self.class.base_rate(type.seats)
      { vehicle_type_id: type.id, per_trip: trip + add, per_hour: hour + add }
    end

    def create_scheme(plan, name = SCHEME, note = "Added from the Get Started checklist")
      params = { name:, description: "Basic pay with 1 trip a day included, topped up to S$2,200", scheme_type: "basic_plus_trips",
                 pay_rate_plan_id: plan.id, basic_salary: 500, basic_covers_daily_trips: true, basic_covered_daily_trips: 1,
                 has_guarantee: true, guaranteed_amount: 2200, on_top_ph: true, has_post_guarantee_boost: true,
                 post_guarantee_boost_type: "percentage", post_guarantee_boost_value: 20, has_rejection_penalty: true,
                 rejection_allowed_jobs: 1, has_daily_volume_incentive: true, has_weekly_target_incentive: true,
                 has_monthly_target_incentive: true,
                 route_bands: [ { up_to_minutes: 40, monthly_amount: 200 }, { up_to_minutes: 70, monthly_amount: 300 }, { up_to_minutes: nil, monthly_amount: 350 } ],
                 volume_tiers: [ { from_trip: 7, to_trip: 10, boost_type: "flat", boost_value: 2 }, { from_trip: 11, to_trip: nil, boost_type: "flat", boost_value: 3 } ],
                 weekly_tiers: [ { target_trips: 20, pay_as: "lump_sum", amount: 50 } ],
                 monthly_tiers: [ { target_trips: 100, pay_as: "lump_sum", amount: 200 } ] }
      PaySchemes::Save.call(scheme: PayScheme.new, params:, user: @user).tap { |s| s.log_audit!(note) }
    end
  end
end
