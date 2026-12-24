# The notice for a Scheduler move (Occurrences::Move, inside its transaction, after the runs moved) or a Plan apply / approval
# (V4-F3, FleetPlan::Write: source "plan", the draft, a trip or a School Bus route). Returns the notice, or nil when the move
# carries none (window none, opt without Notify Now, or the runs went back to the bus a pending notice started from).
# Pending notices about the same runs are closed first (not_sent: changed_again, or moved_back), and the new one keeps their
# first bus as "was". `deliver?` says whether the caller sends it after the commit.
#   choice      send_now | send_later | keep_pending | dont_send; blank = `default`, else Send Later (Keep Pending when no
#               full hour is left), and Send Now under 1 hour
#   send_at     Send Later's hour (Time or ISO 8601); blank = the next one
#   soon        Plan only: the choice for notices under 1 hour (send_now | dont_send)
#   strict      a single move: a choice or hour the window does not offer is refused. A Plan apply covers many trips, so there
#               it falls back (under 1 hour: sent; an hour too late for this trip: its next hour, else Keep Pending)
#   notify_now  opt window only
#   first_run   Plan only, when no run is stored yet (past the 120-day horizon): { at:, date:, start_time: } of the first changed run
module BusChangeNotices
  class Create < ApplicationService
    def initialize(members:, from_vehicle:, to_vehicle:, scope:, user:, trip: nil, school_route: nil, choice: nil, send_at: nil, soon: nil,
                   default: nil, strict: false, notify_now: false, source: "scheduler", draft: nil, first_run: nil, now: Time.current)
      @trip = trip
      @route = school_route
      @source = source
      @draft = draft
      @first_run = first_run
      # A cancelled run is moved silently (V8-A3): it gets no notice, now or when restored.
      @all_cancelled = members.any? && members.all?(&:cancelled?)
      @members = members.reject(&:cancelled?)
      @from = from_vehicle
      @to = to_vehicle
      @scope = scope
      @user = user
      @choice = choice.presence
      @send_at = BusChangeNotices.parse_send_at(send_at)
      @soon = soon.presence
      @default = default
      @strict = strict
      @deliver = false
      @notify_now = ActiveModel::Type::Boolean.new.cast(notify_now) || false
      @now = now
    end

    def deliver? = @deliver

    def call
      raise Error.new(CHOICES_TEXT, field: :notice_choice) if @choice && !CHOICES.include?(@choice)
      return if @all_cancelled

      from = close_pending
      return if from == :moved_back
      return unless applies?
      # The office correcting which bus ran a run that is over: nobody to tell.
      return if @members.any? && @members.all? { it.ends_at <= @now }

      first = first_run
      return if first.nil?

      outcome = outcome_for(BusChangeNotices.rule(BusChangeNotices.hours_until(first[:at], @now)), first[:at])
      return if outcome.nil?

      @deliver = outcome == :send
      decided = outcome == :dont_send
      target = @trip || @route
      BusChangeNotice.create!(
        source: @source, trip: @trip, school_route: @route, fleet_plan_draft: @draft, scope: @scope, occurrence_ids: @members.map(&:id),
        occurrence_date: @members.any? ? first[:date] : nil, first_run_at: first[:at], effective_from: first[:date], from_vehicle: from, to_vehicle: @to,
        audience: BusChangeNotices.audience(trip: @trip, school_route: @route), title: target.title,
        message: BusChangeNotices.message(company: target.company, title: target.title, scope: @scope, date: first[:date], start_time: first[:start_time],
                                          from_plate: from&.plate, to_plate: @to.plate, source: @source),
        send_at: (@hour if outcome == :later), status: decided ? "not_sent" : "pending", created_by: @user,
        decided_by: decided ? @user : nil, decided_at: decided ? @now : nil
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

    # Pending notices about these runs are out of date once they move again. Returns the bus the message should say the runs
    # came from (the first one, while nobody was told), or :moved_back when they are on it again (Undo, a change of mind).
    def close_pending
      ids = @members.map(&:id)
      return @from if ids.empty?

      earlier = BusChangeNotice.pending.where(@trip ? { trip_id: @trip.id } : { school_route_id: @route.id })
                               .where(occurrence_date: @members.map(&:date).uniq).where("occurrence_ids && ARRAY[?]::bigint[]", ids).order(:id).lock.to_a
      return @from if earlier.empty?

      back = earlier.first.from_vehicle_id == @to&.id
      earlier.each { it.update!(status: "not_sent", closed_reason: back ? "moved_back" : "changed_again", send_at: nil, decided_at: @now) }
      back ? :moved_back : earlier.first.from_vehicle
    end

    # :send (after the commit) | :later (at @hour) | :keep | :dont_send, or nil for no notice.
    def outcome_for(window, first_at)
      case window
      when "soon" then soon_outcome
      when "ask" then ask_outcome(first_at)
      when "opt" then :send if @notify_now
      end
    end

    def soon_outcome
      choice = @soon || @choice || "send_now"
      raise Error.new("This trip starts in under 1 hour: choose Send Now or Don't Send", field: :notice_choice) if @strict && !SOON_CHOICES.include?(choice)

      choice == "dont_send" ? :dont_send : :send
    end

    def ask_outcome(first_at)
      choice = @choice || @default || (BusChangeNotices.send_later(@now, first_at) ? "send_later" : "keep_pending")
      case choice
      when "send_now" then :send
      when "dont_send" then :dont_send
      when "keep_pending" then :keep
      else
        @hour = hour_for(first_at)
        @hour ? :later : :keep
      end
    end

    def hour_for(first_at)
      fallback = BusChangeNotices.send_later(@now, first_at)
      if @strict
        raise Error.new("No full hour is left before this trip: choose Send Now, Keep Pending or Don't Send", field: :notice_choice) unless fallback

        BusChangeNotices.check_send_at!(@send_at, now: @now, first: first_at) if @send_at
        @send_at || fallback
      else
        @send_at && !BusChangeNotices.send_at_error(@send_at, now: @now, first: first_at) ? @send_at : fallback
      end
    end
  end
end
