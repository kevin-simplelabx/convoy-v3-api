# A region (country) a company or driver can be in: `regions` table, seeded from config/presets/countries.yml. Convoy
# Admin switches `open` (Regions page); a closed region shows "Coming soon" in the Driver app and refuses log-in and
# sign-up codes. Base map, weather and traffic sources, currency and timezone are fixed by the preset.
# == Schema Information
#
# Table name: regions
# Database name: primary
#
#  changed_at    :datetime
#  code          :string           not null, primary key
#  currency      :string           not null
#  map           :string           not null
#  name          :string           not null
#  open          :boolean          default(FALSE), not null
#  phone_prefix  :string           not null
#  position      :integer          default(0), not null
#  timezone      :string           not null
#  traffic       :text
#  weather       :text
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  changed_by_id :bigint
#
# Indexes
#
#  index_regions_on_changed_by_id  (changed_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (changed_by_id => users.id)
#
class Country < ApplicationRecord
  self.table_name = "regions"
  self.primary_key = "code"

  PRESETS = Rails.root.join("config/presets/countries.yml")

  belongs_to :changed_by, class_name: "User", optional: true

  validates :name, :timezone, :currency, :phone_prefix, :map, presence: true

  scope :ordered, -> { order(:position, :code) }
  scope :open_now, -> { where(open: true) }

  # Create-only by code: a region Convoy Admin switched keeps its `open`.
  def self.sync_presets!
    YAML.load_file(PRESETS).each_with_index do |h, i|
      region = find_or_initialize_by(code: h["code"])
      region.assign_attributes(h.slice("name", "timezone", "currency", "phone_prefix", "map", "weather", "traffic").merge(position: i))
      region.open = h["live"] if region.new_record?
      region.save!
    end
  end

  def self.lookup(code) = find_by(code: code.to_s.strip.upcase)
  def self.codes = ordered.pluck(:code)
  def self.live_codes = open_now.ordered.pluck(:code)

  # The last switch of any region: { region, by, at } or nil before any change.
  def self.last_change
    where.not(changed_at: nil).includes(:changed_by).order(changed_at: :desc).first
  end

  def live = open
  def sources = "Base map #{map}, weather from #{weather}, traffic from #{traffic}"
end
