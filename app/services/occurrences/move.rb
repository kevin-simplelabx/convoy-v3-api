# A run dropped on another bus (or on Unassigned) in the Scheduler. Its Runs That Move Together go with it.
# - scope "one": this date only (the run's vehicle is overridden; Sync keeps it).
# - scope "later": From This Date On, written as an assignment (shown on the Assign page).
# - a trip that does not repeat, or a drop on the first date of a series, changes the trip's own vehicle.
# A non-own bus may carry the cost agreed with its operator: per run, day, month, or per hour (Disposal).
# A recurring trip's runs put on another bus carry a Bus Change Notice (V4-E1, BusChangeNotices): `notice` send | pending | skip
# (the ask rule, 1 hour – 7 days ahead) and `notify_now` (over 7 days); `notice` (reader) is the row written, if any. It is sent
# after the commit (Send Now, Notify Now, or by Convoy under 1 hour).
module Occurrences
  class Move < ApplicationService
    SCOPES = %w[one later].freeze

    attr_reader :notice

    def initialize(occurrence:, vehicle:, scope:, user:, cost: nil, cost_basis: nil, lock_version: nil, notice: nil, notify_now: false)
      @occ = occurrence
      @vehicle = vehicle
      @scope = scope.to_s
      @user = user
      @cost = cost.presence&.to_d
      @basis = cost_basis.presence || "run"
      @notice_choice = notice
      @notify_now = notify_now
      @occ.lock_version = lock_version.to_i if lock_version.present?
    end

    def call
      raise Error, "Pick Just This Date or From This Date On" unless SCOPES.include?(@scope)
      raise Error, "That bus is no longer in use" if @vehicle&.discarded?
      raise Error, "This run does not run that day (#{@occ.skip_reason})" if @occ.skipped?

      trip = @occ.trip
      from_vehicle = @occ.vehicle
      creator = nil
      moved = TripOccurrence.transaction do
        @occ.touch # checks lock_version
        members = Members.on_date(@occ)
        if !trip.recurring? || (@scope == "later" && @occ.date <= trip.starts_on) then change_trip(trip, members)
        elsif @scope == "one" then members.each { |m| override(m, members.size) }.then { resync(trip) }.then { bell.flush }
        else assign_from_here(trip, members)
        end
        members.map(&:reload).tap do |runs|
          creator = BusChangeNotices::Create.new(trip:, members: runs, from_vehicle:, to_vehicle: @vehicle, scope: @scope, user: @user,
                                                 choice: @notice_choice, notify_now: @notify_now)
          @notice = creator.call
        end
      end
      @notice = BusChangeNotices::Deliver.call(notice: @notice, as: creator.deliver_as, user: @user) || @notice.reload if creator&.deliver_as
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
      occ.assign_attributes(attrs.merge(overridden_fields: fields))
      occ.driver_seen_at = nil if Sync::DRIVER_SEES.any? { occ.will_save_change_to_attribute?(it) }
      occ.save!
      bell.changed(occ, before, occ.attributes.symbolize_keys)
    end

    def bell = @bell ||= DriverApp::RunNotifications.new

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
