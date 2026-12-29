# == Schema Information
#
# Table name: trip_occurrences
# Database name: primary
#
#  id                          :bigint           not null, primary key
#  cancelled_at                :timestamptz
#  cancelled_by_client         :boolean          default(FALSE), not null
#  completed_via               :string
#  contractor_app_choice       :string
#  contractor_app_chosen_at    :timestamptz
#  date                        :date             not null
#  driver_assigned_at          :timestamptz
#  driver_end                  :string
#  driver_end_reason           :string
#  driver_name                 :string
#  driver_phone                :string
#  driver_seen_at              :datetime
#  early_min                   :integer
#  end_on_board                :integer
#  end_time                    :integer          not null
#  ended_at                    :timestamptz
#  ends_at                     :timestamptz      not null
#  gps_off_at                  :timestamptz
#  issue_raised_at             :timestamptz
#  issue_reason                :text
#  kind                        :string           not null
#  last_point_left_at          :timestamptz
#  late_min                    :integer
#  lock_version                :integer          default(0), not null
#  max_delay_minutes           :integer
#  operator_cost               :decimal(12, 2)
#  overridden_fields           :string           default([]), not null, is an Array
#  part                        :integer          default(1), not null
#  pax                         :integer          default(0), not null
#  price                       :decimal(12, 2)   default(0.0), not null
#  run_key                     :string
#  shift_minutes               :integer          default(0), not null
#  skip_reason                 :string
#  slot_no                     :integer          default(1), not null
#  source_digest               :string
#  start_time                  :integer          not null
#  started_at                  :timestamptz
#  starts_at                   :timestamptz      not null
#  status                      :string           default("scheduled"), not null
#  trip_label                  :string           not null
#  trip_value                  :decimal(10, 2)   default(0.0), not null
#  usual_start_time            :integer
#  vehicle_assigned_at         :timestamptz
#  created_at                  :timestamptz      not null
#  updated_at                  :timestamptz      not null
#  client_id                   :bigint
#  company_id                  :bigint           not null
#  driver_id                   :bigint
#  issue_raised_by_id          :bigint
#  operator_driver_id          :bigint
#  operator_id                 :bigint
#  original_driver_id          :bigint
#  original_operator_driver_id :bigint
#  original_vehicle_id         :bigint
#  replacement_id              :bigint
#  school_route_id             :bigint
#  trip_assignment_id          :bigint
#  trip_id                     :bigint
#  trip_revision_id            :bigint
#  trip_run_id                 :bigint
#  vehicle_assigned_by_id      :bigint
#  vehicle_id                  :bigint
#
# Indexes
#
#  index_trip_occurrences_identity                          (COALESCE(trip_id, (0)::bigint), COALESCE(school_route_id, (0)::bigint), date, COALESCE(trip_run_id, (0)::bigint), slot_no, part) UNIQUE
#  index_trip_occurrences_on_company_date                   (company_id,date)
#  index_trip_occurrences_on_driver_date                    (driver_id,date) WHERE (driver_id IS NOT NULL)
#  index_trip_occurrences_on_id                             (id)
#  index_trip_occurrences_on_operator_driver_date           (operator_driver_id,date) WHERE (operator_driver_id IS NOT NULL)
#  index_trip_occurrences_on_original_driver_date           (original_driver_id,date) WHERE (original_driver_id IS NOT NULL)
#  index_trip_occurrences_on_original_operator_driver_date  (original_operator_driver_id,date) WHERE (original_operator_driver_id IS NOT NULL)
#  index_trip_occurrences_on_route_date                     (school_route_id,date) WHERE (school_route_id IS NOT NULL)
#  index_trip_occurrences_on_starts_at                      (company_id,starts_at)
#  index_trip_occurrences_on_trip_date                      (trip_id,date)
#  index_trip_occurrences_on_vehicle_date                   (vehicle_id,date)
#  index_trip_occurrences_unassigned                        (company_id,date) WHERE ((vehicle_id IS NULL) AND ((status)::text = 'scheduled'::text))
#
# Foreign Keys
#
#  fk_rails_...                                       (vehicle_assigned_by_id => users.id)
#  trip_occurrences_client_id_fkey                    (client_id => clients.id)
#  trip_occurrences_company_id_fkey                   (company_id => companies.id)
#  trip_occurrences_driver_id_fkey                    (driver_id => drivers.id)
#  trip_occurrences_issue_raised_by_id_fkey           (issue_raised_by_id => users.id)
#  trip_occurrences_operator_driver_id_fkey           (operator_driver_id => operator_drivers.id)
#  trip_occurrences_operator_id_fkey                  (operator_id => operators.id)
#  trip_occurrences_original_driver_id_fkey           (original_driver_id => drivers.id) ON DELETE => nullify
#  trip_occurrences_original_operator_driver_id_fkey  (original_operator_driver_id => operator_drivers.id) ON DELETE => nullify
#  trip_occurrences_original_vehicle_id_fkey          (original_vehicle_id => vehicles.id)
#  trip_occurrences_replacement_id_fkey               (replacement_id => replacements.id) ON DELETE => nullify
#  trip_occurrences_school_route_id_fkey              (school_route_id => school_routes.id)
#  trip_occurrences_trip_assignment_id_fkey           (trip_assignment_id => trip_assignments.id) ON DELETE => nullify
#  trip_occurrences_trip_id_fkey                      (trip_id => trips.id)
#  trip_occurrences_trip_run_id_fkey                  (trip_run_id => trip_run_lines.id) ON DELETE => nullify
#  trip_occurrences_vehicle_id_fkey                   (vehicle_id => vehicles.id)
#
# One run of a trip on a date for a vehicle slot (and a shuttle run), with everything resolved: times, vehicle,
# driver, price. Written only by Occurrences services (Sync, actions); the table is partitioned by month on `date`.
class TripOccurrence < ApplicationRecord
  include TenantScoped
  include AASM
  include MinuteTime
  # Sync writes in bulk (no audit); changes made by people (cancel, move, time, issue) are audited with the trip.
  audited associated_with: :trip, except: %w[source_digest lock_version]

  self.primary_key = :id
  # Dropped by V8-R2 (who / when is in status_changes); ignored while a process with the old column list may still run.
  self.ignored_columns += %w[cancelled_by_id ended_by_id missed_at standby_arrived_at standby_left_at standby_skipped_at]

  STATUSES = %w[scheduled cancelled completed missed removed skipped].freeze

  # The driver's record at a leg of this run (V8-R1), from the loaded leg_events when they are preloaded.
  def leg_event(kind) = leg_events.find { it.kind == kind.to_s }
  # The standby times every reader used before V8-R1 (drawer, Trip History, Ops Control, Live Map, Driver app).
  def standby_arrived_at = leg_event(:standby)&.arrived_at
  def standby_left_at = leg_event(:standby)&.left_at
  def standby_skipped_at = leg_event(:standby)&.skipped_at
  # Fields a person changed on this one run; Sync leaves them alone.
  OVERRIDABLE = %w[vehicle_id operator_cost shift_minutes status].freeze
  # Writes the WebSocket does not announce (the Driver app opening the run).
  QUIET = %w[driver_seen_at updated_at lock_version].freeze

  # Watchers of the run and its drivers, before and after, hear about a change (Realtime; Sync's bulk writes report their own).
  after_commit :announce_change

  belongs_to :trip, optional: true
  belongs_to :school_route, optional: true
  # V9-R2: the trip as it was when the run was made or last synced: its revision (none on a School Bus run), and on a shuttle
  # the revision's row of the run's timing. `trip_run_id` is the timing's line: part of the run's identity.
  belongs_to :trip_revision, optional: true
  belongs_to :trip_run, foreign_key: %i[trip_revision_id trip_run_id], primary_key: %i[trip_revision_id line_id], optional: true, inverse_of: false
  belongs_to :client, optional: true
  belongs_to :vehicle, optional: true
  belongs_to :driver, optional: true
  belongs_to :operator_driver, optional: true
  belongs_to :operator, optional: true
  belongs_to :original_vehicle, class_name: "Vehicle", optional: true
  belongs_to :trip_assignment, optional: true
  belongs_to :replacement, optional: true
  belongs_to :issue_raised_by, class_name: "User", optional: true
  # Trip History: notes and the driver's report point at the run by (occurrence_id, occurrence_date).
  has_many :history_notes, -> { order(:created_at) }, class_name: "OccurrenceNote", foreign_key: %i[occurrence_id occurrence_date],
                                                      primary_key: %i[id date], inverse_of: :occurrence, dependent: :delete_all
  has_one :driver_report, class_name: "OccurrenceDriverReport", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                          inverse_of: :occurrence, dependent: :destroy
  has_one :correction, class_name: "OccurrenceCorrection", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                       inverse_of: :occurrence, dependent: :destroy
  has_many :stop_events, -> { order(:position) }, class_name: "OccurrenceStopEvent", foreign_key: %i[occurrence_id occurrence_date],
                                                  primary_key: %i[id date], inverse_of: :occurrence, dependent: :delete_all
  has_one :trip_summary, class_name: "OccurrenceTripSummary", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                         inverse_of: :occurrence, dependent: :delete
  has_many :positions, class_name: "OccurrencePosition", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                       dependent: :delete_all
  has_many :ops_alerts, foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date], inverse_of: :occurrence,
                        dependent: :delete_all
  has_one :disposal, class_name: "OccurrenceDisposal", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                     inverse_of: :occurrence, dependent: :destroy
  has_many :passenger_marks, class_name: "OccurrencePassenger", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                       inverse_of: :occurrence, dependent: :delete_all
  has_many :passenger_events, -> { order(:at, :id) }, class_name: "OccurrencePassengerEvent", foreign_key: %i[occurrence_id occurrence_date],
                                                     primary_key: %i[id date], inverse_of: :occurrence, dependent: :delete_all
  # Every change of the stored status, oldest first (V8-R2): who cancelled, marked done or force ended it, and when.
  # V8-R1: what the driver recorded at the legs before / after the stops (standby, bus attendant pick-up / drop-off).
  has_many :leg_events, class_name: "OccurrenceLegEvent", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                        inverse_of: :occurrence, dependent: :delete_all
  has_many :status_changes, -> { order(:at, :id) }, class_name: "OccurrenceStatusChange", foreign_key: %i[occurrence_id occurrence_date],
                                                    primary_key: %i[id date], inverse_of: :occurrence, dependent: :delete_all
  # This Date Only: why the time changed (V5-A2); present only while shift_minutes is not 0.
  has_one :time_change, class_name: "OccurrenceTimeChange", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                        inverse_of: :occurrence, dependent: :destroy

  # The stored status changes only on events (V8-R2); each service that fires one writes the log (Occurrences::StatusLog).
  # Sync writes removed / skipped (layer 1, not events) and Occurrences::Complete writes miss / complete in bulk from the
  # scheduled rows (complete = the driver ended it; never the clock, V8-A2). What a run shows is worked out by RunStatus.
  # skipped: the calendar skips the date (public holiday, day off); kept for Trip History, never on the Scheduler.
  # missed: the driver did not start it within RunStatus::MISSED_AFTER; only the office can say it ran.
  # The event's target when it goes back to what the clock says (#clock_status).
  def self.back_to_clock(event, from:)
    event.transitions from:, to: :missed, guard: -> { clock_status[:status] == "missed" }
    event.transitions from:, to: :completed, guard: -> { clock_status[:status] == "completed" }
    event.transitions from:, to: :scheduled
  end

  aasm column: :status, whiny_persistence: true do
    state :scheduled, initial: true
    state :cancelled, :completed, :missed, :removed, :skipped

    event(:cancel) { transitions from: %i[scheduled completed missed], to: :cancelled }
    event(:restore) { TripOccurrence.back_to_clock(self, from: :cancelled) }
    event(:force_end) { transitions from: :scheduled, to: :completed }
    event(:office_done) { transitions from: %i[scheduled missed], to: :completed }
    event(:office_undo) { TripOccurrence.back_to_clock(self, from: :completed) }
    # Off its bus a Missed run waits no more; a bus-less run the clock completed before V8-A2 now waits for its driver (Move).
    event(:bus_change) { TripOccurrence.back_to_clock(self, from: %i[missed completed]) }
    # Started on the phone in time, sent after the job marked it missed (offline).
    event(:driver_start) { transitions from: :missed, to: :scheduled }
    event(:driver_skip) { transitions from: %i[scheduled missed], to: :cancelled }
    # The job may have completed a started run at its planned end before the driver force ends it.
    event(:driver_force_end) { transitions from: %i[scheduled completed], to: :completed }
    event(:miss) { transitions from: :scheduled, to: :missed }
    event(:complete) { transitions from: :scheduled, to: :completed }
  end
  validates :status, inclusion: { in: STATUSES }

  minute_time :start_time, :end_time, :usual_start_time

  scope :on, ->(date) { where(date:) }
  scope :between, ->(from, to) { where(date: from..to) }
  scope :in_month, ->(month) { between(month.beginning_of_month, month.end_of_month) }
  # Runs that are on the Scheduler, lists, pay and invoices (not removed, not skipped by the calendar).
  scope :visible, -> { where.not(status: %w[removed skipped]) }
  scope :unassigned, -> { scheduled.where(vehicle_id: nil) }
  # Paid work only: a Dry Run (V4-D1) is a real bus on the road but never money (client invoices, operator pay, driver pay
  # and bonuses, Vehicle P&L, Dashboard revenue) and not timed against the clock (punctuality, Ops Control late alerts).
  scope :without_dry_runs, -> { where.not(kind: "dry_run") }
  scope :for_vehicle, ->(vehicle) { where(vehicle:) }
  # A driver's runs: own drivers by driver_id, operator drivers by operator_driver_id.
  scope :for_driver, ->(driver) { driver.is_a?(OperatorDriver) ? where(operator_driver: driver) : where(driver:) }
  scope :chronological, -> { order(:starts_at, :trip_label) }
  scope :ended, ->(now = Time.current) { where(RunStatus::ENDED_SQL, now:) }
  scope :done, -> { where(RunStatus::DONE_SQL) }
  scope :awaiting_start, ->(yes = true) { where(yes ? RunStatus::AWAITING_START_SQL : "NOT #{RunStatus::AWAITING_START_SQL}") }
  # Still scheduled, but nobody started it in time: what Occurrences::Complete marks missed.
  scope :clock_missed, ->(now = Time.current) { scheduled.awaiting_start.where("#{RunStatus::MISSED_AT_SQL} <= ?", now) }


  before_validation :take_revision
  before_save :take_revision

  # The trip as this run has it (TripShape): its own date's times, stops and notes, whatever the trip says today. The
  # revision is read when a field of it is; preload it for lists: `includes(:trip, trip_revision: :stops)`.
  def trip
    found = super
    return found if found.nil? || trip_revision_id.nil?

    @as_run = nil unless @as_run_of&.first.equal?(found) && @as_run_of.last == trip_revision_id
    @as_run_of = [ found, trip_revision_id ]
    @as_run ||= found.for_run(self)
  end

  # Takes its trip, revision and timing from a trip loaded with its revisions (Trip.shape), so a list of runs reads nothing more.
  def read_from(loaded)
    association(:trip).inversed_from(loaded)
    found = loaded.trip_revisions.find { it.id == trip_revision_id } or return self
    association(:trip_revision).inversed_from(found)
    @as_run_of = [ loaded, trip_revision_id ]
    @as_run = loaded.on_revision(found)
    run = trip_run_id && found.runs.find { it.line_id == trip_run_id }
    association(:trip_run).inversed_from(run) if run
    self
  end

  def trip_run
    run = super
    link = run&.association(:trip_revision)
    link.inversed_from(trip_revision) if link && link.target.nil? && association(:trip_revision).loaded?
    run
  end

  def self.ransackable_attributes(_auth = nil) = %w[date status kind client_id vehicle_id driver_id trip_id trip_label]

  def overridden?(field) = overridden_fields.include?(field.to_s)
  def issue? = issue_reason.present?

  # Identity used by Sync: one row per trip (or school route), date, run, slot and part.
  def identity = [ trip_id, school_route_id, date, trip_run_id, slot_no, part ]

  # What the run shows and the facts behind it (V8-R2): one definition, Ruby and SQL.
  def run_status(now = Time.current) = RunStatus.new(self, now)

  # Nothing more happens on the run (RunStatus::ENDED_SQL: done or missed); a cancelled run never ends, callers check
  # cancelled? first.
  def ended?(now = Time.current) = run_status(now).ended?
  # Completed by the driver or the office (RunStatus::DONE_SQL).
  def done? = run_status.done?
  def start_closes_at = run_status.start_closes_at
  def awaiting_start? = run_status.awaiting_start?
  # Missed (RunStatus::MISSED_SQL): marked by the job, or its time to start is over.
  def missed_run?(now = Time.current) = run_status(now).missed?
  # When the job marks it (or would): the start + RunStatus::MISSED_AFTER.
  def missed_at = (start_closes_at if missed?)

  # The fact (stays true once the run is started or completed): bus to bus keeps the first stamp, so it never counts.
  def assigned_after_start?
    !cancelled? && trip_id.present? && vehicle_id.present? && vehicle_assigned_at.present? && vehicle_assigned_at > starts_at
  end

  # RunStatus::AFTER_START_SQL.
  def after_start? = run_status.after_start?

  # Completed switch (V7-A3): the office said a Missed or Assigned After Start run did happen. ended_at is when it was
  # marked, ended_by who.
  def office_done? = completed_via == "office"

  # Who cancelled it (nil: the driver skipped it, or nobody signed in) and who marked it done or force ended it from the
  # drawer (nil: the driver ended it): the latest log row of that event. Preload status_changes: :by_user for lists.
  def cancelled_by = (last_status_change("cancel", "driver_skip")&.by_user if cancelled?)
  def ended_by = (last_status_change("office_done", "force_end")&.by_user if completed?)
  def last_status_change(*events) = status_changes.reverse.find { events.include?(it.event) }

  # When the run really finished; an office mark says nothing about that (the planned end stands).
  def finished_at = (ended_at unless office_done?)

  # The drawer shows the switch: to turn it on (Missed, Not Started, Assigned After Start), or back off.
  def office_switchable?(now = Time.current) = office_done? || %w[after missed not_started].include?(status_group(now))

  # The status a run nobody set by hand goes back to (a cancelled run restored, the Completed switch off), as
  # Occurrences::Complete would write it: completed when the driver ended it, missed when its time to start is over, else
  # scheduled. Never completed by the clock (V8-A2).
  def clock_status(now = Time.current)
    return { status: "completed", completed_via: "driver" } if ended_at.present?
    return { status: "missed", completed_via: nil } if awaiting_start? && start_closes_at <= now

    { status: "scheduled", completed_via: nil }
  end

  def done_for_pay?(now = Time.current) = run_status(now).done_for_pay?
  def billable_done?(now = Time.current) = run_status(now).billable_done?
  # The Scheduler card and the Trips chip (RunStatus#grid, #office).
  def grid_status(now = Time.current) = run_status(now).grid
  def status_group(now = Time.current) = run_status(now).office

  private

  def take_revision
    return if trip_revision_id || trip_id.nil?

    self.trip_revision_id = association(:trip).reader.revision_on(date).id
  end

  def announce_change
    changed = saved_changes.keys - QUIET
    return if changed.empty? && !destroyed?

    before = { id:, date:, driver_id: saved_changes.dig("driver_id", 0) || driver_id,
               operator_driver_id: saved_changes.dig("operator_driver_id", 0) || operator_driver_id }
    Realtime.runs_changed([ self, before ])
  end
end
