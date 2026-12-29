# How a trip runs lives in its revisions (V9-R2, TripRevision); a Trip object stands on one of them and reads and writes the
# operational and price fields, stops, timings... through it, so `trip.start_time` and `trip.stops` work as columns did.
# - A trip found by itself stands on the revision in force today (the first before the trip starts, the last after it
#   ends; never a one-day change): what the Trips list, the trip form and "the usual timetable" show.
# - `trip.on(date)`: the trip as it runs on the date, a one-day change included.
# - `run.trip` (TripOccurrence): the trip as that run has it. So no reader can show today's stops on a run of another date.
# Lists: preload with Trip.shape(...) → `includes(Trip.shape(:stops))`; runs: `includes(:trip, trip_revision: :stops)`.
module TripShape
  extend ActiveSupport::Concern

  ASSOCIATIONS = %i[stops vehicle_requirements vehicle_slots legs standby attendant_pickup attendant_dropoff runs run_groups price_cells].freeze
  NESTED = %i[stops vehicle_requirements vehicle_slots runs standby attendant_pickup attendant_dropoff].freeze
  MINUTES = %i[start_time end_time flight_time].freeze
  PREDICATES = %i[
    price_per_route? price_per_vehicle? price_same? price_each? charge_per_trip? charge_per_day? charge_per_month?
    price_by_all? price_by_direction? price_by_run? trip_value_by_trips? trip_value_by_hours? trip_value_per_run? trip_value_per_day?
    round_up? round_down? operator_budget_per_run? operator_budget_per_day? operator_budget_per_month? operator_budget_per_hour?
    operator_budget_per_trip? operator_budget_covers_one? operator_budget_covers_both? arrival? departure? heading_to_school? heading_home?
  ].freeze
  # Worked out from the shape (TripRevision).
  READERS = %i[stops_in kept_runs pick_up drop_off outbound_stops luggage_total before_order client_price_total run_operator_cost
               budget_as_agreed_pay].freeze

  included do
    # The old columns stay in the table until the revisions have run in production (V9-R2 step 4 drops them).
    self.ignored_columns += TripRevision::COLUMNS

    has_many :trip_revisions, -> { order(:valid_from, :one_day, :id) }, class_name: "TripRevision", dependent: :destroy, inverse_of: :trip,
                         autosave: false, validate: false # save_revision, revision_rows

    TripRevision::COLUMNS.each do |column|
      delegate column, :"#{column}=", :"#{column}?", :"#{column}_changed?", :"#{column}_was", :"#{column}_in_database", :"#{column}_came_from_user?", to: :trip_revision
    end
    delegate(*MINUTES.map { :"#{it}_hm" }, *PREDICATES, *READERS, :before_order=, to: :trip_revision)
    delegate(*ASSOCIATIONS.flat_map { [ it, :"#{it}=" ] }, *NESTED.map { :"#{it}_attributes=" }, to: :trip_revision)

    validate :revision_rows # first, as nested rows are checked before the trip's own fields
    before_save :count_revision_as_a_change
    after_save :save_revision
  end

  class_methods do
    # What to preload to read these parts of the trip in a list (every revision's).
    def shape(*associations) = { trip_revisions: associations }
  end

  # The revision this object stands on.
  def trip_revision
    return @revision if @revision
    return stand_on(@run.trip_revision).trip_revision if @run

    @revision = new_record? ? TripRevision.new(trip: self, company_id:, valid_from: starts_on) : revision_in_force(Date.current)
  end

  # The revision a run on the date has (one-day changes included).
  def revision_on(date) = trip_revisions.find { it.one_day? && it.superseded_at.nil? && it.valid_from == date } || revision_in_force(date)

  def revision_in_force(date) = TripRevision.in_force(trip_revisions.to_a, date) || raise(ActiveRecord::RecordNotFound, "Trip #{id} has no revision")

  # The weekdays it runs on, by the revision of the date.
  def days_on(date) = new_record? ? days : revision_on(date).days

  # This trip as it runs on the date.
  def on(date) = on_revision(revision_on(date))

  # This trip as the run has it, from the revisions already loaded here (TripOccurrence#trip reads the run's own).
  def as_run(occ) = on_revision(trip_revisions.find { it.id == occ.trip_revision_id })

  # This trip standing on the revision: itself when it already does, else a second object over the same row (one per loaded
  # revision), so every reader keeps the revision it asked for.
  def on_revision(wanted)
    return self if wanted.nil? || stands_on?(wanted)

    held = wanted.association(:trip).target
    held&.stands_on?(wanted) ? held : clone.stand_on(wanted)
  end

  # This trip as a run has it; the run's revision is only read when needed.
  def for_run(run) = clone.tap { it.follow(run) }

  def follow(run)
    @revision = nil
    @run = run
  end

  def stands_on?(wanted) = @revision.equal?(wanted) || (!@revision.nil? && !wanted.id.nil? && @revision.id == wanted.id)

  # Makes this object read and write the revision from now on.
  def stand_on(wanted)
    @run = nil
    @revision = wanted
    @chosen = true
    wanted.association(:trip).inversed_from(self)
    self
  end

  # Reads the same revision again when it stands on one that is not today's.
  def reload(*)
    chosen = @run ? @run.trip_revision_id : @chosen && @revision&.id
    @run = nil
    @revision = nil
    super
    @revision = trip_revisions.find { it.id == chosen } if chosen
    self
  end

  private

  # The revision's errors are the trip's, as they are (ErrorFields names their fields by the model they came from) and in
  # its order: its rows' ("stops[0].name") are checked first, then its own rules (Trip declares revision_rules where those belong).
  def revision_rows
    trip_revision.valid?
    errors.objects.concat(row_errors)
  end

  def revision_rules
    errors.objects.concat(trip_revision.errors.objects.drop(row_errors.size))
  end

  def row_errors = trip_revision.errors.objects.take_while { it.attribute.to_s.match?(/[\[.]/) }

  # The first revision starts with the trip (it covers every date before the next one, whatever its date says).
  def start_revision
    return if starts_on.nil? || trip_revision.valid_from == starts_on || !trip_revision.normal?
    return if trip_revision.persisted? && trip_revisions.any? { it.normal? && it.id != trip_revision.id && it.valid_from <= [ starts_on, trip_revision.valid_from ].max }

    trip_revision.valid_from = starts_on
  end

  # An edit of the revision alone moves the trip's lock_version too: two people saving it do not overwrite each other.
  def count_revision_as_a_change
    self.updated_at = Time.current if persisted? && @revision&.has_changes_to_save?
  end

  def save_revision
    return unless @revision

    fresh = @revision.new_record?
    @revision.trip_id = id
    @revision.save!(validate: false)
    association(:trip_revisions).reset if fresh
  end
end
