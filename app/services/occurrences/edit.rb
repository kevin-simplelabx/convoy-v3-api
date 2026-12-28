# What a person does to one run from the Scheduler drawer: cancel and restore, force end a run on the road, raise and
# clear an issue, change the pick-up time for this date only or for every run from this date. Each change is audited with the trip, records the
# field as overridden (Sync keeps it), and checks lock_version (409 when someone else just changed the run).
module Occurrences
  class Edit
    def initialize(occurrence, user, lock_version: nil)
      @occ = occurrence
      @user = user
      @occ.lock_version = lock_version.to_i if lock_version.present?
    end

    # by_client: cancelled at the client's request (Trip History: Cancelled by Client), else by us: a run made from a
    # booking then tells the person who booked (E9 cancelled).
    # at: when it counts as cancelled (a client's cancellation request: when the client asked, for the late-cancel rule).
    # source: where it was cancelled (os, or the portal / app for a booking the client cancelled there).
    def cancel!(by_client: false, at: Time.current, source: "os")
      raise ApplicationService::Error, "This run is already cancelled. Reload the Scheduler to see it" if @occ.cancelled?

      unmarked = @occ.office_done? ? { completed_via: nil, ended_at: nil } : {}
      transition!(:cancel, source:, by_client:, at:, cancelled_at: at, cancelled_by_client: by_client, overridden_fields: add(:status), **unmarked).tap do
        DriverApp::RunNotifications.cancelled(it)
        bt = it.trip&.booking_trip
        Bookings::Emails.update(bt.booking, "cancelled", trips: [ bt ]) if bt && !by_client
      end
    end

    # Restore (V8-A3): the run comes back on the bus and at the time it has now (it may have been moved or re-timed while
    # cancelled), also after its start (the status follows the driver, V8-A2). Its driver gets trip.restored. A run we
    # cancelled on a booking tells the person who booked (E9 confirmed); a run the client cancelled sends nothing and its
    # booking trip stays cancelled (the drawer's booking_trip_cancelled lets the FE ask first).
    def restore!
      raise ApplicationService::Error, "This run is not cancelled, so there is nothing to restore. Reload the Scheduler" unless @occ.cancelled?

      by_client = @occ.cancelled_by_client
      skipped = @occ.driver_end == "skipped" ? { driver_end: nil, driver_end_reason: nil } : {}
      transition!(:restore, completed_via: @occ.clock_status[:completed_via], cancelled_at: nil, cancelled_by_client: false, overridden_fields: drop(:status),
                  **skipped).tap do
        DriverApp::RunNotifications.restored(it)
        bt = it.trip&.booking_trip
        Bookings::Emails.update(bt.booking, "confirmed", trips: [ bt ]) if bt&.approved? && !by_client
      end
    end

    # Force End Trip: a run on the road ends now (the driver did not press End). It counts as done at once (pay, invoices,
    # Trip History); the planned end stays in ends_at. No undo.
    def force_end!
      raise ApplicationService::Error, "This run is #{@occ.status}, so it cannot be force ended" if LiveMap::NOT_DRIVEN.include?(@occ.status)
      raise ApplicationService::Error, "This run was missed: the driver did not start it. Mark it Completed if it did run" if @occ.missed_run?
      raise ApplicationService::Error, "This run has already ended, so there is nothing to force end" if done?
      raise ApplicationService::Error, "This run was assigned after its start: mark it Completed instead" if @occ.after_start?
      raise ApplicationService::Error, "This run has not started yet. Force End is for a run on the road" if @occ.started_at.nil? && @occ.starts_at > Time.current
      raise ApplicationService::Error, "This run has no bus. Assign a bus first" if @occ.vehicle_id.nil?
      # V8-A2: only the driver's Start puts a run on the road.
      raise ApplicationService::Error, "The driver has not pressed Start on this run. Mark it Completed if it did run" if @occ.started_at.nil?

      transition!(:force_end, completed_via: "force_end", ended_at: Time.current, overridden_fields: add(:status))
      Companies::Activate.call(@occ.company_id)
    end

    # Completed switch (V7-A3, V8-A2): the office says a Missed, Not Started or Assigned After Start run did happen, so it
    # counts as completed (driver pay included). Off puts it back where the driver left it: Missed / Not Started / Assigned
    # After Start.
    def office_done!(done)
      done ? mark_office_done! : unmark_office_done!
    end

    # Raise an Issue: only on a run that is done; holds the driver's pay for it until cleared.
    def raise_issue!(reason)
      pay_confirmed!
      raise ApplicationService::Error.new("Say what the issue is", field_code: "required", field: :reason) if reason.blank?
      raise ApplicationService::Error, "An issue can be raised on a completed run only. Wait until this run is completed" if !done? || @occ.missed_run?

      save!(issue_reason: reason.squish, issue_raised_at: Time.current, issue_raised_by: @user)
    end

    def clear_issue!
      pay_confirmed!
      save!(issue_reason: nil, issue_raised_at: nil, issue_raised_by: nil)
    end

    # This Date Only: this run moves; every stop moves by the same amount. A cancelled run too, silently (V8-A3). Any run type, School Bus routes and shuttle
    # runs included (their timetable / route plan times stay). Changes on the same date add up; the run keeps one time
    # change (why, files; by / at = the latest) and its driver gets "Time changed" (V5-A2) instead of "Trip changed".
    # Back at the usual time it is an undo: the time change goes and the bell rings as before.
    # note: the Why line sent with the change (nil leaves the saved note as it is).
    def shift_today!(start_time, note: nil)
      time_editable!
      delta = Clock.minutes(start_time) - @occ.start_time
      raise ApplicationService::Error.new("The run already starts at #{TimeText.hm(@occ.start_time)}. Pick a different time", field: :start_time) if delta.zero?

      shift = @occ.shift_minutes + delta
      return move!(0) if shift.zero?

      TripOccurrence.transaction do
        move!(shift, bell: false)
        change = @occ.time_change || @occ.build_time_change(company_id: @occ.company_id)
        change.note = note unless note.nil?
        change.update!(changed_by: @user, changed_at: Time.current)
        DriverApp::RunNotifications.time_changed(@occ, change)
      end
      @occ
    end

    # Why the time changed for this date only: the note (blank clears it), a file added (image, PDF, Word; up to 5,
    # 5 MB each) or removed. Only while the run has a This Date Only shift, and only when its time could be changed.
    def time_note!(note)
      time_change!.update!(note: note.to_s)
      @occ
    end

    def add_time_file!(file)
      change = time_change!
      change.save! if change.new_record?
      change.files.create!(file:, company_id: @occ.company_id, uploaded_by: @user)
      @occ
    end

    def remove_time_file!(file_id)
      change = @occ.time_change or raise ActiveRecord::RecordNotFound
      time_editable!
      change.files.find(file_id).destroy!
      @occ
    end

    # Back to Regular Bus: drop the bus set by hand on this run; it takes the bus its plan says again.
    def reset_vehicle!
      raise ApplicationService::Error, "This run is already on its regular bus" unless @occ.overridden?(:vehicle_id)
      raise ApplicationService::Error, "This run has started, so its bus cannot go back to the regular one" if @occ.starts_at <= Time.current

      TripOccurrence.transaction do
        save!(overridden_fields: @occ.overridden_fields - %w[vehicle_id operator_cost], source_digest: nil)
        Sync.call(trips: [ @occ.trip_id ].compact, routes: [ @occ.school_route_id ].compact, from: @occ.date, to: @occ.date)
      end
      @occ.reload
    end

    # Back to the usual time (also the Undo of This Date Only).
    def reset_time!
      raise ApplicationService::Error, "This run is already at its usual time" if @occ.shift_minutes.zero?

      time_editable!
      move!(0)
    end

    # Every Run From This Date: Scheduler trips only (a shuttle's timetable is changed in the trip form, a School Bus
    # route's times in School Bus). When that is the whole trip (a one-off trip, or the first run of a recurring trip not
    # yet changed), the trip's own times move (Trips::MoveTime); otherwise a time change splits the trip from this date.
    # Either way the This Date Only shifts from then on are dropped with their why, so every run takes the new time
    # (as the prototype, `schTmMove`).
    def change_from_here!(start_time)
      trip = @occ.trip
      raise ApplicationService::Error, "School Bus route times are changed in School Bus, not here" if trip.nil?
      raise ApplicationService::Error, "A shuttle's timetable is changed in the trip form. Open the trip and edit it there" if trip.corporate_shuttle?

      time_editable!
      # This path moves the trip, not this row, so save! never checks the version the drawer sent.
      raise ActiveRecord::StaleObjectError.new(@occ, "update") if @occ.lock_version_changed?

      delta = Clock.minutes(start_time) - @occ.start_time
      raise ApplicationService::Error.new("The run already starts at #{TimeText.hm(@occ.start_time)}. Pick a different time", field: :start_time) if delta.zero?
      return move_trip!(trip, delta) if whole_trip?(trip)

      TripOccurrence.transaction do
        split_time!(trip, delta)
        Trips::MoveTime.drop_shifts!(TripOccurrence.where(trip:, date: @occ.date..).where(starts_at: Time.current..))
        Sync.call(trips: [ trip ], from: @occ.date)
      end
      @occ.reload
    end

    private

    def mark_office_done!
      raise ApplicationService::Error, "This run is already marked Completed. Reload the Scheduler to see it" if @occ.office_done?
      raise ApplicationService::Error, "Only a Missed, Not Started or Assigned After Start run can be marked Completed" unless @occ.office_switchable?

      pay_confirmed!
      transition!(:office_done, completed_via: "office", ended_at: Time.current, overridden_fields: add(:status))
      Companies::Activate.call(@occ.company_id)
    end

    def unmark_office_done!
      raise ApplicationService::Error, "This run is not marked Completed by the office, so there is nothing to undo" unless @occ.office_done?

      pay_confirmed!
      @occ.ended_at = nil # clock_status reads it
      transition!(:office_undo, completed_via: @occ.clock_status[:completed_via], overridden_fields: drop(:status))
    end

    # Refused: a run that has started, and either part of a handover (its handover time is fixed in the replacement).
    # A cancelled run can be re-timed (V8-A3); nobody is told while it stays cancelled (RunNotifications skips it).
    def time_editable!
      raise ApplicationService::Error, "This run has started, so its time cannot be changed" if @occ.started_at || @occ.starts_at <= Time.current
      raise ApplicationService::Error, "This run is part of a handover. Remove the handover first" if handover?
    end

    def handover? = @occ.part > 1 || @occ.replacement&.kind == "hand"

    # The run's time change, to add the why to (a shift made before V5-A2 gets one now, by and at unknown).
    def time_change!
      time_editable!
      raise ApplicationService::Error, "This run is at its usual time. Change the time first, then say why" if @occ.shift_minutes.zero?

      @occ.time_change || @occ.build_time_change(company_id: @occ.company_id, changed_at: @occ.updated_at)
    end

    # The trip's time from this date on: one change per date, so a change made again on the same date (an Undo, a second
    # try) replaces it, and a change back to the time before it is dropped.
    def split_time!(trip, delta)
      changes = trip.time_changes.select { |c| c.effective_from <= @occ.date && c.trip_run_id.nil? } # ordered by date, id
      same_day = changes.select { it.effective_from == @occ.date }
      before = (changes - same_day).last&.minutes.to_i
      same_day = same_day.last
      minutes = (same_day&.minutes || before) + delta + @occ.shift_minutes # the run's start includes its This Date Only shift
      if same_day && minutes == before then same_day.destroy!
      elsif same_day then same_day.update!(minutes:, created_by: @user)
      else trip.time_changes.create!(effective_from: @occ.date, minutes:, created_by: @user)
      end
      trip.time_changes.reset
    end

    def whole_trip?(trip) = !trip.recurring? || (@occ.date <= trip.starts_on && trip.time_changes.none?)

    def move_trip!(trip, delta)
      raise ApplicationService::Error, "This run has started, so its time cannot be changed" if @occ.starts_at <= Time.current

      trip = Trip.includes(*Trip::FULL_INCLUDES).find(trip.id) # as the trip form saves it
      Trips::MoveTime.call(trip:, minutes: delta + @occ.shift_minutes, user: @user, trip_run: trip.runs.find { it.id == @occ.trip_run_id })
      @occ.reload
    end

    # A driver's pay for a confirmed month is frozen: its runs' issues can't change until it is reopened.
    def pay_confirmed!
      return unless DriverPayMonth.confirmed_for?(@occ.driver_id, @occ.date)

      raise ApplicationService::Error, "Driver pay for #{@occ.date.strftime('%B %Y')} is confirmed, so this run cannot change. Reopen it in HR, Earnings first"
    end

    def done? = @occ.ended?

    # Sync for the date only brings source_digest up to date (same values: the version stays), so occurrences:verify agrees.
    # Back at the usual time the run's time change (why, files) goes too.
    def move!(shift, bell: true)
      delta = shift - @occ.shift_minutes
      TripOccurrence.transaction do
        save!(shift_minutes: shift, start_time: @occ.start_time + delta, end_time: @occ.end_time + delta,
              starts_at: @occ.starts_at + delta.minutes, ends_at: @occ.ends_at + delta.minutes,
              overridden_fields: shift.zero? ? drop(:shift_minutes) : add(:shift_minutes), bell:)
        OccurrenceTimeChange.clear(@occ) if shift.zero?
        Sync.call(trips: [ @occ.trip_id ].compact, routes: [ @occ.school_route_id ].compact, from: @occ.date, to: @occ.date)
      end
      @occ
    end

    # A lifecycle event (TripOccurrence aasm: refused when the run's status does not allow it), saved with attrs, and its
    # line in the status log by this user.
    def transition!(event, source: "os", by_client: false, at: Time.current, **attrs)
      runs_that_day!
      from = @occ.status
      TripOccurrence.transaction do
        @occ.public_send(event)
        save!(**attrs).tap { Occurrences::StatusLog.add(it, event:, from:, source:, by: @user, by_client:, at:) }
      end
    end

    def runs_that_day!
      raise ApplicationService::Error, "This run does not run on #{Company.date_text(@occ.date)} (#{@occ.skip_reason}). Pick a day it runs" if @occ.skipped?
    end

    def add(field) = (@occ.overridden_fields | [ field.to_s ])
    def drop(field) = (@occ.overridden_fields - [ field.to_s ])

    # A new time or bus shows the run as New again in the Driver app and rings the driver's bell (as Sync does).
    # bell: false when the caller writes its own line (This Date Only: time_changed).
    def save!(bell: true, **attrs)
      runs_that_day!
      lines = DriverApp::RunNotifications.new
      before = @occ.attributes.symbolize_keys
      @occ.assign_attributes(attrs)
      @occ.driver_seen_at = nil if Sync::DRIVER_SEES.any? { @occ.will_save_change_to_attribute?(it) }
      @occ.save!
      if bell
        lines.changed(@occ, before, @occ.attributes.symbolize_keys)
        lines.flush
      end
      @occ
    end
  end
end
