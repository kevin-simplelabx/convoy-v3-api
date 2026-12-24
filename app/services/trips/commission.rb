# V7-G1: the commission we pay the transport-company client for one run of a trip that bills its End Customer (port of
# logic/parties.js commission(), used by finance.js opDue). It is the whole amount paid, GST included: nothing is added.
# - percent: of the run's price before GST (prices quoted incl. GST in Finance Settings lose their GST part first);
# - amount, trip priced per trip: the amount for each run (each bus of the trip, as the prototype counts per bus);
# - amount, trip priced per day / month: spread like the price, amount x run price / the agreed figure that run price
#   comes from (Pricing::TripPrice#agreed_amount); both are on the same GST basis, so a month's runs add up to the amount.
# Nothing when the trip does not bill its End Customer, has no commission, or the run has no price.
module Trips
  class Commission
    def initialize(trip, gst: Cancellations::Gst.current)
      @trip = trip
      @gst = gst
    end

    def amount(occ)
      t = @trip
      return 0.to_d unless t.bills_end_customer? && t.commission_kind && t.commission_value.to_d.positive? && occ.price.to_d.positive?

      value = t.commission_value.to_d
      return cents(@gst.before_gst(occ.price) * value / 100) if t.commission_percent?
      return cents(value) if t.charge_per_trip?

      unit = Pricing::TripPrice.new(t, nil).agreed_amount(slot: occ.slot_no, run: occ.trip_run)
      unit.positive? ? cents(occ.price.to_d * value / unit) : cents(value)
    end

    # "10% of S$181.82" or "agreed amount" (the Operator Payments line).
    def basis_text(occ)
      @trip.commission_percent? ? "#{@trip.commission_value.to_d.to_s('F').delete_suffix('.0')}% of #{MailFormat.sgd(@gst.before_gst(occ.price))}" : "agreed amount"
    end

    private

    def cents(v) = v.to_d.round(2)
  end
end
