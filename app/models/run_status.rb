# The status a run shows (V8-R2): the one place that says what a run's stored status (its lifecycle, TripOccurrence aasm)
# and the driver's taps make of it, in Ruby and in SQL from the same rules. spec/models/run_status_spec.rb keeps the two equal.
#
# The status follows the driver, not the clock (V8-A2): a run is completed only when the driver ends it or the office marks
# it (Completed switch, Force End), and on the road only once the driver pressed Start; a started run stays on the road past
# its end, and a run with no bus stays unassigned in the past. The clock only says Not Started (start passed) and Missed
# (start + MISSED_AFTER). Runs the job completed by the clock before V8-A2 keep completed_via auto and still count as done.
#
# Facts: awaiting_start? (a run with a bus waits for its driver), missed? (nobody started it in time), done? (completed by
# the driver or the office), ended? (nothing more happens: done or missed), after_start? (Assigned After Start, V7-A2),
# billable_done? (operator pay, by the clock: V7 Q3 / V8 Q4).
# #office: the office status, in this order (prototype schSt): cancelled, completed, unassigned, after, live, missed,
# not_started, assigned. The Scheduler grid (#grid), the Trips chips (OFFICE_SQL), driver pay (#pay) and Trip History read it.
# #progress: where the run is on the road for Live Ops and the client (Portal, Convoy App): cancelled, ended, on_road
# (driver pressed Start), missed, not_started (start passed), soon (starts within 30 min), scheduled. #live_view and #portal
# put it in their words (the Portal splits on_road: started once the driver left the first stop, else on_the_way).
class RunStatus
  # The driver can start a run up to this long after its (current) start (V7-A1).
  MISSED_AFTER = 120.minutes
  SOON = 30.minutes
  OFFICE = %w[cancelled completed unassigned after live missed not_started assigned].freeze

  MISSED_AT_SQL = "trip_occurrences.starts_at + interval '#{MISSED_AFTER.in_minutes.to_i} minutes'".freeze
  # Runs with a bus (Scheduler runs and School Bus routes, V8-A2 Q3) wait for their driver: not started, they become
  # Missed, never done by the clock.
  AWAITING_START_SQL = "(trip_occurrences.vehicle_id IS NOT NULL AND trip_occurrences.started_at IS NULL " \
                       "AND trip_occurrences.ended_at IS NULL)"
  # Missed, or due to be (before Occurrences::Complete catches up).
  MISSED_SQL = "(trip_occurrences.status = 'missed' OR (trip_occurrences.status = 'scheduled' AND #{AWAITING_START_SQL} " \
               "AND #{MISSED_AT_SQL} <= :now))".freeze
  # Completed by the driver (End, Force End in the app), by the office (Completed switch, Force End), or by the clock
  # before V8-A2 (completed_via auto). A cancelled run is never done; callers check cancelled first.
  DONE_SQL = "(trip_occurrences.status = 'completed' OR trip_occurrences.ended_at IS NOT NULL)"
  # Nothing more happens on the run (V7-R3): done or missed.
  ENDED_SQL = "(#{DONE_SQL} OR #{MISSED_SQL})".freeze
  # A booking (bookings in the query) has a run of an approved trip, on that trip's date, that is neither done nor
  # cancelled (V8-A2): its dates passing does not complete it.
  BOOKING_RUN_OPEN_SQL = <<~SQL.squish.freeze
    EXISTS (SELECT 1 FROM booking_trips run_bt JOIN booking_days run_bd ON run_bd.id = run_bt.booking_day_id
            JOIN trips run_t ON run_t.booking_trip_id = run_bt.id AND run_t.discarded_at IS NULL
            JOIN trip_occurrences ON trip_occurrences.trip_id = run_t.id AND trip_occurrences.date = run_bd.date
            WHERE run_bt.booking_id = bookings.id AND run_bt.status = 'approved'
              AND trip_occurrences.status NOT IN ('cancelled', 'removed', 'skipped') AND NOT #{DONE_SQL})
  SQL
  # Assigned After Start (V7-A2): a Scheduler run that got its bus after its (current) start, shown so until the run is
  # started, ended or completed.
  AFTER_START_SQL = "(trip_occurrences.status IN ('scheduled', 'missed') AND trip_occurrences.trip_id IS NOT NULL " \
                    "AND #{AWAITING_START_SQL} AND trip_occurrences.vehicle_assigned_at > trip_occurrences.starts_at)".freeze
  OFFICE_SQL = <<~SQL.squish.freeze
    CASE WHEN trip_occurrences.status = 'cancelled' THEN 'cancelled'
         WHEN #{DONE_SQL} THEN 'completed'
         WHEN trip_occurrences.vehicle_id IS NULL THEN 'unassigned'
         WHEN #{AFTER_START_SQL} THEN 'after'
         WHEN trip_occurrences.started_at IS NOT NULL THEN 'live'
         WHEN #{MISSED_SQL} THEN 'missed'
         WHEN trip_occurrences.starts_at <= :now THEN 'not_started'
         ELSE 'assigned' END
  SQL

  attr_reader :occ, :now

  def initialize(occ, now = Time.current)
    @occ = occ
    @now = now
  end

  def awaiting_start? = occ.vehicle_id.present? && occ.started_at.nil? && occ.ended_at.nil?

  # The last moment the driver can start the run; it follows the start when the office moves it.
  def start_closes_at = occ.starts_at + MISSED_AFTER

  def missed? = occ.missed? || (occ.scheduled? && awaiting_start? && start_closes_at <= now)

  def done? = occ.completed? || occ.ended_at.present?

  def ended? = done? || missed?

  def after_start? = (occ.scheduled? || occ.missed?) && awaiting_start? && occ.assigned_after_start?

  # Operator pay is due once the run's time is over (V7 Q3, unchanged by V8-A2 Q4: Missed and never-ended runs count); a
  # cancelled run (paid in full) once its day has passed.
  def billable_done?
    return occ.date < now.to_date if occ.cancelled?

    ended? || (awaiting_start? ? start_closes_at : occ.ends_at) <= now
  end

  def office
    @office ||=
      if occ.cancelled? then "cancelled"
      elsif done? then "completed"
      elsif occ.vehicle_id.nil? then "unassigned"
      elsif after_start? then "after"
      elsif occ.started_at then "live"
      elsif missed? then "missed"
      elsif occ.starts_at <= now then "not_started"
      else "assigned"
      end
  end

  # Driver pay (V7-A3): a run completed and not cancelled; a Missed, Not Started or Assigned After Start one only once the
  # office marks it.
  def done_for_pay? = office == "completed"

  # The Scheduler card: a cancelled card says whether it had a bus; an upcoming one says whether it was replaced (bus change
  # only; a driver-only replacement stays ok, as in the HTML).
  def grid
    case office
    when "cancelled" then occ.vehicle_id ? "cancel" : "cancel_unassigned"
    when "completed" then "done"
    when "assigned" then (occ.replacement_id || occ.school_route_id) && occ.original_vehicle_id ? "replacement" : "ok"
    else office
    end
  end

  # Driver pay rows (Pay::DriverMonth): completed | issue | after | missed | not_started | running | upcoming | cancelled.
  def pay
    case office
    when "completed" then occ.issue_raised_at ? "issue" : "completed"
    when "live" then "running"
    when "unassigned", "assigned" then "upcoming"
    else office
    end
  end

  def progress
    @progress ||=
      if occ.cancelled? || occ.skipped? then "cancelled"
      elsif done? then "ended"
      elsif occ.started_at then "on_road"
      elsif missed? then "missed"
      elsif now >= occ.starts_at then "not_started"
      elsif now >= occ.starts_at - SOON then "soon"
      else "scheduled"
      end
  end

  # Live Ops (LiveViews::Run): scheduled, on_the_way, running, not_started, ended, missed, cancelled.
  LIVE_VIEW = { "on_road" => "running", "soon" => "on_the_way" }.freeze
  def live_view = LIVE_VIEW.fetch(progress, progress)

  # Client Portal / Convoy App (Portal::RunState): scheduled, on_the_way, started, ended, missed; cancelled = ended. Only
  # the driver's taps move it: before Start (also past the start time) the run is scheduled. V8-D4 (Q17): the client's
  # trip ends when the bus leaves the last point (last_point_left_at), while the driver's run stays open until Complete
  # Trip (a School Run still drops off the bus attendant).
  PORTAL = { "cancelled" => "ended", "not_started" => "scheduled", "soon" => "scheduled" }.freeze
  def portal
    if progress == "on_road"
      return "ended" if occ.last_point_left_at
      return occ.stop_events.any?(&:departed_at) ? "started" : "on_the_way"
    end

    PORTAL.fetch(progress, progress)
  end
end
