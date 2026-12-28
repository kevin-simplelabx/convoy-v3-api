# A rate plan or a rate card: an ordered list of periods (position). Where two cover the same time, the higher one is used
# (PeriodPriority). `period_checks`: the overlaps someone has looked at. The model says how a public holiday counts: PH_MODE.
module PrioritisedPeriods
  extend ActiveSupport::Concern

  included do
    has_many :period_checks, class_name: "RatePeriodCheck", as: :owner, dependent: :delete_all, inverse_of: :owner
  end

  def period_priority = PeriodPriority.new(periods.sort_by(&:position), ph: self.class::PH_MODE)
end
