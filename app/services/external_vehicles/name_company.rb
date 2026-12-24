# An unnamed bus's company turned out to be one already on file (or the bus was moved to another operator): everything
# not yet in a payment batch moves from the unnamed record to it and the record is discarded. Lines already batched stay
# on the old record. This is the one place that edits runs that have started: who is paid for them was not known.
module ExternalVehicles
  class NameCompany < ApplicationService
    def initialize(from:, into:)
      @from = from
      @into = into
    end

    def call
      return unless @from.name_unknown? && @from.id != @into.id

      Operator.transaction do
        @from.lock!
        move_school_payouts
        runs = move_runs
        assignments = TripAssignment.where(operator_id: @from.id)
        trips = assignments.pluck(:trip_id)
        assignments.find_each { |a| a.update!(operator: @into) }
        OperatorPayItem.where(operator_id: @from.id).where.not(id: batched_ids("item")).find_each { |i| i.update!(operator: @into) }
        SchoolPayoutAdjustment.where(paired_operator_id: @from.id).find_each { |a| a.update!(paired_operator: @into) }
        SchoolRoute.where(pay_to_operator_id: @from.id).find_each { |r| r.update!(pay_to_operator: @into) }
        @from.discard! unless @from.vehicles.kept.exists?
        # Future runs take the new company through Sync too, so their stored digests stay true (occurrences:verify).
        Occurrences::Sync.call(trips: (trips + runs.filter_map(&:first)).uniq, routes: runs.filter_map(&:last).uniq)
      end
    end

    private

    # The ids of the unnamed record's refs of one kind that are in a batch ("run:<id>:<date>", "item:<id>").
    def batched_ids(kind)
      @batched ||= OperatorPayBatchLine.joins(:operator_pay_batch_operator)
                                       .where(operator_pay_batch_operators: { operator_id: @from.id }).pluck(:ref)
      @batched.filter_map { |ref| ref.split(":")[1].to_i if ref.start_with?("#{kind}:") }
    end

    # [[trip_id, school_route_id]] of the runs moved.
    def move_runs
      scope = TripOccurrence.where(operator_id: @from.id).where.not(id: batched_ids("run"))
      sources = scope.distinct.pluck(:trip_id, :school_route_id)
      scope.update_all(operator_id: @into.id, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      sources
    end

    # One pay run per school, month and operator: the unnamed record's open one joins the company's open one.
    def move_school_payouts
      SchoolPayout.where(operator_id: @from.id).where.not(id: batched_ids("school_payout")).includes(:school, :adjustments, :payments).find_each do |payout|
        target = SchoolPayout.find_by(school_id: payout.school_id, month: payout.month, operator_id: @into.id)
        next payout.update!(operator: @into) unless target

        if payout.locked? || target.locked?
          raise Error, "#{payout.school.name}'s #{payout.month.strftime('%b %Y')} pay run is with Finance or approved. Recall or reopen it first"
        end

        payout.adjustments.each { |line| line.update!(school_payout: target) }
        payout.reload.destroy!
      end
    end
  end
end
