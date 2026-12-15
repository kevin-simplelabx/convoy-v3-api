# One-off (backlog 2026-12-15, V4-B4; rake occurrences:fix_hourly_budget): a Disposal's per-hour Operator Budget was
# copied onto its runs as the whole run's cost (4 h at S$60/h paid S$60). Sync now gives future runs rate x hours; this
# also sets runs that have started and are not in an Operator Payments batch yet. Runs keep their cost when it was set by
# hand (Move with a cost), comes from an agreed pay, or is already in a batch. Returns { synced:, fixed:, check: } where
# `check` lists assignments saved by a drop From This Date On with the hourly budget as per-run pay (no way to tell them
# from a per-run pay typed by hand, so they are only listed).
module Occurrences
  class FixHourlyBudget < ApplicationService
    def initialize(now: Time.current)
      @now = now
    end

    def call
      trips = Trip.with_discarded.where(kind: "disposal", operator_cost_basis: "hour").where.not(operator_cost: nil).to_a
      return { synced: 0, fixed: 0, check: [] } if trips.empty?

      synced = Sync.call(trips: trips.map(&:id)).size
      { synced:, fixed: fix_started(trips.index_by(&:id)), check: assignments_to_check(trips) }
    end

    private

    def fix_started(trips)
      taken = OperatorPayBatchLine.where("ref LIKE 'run:%'").pluck(:ref).to_set
      runs = TripOccurrence.where(trip_id: trips.keys).where.not(operator_id: nil).where(starts_at: ..@now)
                           .includes(:trip_assignment)
      runs.count do |occ|
        trip = trips[occ.trip_id]
        next false if taken.include?("run:#{occ.id}:#{occ.date}") || occ.overridden?(:operator_cost) || occ.trip_assignment&.pay_amount
        next false unless occ.operator_cost == trip.operator_cost

        occ.update!(operator_cost: trip.run_operator_cost(occ.end_time - occ.start_time))
      end
    end

    def assignments_to_check(trips)
      TripAssignment.where(trip_id: trips.map(&:id), pay_basis: "run").where.not(pay_amount: nil).includes(:trip)
                    .select { |a| a.pay_amount == a.trip.operator_cost }
                    .map { |a| "#{a.trip.title} (trip #{a.trip_id}) from #{a.effective_from}: pay #{a.pay_amount} per run" }
    end
  end
end
