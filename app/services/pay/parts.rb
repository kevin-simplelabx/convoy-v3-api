# A driver's month in the parts the Driver app's My Earnings shows (stacked bar + lines): basic, trip pay, school route
# pay, hourly pay, incentives, guarantee top-up, bonuses. Built from the breakdown rows of a live month (Pay::Engine
# rows + bonuses paid now) or the lines of a confirmed one (same keys), so both read the same. Zero parts are left out.
module Pay
  module Parts
    GROUPS = { "base" => "basic", "trip_pay" => "trip_pay", "route_pay" => "route_pay", "hour_pay" => "hour_pay",
               "daily_volume" => "incentives", "weekly_target" => "incentives", "monthly_target" => "incentives",
               "after_guarantee" => "incentives", "top_up" => "top_up", "bonus" => "bonuses" }.freeze
    LABELS = { "trip_pay" => "Trip pay", "route_pay" => "School route pay", "hour_pay" => "Hourly pay", "incentives" => "Incentives",
               "top_up" => "Guarantee top-up", "bonuses" => "Bonuses" }.freeze

    module_function

    # lines: [{ key, label, amount, paid_units, unit_rate }]; trips: runs paid per trip (completed, not by the hour).
    def call(lines, trips:)
      lines.select { |l| GROUPS[l[:key].to_s] }.group_by { |l| GROUPS[l[:key].to_s] }.filter_map do |group, ls|
        amount = ls.sum(0.to_d) { |l| l[:amount].to_d }
        next unless amount.positive?

        part = { key: group, label: LABELS[group] || ls.first[:label].capitalize, amount: }
        part.merge!(trips:, trip_value: ls.sum(0.to_d) { |l| l[:paid_units].to_d }, rate: one_rate(ls)) if group == "trip_pay"
        part.merge!(hours: ls.sum(0.to_d) { |l| l[:paid_units].to_d }, rate: one_rate(ls)) if group == "hour_pay"
        part
      end
    end

    # The lines a confirmed month stores for an engine row (paid units, and the rate when a single rate paid them all).
    def units(row) = row[:units]&.sum(0.to_d) { |u| u[:units] }

    def rate(row)
      rates = row[:units]&.map { |u| u[:rate] }&.uniq
      rates.first if rates&.size == 1
    end

    def one_rate(lines)
      rates = lines.map { |l| l[:unit_rate] }.uniq
      rates.first if rates.size == 1
    end
  end
end
