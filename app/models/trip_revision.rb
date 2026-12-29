# How a trip runs from a date on (V9-R2): its times, days, route, timings, vehicles, notes and prices, and the rows that
# hold them. `trips` keeps what is the same on every date (who it is for, its name, its series, the terms with the client).
# - In force from `valid_from` until the day before the next revision (Trip#revision_on). `one_day`: on that date only, and
#   the revision before it comes back the day after.
# - `superseded_at`: replaced on its own first day, after its first runs had started. It keeps those runs, no other date.
# - A stored run points at its revision (`trip_occurrences.trip_revision_id`), so what it shows never changes afterwards.
# - A timing / stop keeps one id over every revision: its line (TripRunLine, TripStopLine), what the API and everything
#   outside the trip use. The rows here have their own ids.
# Code reads and writes these fields on the trip (`trip.start_time`, `trip.stops`; TripShape), which stands on one revision:
# Trip#on(date) for a date, `run.trip` for a run. Times are minutes after midnight ("HH:MM" accepted); end_time passes 1440
# when the trip ends after midnight.
# == Schema Information
#
# Table name: trip_revisions
# Database name: primary
#
#  id                      :bigint           not null, primary key
#  airport_direction       :string
#  days                    :integer          default([]), not null, is an Array
#  direction               :string
#  end_source              :string
#  end_time                :integer          not null
#  flight_city             :string
#  flight_number           :string
#  flight_time             :integer
#  hourly_rate             :boolean          default(FALSE), not null
#  hours                   :decimal(5, 2)
#  luggage_cabin           :integer          default(0), not null
#  luggage_extra_large     :integer          default(0), not null
#  luggage_large           :integer          default(0), not null
#  luggage_medium          :integer          default(0), not null
#  luggage_on              :boolean          default(FALSE), not null
#  luggage_oversized       :integer          default(0), not null
#  meet_and_greet          :boolean          default(FALSE), not null
#  meet_and_greet_fee      :decimal(12, 2)   default(0.0), not null
#  notes                   :text
#  one_day                 :boolean          default(FALSE), not null
#  operator_cost           :decimal(12, 2)
#  operator_cost_basis     :string           default("run"), not null
#  operator_cost_way       :string           default("one"), not null
#  pax                     :integer          default(0), not null
#  price                   :decimal(12, 2)   default(0.0), not null
#  price_basis             :string           default("trip"), not null
#  price_by                :string           default("all"), not null
#  price_per               :string           default("route"), not null
#  price_set               :string           default("same"), not null
#  route_list_imported_at  :datetime
#  route_list_name         :string
#  school_time_estimated   :boolean          default(FALSE), not null
#  shuttle_return          :boolean          default(FALSE), not null
#  shuttle_separate_return :boolean          default(FALSE), not null
#  signboard_name          :string
#  start_time              :integer          not null
#  stop_times_set          :boolean          default(FALSE), not null
#  superseded_at           :datetime
#  terminal                :string
#  trip_value              :decimal(10, 2)   default(1.0), not null
#  trip_value_mode         :string           default("trips"), not null
#  trip_value_per          :string           default("run"), not null
#  trip_value_return       :decimal(10, 2)
#  trip_value_rounding     :string           default("up"), not null
#  valid_from              :date             not null
#  vehicles_count          :integer          default(1), not null
#  wait_minutes            :integer          default(0), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  company_id              :bigint           not null
#  created_by_id           :bigint
#  trip_id                 :bigint           not null
#
# Indexes
#
#  index_trip_revisions_on_company_id  (company_id)
#  index_trip_revisions_on_trip_id     (trip_id)
#  trip_revisions_one_per_day          (trip_id,valid_from) UNIQUE WHERE (one_day AND (superseded_at IS NULL))
#  trip_revisions_one_per_start        (trip_id,valid_from) UNIQUE WHERE ((NOT one_day) AND (superseded_at IS NULL))
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (trip_id => trips.id)
#
class TripRevision < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip
  include MinuteTime

  PRICE_COLUMNS = %w[price price_per price_set price_basis price_by hourly_rate meet_and_greet_fee trip_value trip_value_mode trip_value_rounding
                     trip_value_per trip_value_return operator_cost operator_cost_basis operator_cost_way].freeze
  COLUMNS = (%w[start_time end_time hours days pax luggage_on luggage_cabin luggage_medium luggage_large luggage_extra_large luggage_oversized
                vehicles_count notes airport_direction flight_number flight_time flight_city terminal wait_minutes meet_and_greet signboard_name
                shuttle_return shuttle_separate_return direction stop_times_set end_source school_time_estimated route_list_name
                route_list_imported_at] + PRICE_COLUMNS).freeze
  MAX_VEHICLES = 20
  # A shuttle picks its budget basis; the other recurring trips a period, else per trip.
  SHUTTLE_BUDGET_BASES = %w[run day month].freeze
  PERIOD_BUDGET_BASES = %w[day month].freeze
  # V8-C2: where an Ad Hoc / Charter end time came from: the drop-off time the user set, road time + boarding (the form),
  # or the rough guess (a stop not on the map). Other kinds end by their hours / timetable / stops: none.
  END_SOURCES = %w[set road guess].freeze
  BEFORE_ORDERS = %w[attendant_first standby_first].freeze
  # School Run: the first stop with a time starts the trip; the school's time ends it (AM), else the last time given;
  # an AM run without the school's time is estimated from the last pick-up (the form may send a road-time estimate).
  # Passengers = the students on its stops.
  SCHOOL_ARRIVAL_MINUTES = 10

  belongs_to :trip, inverse_of: :trip_revisions
  belongs_to :created_by, class_name: "User", optional: true

  # Before the stops go: a timing's times point at them.
  before_destroy { TripRunTime.where(trip_run_id: runs.select(:id)).delete_all }
  has_many :stops, -> { order(:direction, :position) }, class_name: "TripStop", dependent: :destroy, inverse_of: :trip_revision,
                   index_errors: :nested_attributes_order
  has_many :vehicle_requirements, class_name: "TripVehicleRequirement", dependent: :destroy, inverse_of: :trip_revision,
                                  index_errors: :nested_attributes_order
  has_many :vehicle_slots, -> { order(:slot_no) }, class_name: "TripVehicleSlot", dependent: :destroy, inverse_of: :trip_revision,
                           index_errors: :nested_attributes_order
  # V8-R1: the drives before / after the stops (standby, bus attendant pick-up / drop-off), one per kind.
  has_many :legs, -> { order(:position, :id) }, class_name: "TripLeg", dependent: :destroy, inverse_of: :trip_revision
  has_one :standby, class_name: "TripStandby", inverse_of: :trip_revision
  # V8-D3 School Run: Pick Up / Drop Off Bus Attendant (legs; a pick-up needs a drop-off).
  has_one :attendant_pickup, class_name: "TripAttendantPickup", inverse_of: :trip_revision
  has_one :attendant_dropoff, class_name: "TripAttendantDropoff", inverse_of: :trip_revision
  has_many :price_cells, class_name: "TripPriceCell", dependent: :delete_all, inverse_of: :trip_revision
  # validate: false: run errors are added to the trip as plain sentences (timetable_complete)
  has_many :runs, -> { order(:direction, :position) }, class_name: "TripRun", dependent: :destroy, inverse_of: :trip_revision, validate: false
  has_many :run_groups, class_name: "TripRunGroup", dependent: :destroy, inverse_of: :trip_revision

  accepts_nested_attributes_for :stops, :vehicle_requirements, :vehicle_slots, :runs, allow_destroy: true
  accepts_nested_attributes_for :standby, allow_destroy: true, update_only: true
  accepts_nested_attributes_for :attendant_pickup, :attendant_dropoff, allow_destroy: true, update_only: true

  enum :price_per, { route: "route", vehicle: "vehicle" }, prefix: :price_per, validate: true
  enum :price_set, { same: "same", each: "each" }, prefix: :price, validate: true
  enum :price_basis, { trip: "trip", day: "day", month: "month" }, prefix: :charge_per, validate: true
  enum :trip_value_mode, { trips: "trips", hours: "hours" }, prefix: :trip_value_by, validate: true
  enum :trip_value_rounding, { up: "up", down: "down" }, prefix: :round, validate: true
  # The Operator Budget (operator_cost) is per: a shuttle picks run / day / month; a Disposal priced per hour is per
  # hour; any other recurring trip picks trip / day / month; a one-off is per trip. Never paid by itself (Q4), but it is
  # copied onto runs on an operator's bus as their cost (run_operator_cost), except a shuttle's day / month budget, which
  # only pre-fills agreed pay.
  enum :operator_cost_basis, { run: "run", day: "day", month: "month", hour: "hour", trip: "trip" }, prefix: :operator_budget_per, validate: true
  # On a two-way trip (a shuttle with a return, or a trip with its return trip), what the budget covers.
  enum :operator_cost_way, { one: "one", both: "both" }, prefix: :operator_budget_covers, validate: true
  enum :airport_direction, { arrival: "arrival", departure: "departure" }, validate: { allow_nil: true }
  enum :price_by, { all: "all", direction: "direction", run: "run" }, prefix: :price_by, validate: true
  enum :trip_value_per, { run: "run", day: "day" }, prefix: :trip_value_per, validate: true
  enum :direction, { to_school: "to_school", home: "home" }, prefix: :heading, validate: { allow_nil: true }

  minute_time :start_time, :end_time, :flight_time
  normalizes :days, with: ->(v) { Array(v).compact_blank.map(&:to_i).uniq.sort }

  # Files still to copy for a revision just copied ([[from, to]] attachments): TripRevisions::Copy.
  attr_accessor :copied_files

  # What the rules below need from the trip itself.
  delegate :corporate_shuttle?, :ad_hoc?, :airport_transfer?, :disposal?, :school_run?, :dry_run?, :recurring?, :starts_on, :calendar_id, :pair_id,
           :skip_public_holidays, :school_calendar_ids, :company, to: :trip

  before_validation { self.company_id ||= trip&.company_id }
  before_validation :shuttle_times_from_first_run, if: :corporate_shuttle?
  before_validation :school_run_times, if: :school_run?
  before_validation :ad_hoc_stop_times, if: :ad_hoc?
  before_validation :clear_end_source, unless: :ad_hoc?
  before_validation :work_out_end_time
  before_save :clear_stale_paths
  before_save :order_legs_before
  before_save :estimate_attendant_dropoff

  validates :valid_from, presence: true
  # A shuttle's times come from its runs: with no run (or a run with errors) timetable_complete says what is wrong.
  validates :start_time, presence: { message: "Enter the start time: when the bus picks up at the first stop" },
                         numericality: { in: 0...1440, allow_nil: true }, if: :times_expected?
  validates :end_time, presence: { message: "Enter the end time, or a drop-off time if you set times at each stop" }, if: :times_expected?
  validates :hours, numericality: { greater_than: 0, message: "Enter the duration: how many hours the bus is needed" }, if: :disposal?
  validates :vehicles_count, numericality: { only_integer: true, in: 1..MAX_VEHICLES }
  validates :pax, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :price, :meet_and_greet_fee, numericality: { greater_than_or_equal_to: 0 }
  validates :flight_city, length: { maximum: 80 }
  validates :trip_value, numericality: { greater_than_or_equal_to: 0 }
  validates :wait_minutes, numericality: { greater_than: 0, message: "Enter how many minutes the driver waits after the flight lands" }, if: -> { airport_transfer? && arrival? }
  validates :airport_direction, presence: true, if: :airport_transfer?
  validate :end_differs_from_start
  validate :route_complete
  validate :vehicles_complete
  validate :timetable_complete, if: :corporate_shuttle?
  validate :stop_times_in_order, if: :ad_hoc?
  validate :dry_run_complete, if: :dry_run?
  validate :attendant_legs_valid
  validates :end_source, inclusion: { in: END_SOURCES, message: "Pick where the end time comes from: set, road or guess" }, allow_nil: true
  validate :end_set_needs_drop_off_time, if: :ad_hoc?
  validates :operator_cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :operator_cost_basis, inclusion: { in: SHUTTLE_BUDGET_BASES, message: "Pick how the shuttle budget counts: per run, per day or per month" },
                                  if: :corporate_shuttle?
  validates :direction, presence: true, if: :school_run?

  scope :normal, -> { where(one_day: false, superseded_at: nil) }

  # In force on its dates: not a one-day change, not replaced.
  def normal? = !one_day? && superseded_at.nil?

  # Of rows (or revisions) in date order, the one in force on the date: the latest start on or before it, else the first.
  # One-day revisions are the caller's business (Trip#revision_on).
  def self.in_force(rows, date)
    dated = rows.select { (block_given? ? yield(it) : it).normal? }
    dated = rows if dated.empty?
    from = ->(row) { (block_given? ? yield(row) : row).valid_from }
    dated.select { from.(it) <= date }.max_by(&from) || dated.min_by(&from)
  end

  # The API and every service name a stop and a timing by its line, so a form opened on one revision saves into another.
  def stops_attributes=(list)
    super(with_row_ids(list, stops))
  end

  def runs_attributes=(list)
    super(with_row_ids(list, runs))
  end

  # The trip, standing on this revision.
  def trip = super&.on_revision(self)

  def stops_in(direction)
    kept = stops.reject(&:marked_for_destruction?).sort_by(&:position)
    return kept.select { |s| s.direction == 1 } if direction == 1

    shuttle_separate_return? ? kept.select { |s| s.direction == 2 } : kept.select { |s| s.direction == 1 }.reverse
  end

  def kept_runs = runs.reject(&:marked_for_destruction?)
  def pick_up = stops.find { |s| s.direction == 1 }
  def drop_off = stops.reverse.find { |s| s.direction == 1 }
  def outbound_stops = stops.select { |s| s.direction == 1 }
  def luggage_total = luggage_cabin + luggage_medium + luggage_large + luggage_extra_large + luggage_oversized

  # V8-D3: which comes first before the stops when both the attendant's pick-up and the standby are away from the first
  # stop (the order is the legs' `position`; on a tie the attendant first). Asked only then; otherwise attendant_first.
  def before_order
    return @before_order if @before_order

    pickup = attendant_pickup
    pickup && standby && standby.position < pickup.position ? "standby_first" : "attendant_first"
  end

  def before_order=(value)
    @before_order = value.presence
  end

  # The amount Who Do You Bill? shares out (prototype party.js ptTotal): the price for the whole route (each vehicle's
  # own price added up, or the price per vehicle times the vehicles).
  def client_price_total
    n = vehicles_count.to_i
    if price_each? && n > 1
      vehicle_slots.reject(&:marked_for_destruction?).sum { it.price.to_d }
    else
      price.to_d * (price_per_vehicle? ? [ n, 1 ].max : 1)
    end.round(2)
  end

  # The budget a run on an operator's bus gets as its cost when no pay is agreed (pricing.spread): per hour is times the
  # run's minutes; per month is shared over the run days of one reference month (budget_month_days), so every run costs
  # the same; a budget for both ways of a two-way trip is halved. nil for a shuttle's per day / month budget.
  def run_operator_cost(minutes = end_time - start_time)
    return nil unless operator_cost
    return nil if corporate_shuttle? && operator_cost_basis.in?(PERIOD_BUDGET_BASES)
    return (operator_cost * minutes / 60).round(2) if operator_budget_per_hour?

    days = operator_budget_per_month? ? budget_month_days : 1
    (operator_cost / (days * budget_ways)).round(2)
  end

  # The budget as agreed pay for the Assign page would be entered (nil without one): a shuttle's one way day / month
  # budget is doubled when the shuttle runs both directions; on a two-way pair each trip gets its half of a both ways one.
  def budget_as_agreed_pay
    return nil unless operator_cost
    return (operator_cost / budget_ways).round(2) unless corporate_shuttle?

    both = operator_budget_covers_one? && shuttle_return? && operator_cost_basis.in?(PERIOD_BUDGET_BASES)
    both ? operator_cost * 2 : operator_cost
  end

  # V8-C2: whether the request sent these (ad_hoc_stop_times / end_set_needs_drop_off_time tell an old form apart).
  def stop_times_set=(value)
    @stop_times_set_given = true
    super
  end

  def end_source=(value)
    @end_source_given = true
    super
  end

  def changes_applied
    super
    @stop_times_set_given = @end_source_given = nil
  end

  private

  # The sent rows with this revision's own ids; a line it does not have = not found, as an unknown id always was.
  def with_row_ids(list, rows)
    list = list.to_h if list.respond_to?(:permitted?)
    list = list.values if list.is_a?(Hash) && !list.key?("id") && !list.key?(:id)
    Array.wrap(list).map do |attrs|
      line = (attrs[:id] || attrs["id"]).presence or next attrs

      row = rows.find { it.line_id == line.to_i } || raise(ActiveRecord::RecordNotFound, "Couldn't find #{rows.klass} with ID=#{line} for Trip with ID=#{trip_id}")
      attrs.merge(id: row.id)
    end
  end

  # V7-R6: a stop moved, added, removed or reordered clears the road pins of each leg it changed (its own and the stop
  # before it), unless the same edit sent new pins for that leg. Each direction's stops are one route.
  def clear_stale_paths
    return unless association(:stops).loaded?
    return if stops.none? { it.new_record? || it.marked_for_destruction? || it.changed? }

    [ 1, 2 ].each do |dir|
      now = stops.select { it.direction == dir && !it.marked_for_destruction? }.sort_by(&:position)
      old = stops.select { it.persisted? && it.direction_in_database == dir }.sort_by(&:position_in_database)
      RoutePath.clear_stale(now, RoutePath.legs(old, read: :in_database))
    end
  end

  # 2 when this trip is one of a pair and its budget is for both ways together (never per hour; a shuttle is one trip).
  def budget_ways
    !corporate_shuttle? && !operator_budget_per_hour? && operator_budget_covers_both? && pair_id ? 2 : 1
  end

  # Run days a per month budget covers (the form's schMxRef): the first full month from the start date, by the trip's
  # weekdays, calendar and public holidays. The end date does not shorten it (a month budget is for a whole month).
  def budget_month_days
    key = [ starts_on, days, calendar_id, school_calendar_ids, skip_public_holidays ]
    @budget_month_days = nil unless @budget_month_key == key
    @budget_month_key = key
    @budget_month_days ||= begin
      month = starts_on.day == 1 ? starts_on : starts_on.next_month.beginning_of_month
      context = Calendars::Context.for(company, from: month, to: month)
      count = (month..month.end_of_month).count { context.pattern_runs_on?(trip, it, days:) }
      [ count, 1 ].max
    end
  end

  # Disposal ends after its hours; an end at or before the start means the next day.
  def work_out_end_time
    return if start_time.nil?

    self.end_time = start_time + (hours.to_f * 60).round if disposal? && hours.to_f.positive?
    self.end_time += 1440 if end_time && end_time < start_time
  end

  # A shuttle's start and end are its first run's (Direction 1, first timing).
  def shuttle_times_from_first_run
    first = kept_runs.each { |r| r.valid? if r.times_input }.min_by { |r| [ r.direction, r.position ] }
    return unless first&.start_time

    self.start_time = first.start_time
    self.end_time = first.end_time
  end

  def timetable_complete
    errors.add(:runs, "Add at least one shuttle trip time") if kept_runs.empty?
    errors.add(:shuttle_return, "Turn on the return direction, or remove the Direction 2 runs") if !shuttle_return? && kept_runs.any? { |r| r.direction == 2 }
    if shuttle_separate_return? && stops_in(2).size < 2
      errors.add(:stops, "Return stops: enter the first and last stop")
    end
    kept_runs.reject(&:valid?).each { |r| r.errors.each { |e| errors.add(:runs, e.message) } }
  end

  def school_run_times
    out = outbound_stops.reject(&:marked_for_destruction?).sort_by(&:position)
    times = out.map(&:scheduled_time)
    known = times.compact
    if known.any?
      self.start_time = known.first
      if times.last
        self.end_time = times.last
        self.school_time_estimated = false
      else
        self.end_time = known.last + SCHOOL_ARRIVAL_MINUTES if end_time.nil? || end_time <= known.last
        self.school_time_estimated = heading_to_school?
      end
    end
    count = out.sum { |s| s.students.reject(&:marked_for_destruction?).size }
    self.pax = [ count, pax.to_i ].max if count.positive?
  end

  # Ad Hoc / Charter "Set times at each stop" (V8-C2). Stop 1's time and Start are one value: each fills the other (a
  # changed Start moves stop 1, else stop 1's time is the start). A drop-off time is the end (end_source set) and wins
  # over any end_time sent. A form that sends stop times without stop_times_set turns it on; stop_times_set false clears
  # them. Middle stops may have no time. Checked in stop_times_in_order.
  def ad_hoc_stop_times
    out = outbound_in_order
    self[:stop_times_set] = true if !@stop_times_set_given && !stop_times_set? && out.any?(&:scheduled_time)
    out.each { it.scheduled_time = nil } unless stop_times_set?
    first = out.first
    if stop_times_set? && first
      if first.scheduled_time.nil? || (first.persisted? && !first.scheduled_time_changed? && start_time_changed?)
        first.scheduled_time = start_time && start_time % 1440
      else
        self.start_time = first.scheduled_time
      end
    end
    if drop_off_time_set?
      self.end_time = timed_stops.last[1]
      self[:end_source] = "set"
    elsif end_source == "set" && !@end_source_given
      self[:end_source] = nil # the drop-off time was cleared: the form works the end out again
    end
  end

  def drop_off_time_set?
    out = outbound_in_order
    stop_times_set? && out.size > 1 && !out.last.scheduled_time.nil?
  end

  # Only Ad Hoc / Charter has Set times at each stop and an end source.
  def clear_end_source
    self[:stop_times_set] = false
    self[:end_source] = nil
  end

  def end_set_needs_drop_off_time
    return unless end_source == "set" && !drop_off_time_set?

    errors.add(:end_source, :drop_off_time_needed, message: "Set the time at the drop-off, or let the end time be worked out")
  end

  # Prototype schSaveTrip: each time must be after the one before it (the start for stop 2); a time 12 h or more back is
  # the next day. One error per stop, on that stop's time (stops_attributes[n].scheduled_time).
  def stop_times_in_order
    return unless stop_times_set?

    timed = timed_stops
    return if timed.empty?

    out = outbound_in_order
    timed.each_cons(2) do |(a, at), (b, bt)|
      next if bt > at

      text = "Stop #{out.index(b) + 1} is at #{TimeText.hm(b.scheduled_time)}, not after stop #{out.index(a) + 1} at #{TimeText.hm(a.scheduled_time)}. " \
             "Change one of the times"
      errors.import(ActiveModel::Error.new(b, :scheduled_time, :stop_time_order, message: text),
                    attribute: :"stops[#{stop_error_index(b)}].scheduled_time")
    end
    errors.add(:stops, "The stop times run over 24 hours from the pick-up. Check the times") if timed.last[1] - timed.first[1] >= 1440
  end

  # The stop's index as the form sent the stops (index_errors: :nested_attributes_order).
  def stop_error_index(stop) = (association(:stops).nested_attributes_target || stops.to_a).index(stop) || stops.to_a.index(stop)

  def outbound_in_order = outbound_stops.reject(&:marked_for_destruction?).sort_by(&:position)

  # [[stop, minute]] for outbound stops with a time, in travel order. A time that goes back 12 hours or more from the one
  # before is the next day (23:40 then 00:10 = 1450); a smaller step back stays as it is, so it shows as going back.
  def timed_stops
    day = 0
    prev = nil
    outbound_in_order.select(&:scheduled_time).map do |s|
      day += 1440 if prev && s.scheduled_time + day <= prev - 720
      prev = s.scheduled_time + day
      [ s, prev ]
    end
  end

  def end_differs_from_start
    return unless start_time && end_time && end_time == start_time

    errors.add(:end_time, "The trip starts and ends at #{TimeText.hm(start_time % 1440)}. Set a different end time")
  end

  def route_complete
    kept = stops.reject(&:marked_for_destruction?)
    errors.add(:stops, "Two stops have the same place in the order. Move one and save again") if kept.map { |s| [ s.direction, s.position ] }.uniq.size < kept.size
    out = kept.select { |s| s.direction == 1 }
    errors.add(:stops, :required, message: "Enter the pick-up: stop 1 on the route is empty") if out.empty?
    errors.add(:stops, :required, message: "Enter the drop-off: the last stop on the route is empty") if !disposal? && !dry_run? && out.size < 2
  end

  def vehicles_complete
    reqs = vehicle_requirements.reject(&:marked_for_destruction?)
    errors.add(:vehicle_requirements, :required, message: "Enter how many vehicles are needed, 1 or more") if reqs.empty?
    slots = vehicle_slots.reject(&:marked_for_destruction?)
    if (over = slots.find { |s| s.slot_no > vehicles_count })
      errors.add(:vehicle_slots, "Vehicle #{over.slot_no} is more than the #{vehicles_count} needed. Remove it, or raise the number of vehicles")
    end
    errors.add(:vehicle_slots, "The same vehicle row is on the list twice. Remove one") if slots.map(&:slot_no).uniq.size < slots.size
  end

  # A dry run is a one-off trip on our own or a managed bus, with nobody on board.
  def dry_run_complete
    errors.add(:days, "A dry run is a one-off trip: clear the repeat days") if recurring?
    if vehicle_slots.reject(&:marked_for_destruction?).any? { it.vehicle&.ownership == "external" }
      errors.add(:vehicle_slots, "A dry run goes on our own bus or a managed bus. Pick one of those")
    end
    errors.add(:stops, "A dry run has no passengers. Remove the students from the stops") if stops.reject(&:marked_for_destruction?).any? { |s| s.students.reject(&:marked_for_destruction?).any? }
  end

  def times_expected? = !corporate_shuttle? || (kept_runs.any? && kept_runs.all?(&:valid?))

  # V8-D3: legs before the stops in the order picked (positions 0 and 1).
  def order_legs_before
    return unless @before_order && BEFORE_ORDERS.include?(@before_order)

    first, second = @before_order == "standby_first" ? [ standby, attendant_pickup ] : [ attendant_pickup, standby ]
    first.position = 0 if first
    second.position = 1 if second
  end

  # The drop-off's "about" time when none is entered: end + the drive from the last stop (never judges the driver late).
  def estimate_attendant_dropoff
    drop = attendant_dropoff
    return if drop.nil? || drop.marked_for_destruction?

    last = stops.reject(&:marked_for_destruction?).select { it.lat && it.lng }.max_by(&:position)
    drop.time_estimated = drop.estimate(last && [ last.lat.to_f, last.lng.to_f ], end_time)
  end

  def attendant_legs_valid
    pickup = attendant_pickup unless attendant_pickup&.marked_for_destruction?
    drop = attendant_dropoff unless attendant_dropoff&.marked_for_destruction?
    if @before_order && BEFORE_ORDERS.exclude?(@before_order)
      errors.add(:before_order, :inclusion, message: "Pick Attendant, Then Standby or Standby, Then Attendant")
    end
    return unless pickup || drop

    unless school_run?
      return errors.add(:attendant_pickup, :school_run_only, message: "Only a School Run picks up or drops off a bus attendant. Turn it off")
    end
    return unless pickup && !drop

    errors.add(:attendant_dropoff, :required, message: "Pick Up Bus Attendant is on, so the drop-off is needed too. Turn on Drop Off Bus Attendant")
  end
end
