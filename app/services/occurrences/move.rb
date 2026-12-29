# A run dropped on another bus (or on Unassigned) in the Scheduler. Its Runs That Move Together go with it.
# A run whose start has passed can still be corrected (every scope), until its driver presses Start in the app, and not once
# its driver pay is confirmed or it is in an operator payment batch.
# - scope "one": this date only (the run's vehicle is overridden; Sync keeps it).
# - scope "later": From This Date On, written as an assignment (shown on the Assign page).
# - a trip that does not repeat, or a drop on the first date of a series, changes the trip's own vehicle (with a later
#   revision, V9-R2, an assignment from that date, which covers them all).
# A non-own bus may carry the cost agreed with its operator: per run, day, month, or per hour (Disposal).
# A recurring trip's runs put on another bus carry a Bus Change Notice (V4-E1, BusChangeNotices): `notice` send_now | send_later (`send_at`) |
# keep_pending | dont_send (see BusChangeNotices::Create) and `notify_now` (over 7 days); `notice` (reader) is the row written,
# if any. Send Now / Notify Now are sent after the commit.
module Occurrences
  class Move < ApplicationService
    SCOPES = %w[one later].freeze

    attr_reader :notice

    def initialize(occurrence:, vehicle:, scope:, user:, cost: nil, cost_basis: nil, lock_version: nil, notice: nil, send_at: nil, notify_now: false)
      @occ = occurrence
      @vehicle = vehicle
      @scope = scope.to_s
      @user = user
      @cost = cost.presence&.to_d
      @basis = cost_basis.presence || "run"
      @notice_choice = notice
      @send_at = send_at
      @notify_now = notify_now
      @occ.lock_version = lock_version.to_i if lock_version.present?
    end

    def call
      raise Error.new("Pick Just This Date or From This Date On", field: :scope) unless SCOPES.include?(@scope)
      raise Error.new("#{@vehicle.plate} is no longer in use. Pick another bus", field: :vehicle_id) if @vehicle&.discarded?
      raise Error, "This run does not run on #{Company.date_text(@occ.date)} (#{@occ.skip_reason}). Pick a day it runs" if @occ.skipped?

      trip = @occ.trip
      from_vehicle = @occ.vehicle
      creator = nil
      moved = TripOccurrence.transaction do
        @occ.touch # checks lock_version
        members = Members.on_date(@occ)
        raise Error.new("The driver has already started this run, so its bus cannot be changed", code: "run_started") if members.any? { it.started_at && !it.cancelled? }

        if @scope == "one" && trip.recurring? then members.each { |m| override(m, members.size) }.then { resync(trip) }
        else
          if !trip.recurring? || (@occ.date <= trip.starts_on && trip.trip_revisions.one?) then change_trip(trip, members)
          else assign_from_here(trip, members)
          end
          apply_to_started(members)
        end
        bell.flush
        members.map(&:reload).tap do |runs|
          creator = BusChangeNotices::Create.new(trip:, members: runs, from_vehicle:, to_vehicle: @vehicle, scope: @scope, user: @user,
                                                 choice: @notice_choice, send_at: @send_at,
                                                 strict: true, notify_now: @notify_now)
          @notice = creator.call
        end
      end
      @notice = BusChangeNotices::Deliver.call(ids: [ @notice.id ], as: "sent", user: @user).first || @notice.reload if @notice && creator.deliver?
      moved
    end

    private

    def fleet = @fleet ||= Fleet.new

    # This date only: the bus, its driver and operator; the cost when one was given. Like Edit#save!, the run shows as New
    # again in the Driver app and the drivers' bells ring (today / tomorrow), as Sync does for the other scopes.
    def override(occ, member_count)
      attrs = Occurrences.vehicle_attrs(fleet, occ.trip, @vehicle&.id, occ.date, minutes: occ.end_time - occ.start_time)
      fields = occ.overridden_fields | [ "vehicle_id" ]
      if @cost && @vehicle && !@vehicle.own?
        attrs[:operator_cost] = cost_per_run(occ, member_count)
        fields |= [ "operator_cost" ]
      end
      before = occ.attributes.symbolize_keys
      gets_bus = occ.vehicle_id.nil? && @vehicle
      protect_pay!(occ, attrs) if occ.starts_at <= Time.current && attrs[:vehicle_id] != occ.vehicle_id
      occ.assign_attributes(attrs.merge(Stamps.for(occ, attrs, by: @user), overridden_fields: fields))
      # Off its bus, a Missed run is a run with no bus again. A run with no bus the clock completed now waits for its driver:
      # Missed / Assigned After Start, not done, until someone says it ran (V7-A2).
      from = occ.status
      reclock = occ.missed? || (gets_bus && occ.completed_via == "auto" && occ.started_at.nil?)
      if reclock
        occ.bus_change
        occ.completed_via = occ.clock_status[:completed_via]
      end
      occ.driver_seen_at = nil if Sync::DRIVER_SEES.any? { occ.will_save_change_to_attribute?(it) }
      occ.save!
      StatusLog.add(occ, event: :bus_change, from:, source: "os", by: @user) if reclock
      bell.changed(occ, before, occ.attributes.symbolize_keys)
    end

    def bell = @bell ||= DriverApp::RunNotifications.new

    # Sync never changes a run whose start has passed, so the trip-level writes miss it: write those runs here, else the
    # trip would say one bus and its run another.
    def apply_to_started(members)
      members.each do |m|
        override(m, members.size) if m.reload.starts_at <= Time.current && !m.cancelled? && m.vehicle_id != @vehicle&.id
      end
    end

    # A run that has started may be paid for already: its driver (old or new) and its operator.
    def protect_pay!(occ, attrs)
      if [ occ.driver_id, attrs[:driver_id] ].any? { DriverPayMonth.confirmed_for?(it, occ.date) }
        raise Error, "Driver pay for #{occ.date.strftime('%B %Y')} is confirmed, so the bus cannot be changed. Reopen it in HR, Earnings first"
      end
      return unless OperatorPayBatchLine.exists?(ref: "run:#{occ.id}:#{occ.date}")

      raise Error, "This run is in an operator payment batch, so its bus cannot be changed. Take it out of the batch in Operator Payments first"
    end

    # Replacements on the new bus (Driver Away, Vehicle Down) apply to the moved runs too.
    def resync(trip)
      Sync.call(trips: [ trip ], from: @occ.date, to: @occ.date)
    end

    def cost_per_run(occ, member_count)
      amount = case @basis
      when "hour" then @cost * ((occ.end_time - occ.start_time) / 60.0)
      when "day" then @cost / member_count
      when "month"
                 days = Calendars::Context.for(occ.company, from: occ.date, to: occ.date).trip_dates(occ.trip, occ.date.beginning_of_month, occ.date.end_of_month).size
                 @cost / member_count / [ days, 1 ].max
      else @cost
      end
      amount.round(2)
    end

    # From This Date On: an assignment for the member slots; their bus changes made by hand from this date are dropped.
    def assign_from_here(trip, members)
      keys = members.map { |m| [ m.trip_run_id, m.slot_no ] }
      Assignments::Create.call(
        trip:, effective_from: @occ.date, slots: keys, user: @user,
        assignee: @vehicle.nil? ? "none" : (@vehicle.own? ? "own" : "operator"),
        operator: @vehicle&.operator, vehicle: @vehicle,
        pay_amount: @vehicle && !@vehicle.own? ? (@cost || Assignments.agreed_pay(trip, @vehicle.operator_id)&.first) : nil,
        pay_basis: %w[run day month hour].include?(@basis) ? @basis : "run"
      )
    end

    # One-off trips (or the first date): the trip's own vehicle slot, or the shuttle run's vehicle.
    def change_trip(trip, members)
      members.each do |m|
        if m.trip_run
          slot = m.trip_run.slots.find_or_initialize_by(slot_no: m.slot_no)
          slot.update!(vehicle: @vehicle, unassigned: @vehicle.nil?)
        else
          trip.vehicle_slots.find_or_initialize_by(slot_no: m.slot_no).update!(vehicle: @vehicle)
        end
        m.update!(overridden_fields: m.overridden_fields - [ "vehicle_id" ])
      end
      Sync.call(trips: [ trip ], from: @occ.date)
      return unless @cost && @vehicle && !@vehicle.own?

      members.each do |m|
        m.reload.update!(operator_cost: cost_per_run(m, members.size), overridden_fields: m.overridden_fields | [ "operator_cost" ])
      end
    end
  end
end
