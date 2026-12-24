# A line of the Convoy App splash tagline bank (platform data, not tenant-scoped). The app reads the active rows
# (GET /app/taglines) and picks on the phone. Kids lines carry an age range; `signature` = the audience's first-launch line.
# == Schema Information
#
# Table name: app_taglines
# Database name: primary
#
#  id         :bigint           not null, primary key
#  active     :boolean          default(TRUE), not null
#  audience   :string(16)       not null
#  code       :string(12)       not null
#  max_age    :integer
#  min_age    :integer
#  position   :integer          not null
#  reference  :string(120)
#  signature  :boolean          default(FALSE), not null
#  tagline    :string(120)      not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_app_taglines_on_active_and_position  (active,position)
#  index_app_taglines_on_code                 (code) UNIQUE
#
class AppTagline < ApplicationRecord
  AUDIENCES = %w[kids general parent school_staff corporate].freeze
  CACHE_KEY = "app_taglines/active".freeze

  validates :code, presence: true, uniqueness: true, length: { maximum: 12 }
  validates :audience, inclusion: { in: AUDIENCES }
  validates :tagline, presence: true, length: { maximum: 120 }
  validates :reference, length: { maximum: 120 }
  validates :position, numericality: { only_integer: true }
  validates :min_age, :max_age, numericality: { only_integer: true, in: 0..99 }, allow_nil: true
  validate :ages_for_kids_only

  normalizes :tagline, :reference, with: ->(v) { v.to_s.strip.presence }

  after_commit -> { self.class.bust_cache }

  scope :active, -> { where(active: true) }
  scope :in_bank_order, -> { order(:position, :id) }

  def self.bust_cache = Rails.cache.delete(CACHE_KEY)

  private

  def ages_for_kids_only
    errors.add(:min_age, "Age limits are for kids lines only") if audience != "kids" && (min_age || max_age)
    errors.add(:max_age, "The highest age can't be below the lowest age") if min_age && max_age && max_age < min_age
  end
end
