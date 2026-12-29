# == Schema Information
#
# Table name: trips
# Database name: primary
#
#  id                       :bigint           not null, primary key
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
#  discarded_at             :datetime
#  end_mode                 :string           default("none"), not null
#  ends_on                  :date
#  guest_is_requestor       :boolean          default(TRUE), not null
#  guest_name               :string
#  guest_phone              :string
#  head_count               :boolean          default(FALSE), not null
#  is_return                :boolean          default(FALSE), not null
#  kind                     :string           not null
#  label                    :string
#  lock_version             :integer          default(0), not null
#  no_fixed_bus             :boolean          default(FALSE), not null
#  occurrence_count         :integer
#  operator_cancel_rule     :string           default("done"), not null
#  paid_months_mode         :string           default("all"), not null
#  payer_split_by           :string
#  project                  :string
#  requestor_email          :string
#  requestor_name           :string
#  requestor_phone          :string
#  require_contractor_app   :boolean          default(FALSE), not null
#  return_billing           :string
#  route_color              :string(7)
#  route_label              :string(32)
#  route_tags               :string           default([]), not null, is an Array
#  seat_reservation         :boolean          default(FALSE), not null
#  service_for              :string
#  skip_public_holidays     :boolean          default(TRUE), not null
#  starts_on                :date             not null
#  students_purged_at       :datetime
#  subcontracted            :boolean          default(FALSE), not null
#  title                    :string           not null
#  trip_no                  :bigint           not null
#  trip_no_count            :integer          default(1), not null
#  trip_no_from             :date             not null
#  unpaid_month_share       :integer          default(50), not null
#  unpaid_months            :integer          default([]), not null, is an Array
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
# A trip template, one-off or recurring: who it is for, its name, its series and the terms with the client and the
# operator. How it runs (times, days, stops, timings, vehicles, notes, prices) is in its dated revisions, read and written
# through this model (TripShape, TripRevision). Its runs on each date and vehicle are occurrences (Phase 4).
class Trip < ApplicationRecord
  include TenantScoped
  audited
  has_associated_audits
  include Discard::Model
  include TagList
  include TripShape

  KIND_NAMES = {
    "ad_hoc" => "Ad Hoc / Charter", "corporate_shuttle" => "Corporate Shuttle", "airport_transfer" => "Airport Transfer",
    "disposal" => "Disposal", "school_run" => "School Run", "dry_run" => "Dry Run"
  }.freeze
  # Trip numbers kept for a series that never ends (one per day, about 10 years).
  NEVER_BLOCK_DAYS = 3653
  MAX_VEHICLES = TripRevision::MAX_VEHICLES
  MAX_ATTACHMENTS = 10
  # Everything the trip form and drawer show, loaded at once.
  FULL_SHAPE = [ :run_groups, { stops: %i[photos students], vehicle_slots: :vehicle, vehicle_requirements: :vehicle_type, standby: :photos,
                                attendant_pickup: :photos, attendant_dropoff: :photos, runs: [ :times, { slots: :vehicle } ], price_cells: :trip_run } ].freeze
  FULL_INCLUDES = [ :client, { parties: :client }, :partner_app, { pair: :trip_revisions }, :attachments, { dry_run: :source_trip }, { trip_revisions: FULL_SHAPE } ].freeze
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
  # Autosave writes the rows before the revision is saved, so a stop / student can point at a school row added in the same
  # save (V7-G2).
  has_many :parties, -> { order(:position, :id) }, class_name: "TripParty", dependent: :delete_all, inverse_of: :trip,
                     autosave: true, validate: false
  # A Dry Run's own details (purpose, photos asked, deadline, note); nil on every other kind.
  has_one :dry_run, class_name: "TripDryRun", dependent: :destroy, inverse_of: :trip
  has_attachments :attachments, profile: :document, limit: MAX_ATTACHMENTS, index_errors: :nested_attributes_order,
                                limit_message: "A trip takes up to #{MAX_ATTACHMENTS} files. Remove one, then add this file"
  has_many :route_list_versions, -> { order(:valid_until) }, dependent: :destroy
  has_many :assignments, -> { order(:effective_from, :id) }, class_name: "TripAssignment", dependent: :destroy
  has_many :time_changes, -> { order(:effective_from, :id) }, class_name: "TripTimeChange", dependent: :destroy
  has_many :occurrences, class_name: "TripOccurrence", dependent: :delete_all

  enum :kind, KIND_NAMES.keys.index_by(&:itself), validate: true
  enum :end_mode, { none: "none", never: "never", date: "date", count: "count" }, prefix: :ends, validate: true
  enum :operator_cancel_rule, { done: "done", full: "full" }, prefix: :operator_paid, validate: true
  SHUTTLE_BUDGET_BASES = TripRevision::SHUTTLE_BUDGET_BASES
  PERIOD_BUDGET_BASES = TripRevision::PERIOD_BUDGET_BASES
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

  accepts_nested_attributes_for :attachments, allow_destroy: true
  accepts_nested_attributes_for :dry_run, update_only: true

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

  END_SOURCES = TripRevision::END_SOURCES

  before_validation :fill_defaults
  before_validation :start_revision
  before_validation :work_out_last_date
  before_save :sync_parties
  before_save :link_stop_schools
  after_save { @schools_input = @payers_input = @schools_synced = nil }

  validates :title, presence: true
  validates :starts_on, presence: { message: "Pick the date of the trip" }
  validates :client, presence: { message: "Pick the client this trip is for, at the top of the form" }, unless: :dry_run?
  validate :revision_rules # after the date and the client, as the form shows them
  validates :route_label, length: { maximum: 32 }
  validates :route_color, inclusion: { in: ROUTE_COLORS.values, message: "Pick the route colour from the list" }, allow_nil: true
  normalizes :contractor_app_name, :contractor_app_android, with: ->(v) { v.to_s.strip.presence }
  normalizes :contractor_app_ios, with: ->(v) { v.to_s.strip.delete_prefix("id").presence }
  before_validation :keep_contractor_app_only_when_required
  before_validation :sync_parties
  validates :contractor_app_name, length: { maximum: 80 }
  validates :contractor_app_android, format: { with: PartnerApp::PACKAGE_FORMAT, message: "%{value} is not an Android package name. Enter it like com.grab.driver" }, allow_nil: true
  validates :contractor_app_ios, format: { with: /\A\d{6,}\z/, message: "%{value} is not an iOS app ID. Enter the number in the App Store link, for example 1234567890" }, allow_nil: true
  validate :partner_app_active, if: -> { partner_app_id_changed? && partner_app }
  validate :recurrence_complete
  validate :belongs_to_client
  validate :parties_valid
  validate :bill_to_valid, if: -> { @bill_to }
  validate :schools_valid, if: :school_run?
  validates :commission_value, numericality: { greater_than: 0, message: "Enter the commission" }, if: :commission_kind
  validates :commission_value, numericality: { less_than_or_equal_to: 100, message: "Commission cannot be over 100%" }, if: :commission_percent?
  validate :subcontracted_needs_main_contractor, if: -> { subcontracted? && (subcontracted_changed? || client_id_changed?) }
  validate :kind_kept_for_dry_run, on: :update
  validates :unpaid_month_share, numericality: { only_integer: true, in: 0..100 }
  validate { errors.add(:unpaid_months, "An unpaid month is not a month of the year. Pick the months from the list") if unpaid_months.any? { |m| !m.to_i.between?(1, 12) } }
  validate { errors.add(:attachments, "A trip takes up to #{MAX_ATTACHMENTS} files. Remove one and save again") if attachments.to_a.count { !it.marked_for_destruction? } > MAX_ATTACHMENTS }

  TRIP_NO_START = 100_001

  # The Trip ID a trip saved now would get (read-only: reserves nothing).
  def self.next_trip_id = "TID#{CompanySequence.peek(:trip_no, start: TRIP_NO_START)}"

  before_create :assign_trip_numbers
  before_update :assign_trip_numbers, if: :numbers_outgrown?

  scope :recurring, -> { where.not(end_mode: "none") }
  scope :one_off, -> { where(end_mode: "none") }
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
  # Repeats: an End is set. While it is being edited, its days say so (fill_defaults then sets the End).
  def recurring? = new_record? || end_mode_changed? ? days.any? : !ends_none?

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

  # V5-F2: the main contractor's own app was typed on the trip (not a listed Partner App).
  def own_contractor_app? = [ contractor_app_name, contractor_app_android, contractor_app_ios ].any?(&:present?)

  private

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

  # End: After N occurrences works out the last date from the calendar.
  def work_out_last_date
    return unless ends_count? && starts_on && occurrence_count.to_i >= 1 && company

    ctx = Calendars::Context.for(company, from: starts_on, to: starts_on + 10.years)
    self.ends_on = ctx.nth_run_date(starts_on, days:, count: occurrence_count, skip_public_holidays:, calendar_id:,
                                                calendar_ids: school_calendar_ids)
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
    return unless trip_revision.association(:stops).loaded?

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
end
