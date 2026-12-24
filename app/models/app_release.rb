# Release notes of one app version, written in Convoy Admin > App Releases and read by the Driver app / Convoy App ("What's new").
# Platform data (not tenant-scoped). Only live releases reach the apps.
# == Schema Information
#
# Table name: app_releases
# Database name: primary
#
#  id            :bigint           not null, primary key
#  app           :string           not null
#  build         :integer
#  major         :integer          not null
#  minor         :integer          not null
#  patch         :integer          not null
#  release_date  :date             not null
#  status        :string           default("draft"), not null
#  version       :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  created_by_id :bigint
#  updated_by_id :bigint
#
# Indexes
#
#  index_app_releases_on_app_and_version  (app,version) UNIQUE
#  index_app_releases_on_created_by_id    (created_by_id)
#  index_app_releases_on_updated_by_id    (updated_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (updated_by_id => users.id)
#
class AppRelease < ApplicationRecord
  APPS = { "driver" => "Driver App", "consumer" => "Convoy App" }.freeze
  STATUSES = { "draft" => "Draft (not in the app)", "live" => "Live (in the stores)" }.freeze
  VERSION_FORMAT = /\A(\d{1,4})\.(\d{1,4})\.(\d{1,4})\z/
  MAX_ITEMS = 5

  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :updated_by, class_name: "User", optional: true
  has_many :items, -> { order(:position) }, class_name: "AppReleaseItem", dependent: :destroy, inverse_of: :app_release

  normalizes :version, with: ->(v) { v.to_s.strip }

  before_validation :parse_version

  validates :app, inclusion: { in: APPS.keys }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :version, format: { with: VERSION_FORMAT, message: "%{value} is not a version. Enter three numbers like 1.0.2" },
                      uniqueness: { scope: :app, message: "Version %{value} is already released for this app. Enter a higher version, or edit that release" }
  validates :build, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :release_date, presence: true

  after_commit -> { self.class.bust_cache(app) }

  scope :live, -> { where(status: "live") }
  scope :newest_first, -> { order(major: :desc, minor: :desc, patch: :desc) }

  # "1.0.10" -> [ 1, 0, 10 ]; nil when it is not three numbers
  def self.parse_version(text) = text.to_s.strip.match(VERSION_FORMAT)&.captures&.map(&:to_i)

  def self.cache_key_for(app) = "app_releases/#{app}/live"
  def self.bust_cache(app) = Rails.cache.delete(cache_key_for(app))

  def live? = status == "live"
  def version_parts = [ major, minor, patch ]

  private

  def parse_version
    self.major, self.minor, self.patch = self.class.parse_version(version)
  end
end
