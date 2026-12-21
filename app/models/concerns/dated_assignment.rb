# A driver's pay scheme / vehicle type from starts_on to ends_on (nil = open). Rows of one driver never overlap:
# after each change the rows are re-cut so each ends the day before the next one starts (DatedAssignment.recut!).
# A start date can go back at most a month.
module DatedAssignment
  extend ActiveSupport::Concern

  BACKDATE = 1.month

  included do
    include TenantScoped
    audited associated_with: :driver

    belongs_to :driver
    belongs_to :set_by, class_name: "User", optional: true

    validates :starts_on, presence: true, uniqueness: { scope: :driver_id, message: "already has an assignment" }
    validate :start_not_too_early, if: -> { starts_on && will_save_change_to_starts_on? }
    validate { errors.add(:ends_on, "is before the start date") if starts_on && ends_on && ends_on < starts_on }

    scope :on, ->(date) { where(starts_on: ..date).where("ends_on IS NULL OR ends_on >= ?", date) }
  end

  class_methods do
    def min_start = Date.current - BACKDATE

    # Each row ends the day before the next one starts (when open or overlapping). A next row that starts in the past
    # takes over days that already happened, so that cut is saved through callbacks and lands in the Audit Log (Q15).
    def recut!(driver_id, today = Date.current)
      rows = where(driver_id:).includes(:driver).order(:starts_on).to_a # the audit is saved with the driver
      rows.each_cons(2) do |a, b|
        next unless a.ends_on.nil? || a.ends_on >= b.starts_on

        if b.starts_on < today
          a.ends_on = b.starts_on - 1
          a.save!(validate: false)
        else
          a.update_columns(ends_on: b.starts_on - 1) # rubocop:disable Rails/SkipsModelValidations
        end
      end
    end
  end

  # upcoming | current | ended
  def tag(today = Date.current)
    return "upcoming" if starts_on > today

    ends_on && ends_on < today ? "ended" : "current"
  end

  # An ended row (end date before today) is a read-only log: no edit, no delete; Duplicate starts a new one.
  def ended?(today = Date.current) = ends_on.present? && ends_on < today
  def can_edit?(today = Date.current) = !ended?(today)

  private

  def start_not_too_early
    errors.add(:starts_on, "can go back up to 1 month, to #{self.class.min_start.strftime('%-d %b %Y')}") if starts_on < self.class.min_start
  end
end
