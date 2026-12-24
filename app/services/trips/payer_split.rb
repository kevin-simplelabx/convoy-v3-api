# V7-G2 Who Do You Bill?: a run's price shared over the trip's billed parties (port of logic/parties.js split()).
# - One payer: the whole price.
# - 2+ payers (a School Run): each pays share_value / sum of share_values of the run's price, rounded to the cent; the last
#   payer takes what is left, so the parts always add up to the price.
# - A school closed that day by its own calendar (school_closed?) pays nothing when the trip is priced per trip / day, or
#   per month with its Charge for No School Days off; the others still pay only their own share (nobody picks up the
#   closed school's part). The main contractor is never closed. The closed check uses the school's own calendar with 2+
#   schools, else the trip's.
module Trips
  class PayerSplit
    Part = Data.define(:party, :amount, :closed)

    # context: a Calendars::Context covering the dates asked (only needed with 2+ payers).
    def initialize(trip, context)
      @trip = trip
      @ctx = context
      @payers = trip.billed_parties.sort_by(&:position)
    end

    attr_reader :payers

    def split? = @payers.size > 1

    # [Part] for a run's price on a date, in the payers' order.
    def call(price, date)
      price = price.to_d.round(2)
      return @payers.map { Part.new(it, price, false) } unless split?

      total = @payers.sum { it.share_value.to_d }
      left = price
      @payers.each_with_index.map do |p, i|
        amount = i == @payers.size - 1 ? left : (price * share(p, total)).round(2)
        left -= amount
        closed?(p, date) ? Part.new(p, 0.to_d, true) : Part.new(p, amount, false)
      end
    end

    private

    def share(party, total) = total.positive? ? party.share_value.to_d / total : 1.to_d / @payers.size

    def closed?(party, date)
      return false unless party.school?
      return false if @trip.charge_per_month? && party.charge_no_school_days?

      @ctx.school_closed?(@trip, several_schools? ? party.calendar_id : @trip.calendar_id, date)
    end

    def several_schools? = @several ||= @trip.school_parties.size > 1
  end
end
