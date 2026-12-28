# == Schema Information
#
# Table name: trips
# Database name: primary
#
#  id                       :bigint           not null, primary key
#  airport_direction        :string
#  approved_riders_only     :boolean          default(FALSE), not null
#  booking_ref              :string
#  business_unit            :string
#  charge_no_school_days    :boolean          default(TRUE), not null
#  color                    :string
#  commission_kind          :string
#  commission_value         :decimal(12, 2)
#  contractor_app_android   :string
#  contractor_app_ios       :string
#  contractor_app_name      :string
#  contractor_contact_name  :string
#  contractor_contact_phone :string
#  days                     :integer          default([]), not null, is an Array
#  direction                :string
#  discarded_at             :datetime
#  end_mode                 :string           default("none"), not null
#  end_source               :string
#  end_time                 :integer          not null
#  ends_on                  :date
#  flight_city              :string
#  flight_number            :string
#  flight_time              :integer
#  guest_is_requestor       :boolean          default(TRUE), not null
#  guest_name               :string
#  guest_phone              :string
#  head_count               :boolean          default(FALSE), not null
#  hourly_rate              :boolean          default(FALSE), not null
#  hours                    :decimal(5, 2)
#  is_return                :boolean          default(FALSE), not null
#  kind                     :string           not null
#  label                    :string
#  lock_version             :integer          default(0), not null
#  luggage_cabin            :integer          default(0), not null
#  luggage_extra_large      :integer          default(0), not null
#  luggage_large            :integer          default(0), not null
#  luggage_medium           :integer          default(0), not null
#  luggage_on               :boolean          default(FALSE), not null
#  luggage_oversized        :integer          default(0), not null
#  meet_and_greet           :boolean          default(FALSE), not null
#  meet_and_greet_fee       :decimal(12, 2)   default(0.0), not null
#  no_fixed_bus             :boolean          default(FALSE), not null
#  notes                    :text
#  occurrence_count         :integer
#  operator_cancel_rule     :string           default("done"), not null
#  operator_cost            :decimal(12, 2)
#  operator_cost_basis      :string           default("run"), not null
#  operator_cost_way        :string           default("one"), not null
#  paid_months_mode         :string           default("all"), not null
#  pax                      :integer          default(0), not null
#  payer_split_by           :string
#  price                    :decimal(12, 2)   default(0.0), not null
#  price_basis              :string           default("trip"), not null
#  price_by                 :string           default("all"), not null
#  price_per                :string           default("route"), not null
#  price_set                :string           default("same"), not null
#  project                  :string
#  requestor_email          :string
#  requestor_name           :string
#  requestor_phone          :string
#  require_contractor_app   :boolean          default(FALSE), not null
#  return_billing           :string
#  route_color              :string(7)
#  route_label              :string(32)
#  route_list_imported_at   :datetime
#  route_list_name          :string
#  route_tags               :string           default([]), not null, is an Array
#  school_time_estimated    :boolean          default(FALSE), not null
#  seat_reservation         :boolean          default(FALSE), not null
#  service_for              :string
#  shuttle_return           :boolean          default(FALSE), not null
#  shuttle_separate_return  :boolean          default(FALSE), not null
#  signboard_name           :string
#  skip_public_holidays     :boolean          default(TRUE), not null
#  start_time               :integer          not null
#  starts_on                :date             not null
#  stop_times_set           :boolean          default(FALSE), not null
#  students_purged_at       :datetime
#  subcontracted            :boolean          default(FALSE), not null
#  terminal                 :string
#  title                    :string           not null
#  trip_no                  :bigint           not null
#  trip_no_count            :integer          default(1), not null
#  trip_no_from             :date             not null
#  trip_value               :decimal(10, 2)   default(1.0), not null
#  trip_value_mode          :string           default("trips"), not null
#  trip_value_per           :string           default("run"), not null
#  trip_value_return        :decimal(10, 2)
#  trip_value_rounding      :string           default("up"), not null
#  unpaid_month_share       :integer          default(50), not null
#  unpaid_months            :integer          default([]), not null, is an Array
#  vehicles_count           :integer          default(1), not null
#  wait_minutes             :integer          default(0), not null
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  booking_trip_id          :bigint
#  calendar_id              :bigint
#  client_id                :bigint
#  client_site_id           :bigint
#  company_id               :bigint           not null
#  created_by_id            :bigint
#  pair_id                  :bigint
#  partner_app_id           :bigint
#
# Indexes
#
#  index_trips_on_booking_trip_id                       (booking_trip_id)
#  index_trips_on_calendar_id                           (calendar_id)
#  index_trips_on_client_id                             (client_id)
#  index_trips_on_client_site_id                        (client_site_id)
#  index_trips_on_company_id                            (company_id)
#  index_trips_on_company_id_and_kind                   (company_id,kind)
#  index_trips_on_company_id_and_starts_on_and_ends_on  (company_id,starts_on,ends_on)
#  index_trips_on_company_id_and_trip_no                (company_id,trip_no) UNIQUE
#  index_trips_on_created_by_id                         (created_by_id)
#  index_trips_on_discarded_at                          (discarded_at)
#  index_trips_on_pair_id                               (pair_id)
#  index_trips_on_partner_app_id                        (partner_app_id)
#  index_trips_on_route_tags                            (route_tags) USING gin
#
# Foreign Keys
#
#  fk_rails_...  (booking_trip_id => booking_trips.id)
#  fk_rails_...  (calendar_id => calendars.id)
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (client_site_id => client_sites.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (pair_id => trips.id)
#  fk_rails_...  (partner_app_id => partner_apps.id)
#
# A trip template, one-off or recurring. Its runs on each date and vehicle are occurrences (Phase 4).
# Times are minutes after midnight ("HH:MM" accepted); end_time passes 1440 when the trip ends after midnight.
class Trip < ApplicationRecord
  include TenantScoped
  audited
  has_associated_audits
  include Discard::Model
  include MinuteTime
  include TagList

  KIND_NAMES = {
    "ad_hoc" => "Ad Hoc / Charter", "corporate_shuttle" => "Corporate Shuttle", "airport_transfer" => "Airport Transfer",
    "disposal" => "Disposal", "school_run" => "School Run", "dry_run" => "Dry Run"
  }.freeze
  # Trip numbers kept for a series that never ends (one per day, about 10 years).
  NEVER_BLOCK_DAYS = 3653
  MAX_VEHICLES = 20
  MAX_ATTACHMENTS = 10
  # Everything the trip form and drawer show, loaded at once.
  FULL_INCLUDES = [ :client, { parties: :client }, :partner_app, :pair, :standby, :attachments, :run_groups, { dry_run: :source_trip },
                    { stops: %i[photos students], vehicle_slots: :vehicle, vehicle_requirements: :vehicle_type, standby: :photos, attendant_pickup: :photos, attendant_dropoff: :photos,
                      runs: [ :times, { slots: :vehicle }, { trip: :stops } ], price_cells: :trip_run } ].freeze
  WEEKDAYS = (0..6).freeze

  # An edit shows on runs that have not started today and tomorrow (the Driver app's Drive tabs, the Convoy App's live
  # screens): their watchers and drivers hear about it (Realtime). Later runs are read when opened; Sync reports the runs it rewrites.
  after_update_commit do
    today = Time.zone.today
    Realtime.runs_changed(TripOccurrence.where(trip_id: id, date: today..today + 1).where(started_at: nil).visible)
  end

  # Every trip has a client except a Dry Run, where it is optional (Q5; CHECK trips_client_unless_dry_run).
  belongs_to :client, optional: true
  belongs_to :client_site, optional: true
  belongs_to :calendar, optional: true
  # The main contractor's app the driver must use (Require Main Contractor App > Which App); cleared when the switch is off.
  belongs_to :partner_app, optional: true
  belongs_to :booking_trip, optional: true, inverse_of: :scheduler_trips
  belongs_to :pair, class_name: "Trip", optional: true
  belongs_to :created_by, class_name: "User", optional: true

  # V7-R1: who the trip is for and who is billed (client, End Customer, schools); written only by sync_parties.
  # validate: false: party errors are added to the trip under client / client_end_customer / schools (parties_valid).
  # Declared before stops: autosave writes the rows first, so a stop / student can point at a school row added in the
  # same save (V7-G2).
  has_many :parties, -> { order(:position, :id) }, class_name: "TripParty", dependent: :delete_all, inverse_of: :trip,
                     autosave: true, validate: false
  has_many :stops, -> { order(:direction, :position) }, class_name: "TripStop", dependent: :destroy, inverse_of: :trip,
                   index_errors: :nested_attributes_order
  has_many :vehicle_requirements, class_name: "TripVehicleRequirement", dependent: :destroy, inverse_of: :trip,
                                  index_errors: :nested_attributes_order
  has_many :vehicle_slots, -> { order(:slot_no) }, class_name: "TripVehicleSlot", dependent: :destroy, inverse_of: :trip,
                           index_errors: :nested_attributes_order
  # V8-R1: the drives before / after the stops (standby, bus attendant pick-up / drop-off), one per kind.
  has_many :legs, -> { order(:position, :id) }, class_name: "TripLeg", dependent: :destroy, inverse_of: :trip
  has_one :standby, class_name: "TripStandby", inverse_of: :trip
  # V8-D3 School Run: Pick Up / Drop Off Bus Attendant (legs; a pick-up needs a drop-off).
  has_one :attendant_pickup, class_name: "TripAttendantPickup", inverse_of: :trip
  has_one :attendant_dropoff, class_name: "TripAttendantDropoff", inverse_of: :trip
  # A Dry Run's own details (purpose, photos asked, deadline, note); nil on every other kind.
  has_one :dry_run, class_name: "TripDryRun", dependent: :destroy, inverse_of: :trip
  has_attachments :attachments, profile: :document, limit: MAX_ATTACHMENTS, index_errors: :nested_attributes_order,
                                limit_message: "A trip takes up to #{MAX_ATTACHMENTS} files. Remove one, then add this file"
  # validate: false: run errors are added to the trip as plain sentences (timetable_complete)
  has_many :runs, -> { order(:direction, :position) }, class_name: "TripRun", dependent: :destroy, inverse_of: :trip,
                  validate: false
  has_many :run_groups, class_name: "TripRunGroup", dependent: :destroy
  has_many :price_cells, class_name: "TripPriceCell", dependent: :delete_all
  has_many :route_list_versions, -> { order(:valid_until) }, dependent: :destroy
  has_many :assignments, -> { order(:effective_from, :id) }, class_name: "TripAssignment", dependent: :destroy
  has_many :time_changes, -> { order(:effective_from, :id) }, class_name: "TripTimeChange", dependent: :destroy
  has_many :occurrences, class_name: "TripOccurrence", dependent: :delete_all

  enum :kind, KIND_NAMES.keys.index_by(&:itself), validate: true
  enum :end_mode, { none: "none", never: "never", date: "date", count: "count" }, prefix: :ends, validate: true
  enum :price_per, { route: "route", vehicle: "vehicle" }, prefix: :price_per, validate: true
  enum :price_set, { same: "same", each: "each" }, prefix: :price, validate: true
  enum :price_basis, { trip: "trip", day: "day", month: "month" }, prefix: :charge_per, validate: true
  enum :trip_value_mode, { trips: "trips", hours: "hours" }, prefix: :trip_value_by, validate: true
  enum :trip_value_rounding, { up: "up", down: "down" }, prefix: :round, validate: true
  enum :operator_cancel_rule, { done: "done", full: "full" }, prefix: :operator_paid, validate: true
  # The Operator Budget (operator_cost) is per: a shuttle picks run / day / month; a Disposal priced per hour is per
  # hour; any other recurring trip picks trip / day / month; a one-off is per trip. Never paid by itself (Q4), but it is
  # copied onto runs on an operator's bus as their cost (run_operator_cost), except a shuttle's day / month budget, which
  # only pre-fills agreed pay.
  enum :operator_cost_basis, { run: "run", day: "day", month: "month", hour: "hour", trip: "trip" }, prefix: :operator_budget_per, validate: true
  # On a two-way trip (a shuttle with a return, or a trip with its return trip), what the budget covers.
  enum :operator_cost_way, { one: "one", both: "both" }, prefix: :operator_budget_covers, validate: true
  SHUTTLE_BUDGET_BASES = %w[run day month].freeze
  PERIOD_BUDGET_BASES = %w[day month].freeze
  enum :airport_direction, { arrival: "arrival", departure: "departure" }, validate: { allow_nil: true }
  enum :price_by, { all: "all", direction: "direction", run: "run" }, prefix: :price_by, validate: true
  enum :trip_value_per, { run: "run", day: "day" }, prefix: :trip_value_per, validate: true
  enum :direction, { to_school: "to_school", home: "home" }, prefix: :heading, validate: { allow_nil: true }
  enum :paid_months_mode, { all: "all", some: "some", part: "part" }, prefix: :paid_months, validate: true
  enum :return_billing, { two_way: "two_way", one_way: "one_way" }, prefix: :billed, validate: { allow_nil: true }
  # V7-G1: commission we pay the transport-company client when its End Customer is billed: an amount (per trip / day /
  # month, like the price) or a percent of the price before GST; GST included (Trips::Commission).
  enum :commission_kind, { amount: "amount", percent: "percent" }, prefix: :commission, validate: { allow_nil: true }
  # V7-G2 Who Do You Bill?: with 2+ billed parties on a School Run, their share_value is an amount (adding up to the Client
  # Price) or a percent (adding up to 100); null otherwise.
  enum :payer_split_by, { amount: "amount", percent: "percent" }, prefix: :split_by, validate: { allow_nil: true }
  # V7-G1 Bill To: who gets the invoice when the trip has an End Customer (the billed trip_parties row, no column).
  BILL_TO = %w[client end_customer].freeze

  minute_time :start_time, :end_time, :flight_time

  accepts_nested_attributes_for :stops, :vehicle_requirements, :vehicle_slots, :attachments, :runs, allow_destroy: true
  accepts_nested_attributes_for :standby, allow_destroy: true, update_only: true
  accepts_nested_attributes_for :attendant_pickup, :attendant_dropoff, allow_destroy: true, update_only: true
  accepts_nested_attributes_for :dry_run, update_only: true

  normalizes :days, with: ->(v) { Array(v).compact_blank.map(&:to_i).uniq.sort }
  tag_list :route_tags

  # Corporate Shuttle Route Label colours (the HTML's swatches, key => hex); Yellow takes dark text, the rest white.
  ROUTE_COLORS = { "teal" => "#007A80", "blue" => "#3267D6", "purple" => "#7B4BC0", "orange" => "#C25E00", "green" => "#1E8E3E",
                   "red" => "#D93025", "pink" => "#AD1457", "yellow" => "#F9AB00", "slate" => "#5F6B70", "black" => "#212121" }.freeze
  DEFAULT_ROUTE_COLOR = ROUTE_COLORS.fetch("teal")
  DARK_TEXT_ROUTE_COLORS = [ ROUTE_COLORS.fetch("yellow") ].freeze
  normalizes :requestor_phone, :guest_phone, :contractor_contact_phone, with: PhoneNormalizer::FREE
  normalizes :route_label, with: ->(v) { v.to_s.strip.presence }
  normalizes :route_color, with: ->(v) { v.to_s.strip.upcase.presence }

  # Shuttle price table from the form: [{row: "all"|"d1"|"d1r0", col: "all"|"1", amount}] (written by Trips::Timetable).
  attr_accessor :price_cells_input

  def price_table=(cells)
    self.price_cells_input = Array(cells.respond_to?(:values) && !cells.is_a?(Array) ? cells.values : cells).map { |c| c.to_h.symbolize_keys }
  end

  # V7-R1: the End Customer is its party row (role end_customer); these keep the trip's own field for the form, the
  # trip JSON, bookings and seeds. Applied to the rows by sync_parties.
  # V7-G2: on a sub-contracted School Run the End Customer is its first school.
  def client_end_customer_id
    return @end_customer_id if @end_customer_given
    return school_list.first&.dig(:client_id) if school_run? && subcontracted?

    end_customer_party&.client_id
  end

  def client_end_customer
    if !@end_customer_given && school_run? && subcontracted?
      id = client_end_customer_id
      return id && (school_parties.find { it.client_id == id }&.client || Client.find_by(id:))
    end
    return end_customer_party&.client unless @end_customer_given

    @end_customer ||= @end_customer_id && Client.find_by(id: @end_customer_id)
  end

  def client_end_customer_id=(id)
    @end_customer_given = true
    @end_customer_id = id.presence&.to_i
    @end_customer = nil
  end

  def client_end_customer=(client)
    self.client_end_customer_id = client&.id
    @end_customer = client
  end

  def reload(*)
    @bill_to = nil
    @schools_input = @payers_input = @schools_synced = nil
    @end_customer_given = false
    @end_customer = nil
    super
  end

  def end_customer_party = parties.find { it.end_customer? && !it.marked_for_destruction? }

  # V7-G2: a School Run's school rows in order.
  def school_parties = parties.reject(&:marked_for_destruction?).select(&:school?).sort_by(&:position)

  # V7-G2 trip form: the schools [{client_id, calendar_id, charge_no_school_days}] in order (under us the first one is
  # the trip's client; under a main contractor they are its End Customers), and who is billed [{client_id, share_value}]
  # (the main contractor and / or schools). Applied to the party rows by sync_parties; not sent = kept.
  def schools=(list)
    rows = Trip.list_input(list)
    @schools_input = rows.empty? ? nil : rows.map do |r|
      { client_id: r[:client_id].presence&.to_i, calendar_id: r[:calendar_id].presence&.to_i,
        charge_no_school_days: ActiveModel::Type::Boolean.new.cast(r[:charge_no_school_days]) != false }
    end
  end

  def payers=(list)
    @payers_input = Trip.list_input(list).map { |r| { client_id: r[:client_id].presence&.to_i, share_value: r[:share_value].presence&.to_d } }
  end

  # [{...}] from a JSON array or a multipart hash keyed "0", "1"…
  def self.list_input(list)
    list = list.to_unsafe_h if list.respond_to?(:to_unsafe_h)
    list = list.values if list.is_a?(Hash)
    Array(list).map { |r| (r.respond_to?(:to_unsafe_h) ? r.to_unsafe_h : r.to_h).symbolize_keys }
  end

  # The schools as {client_id, calendar_id, charge_no_school_days}: what the form sent, else the saved rows.
  def school_list
    return [] unless school_run?

    @schools_input || school_parties.map { { client_id: it.client_id, calendar_id: it.calendar_id, charge_no_school_days: it.charge_no_school_days } }
  end

  # V7-G2: a School Run serving 2+ schools runs on every day at least one of them is open, each by its own calendar
  # (prototype calendars.runsOn); nil = the trip's own calendar_id (every other trip, and a School Run with one school).
  def school_calendar_ids
    list = school_list
    list.size > 1 ? list.map { it[:calendar_id] } : nil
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

  # V7-R1: the parties Client Invoices bill (one today; V7-G1 / G2 bill the End Customer or split between schools).
  def billed_parties = parties.reject(&:marked_for_destruction?).select(&:billed?)

  # V7-G1 Bill To: "end_customer" when the End Customer row is billed, else "client". Set from the trip form; applied to
  # the party rows by sync_parties (switching back to the client clears the commission, as the prototype does).
  def bill_to = @bill_to || (end_customer_party&.billed? ? "end_customer" : "client")

  def bill_to=(value)
    @bill_to = value.presence&.to_s || "client"
  end

  def bills_end_customer? = bill_to == "end_customer" && end_customer_allowed? && client_end_customer_id.present?

  # End Customer, Bill To and commission belong to every kind except School Run and Dry Run (prototype parties.endOk).
  def end_customer_allowed? = !school_run? && !dry_run?

  # V8-C2: where an Ad Hoc / Charter end time came from: the drop-off time the user set, road time + boarding (the form),
  # or the rough guess (a stop not on the map). Other kinds end by their hours / timetable / stops: none.
  END_SOURCES = %w[set road guess].freeze

  before_validation :fill_defaults
  before_validation :shuttle_times_from_first_run, if: :corporate_shuttle?
  before_validation :school_run_times, if: :school_run?
  before_validation :ad_hoc_stop_times, if: :ad_hoc?
  before_validation :clear_end_source, unless: :ad_hoc?
  before_validation :work_out_end_time
  before_validation :work_out_last_date
  before_save :clear_stale_paths
  before_save :order_legs_before
  before_save :estimate_attendant_dropoff
  before_save :sync_parties
  before_save :link_stop_schools
  after_save { @schools_input = @payers_input = @schools_synced = nil }

  validates :title, presence: true
  validates :starts_on, presence: { message: "Pick the date of the trip" }
  validates :client, presence: { message: "Pick the client this trip is for, at the top of the form" }, unless: :dry_run?
  # A shuttle's times come from its runs: with no run (or a run with errors) timetable_complete says what is wrong.
  validates :start_time, presence: { message: "Enter the start time: when the bus picks up at the first stop" },
                         numericality: { in: 0...1440, allow_nil: true }, if: :times_expected?
  validates :end_time, presence: { message: "Enter the end time, or a drop-off time if you set times at each stop" }, if: :times_expected?
  validates :hours, numericality: { greater_than: 0, message: "Enter the duration: how many hours the bus is needed" }, if: :disposal?
  validates :vehicles_count, numericality: { only_integer: true, in: 1..MAX_VEHICLES }
  validates :pax, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :price, :meet_and_greet_fee, numericality: { greater_than_or_equal_to: 0 }
  validates :flight_city, length: { maximum: 80 }
  validates :route_label, length: { maximum: 32 }
  validates :route_color, inclusion: { in: ROUTE_COLORS.values, message: "Pick the route colour from the list" }, allow_nil: true
  validates :trip_value, numericality: { greater_than_or_equal_to: 0 }
  validates :wait_minutes, numericality: { greater_than: 0, message: "Enter how many minutes the driver waits after the flight lands" }, if: -> { airport_transfer? && arrival? }
  validates :airport_direction, presence: true, if: :airport_transfer?
  normalizes :contractor_app_name, :contractor_app_android, with: ->(v) { v.to_s.strip.presence }
  normalizes :contractor_app_ios, with: ->(v) { v.to_s.strip.delete_prefix("id").presence }
  before_validation :keep_contractor_app_only_when_required
  before_validation :sync_parties
  validates :contractor_app_name, length: { maximum: 80 }
  validates :contractor_app_android, format: { with: PartnerApp::PACKAGE_FORMAT, message: "%{value} is not an Android package name. Enter it like com.grab.driver" }, allow_nil: true
  validates :contractor_app_ios, format: { with: /\A\d{6,}\z/, message: "%{value} is not an iOS app ID. Enter the number in the App Store link, for example 1234567890" }, allow_nil: true
  validate :partner_app_active, if: -> { partner_app_id_changed? && partner_app }
  validate :end_differs_from_start
  validate :recurrence_complete
  validate :route_complete
  validate :vehicles_complete
  validate :belongs_to_client
  validate :parties_valid
  validate :bill_to_valid, if: -> { @bill_to }
  validate :schools_valid, if: :school_run?
  validates :commission_value, numericality: { greater_than: 0, message: "Enter the commission" }, if: :commission_kind
  validates :commission_value, numericality: { less_than_or_equal_to: 100, message: "Commission cannot be over 100%" }, if: :commission_percent?
  validate :subcontracted_needs_main_contractor, if: -> { subcontracted? && (subcontracted_changed? || client_id_changed?) }
  validate :timetable_complete, if: :corporate_shuttle?
  validate :dry_run_complete, if: :dry_run?
  validate :kind_kept_for_dry_run, on: :update
  validate :stop_times_in_order, if: :ad_hoc?
  validate :attendant_legs_valid
  validates :end_source, inclusion: { in: END_SOURCES, message: "Pick where the end time comes from: set, road or guess" }, allow_nil: true
  validate :end_set_needs_drop_off_time, if: :ad_hoc?
  validates :operator_cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :operator_cost_basis, inclusion: { in: SHUTTLE_BUDGET_BASES, message: "Pick how the shuttle budget counts: per run, per day or per month" },
                                  if: :corporate_shuttle?
  validates :direction, presence: true, if: :school_run?
  validates :unpaid_month_share, numericality: { only_integer: true, in: 0..100 }
  validate { errors.add(:unpaid_months, "An unpaid month is not a month of the year. Pick the months from the list") if unpaid_months.any? { |m| !m.to_i.between?(1, 12) } }
  validate { errors.add(:attachments, "A trip takes up to #{MAX_ATTACHMENTS} files. Remove one and save again") if attachments.to_a.count { !it.marked_for_destruction? } > MAX_ATTACHMENTS }

  TRIP_NO_START = 100_001

  # The Trip ID a trip saved now would get (read-only: reserves nothing).
  def self.next_trip_id = "TID#{CompanySequence.peek(:trip_no, start: TRIP_NO_START)}"

  before_create :assign_trip_numbers
  before_update :assign_trip_numbers, if: :numbers_outgrown?

  scope :recurring, -> { where.not(days: []) }
  # Trips that follow a calendar: their own, or (V7-G2) one of their schools' on a School Run with 2+ schools.
  scope :using_calendar, ->(ids) { where(calendar_id: ids).or(where(id: TripParty.where(calendar_id: ids).select(:trip_id))) }
  # Trips with runs on or after the date (never-ending, or last date not passed).
  scope :running_on, ->(date) { where("trips.end_mode = 'never' OR COALESCE(trips.ends_on, trips.starts_on) >= ?", date) }
  # Trips that may run between two dates.
  scope :active_between, lambda { |from, to|
    where(starts_on: ..to).where("trips.end_mode = 'never' OR COALESCE(trips.ends_on, trips.starts_on) >= ?", from)
  }
  scope :search, lambda { |q|
    next all if q.blank?

    term = q.to_s.strip
    number = term.delete_prefix("TID").to_i
    like = "%#{sanitize_sql_like(term)}%"
    left_joins(:client).where("trips.title ILIKE :q OR clients.name ILIKE :q OR trips.label ILIKE :q OR trips.route_label ILIKE :q", q: like)
                       .or(left_joins(:client).where(trip_no: ..number).where("trips.trip_no + trips.trip_no_count > ?", number))
  }

  def self.ransackable_attributes(_auth = nil) = %w[kind client_id title starts_on ends_on trip_no]

  def kind_name = KIND_NAMES[kind]
  def recurring? = days.any?
  # Stops of a direction in travel order: Direction 2 has its own stops when they differ, else the outbound reversed.
  BEFORE_ORDERS = %w[attendant_first standby_first].freeze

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

  # Last date the series runs (nil for one that never ends).
  def last_date = ends_never? ? nil : (ends_on || starts_on)

  # Trip ID on a date for a vehicle slot: TID + number (+ days since trip_no_from for recurring trips), -slot when 2+ vehicles.
  def trip_id_on(date = starts_on, slot = 1)
    offset = recurring? ? [ (date - trip_no_from).to_i, 0 ].max : 0
    base = "TID#{trip_no + offset}"
    vehicles_count > 1 ? "#{base}-#{slot}" : base
  end

  # Is the month (1..12) paid in full (1), not at all (0) or at the share for unticked months?
  def paid_share(month)
    return 1 if paid_months_all? || unpaid_months.exclude?(month)

    paid_months_some? ? 0 : unpaid_month_share / 100.0
  end

  # Text colour on the route chip: dark on Yellow, white on the rest (nil when there is no chip).
  def route_text_color = route_color && (DARK_TEXT_ROUTE_COLORS.include?(route_color) ? "#212121" : "#FFFFFF")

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

  # V5-F2: the main contractor's own app was typed on the trip (not a listed Partner App).
  def own_contractor_app? = [ contractor_app_name, contractor_app_android, contractor_app_ios ].any?(&:present?)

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
      count = (month..month.end_of_month).count { context.pattern_runs_on?(self, it) }
      [ count, 1 ].max
    end
  end

  def fill_defaults
    school_client_from_list
    self.end_mode = "none" if days.empty?
    self.end_mode = "never" if days.any? && ends_none?
    # Only a Corporate Shuttle has a head count option (a School Run counts when it has no name list, the rest never count).
    self.head_count = false unless corporate_shuttle?
    # Route label + colour belong to a Corporate Shuttle only (ignored on other kinds); a shuttle always has a colour.
    # A shuttle has no Passengers field (pax 0) and picks its budget basis; the other kinds' basis follows the kind.
    if corporate_shuttle?
      self.route_color ||= DEFAULT_ROUTE_COLOR
      self.pax = 0
      self.operator_cost_way = "both" if new_record? && !operator_cost_way_came_from_user?
    else
      self.route_label = self.route_color = nil
      fill_budget_basis
    end
    dry_run_defaults if dry_run?
    # A trip for a main contractor is sub-contracted unless the form says otherwise (a shuttle and a dry run never are).
    self.subcontracted = true if new_record? && client&.main_contractor? && !subcontracted_changed? && !dry_run? && !corporate_shuttle?
    self.subcontracted = false if corporate_shuttle?
    clear_contractor_fields unless subcontracted?
    self.commission_value = nil if commission_kind.nil?
    self.service_for = client_end_customer.name if client_end_customer && service_for.blank?
    self.title = default_title if title.blank?
  end

  def fill_budget_basis
    if disposal? && hourly_rate?
      self.operator_cost_basis = "hour"
    elsif days.empty? || !operator_cost_basis.in?(PERIOD_BUDGET_BASES)
      self.operator_cost_basis = "trip"
    end
  end

  # Trip Name is optional: a shuttle's Route Label (the sign on the bus), else the Service For customer on a
  # sub-contracted trip, else the client.
  def default_title
    return "Dry Run" if dry_run?

    (corporate_shuttle? && route_label) || (subcontracted? && service_for.presence) || client&.name
  end

  # A Dry Run is never paid work (Q5, Q6): no client price, no driver pay, no operator budget, no passengers or luggage.
  def dry_run_defaults
    self.price = 0
    self.trip_value = 0
    self.operator_cost = nil
    self.pax = 0
    self.hourly_rate = self.meet_and_greet = self.luggage_on = self.subcontracted = false
    self.meet_and_greet_fee = 0
    self.price_per = "route"
    self.price_set = "same"
    self.price_basis = "trip"
    vehicle_slots.each { it.price = nil }
    build_dry_run if dry_run.nil?
  end

  # Disposal ends after its hours; an end at or before the start means the next day.
  def work_out_end_time
    return if start_time.nil?

    self.end_time = start_time + (hours.to_f * 60).round if disposal? && hours.to_f.positive?
    self.end_time += 1440 if end_time && end_time < start_time
  end

  # End: After N occurrences works out the last date from the calendar.
  def work_out_last_date
    return unless ends_count? && starts_on && occurrence_count.to_i >= 1 && company

    ctx = Calendars::Context.for(company, from: starts_on, to: starts_on + 10.years)
    self.ends_on = ctx.nth_run_date(starts_on, days:, count: occurrence_count, skip_public_holidays:, calendar_id:,
                                                calendar_ids: school_calendar_ids)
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

  # School Run: the first stop with a time starts the trip; the school's time ends it (AM), else the last time given;
  # an AM run without the school's time is estimated from the last pick-up (the form may send a road-time estimate).
  # Passengers = the students on its stops.
  SCHOOL_ARRIVAL_MINUTES = 10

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

  def recurrence_complete
    return unless recurring?

    errors.add(:days, "The repeat has a day that does not exist. Pick the days from Monday to Sunday") if days.any? { |d| WEEKDAYS.exclude?(d) }
    if ends_date? && (ends_on.nil? || (starts_on && ends_on < starts_on))
      errors.add(:ends_on, "Pick the last date of the series. It must be on or after #{starts_on ? Company.date_text(starts_on) : 'the first date'}")
    end
    errors.add(:occurrence_count, "Enter how many times the trip runs, 1 or more") if ends_count? && occurrence_count.to_i < 1
  end

  # V6-D2: Main Contractor = us means the customer is the client; the contractor's contact and app belong to a
  # sub-contracted trip only (prototype onMc). The site is the main contractor's, so it goes when the trip turns back to us.
  # V7-G1: with us as the main contractor a transport-company client keeps its End Customer (Add End Customer, prototype
  # party.js endFld = sub || transport company); any other client has none.
  def clear_contractor_fields
    self.service_for = self.client_end_customer = nil unless client&.main_contractor? && end_customer_allowed?
    self.contractor_contact_name = self.contractor_contact_phone = nil
    self.require_contractor_app = false
    self.client_site = nil if persisted? && subcontracted_changed? && !client_site_id_changed?
  end

  # V6-D2 (Q20): checked on change only, so a saved trip with a transport-company client and subcontracted false stays valid.
  def subcontracted_needs_main_contractor
    return if client&.main_contractor?

    errors.add(:subcontracted, "Only a trip whose client is a transport company is sub-contracted. Turn it off, or pick another client")
  end

  # V5-F2: the listed Partner App needs Require Main Contractor App; the typed own app also needs a sub-contracted trip.
  # Typed values win: partner_app_id is cleared when any is set.
  def keep_contractor_app_only_when_required
    self.partner_app = nil unless require_contractor_app
    self.contractor_app_name = self.contractor_app_android = self.contractor_app_ios = nil unless require_contractor_app && subcontracted?
    self.partner_app = nil if own_contractor_app?
  end

  def partner_app_active
    errors.add(:partner_app, "#{partner_app.name} is switched off. Pick another app, or turn it on in Partner Apps") unless partner_app.active?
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

  # Runs, pay and invoices read the kind, so a trip can't turn into a dry run or back.
  def kind_kept_for_dry_run
    return unless kind_changed? && kind_was.present? && [ kind, kind_was ].include?("dry_run")

    errors.add(:kind, dry_run? ? "A trip cannot change to Dry Run. Create a dry run from the trip instead" : "A dry run stays a dry run. Create a new trip instead")
  end

  def belongs_to_client
    errors.add(:client_site, "#{client_site.name} is not a site of this client. Pick a site of this client") if client_site && client_site.client_id != client_id
  end

  # V7-R1: the party rows' checks (V7-R2: a main client must be managed; the End Customer must be on the client's list),
  # shown on the trip's own fields.
  def parties_valid
    parties.each do |p|
      next if p.marked_for_destruction? || p.valid?

      key = if p.end_customer? then :client_end_customer
      elsif p.school? && (subcontracted? || p.position.positive?) then :schools
      else :client
      end
      p.errors.each { |e| errors.add(key, e.message) unless e.attribute == :trip }
    end
  end

  # V7-G1: Bill To End Customer needs an End Customer and a kind that has one; the managed check is on the row.
  def bill_to_valid
    return errors.add(:bill_to, "Pick who is billed: the client or the End Customer") unless BILL_TO.include?(@bill_to)
    return if @bill_to == "client"
    return errors.add(:bill_to, "A #{kind_name} cannot be billed to an End Customer. Bill the client") unless end_customer_allowed?

    errors.add(:bill_to, "Pick the End Customer first, or bill the client") if client_end_customer_id.blank?
  end

  # V7-G2 Who Do You Bill?: schools listed once, payers among the trip's parties, and with 2+ payers each has an amount
  # and they add up to the Client Price (or 100%) (prototype party.js ptErr, parties.checkSplit).
  def schools_valid
    errors.add(:schools, "Pick a school in every row, or remove the empty row") if @school_blank
    errors.add(:schools, "The same school is picked twice. Remove one") if @school_twice
    errors.add(:payers, "Only the main contractor or a school of this trip can be billed. Pick the payers again") if @payer_unknown
    payers = billed_parties
    return if payers.size < 2

    want = split_by_percent? ? 100.to_d : client_price_total
    if !split_by_percent? && !want.positive?
      return errors.add(:payers, "Enter the Client Price before sharing it between #{payers.size} bills")
    end

    sum = payers.sum { it.share_value.to_d }
    return if (sum - want).abs < 0.005 && payers.all? { it.share_value.to_d.positive? }

    errors.add(:payers, "The amounts under Who Do You Bill? must add up to #{split_by_percent? ? '100%' : MailFormat.money(want)}, with an amount for each")
  end

  # V7-R1: keeps the party rows in step with the trip. The main row (role client, or school for a School Run we run
  # for the school itself) follows client_id and keeps its id; the End Customer row follows client_end_customer_id.
  # V7-G1 Bill To: exactly one of the two is billed. V7-G2: a School Run's rows are its schools (+ the main contractor's
  # client row when sub-contracted) and Who Do You Bill? (sync_school_parties).
  def sync_parties
    rows = parties.to_a
    return sync_school_parties(rows) if school_run?

    main = rows.find(&:client?) || rows.select(&:school?).min_by(&:position)
    if client_id
      main ||= parties.build(billed: true, position: 0)
      main.assign_attributes(company_id:, client:, role: "client", calendar_id: nil, charge_no_school_days: true, share_value: nil)
    elsif main
      main.mark_for_destruction
    end
    rows.select(&:school?).reject { it.equal?(main) }.each(&:mark_for_destruction) # no longer a School Run
    self.payer_split_by = nil
    sync_end_customer(rows) if @end_customer_given
    sync_bill_to(main)
  end

  # V7-G2: the School Run's party rows, matched by client so each school keeps its row (and the stops / students that
  # point at it); the main row keeps its id when its client changes. Under us the first school is the trip's client;
  # under a main contractor the client row comes first, then the schools (its End Customers).
  def sync_school_parties(rows)
    list = school_list_for_sync(rows)
    school_client_from_list
    want = (subcontracted? && client_id ? [ { client_id:, role: "client" } ] : []) + list.map { it.merge(role: "school") }
    several = list.size > 1
    # One school uses the trip's calendar; 2+ each have their own and the trip has none (prototype ptSrSave).
    if several then self.calendar_id = nil
    elsif @schools_input && list.first&.dig(:calendar_id) then self.calendar_id ||= list.first[:calendar_id]
    end

    main = rows.find(&:client?) || rows.select(&:school?).min_by(&:position)
    kept = want.each_with_index.map do |w, i|
      row = rows.find { |r| r.client_id == w[:client_id] }
      row ||= main if i.zero? && main && want.none? { it[:client_id] == main.client_id }
      row ||= parties.build(billed: false)
      row.assign_attributes(company_id:, client_id: w[:client_id], role: w[:role], position: i,
                            calendar_id: several && w[:role] == "school" ? w[:calendar_id] : nil,
                            charge_no_school_days: w[:role] == "client" || w[:charge_no_school_days] != false)
      row.client = client if w[:role] == "client"
      row
    end
    (rows - kept).each(&:mark_for_destruction)
    @end_customer_given = false
    @end_customer = nil
    sync_school_payers(kept)
  end

  # V7-G2: under us the first school sent is the trip's client (a transport company sent as the client is the main
  # contractor: the trip is sub-contracted, fill_defaults).
  def school_client_from_list
    return unless school_run? && !subcontracted? && @schools_input&.first&.dig(:client_id)
    return if client&.main_contractor? && client_id != @schools_input.first[:client_id]

    self.client_id = @schools_input.first[:client_id]
  end

  # The schools to keep: the form's list, else the saved rows with the client (under us) or the End Customer (under a
  # main contractor) as the first one. Switching main contractor without a list keeps only that first school (the
  # prototype's onMc starts the list again). Blank and repeated schools are dropped here and reported by schools_valid.
  # Worked out once per save (sync_parties runs before validation and again before saving).
  def school_list_for_sync(rows)
    if @schools_input
      ids = @schools_input.map { it[:client_id] }
      @school_blank = ids.include?(nil)
      @school_twice = ids.compact.uniq.size < ids.compact.size
      list = @schools_input
    else
      list = @schools_synced || saved_school_list(rows)
    end
    @schools_synced = list.select { it[:client_id] }.uniq { it[:client_id] }.reject { subcontracted? && it[:client_id] == client_id }
  end

  def saved_school_list(rows)
    saved = rows.reject(&:marked_for_destruction?).select { it.school? || it.end_customer? }.sort_by(&:position)
                .map { { client_id: it.client_id, calendar_id: it.calendar_id, charge_no_school_days: it.charge_no_school_days } }
    first = if !subcontracted? then client_id
    elsif @end_customer_given then @end_customer_id
    elsif !subcontracted_changed? then saved.first&.dig(:client_id)
    end
    rest = subcontracted_changed? ? [] : saved.drop(1)
    return rest unless first

    [ saved.find { it[:client_id] == first } || { client_id: first, calendar_id: nil, charge_no_school_days: true } ] + rest
  end

  # Who Do You Bill?: the form's payers (with their shares), else the rows' own; nobody billed = the main contractor,
  # else the first school (prototype ptBill). One payer is billed the full price (no share); 2+ share it.
  def sync_school_payers(kept)
    if @payers_input
      given = @payers_input.index_by { it[:client_id] }
      @payer_unknown = (given.keys - kept.map(&:client_id)).any?
      kept.each do |r|
        r.billed = given.key?(r.client_id)
        r.share_value = given[r.client_id]&.dig(:share_value)
      end
    end
    kept.first.billed = true if kept.any? && kept.none?(&:billed?)
    payers = kept.select(&:billed?)
    (kept - payers).each { it.share_value = nil }
    if payers.size < 2
      payers.each { it.share_value = nil }
      self.payer_split_by = nil
    else
      self.payer_split_by ||= "amount"
      payers.each { it.share_value = nil unless it.share_value.to_d.positive? }
    end
    self.commission_kind = self.commission_value = nil
  end

  # V7-G2: a stop (and each student) points at the school row it belongs to (school_client_id from the form); a school
  # that leaves the trip leaves its stops and students without one (a student then counts for the first school).
  def link_stop_schools
    return unless association(:stops).loaded?

    by_client = school_run? ? school_parties.index_by(&:client_id) : {}
    stops.each do |stop|
      next if stop.marked_for_destruction?

      stop.link_school(by_client)
      stop.students.each { it.link_school(by_client) unless it.marked_for_destruction? } if stop.association(:students).loaded?
    end
  end

  def sync_bill_to(main)
    ends = bills_end_customer?
    main.billed = !ends if main && !main.marked_for_destruction?
    end_customer_party&.billed = ends
    self.commission_kind = self.commission_value = nil unless ends
  end

  def sync_end_customer(rows)
    row = rows.find(&:end_customer?)
    if @end_customer_id
      row ||= parties.build(role: "end_customer", billed: false, position: 1)
      row.assign_attributes(company_id:, client_id: @end_customer_id)
      row.client = @end_customer if @end_customer
    else
      row&.mark_for_destruction
    end
    @end_customer_given = false
    @end_customer = nil
  end

  def number_block_days
    return 1 unless recurring?
    return NEVER_BLOCK_DAYS if ends_never?

    [ (last_date - starts_on).to_i + 1, 1 ].max
  end

  # A recurring trip whose dates moved out of its block of numbers gets a new block.
  def numbers_outgrown?
    return false unless trip_no
    return true if recurring? && trip_no_from > starts_on

    recurring? && (trip_no_from + trip_no_count - 1) < (last_date || (starts_on + NEVER_BLOCK_DAYS - 1))
  end

  def assign_trip_numbers
    count = number_block_days
    self.trip_no = CompanySequence.next_block!(:trip_no, count, start: TRIP_NO_START)
    self.trip_no_from = starts_on
    self.trip_no_count = count
  end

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
