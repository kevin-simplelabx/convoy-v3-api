# == Schema Information
#
# Table name: calendar_days
# Database name: primary
#
#  id             :bigint           not null, primary key
#  ends_on        :date             not null
#  in_place_of    :date
#  kind           :string           not null
#  label          :string
#  new_time       :integer
#  notify_drivers :boolean          default(FALSE), not null
#  shift_minutes  :integer
#  starts_on      :date             not null
#  usual_time     :integer
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  calendar_id    :bigint           not null
#  company_id     :bigint
#
# Indexes
#
#  index_calendar_days_on_calendar_id                            (calendar_id)
#  index_calendar_days_on_calendar_id_and_starts_on_and_ends_on  (calendar_id,starts_on,ends_on)
#  index_calendar_days_on_company_id                             (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (calendar_id => calendars.id)
#  fk_rails_...  (company_id => companies.id)
#
# One entry on a calendar: a single day or a range. Times are minutes after midnight.
# V8-C4: the days of a built-in calendar have no company (company_id NULL, like their calendar) and may also be a
# School Term (kind term: the four MOE terms; trips ignore it, Set Up School Bus reads it).
class CalendarDay < ApplicationRecord
  # Not TenantScoped: the same tenant scope, plus the built-in calendar's days (company_id NULL).
  acts_as_tenant :company, optional: true, has_global_records: true
  validates :company_id, presence: true, unless: -> { calendar&.built_in? }
  audited associated_with: :calendar
  include MinuteTime

  SCHOOL_KINDS = %w[hol ns early late].freeze
  GENERAL_KINDS = %w[off shift oil work].freeze
  # Kinds a built-in (MOE) calendar takes: the school kinds and its terms.
  BUILT_IN_KINDS = (SCHOOL_KINDS + %w[term]).freeze
  NAMES = { "hol" => "School Holiday", "ns" => "No School", "early" => "Early Dismissal", "late" => "Late Arrival",
            "off" => "Day Off", "oil" => "Off in Lieu", "work" => "Working Holiday", "shift" => "Changed Times",
            "term" => "School Term" }.freeze
  # Kinds on which trips do not run.
  OFF_KINDS = %w[hol ns off oil].freeze

  include SyncsOccurrences

  belongs_to :calendar, inverse_of: :days

  # A day has its calendar's company (none on a built-in calendar), whatever tenant is set.
  before_validation(on: :create) { self.company_id = calendar.company_id if calendar }

  # Trips that follow the calendar run, stop or move on the days changed. A built-in calendar's day re-syncs the trips
  # of every company that uses it (one job per company). A term moves no run.
  after_commit do
    next if term? && (destroyed? || kind_before_last_save.in?([ nil, "term" ]))

    dates = [ starts_on, ends_on, starts_on_before_last_save, ends_on_before_last_save ].compact
    if company_id.nil? && calendar&.built_in?
      resync_every_company(from: dates.min, to: dates.max)
    else
      resync_occurrences(Trip.kept.using_calendar(calendar_id), from: dates.min, to: dates.max,
                         routes: SchoolRoute.joins(plan: :school).where(schools: { calendar_id: }).pluck(:id))
    end
  end

  enum :kind, NAMES.keys.index_by(&:itself), validate: true
  minute_time :usual_time, :new_time

  before_validation { self.ends_on ||= starts_on }

  validates :starts_on, :ends_on, presence: true
  validates :ends_on, comparison: { greater_than_or_equal_to: :starts_on }, if: -> { starts_on && ends_on }
  validate :kind_fits_calendar
  validate :terms_apart
  validates :label, presence: { message: "Enter the term's name, for example Term 1" }, if: :term?
  validates :usual_time, :new_time, presence: true, numericality: { in: 0...1440 }, if: -> { early? || late? }
  validates :shift_minutes, presence: true, numericality: { other_than: 0, in: -720..720 }, if: :shift?

  scope :overlapping, ->(from, to) { where("starts_on <= ? AND ends_on >= ?", to, from) }

  def kind_name = NAMES[kind]
  def off? = OFF_KINDS.include?(kind)

  # Minutes trips move on this day: new minus usual time (early / late), or the shift.
  def time_change
    return shift_minutes.to_i if shift?
    return new_time - usual_time if (early? || late?) && new_time && usual_time

    0
  end

  private

  def kind_fits_calendar
    return unless calendar

    allowed = if calendar.built_in? then BUILT_IN_KINDS
    elsif calendar.school? then SCHOOL_KINDS
    else GENERAL_KINDS
    end
    errors.add(:kind, "That day type is not used on a #{calendar.kind} calendar. Pick another") if allowed.exclude?(kind)
  end

  # Terms of one calendar do not overlap (Set Up School Bus reads them in order).
  def terms_apart
    return unless term? && calendar && starts_on && ends_on

    clash = calendar.days.term.where.not(id:).overlapping(starts_on, ends_on).first
    errors.add(:starts_on, "#{clash.label.presence || 'Another term'} already covers these dates. Change the dates") if clash
  end

  # Every company's trips and School Bus routes on the built-in calendar (theirs or a school's), one sync job each.
  def resync_every_company(from:, to:)
    from = [ from, Date.current ].max
    ActsAsTenant.without_tenant do
      trips = Trip.kept.using_calendar(calendar_id).pluck(:company_id, :id).group_by(&:first)
      routes = SchoolRoute.joins(plan: :school).where(schools: { calendar_id: }).pluck(:company_id, :id).group_by(&:first)
      (trips.keys | routes.keys).each do |company_id|
        OccurrenceSyncJob.perform_later(company_id, trips.fetch(company_id, []).map(&:last), from.iso8601, to&.iso8601,
                                        routes.fetch(company_id, []).map(&:last))
      end
    end
  end
end
