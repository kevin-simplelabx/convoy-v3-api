# Driver Time Off (V5-B1, Q6): a period a driver is away. Medical Appointment / Personal Matters for some hours on one date
# (start / end in minutes); Leave AM (00:00-12:00), PM (12:00-24:00) or Whole Day, Whole Day over one or more dates. It
# follows the driver: the Scheduler draws it on every bus the driver drives that day (DriverTimeOffBlocks). Runs are never
# moved or blocked; overlapping runs show "to decide" until the office marks Keep per run. Hard delete (files and keeps go).
# == Schema Information
#
# Table name: driver_time_offs
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  end_time           :integer
#  ends_on            :date             not null
#  files_count        :integer          default(0), not null
#  kind               :string           not null
#  note               :text
#  start_time         :integer
#  starts_on          :date             not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_id         :bigint           not null
#  created_by_id      :bigint
#  driver_id          :bigint
#  operator_driver_id :bigint
#
# Indexes
#
#  index_driver_time_offs_on_company_id                            (company_id)
#  index_driver_time_offs_on_company_id_and_starts_on_and_ends_on  (company_id,starts_on,ends_on)
#  index_driver_time_offs_on_created_by_id                         (created_by_id)
#  index_driver_time_offs_on_driver_id_and_starts_on               (driver_id,starts_on) WHERE (driver_id IS NOT NULL)
#  index_driver_time_offs_on_operator_driver_id_and_starts_on      (operator_driver_id,starts_on) WHERE (operator_driver_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (driver_id => drivers.id) ON DELETE => cascade
#  fk_rails_...  (operator_driver_id => operator_drivers.id) ON DELETE => cascade
#
class DriverTimeOff < ApplicationRecord
  include TenantScoped
  include MinuteTime
  audited

  # kind => [group, label, fixed start, fixed end] (minutes; nil = the record's own times)
  KINDS = {
    "medical" => [ "Time Off", "Medical Appointment", nil, nil ],
    "personal" => [ "Time Off", "Personal Matters", nil, nil ],
    "leave_am" => [ "Leave", "AM", 0, 720 ],
    "leave_pm" => [ "Leave", "PM", 720, 1440 ],
    "leave_day" => [ "Leave", "Whole Day", 0, 1440 ]
  }.freeze
  TIMED = %w[medical personal].freeze
  MAX_NOTE = 500
  MAX_FILES = 5
  MAX_DAYS = 366

  belongs_to :driver, optional: true
  belongs_to :operator_driver, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_attachments :files, profile: :time_off, limit: MAX_FILES, counter: :files_count,
                          limit_message: "A time off keeps up to #{MAX_FILES} files. Remove one before adding another"
  has_many :keeps, class_name: "DriverTimeOffKeep", inverse_of: :time_off, dependent: :delete_all

  enum :kind, KINDS.keys.index_by(&:itself), validate: { message: "Pick the type of time off: #{KINDS.keys.join(', ')}" }

  minute_time :start_time, :end_time
  normalizes :note, with: ->(v) { v.strip.presence }

  before_validation :fit_dates_and_times

  validate { errors.add(:driver, :required, message: "Pick the driver") if person.nil? }
  validate { errors.add(:driver, "Pick one driver, either your own or an operator driver") if driver_id && operator_driver_id }
  validate { errors.add(:starts_on, :required, message: "Pick the date") if starts_on.nil? }
  validate :times_given, if: :timed?
  validate { errors.add(:ends_on, "Time off can be at most #{MAX_DAYS} days. Pick an earlier end date") if starts_on && ends_on && ends_on - starts_on >= MAX_DAYS }
  validate :active_driver, if: -> { driver && (new_record? || driver_id_changed?) }
  validates :note, length: { maximum: MAX_NOTE }

  scope :overlapping, ->(from, to) { where("driver_time_offs.starts_on <= ? AND driver_time_offs.ends_on >= ?", to, from) }

  def timed? = TIMED.include?(kind)
  def group = KINDS.dig(kind, 0)
  def label = "#{group} | #{KINDS.dig(kind, 1)}"
  def person = driver || operator_driver

  # Minutes of the day it covers: [start, end] (end 1440 = to midnight).
  def span = timed? ? [ self[:start_time], self[:end_time] ] : KINDS[kind].values_at(2, 3)
  def all_day? = span == [ 0, 1440 ]
  # The span as "HH:MM" (the end of the day is "24:00").
  def span_hm = span.map { it == 1440 ? "24:00" : Clock.hm(it) }

  private

  # Only Leave (Whole Day) has a To date (empty or earlier = the From date); leave kinds have fixed times, not stored.
  def fit_dates_and_times
    self.ends_on = starts_on if starts_on && (!leave_day? || ends_on.nil? || ends_on < starts_on)
    self.start_time = self.end_time = nil if kind && !timed?
  end

  def times_given
    s = self[:start_time]
    e = self[:end_time]
    errors.add(s.nil? ? :start_time : :end_time, "Enter a start and end time, with the end after the start") if s.nil? || e.nil? || e <= s
  end

  def active_driver
    errors.add(:driver, "#{driver.name} is not an active driver. Pick an active driver") unless driver.active? && !driver.discarded?
  end
end
