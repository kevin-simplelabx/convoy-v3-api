# == Schema Information
#
# Table name: calendars
# Database name: primary
#
#  id                :bigint           not null, primary key
#  afternoon_time    :integer          default(810), not null
#  built_in          :boolean          default(FALSE), not null
#  discarded_at      :datetime
#  key               :string
#  kind              :string           not null
#  morning_time      :integer          default(450), not null
#  name              :string           not null
#  observed_holidays :string           default("off"), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  company_id        :bigint
#
# Indexes
#
#  index_calendars_on_company_id           (company_id)
#  index_calendars_on_company_id_and_name  (company_id,name) UNIQUE WHERE (discarded_at IS NULL)
#  index_calendars_on_discarded_at         (discarded_at)
#  index_calendars_on_key                  (key) UNIQUE WHERE (key IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#
# A calendar a recurring trip can follow: school (holidays, no school, early dismissal, late arrival)
# or general (days off, changed times, off in lieu, working holidays).
# V8-C4: a built-in calendar (built_in, company_id NULL, key 'moe' = MOE School Calendar) belongs to no company and is
# read by every company (acts_as_tenant global records: the default scope is own + built-in, so trip.calendar,
# school.calendar and policy_scope all see it). Only Convoy Admin changes its days (/admin/calendars/moe/days); a
# company makes a copy. V8-R5: the row is the only source of MOE dates (copy, Set Up School Bus terms).
class Calendar < ApplicationRecord
  # Not TenantScoped: the same tenant scope, plus the built-in rows (company_id NULL).
  acts_as_tenant :company, optional: true, has_global_records: true
  validates :company_id, presence: true, unless: :built_in?
  audited
  has_associated_audits
  include Discard::Model
  include MinuteTime

  MOE = "moe".freeze
  MOE_SEED = Rails.root.join("config/presets/moe_school_holidays.yml")

  has_many :days, -> { order(:starts_on) }, class_name: "CalendarDay", dependent: :destroy, inverse_of: :calendar,
                  index_errors: :nested_attributes_order
  # The school terms of a built-in calendar (kind term).
  has_many :term_days, -> { term.order(:starts_on) }, class_name: "CalendarDay", inverse_of: :calendar

  scope :own, -> { where(built_in: false) }

  # A company's calendars + the built-in ones, whatever tenant is set (unscoped on purpose).
  def self.usable_by(company) = unscoped.where(company_id: [ company&.id, nil ].uniq)

  def self.built_in_message = "The MOE School Calendar is built in, so it can't be changed or deleted. Make a copy to change it"

  # The built-in MOE School Calendar (nil before its migration / seed).
  def self.moe = unscoped.find_by(key: MOE, built_in: true)

  enum :kind, { school: "school", general: "general" }, validate: true
  enum :observed_holidays, { off: "off", work: "work" }, prefix: :observed, validate: true

  accepts_nested_attributes_for :days, allow_destroy: true
  minute_time :morning_time, :afternoon_time

  normalizes :name, with: ->(v) { v.to_s.squish }

  validates :name, presence: true, uniqueness: { scope: :company_id, case_sensitive: false, conditions: -> { kept },
                                                 message: "is already used by another calendar" }
  validate { errors.add(:name, "Public Holidays is the built-in calendar's name. Enter a different name") if name.to_s.casecmp?("Public Holidays") }
  validate(on: :update) { errors.add(:kind, "The calendar type cannot be changed. Make a new calendar instead") if kind_changed? }
  validate(on: :create) { errors.add(:base, "Built-in calendars come from Convoy. Make a copy instead") if built_in? && company_id }

  def self.ransackable_attributes(_auth = nil) = %w[name kind]

  include SyncsOccurrences

  has_many :trips, dependent: :restrict_with_error
  # V7-G2: the schools of School Runs with 2+ schools that follow this calendar.
  has_many :trip_parties, dependent: :restrict_with_error

  after_update_commit if: -> { saved_change_to_observed_holidays? || saved_change_to_morning_time? || saved_change_to_afternoon_time? } do
    resync_occurrences(using_trips)
  end

  # Kept trips that follow the calendar (their own, or one of their schools').
  def using_trips = Trip.kept.using_calendar(id)

  # A calendar in use by a trip can't be deleted.
  def in_use? = using_trips.exists?

  # Years with school terms on a built-in calendar (MOE has announced them).
  def years_known = term_days.map { it.starts_on.year }.uniq.sort

  # Make a Copy (POST /calendars start_from: moe): fill a school calendar of the company with the built-in MOE
  # calendar's days as they are now (not its terms). Safe to run twice; later MOE changes do not reach the copy.
  def apply_moe_preset!
    Calendar.moe&.days&.reject(&:term?)&.each do |d|
      days.find_or_create_by!(kind: d.kind, starts_on: d.starts_on, ends_on: d.ends_on) do |day|
        day.assign_attributes(d.attributes.slice("label", "usual_time", "new_time", "shift_minutes", "in_place_of", "notify_drivers"))
      end
    end
  end

  # Seed of the built-in MOE row (seed 00_1_moe_calendar; the migration 20261225170100 does the same in SQL): makes
  # the row, then copies each year of config/presets/moe_school_holidays.yml that the row has no day in, so Convoy
  # Admin's edits of a year stay. The only reader of the yml.
  def self.sync_moe!
    preset = YAML.load_file(MOE_SEED)
    ActsAsTenant.without_tenant do
      cal = moe || create!(built_in: true, key: MOE, name: preset["name"], kind: :school)
      known = cal.days.map { it.starts_on.year }.to_set
      rows = preset["terms"].map { [ "term", it ] } + preset["holidays"].map { [ "hol", it ] }
      rows.reject { known.include?(it[1]["from"][0, 4].to_i) }.each do |kind, d|
        cal.days.create!(kind:, starts_on: d["from"], ends_on: d["to"].presence || d["from"], label: d["label"])
      end
      cal
    end
  end
end
