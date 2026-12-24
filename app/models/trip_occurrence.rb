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
#  late_min                    :integer
#  lock_version                :integer          default(0), not null
#  max_delay_minutes           :integer
#  missed_at                   :timestamptz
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
#  standby_arrived_at          :timestamptz
#  standby_left_at             :timestamptz
#  standby_skipped_at          :timestamptz
#  start_time                  :integer          not null
#  started_at                  :timestamptz
#  starts_at                   :timestamptz      not null
#  status                      :string           default("scheduled"), not null
#  trip_label                  :string           not null
#  trip_value                  :decimal(10, 2)   default(0.0), not null
#  vehicle_assigned_at         :timestamptz
#  created_at                  :timestamptz      not null
#  updated_at                  :timestamptz      not null
#  cancelled_by_id             :bigint
#  client_id                   :bigint
#  company_id                  :bigint           not null
#  driver_id                   :bigint
#  ended_by_id                 :bigint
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
#  trip_occurrences_cancelled_by_id_fkey              (cancelled_by_id => users.id)
#  trip_occurrences_client_id_fkey                    (client_id => clients.id)
#  trip_occurrences_company_id_fkey                   (company_id => companies.id)
#  trip_occurrences_driver_id_fkey                    (driver_id => drivers.id)
#  trip_occurrences_ended_by_id_fkey                  (ended_by_id => users.id) ON DELETE => nullify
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
#  trip_occurrences_trip_run_id_fkey                  (trip_run_id => trip_runs.id) ON DELETE => nullify
#  trip_occurrences_vehicle_id_fkey                   (vehicle_id => vehicles.id)
#
# One run of a trip on a date for a vehicle slot (and a shuttle run), with everything resolved: times, vehicle,
# driver, price. Written only by Occurrences services (Sync, actions); the table is partitioned by month on `date`.
class TripOccurrence < ApplicationRecord
  include TenantScoped
  include MinuteTime
  # Sync writes in bulk (no audit); changes made by people (cancel, move, time, issue) are audited with the trip.
  audited associated_with: :trip, except: %w[source_digest lock_version]

  self.primary_key = :id

  # Missed (V7-A1): the driver can start a run up to this long after its (current) start.
  MISSED_AFTER = 120.minutes
  MISSED_AT_SQL = "trip_occurrences.starts_at + interval '#{MISSED_AFTER.in_minutes.to_i} minutes'"
  # Scheduler runs with a bus wait for their driver: not started, they become Missed, never done by the clock. Runs with no bus
  # and School Bus routes end at their planned end. #awaiting_start? is the same in Ruby.
  AWAITING_START_SQL = "(trip_occurrences.trip_id IS NOT NULL AND trip_occurrences.vehicle_id IS NOT NULL " \
                       "AND trip_occurrences.started_at IS NULL AND trip_occurrences.ended_at IS NULL)"
  # Missed, or due to be (before Occurrences::Complete catches up). #missed_run? is the same in Ruby.
  MISSED_SQL = "(trip_occurrences.status = 'missed' OR (trip_occurrences.status = 'scheduled' AND #{AWAITING_START_SQL} AND #{MISSED_AT_SQL} <= :now))"
  # The one "run is over" rule (V7-R3): completed, missed, ended in the Driver app / Force End, or its time is over (before
  # Occurrences::Complete catches up). #ended? is the same in Ruby; spec/models/trip_occurrence_done_rule_spec.rb keeps them equal.
  ENDED_SQL = "(trip_occurrences.status IN ('completed', 'missed') OR trip_occurrences.ended_at IS NOT NULL " \
              "OR CASE WHEN #{AWAITING_START_SQL} THEN #{MISSED_AT_SQL} ELSE trip_occurrences.ends_at END <= :now)"
  # Assigned After Start (V7-A2): a Scheduler run that got its bus after its (current) start, or was entered after it (Sync
  # stamps new rows). The status says so until the run is started, ended or completed. #after_start? is the same in Ruby.
  AFTER_START_SQL = "(trip_occurrences.status IN ('scheduled', 'missed') AND #{AWAITING_START_SQL} " \
                    "AND trip_occurrences.vehicle_assigned_at > trip_occurrences.starts_at)"
  # Fields a person changed on this one run; Sync leaves them alone.
  OVERRIDABLE = %w[vehicle_id operator_cost shift_minutes status].freeze
  # Writes the WebSocket does not announce (the Driver app opening the run).
  QUIET = %w[driver_seen_at updated_at lock_version].freeze

  # Watchers of the run and its drivers, before and after, hear about a change (Realtime; Sync's bulk writes report their own).
  after_commit :announce_change

  belongs_to :trip, optional: true
  belongs_to :school_route, optional: true
  belongs_to :trip_run, optional: true
  belongs_to :client, optional: true
  belongs_to :vehicle, optional: true
  belongs_to :driver, optional: true
  belongs_to :operator_driver, optional: true
  belongs_to :operator, optional: true
  belongs_to :original_vehicle, class_name: "Vehicle", optional: true
  belongs_to :trip_assignment, optional: true
  belongs_to :replacement, optional: true
  belongs_to :cancelled_by, class_name: "User", optional: true
  belongs_to :issue_raised_by, class_name: "User", optional: true
  belongs_to :ended_by, class_name: "User", optional: true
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
  # This Date Only: why the time changed (V5-A2); present only while shift_minutes is not 0.
  has_one :time_change, class_name: "OccurrenceTimeChange", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                        inverse_of: :occurrence, dependent: :destroy

  # skipped: the calendar skips the date (public holiday, day off); kept for Trip History, never on the Scheduler.
  # missed: the driver did not start it within MISSED_AFTER; only the office can say it ran.
  enum :status, { scheduled: "scheduled", cancelled: "cancelled", completed: "completed", missed: "missed", removed: "removed", skipped: "skipped" },
       validate: true

  minute_time :start_time, :end_time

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
  scope :ended, ->(now = Time.current) { where(ENDED_SQL, now:) }
  scope :awaiting_start, ->(yes = true) { where(yes ? AWAITING_START_SQL : "NOT #{AWAITING_START_SQL}") }
  # Still scheduled, but nobody started it in time: what Occurrences::Complete marks missed.
  scope :clock_missed, ->(now = Time.current) { scheduled.awaiting_start.where("#{MISSED_AT_SQL} <= ?", now) }

  def self.ransackable_attributes(_auth = nil) = %w[date status kind client_id vehicle_id driver_id trip_id trip_label]

  def overridden?(field) = overridden_fields.include?(field.to_s)
  def issue? = issue_reason.present?

  # Identity used by Sync: one row per trip (or school route), date, run, slot and part.
  def identity = [ trip_id, school_route_id, date, trip_run_id, slot_no, part ]

  # The run is over (ENDED_SQL); a cancelled run is never over, callers check cancelled? first.
  def ended?(now = Time.current) = completed? || missed? || ended_at.present? || (awaiting_start? ? start_closes_at : ends_at) <= now

  # The last moment the driver can start the run; it follows the start when the office moves it.
  def start_closes_at = starts_at + MISSED_AFTER

  # AWAITING_START_SQL.
  def awaiting_start? = trip_id.present? && vehicle_id.present? && started_at.nil? && ended_at.nil?

  # Missed (MISSED_SQL): marked by the job, or its time to start is over.
  def missed_run?(now = Time.current) = missed? || (scheduled? && awaiting_start? && start_closes_at <= now)

  # The fact (stays true once the run is started or completed): bus to bus keeps the first stamp, so it never counts.
  def assigned_after_start?
    !cancelled? && trip_id.present? && vehicle_id.present? && vehicle_assigned_at.present? && vehicle_assigned_at > starts_at
  end

  # AFTER_START_SQL.
  def after_start? = (scheduled? || missed?) && awaiting_start? && assigned_after_start?

  # Completed switch (V7-A3): the office said a Missed or Assigned After Start run did happen. ended_at / ended_by are
  # when and who marked it.
  def office_done? = completed_via == "office"

  # When the run really finished; an office mark says nothing about that (the planned end stands).
  def finished_at = (ended_at unless office_done?)

  # The drawer shows the switch: to turn it on, or back off.
  def office_switchable?(now = Time.current) = office_done? || after_start? || missed_run?(now)

  # The status the clock gives a run nobody set by hand (a cancelled run restored): as Occurrences::Complete would.
  def clock_status(now = Time.current)
    base = { status: "scheduled", completed_via: nil, missed_at: nil }
    return base unless (awaiting_start? ? start_closes_at : ends_at) <= now

    awaiting_start? ? base.merge(status: "missed", missed_at: start_closes_at) : base.merge(status: "completed", completed_via: "auto")
  end

  # Driver pay (Pay::DriverMonth): an ended run that was not cancelled. A Missed run is not paid until the office says it ran (Q3).
  def done_for_pay?(now = Time.current) = !cancelled? && !missed_run?(now) && ended?(now)

  # Operator pay is due once the run is over; a cancelled run (paid in full) once its day has passed. Missed runs count (Q3).
  def billable_done?(now = Time.current) = cancelled? ? date < now.to_date : ended?(now)

  # Status shown on the grid: cancelled, assigned after start, missed, done, live, unassigned, replaced (bus change only; a driver-only replacement stays ok, as in the HTML) or on time.
  def grid_status(now = Time.current)
    return vehicle_id ? "cancel" : "cancel_unassigned" if cancelled?
    return "after" if after_start?
    return "missed" if missed_run?(now)
    return "done" if ended?(now)
    return "unassigned" if vehicle_id.nil?
    return "live" if starts_at <= now

    (replacement_id || school_route_id) && original_vehicle_id ? "replacement" : "ok"
  end

  # Status chip on the Trips page (RunSearch::STATUS_SQL is the same in SQL).
  def status_group(now = Time.current)
    return "cancelled" if cancelled?
    return "after" if after_start?
    return "missed" if missed_run?(now)
    return "completed" if ended?(now)
    return "unassigned" if vehicle_id.nil?

    starts_at <= now ? "live" : "assigned"
  end

  private

  def announce_change
    changed = saved_changes.keys - QUIET
    return if changed.empty? && !destroyed?

    before = { id:, date:, driver_id: saved_changes.dig("driver_id", 0) || driver_id,
               operator_driver_id: saved_changes.dig("operator_driver_id", 0) || operator_driver_id }
    Realtime.runs_changed([ self, before ])
  end
end
