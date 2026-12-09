# One highlight of an app release: icon, title and one line in English (required), 简体 and 繁體 (fall back to English).
# == Schema Information
#
# Table name: app_release_items
# Database name: primary
#
#  id             :bigint           not null, primary key
#  icon           :string           not null
#  line_en        :string           not null
#  line_zh_hans   :string
#  line_zh_hant   :string
#  position       :integer          not null
#  title_en       :string           not null
#  title_zh_hans  :string
#  title_zh_hant  :string
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  app_release_id :bigint           not null
#
# Indexes
#
#  index_app_release_items_on_app_release_id               (app_release_id)
#  index_app_release_items_on_app_release_id_and_position  (app_release_id,position) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (app_release_id => app_releases.id)
#
class AppReleaseItem < ApplicationRecord
  ICONS = {
    "auto_awesome" => "New", "volume_up" => "Sound", "photo_camera" => "Photo", "schedule" => "Time", "help" => "Help",
    "face" => "Profile", "map" => "Map", "notifications" => "Alerts", "qr_code_scanner" => "Scan", "lock" => "Security",
    "speed" => "Faster", "build" => "Fix"
  }.freeze
  # Language code of the apps -> column suffix
  LANGUAGES = { "en" => "en", "zh-Hans" => "zh_hans", "zh-Hant" => "zh_hant" }.freeze
  LANGUAGE_LABELS = { "en" => "English", "zh-Hans" => "简体", "zh-Hant" => "繁體" }.freeze
  TEXT_COLUMNS = LANGUAGES.values.flat_map { [ :"title_#{it}", :"line_#{it}" ] }.freeze

  belongs_to :app_release, inverse_of: :items, touch: true

  normalizes(*TEXT_COLUMNS, with: ->(v) { v.to_s.squish.presence })

  validates :icon, inclusion: { in: ICONS.keys }
  validates :position, inclusion: { in: 1..AppRelease::MAX_ITEMS }
  validates :title_en, presence: { message: "Add an English title" }, length: { maximum: 80 }
  validates :line_en, presence: { message: "Add an English line" }, length: { maximum: 280 }
  validates(*TEXT_COLUMNS.reject { it.to_s.end_with?("_en") }, length: { maximum: 280 })

  # Title and line in a language ("en", "zh-Hans", "zh-Hant"), English where the Chinese is missing
  def title_in(lang) = self[:"title_#{LANGUAGES.fetch(lang, "en")}"].presence || title_en
  def line_in(lang) = self[:"line_#{LANGUAGES.fetch(lang, "en")}"].presence || line_en

  # Written in this language (both title and line)
  def written_in?(lang) = %w[title line].all? { self[:"#{it}_#{LANGUAGES.fetch(lang)}"].present? }
end
