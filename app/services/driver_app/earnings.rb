# Convoy Driver app › Account › My Earnings (V2 24/11/2026, B4–B6): an own driver's pay for a month, the same numbers as
# HR > Earnings (Pay::DriverMonth; a confirmed month from its snapshot). The company's Show Pay to Drivers picks the months:
# live = this month (in progress) and every earlier month, confirmed = confirmed months only, off = none (the caller
# answers 403). Months go back to the driver's first pay month with the company (R10): the first confirmed month or the
# month of the first run on an own bus, whichever is earlier. Operator drivers are paid by their own company:
# state not_own_driver. Nothing to show yet: state no_earnings.
module DriverApp
  class Earnings < ApplicationService
    class Hidden < StandardError; end

    Out = Struct.new(:state, :scope, :months, :month, :pay, :company, :vehicle, keyword_init: true) do
      def current? = month == Date.current.beginning_of_month
    end

    def initialize(member:, month: nil)
      @member = member
      @month = month
    end

    def call
      company = @member.company
      raise Hidden if company.pay_off?
      return Out.new(state: "not_own_driver", months: []) unless @member.is_a?(Driver)

      months = available_months(company.pay_visibility)
      return Out.new(state: "no_earnings", scope: company.pay_visibility, months:) if months.empty?

      month = pick(months, company.pay_visibility)
      pay = Pay::DriverMonth.call(driver: @member, month:)
      Out.new(state: "ok", scope: company.pay_visibility, months:, month:, pay:, company:,
              vehicle: @member.vehicle_on([ month.end_of_month, Date.current ].min))
    end

    private

    # [{ month, confirmed }] newest first.
    def available_months(scope)
      confirmed = @member.pay_months.pluck(:month).to_set
      list = if scope == "confirmed"
        confirmed.to_a
      else
        first = [ confirmed.min, first_run_month ].compact.min
        first ? (0..months_between(first, Date.current)).map { |i| first >> i } : []
      end
      list.sort.reverse.map { |m| { month: m, confirmed: confirmed.include?(m) } }
    end

    def months_between(from, to) = ((to.year * 12) + to.month) - ((from.year * 12) + from.month)

    def first_run_month
      TripOccurrence.visible.without_dry_runs.where(driver: @member, date: ..Date.current).left_joins(:vehicle).where(vehicles: { operator_id: nil })
                    .minimum(:date)&.beginning_of_month
    end

    def pick(months, scope)
      return months.first[:month] if @month.blank?
      raise Error.new("Pick a month like #{Date.current.strftime('%Y-%m')}", code: "invalid", field: :month) unless @month.to_s.match?(/\A\d{4}-\d{2}\z/)

      month = Date.strptime(@month.to_s, "%Y-%m")
      return month if months.any? { |m| m[:month] == month }
      raise Error.new("Your company shows your pay once a month is confirmed. Pick an earlier month", code: "not_confirmed", field: :month) if scope == "confirmed"

      raise Error.new("Pick a month from #{months.last[:month].strftime('%B %Y')} to #{months.first[:month].strftime('%B %Y')}", field_code: "out_of_range", field: :month)
    rescue Date::Error
      raise Error.new("Pick a month like #{Date.current.strftime('%Y-%m')}", code: "invalid", field: :month)
    end
  end
end
