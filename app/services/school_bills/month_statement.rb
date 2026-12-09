# A family's statement for one month (E13c), from the Statement of Account worked out at the month's end: the balance
# before the month, the month's lines (bills, notes, payments, late fee to date) and the balance at its end. nil when the
# month had nothing and nothing is owed.
module SchoolBills
  class MonthStatement < ApplicationService
    def initialize(family, month)
      @family = family
      @month = month.beginning_of_month
    end

    def call
      full = Statement.call(@family.school, "family:#{@family.id}", today: @month.end_of_month)
      before = full[:lines].select { it[:date] < @month }
      lines = full[:lines].select { (@month..@month.end_of_month).cover?(it[:date]) }
      return if lines.empty? && full[:balance] <= 0.005

      { opening: before.last&.dig(:balance) || 0.to_d, closing: full[:balance],
        lines: lines.map { { date: it[:date], details: it[:details], amount: it[:charge] || -it[:credit] } } }
    rescue ApplicationService::Error
      nil
    end
  end
end
