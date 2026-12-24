# An app a main contractor asks our drivers to use (platform list kept by Convoy Admin). The Driver app opens it if
# installed (Android intent by package id, iOS by URL scheme when the partner has one), else the store page
# (Play Store by package id, App Store by id).
# == Schema Information
#
# Table name: partner_apps
# Database name: primary
#
#  id              :bigint           not null, primary key
#  active          :boolean          default(TRUE), not null
#  android_package :string
#  ios_url_scheme  :string
#  name            :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  ios_app_id      :string
#
# Indexes
#
#  index_partner_apps_on_lower_name  (lower((name)::text)) UNIQUE
#
class PartnerApp < ApplicationRecord
  PACKAGE_FORMAT = /\A[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)+\z/
  IOS_ID_FORMAT = /\A\d{5,}\z/

  has_many :trips

  # Only trips that are not deleted keep an app: deleted (discarded) trips let go of it, so they never block the delete.
  before_destroy :release_trips, prepend: true

  normalizes :name, with: ->(v) { v.to_s.squish }
  normalizes :android_package, :ios_url_scheme, with: ->(v) { v.to_s.strip.presence }
  normalizes :ios_app_id, with: ->(v) { v.to_s.strip.delete_prefix("id").presence }

  validates :name, presence: true, uniqueness: { case_sensitive: false, message: "%{value} is already a partner app. Use it, or enter a different name" }
  validates :android_package, format: { with: PACKAGE_FORMAT, message: "looks wrong, e.g. com.grab.driver" }, allow_nil: true
  validates :ios_app_id, format: { with: IOS_ID_FORMAT, message: "is the number in the App Store link, e.g. 1234567890" }, allow_nil: true
  validates :ios_url_scheme, format: { with: /\A[a-zA-Z][a-zA-Z0-9+.\-]*(:\/\/)?\z/, message: "looks wrong, e.g. grabdriver://" }, allow_nil: true
  validate :has_a_store

  scope :active, -> { where(active: true) }

  private

  def release_trips
    used = trips.kept.count
    if used.positive?
      errors.add(:base, "#{used} #{'trip'.pluralize(used)} still #{used == 1 ? 'uses' : 'use'} this app. Switch it off instead, or change those trips first")
      throw :abort
    end
    trips.discarded.update_all(partner_app_id: nil)
  end

  def has_a_store
    errors.add(:base, "Enter the Android package id or the Apple App Store id") if android_package.blank? && ios_app_id.blank?
  end
end
