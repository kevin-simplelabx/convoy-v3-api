# The notice for a Scheduler move (Occurrences::Move, inside its transaction, after the runs moved) or a Plan apply / approval
# (V4-F3, FleetPlan::Write: source "plan", the draft, a trip or a School Bus route). Returns the notice, or nil
# when the move carries none (rule none, opt without Notify Now, or the runs went back to the bus a pending notice started
# from). Pending notices about the same runs are closed first (not_sent, changed_again). `deliver_as` says what the caller does after the commit:
# "sent" (Send Now / Notify Now) or "auto" (under 1 hour); nil = keep it as it is (pending or not_sent).
#   choice    ask rule only: send (default, the dialog's Send Now) | pending | skip (Don't Send: kept as not_sent)
#   notify_now opt rule only
#   first_run Plan only, when no run is stored yet (past the 120-day horizon): { at:, date:, start_time: } of the first changed run
module BusChangeNotices
  class Create < ApplicationService
    CHOICES = %w[send pending skip].freeze

    attr_reader :deliver_as

    def initialize(members:, from_vehicle:, to_vehicle:, scope:, user:, trip: nil, school_route: nil, choice: nil, notify_now: false,
                   source: "scheduler", draft: nil, first_run: nil, now: Time.current)
      @trip = trip
      @route = school_route
      @source = source
      @draft = draft
      @first_run = first_run
      @members = members
      @from = from_vehicle
      @to = to_vehicle
      @scope = scope
      @user = user
      @choice = choice.presence || "send"
      @notify_now = ActiveModel::Type::Boolean.new.cast(notify_now) || false
      @now = now
    end

    def call
      raise Error, "Choose Send Now, Keep Pending or Don't Send" unless CHOICES.include?(@choice)

      earlier = close_pending
      return unless applies?
      # Moved back to the bus a pending notice started from (Undo, or a change of mind): nobody was told, nothing to tell.
      return if earlier.any? { it.from_vehicle_id == @to.id }

      first = first_run
      return if first.nil?

      status = status_for(BusChangeNotices.rule(BusChangeNotices.hours_until(first[:at], @now)))
      return if status.nil?

      @deliver_as = status if BusChangeNotice::SENT.include?(status)
      decided = status == "not_sent"
      target = @trip || @route
      BusChangeNotice.create!(
        source: @source, trip: @trip, school_route: @route, fleet_plan_draft: @draft, scope: @scope, occurrence_ids: @members.map(&:id),
        occurrence_date: @members.any? ? first[:date] : nil, first_run_at: first[:at], effective_from: first[:date], from_vehicle: @from, to_vehicle: @to,
        audience: BusChangeNotices.audience(trip: @trip, school_route: @route), title: target.title,
        message: BusChangeNotices.message(company: target.company, title: target.title, scope: @scope, date: first[:date], start_time: first[:start_time],
                                          from_plate: @from&.plate, to_plate: @to.plate, source: @source),
        status: decided ? "not_sent" : "pending", created_by: @user, decided_by: decided ? @user : nil, decided_at: decided ? @now : nil
      )
    end

    private

    def applies?
      return BusChangeNotices.applies?(@trip, @from&.id, @to&.id) if @trip

      @route.present? && @to.present? && @from&.id != @to.id
    end

    def first_run
      run = @members.min_by(&:starts_at)
      return { at: run.starts_at, date: run.date, start_time: run.start_time } if run

      @first_run
    end

    # Pending notices about these runs are out of date once they move again: closed (changed_again). Returns them.
    def close_pending
      ids = @members.map(&:id)
      return [] if ids.empty?

      BusChangeNotice.pending.where(@trip ? { trip_id: @trip.id } : { school_route_id: @route.id }).where(occurrence_date: @members.map(&:date).uniq).where("occurrence_ids && ARRAY[?]::bigint[]", ids).lock.to_a.each do |n|
        n.update!(status: "not_sent", closed_reason: "changed_again", decided_at: @now)
      end
    end

    def status_for(rule)
      case rule
      when "auto" then "auto"
      when "ask" then { "send" => "sent", "pending" => "pending", "skip" => "not_sent" }.fetch(@choice)
      when "opt" then @notify_now ? "sent" : nil
      end
    end
  end
end
