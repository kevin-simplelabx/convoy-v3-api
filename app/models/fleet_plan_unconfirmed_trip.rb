# == Schema Information
#
# Table name: fleet_plan_unconfirmed_trips
# Database name: primary
#
#  id            :bigint           not null, primary key
#  client_name   :string
#  days          :integer          default([]), not null, is an Array
#  end_time      :integer          not null
#  from_text     :string
#  kind          :string           default("corporate_shuttle"), not null
#  lock_version  :integer          default(0), not null
#  monthly_price :decimal(12, 2)   default(0.0), not null
#  note          :text
#  seats         :integer          default(0), not null
#  start_time    :integer          not null
#  title         :string
#  to_text       :string
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  client_id     :bigint
#  company_id    :bigint           not null
#  created_by_id :bigint
#  vehicle_id    :bigint
#
# Indexes
#
#  index_fleet_plan_unconfirmed_trips_on_client_id      (client_id)
#  index_fleet_plan_unconfirmed_trips_on_company_id     (company_id)
#  index_fleet_plan_unconfirmed_trips_on_created_by_id  (created_by_id)
#  index_fleet_plan_unconfirmed_trips_on_vehicle_id     (vehicle_id)
#
# Foreign Keys
#
#  fk_rails_...  (client_id => clients.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (vehicle_id => vehicles.id) ON DELETE => nullify
#
# A Plan Unconfirmed Trip (V5-C2, Q9): a trip being discussed with a client, typed in with what is known and put on a bus (or
# Unassigned, vehicle nil) to see how it would fit. Company-wide: on Live and every draft (not on saved versions), board key
# "p|<id>"; a drag changes `vehicle_id` at once. From / to are text only (no pins: no km, gaps unknown). Client: free text,
# optionally linked to a Managed Client (the name is copied when blank). Never reaches the Scheduler, Apply, drivers or clients;
# Convert to Trip (POST /trips { fleet_plan_unconfirmed_trip_id }) deletes it with the trip's create.
class FleetPlanUnconfirmedTrip < ApplicationRecord
  include TenantScoped
  include MinuteTime
  audited

  KINDS = Trip::KIND_NAMES.except("dry_run").keys.freeze
  DEFAULT_TITLE = "Unconfirmed trip".freeze
  MAX_NOTE = 500
  MAX_TEXT = 160
  # Runs a month = days a week x 4.33 (no days = every day, but counted as 5 a week, as the prototype)
  WEEKS_A_MONTH = 4.33
  # A card is drawn at least 15 minutes long
  MIN_CARD_MINUTES = 15

  belongs_to :client, optional: true
  belongs_to :vehicle, optional: true
  belongs_to :created_by, class_name: "User", optional: true

  minute_time :start_time, :end_time
  normalizes :title, :client_name, :from_text, :to_text, with: ->(v) { v.squish.presence }
  normalizes :note, with: ->(v) { v.strip.presence }
  normalizes :days, with: ->(v) { Array(v).compact_blank.map(&:to_i).uniq.sort }

  before_validation do
    self.client_name ||= client&.name
    self.kind = "corporate_shuttle" if kind.blank?
    self.seats ||= 0 # blank = 0, as the prototype
    self.monthly_price ||= 0
  end

  validates :kind, inclusion: { in: KINDS, message: "Pick the type of trip: #{KINDS.join(', ')}" }
  validate { errors.add(:title, :required, message: "Give it a name or a client") if title.blank? && client_name.blank? }
  validate :times_given
  validate { errors.add(:days, "Pick days of the week from the list") if days.any? { Trip::WEEKDAYS.exclude?(it) } }
  validates :seats, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :monthly_price, numericality: { greater_than_or_equal_to: 0 }
  validates :title, :client_name, :from_text, :to_text, length: { maximum: MAX_TEXT }
  validates :note, length: { maximum: MAX_NOTE }
  validate { errors.add(:client, "Pick one of your own clients") if client && client.company_id != company_id }
  validate { errors.add(:vehicle, "Pick one of your own buses") if vehicle && vehicle.company_id != company_id }

  # Those that run on the weekday of a date (no days = every day).
  scope :on_date, ->(date) { where("days = '{}' OR ? = ANY(days)", date.wday) }

  def display_title = title || client_name || DEFAULT_TITLE
  def kind_name = Trip::KIND_NAMES[kind]
  def every_day? = days.empty?
  def runs_month = ((every_day? ? 5 : days.size) * WEEKS_A_MONTH).round
  # The card's end on the board: at least 15 minutes after the start
  def card_end = [ self[:start_time].to_i + MIN_CARD_MINUTES, self[:end_time].to_i ].max
  # Recurring when it is a Shuttle or a School Run, or runs on more than one day (Convert to Trip)
  def recurring? = %w[corporate_shuttle school_run].include?(kind) || days.size > 1

  private

  def times_given
    s = self[:start_time]
    e = self[:end_time]
    if s.nil? || e.nil? then errors.add(s.nil? ? :start_time : :end_time, :required, message: "Enter the start and end times")
    elsif e <= s then errors.add(:end_time, "The end time must be after the start time. Pick a later end time")
    end
  end
end
