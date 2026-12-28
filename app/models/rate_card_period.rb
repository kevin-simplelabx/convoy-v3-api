# == Schema Information
#
# Table name: rate_card_periods
# Database name: primary
#
#  id           :bigint           not null, primary key
#  col          :integer          default(0), not null
#  days         :string           default([]), not null, is an Array
#  name         :string           not null
#  position     :integer          default(0), not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  company_id   :bigint           not null
#  rate_card_id :bigint           not null
#
# Indexes
#
#  index_rate_card_periods_on_company_id    (company_id)
#  index_rate_card_periods_on_rate_card_id  (rate_card_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (rate_card_id => rate_cards.id)
#
# A period of a rate card (Off Peak, Peak, Night, Weekend and PH): days, time ranges and rates by vehicle type.
# `position` is its priority: where periods cover the same time, the higher one is used (PeriodPriority). `col`: its
# colour number.
class RateCardPeriod < ApplicationRecord
  include TenantScoped
  audited associated_with: :rate_card

  belongs_to :rate_card, inverse_of: :periods
  has_many :ranges, class_name: "RateCardRange", dependent: :destroy, inverse_of: :period
  has_many :rates, class_name: "RateCardRate", dependent: :destroy, inverse_of: :period

  validates :name, presence: true
  validate { errors.add(:days, "has an unknown day") if (days - PeriodPriority::DAYS).any? }

  # [[from, to]] in minutes, for PeriodPriority.
  def time_spans = ranges.map { [ it.starts_at, it.ends_at ] }.select(&:all?)
end
