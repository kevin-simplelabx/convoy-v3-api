# Unconfirmed trips on Plan's board (V5-C2, logic/mixins/plan-pen.js pnPenItems): the company's unconfirmed trips that run on the
# date's weekday (no days = every day) as board items, keyed "p|<id>". Added by Board / BestBus after a draft is placed, so drafts
# (moves, Live changed since, Compare, Apply) and versions never see them. No pins: no trip km, gaps with them are unknown; they
# count in clashes, the bus's revenue (the monthly price as typed), its runs (days a week x 4.33) and the shared-cost divisor.
#   FleetPlan::Unconfirmed.items(date) → [Live::Item]
module FleetPlan
  module Unconfirmed
    KEY = /\Ap\|(\d+)\z/

    # What the board reads from a generator row, for an unconfirmed trip.
    Row = Data.define(:start_time, :end_time, :pax) do
      def slot_no = nil
      def trip_run_id = nil
      def trip_label = nil
      def price = nil
      def operator_id = nil
    end

    module_function

    def key_for(id) = "p|#{id}"
    def id_from(key) = key.to_s[KEY, 1]&.to_i

    def items(date)
      FleetPlanUnconfirmedTrip.on_date(date).order(:start_time, :id).map do |p|
        runs = p.runs_month
        Live::Item.new(key: key_for(p.id), source: "unconfirmed", one_off: false, unconfirmed: p, vehicle_id: p.vehicle_id,
                       row: Row.new(start_time: p.start_time, end_time: p.card_end, pax: p.seats),
                       month: { revenue: p.monthly_price, runs:, run_days: runs, operator_pay: nil })
      end
    end
  end
end
