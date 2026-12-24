# A place a bus is kept from a date (Plan, V4-F1): driver_parkings (where a driver keeps the bus overnight) and vehicle_depots
# (where a bus is kept on days it has no default driver, or its driver has no parking). History: each entry starts on
# `starts_on`; an entry on the same date replaces the old one (the change stays in the audit), nothing is deleted.
# A place typed without picking a search result has no map pin (lat / lng empty): it is saved, but no distance is counted.
module ParkingPlace
  extend ActiveSupport::Concern

  included do
    include TenantScoped

    belongs_to :created_by, class_name: "User", optional: true

    normalizes :address, with: ->(v) { v.to_s.squish.presence }

    validates :address, :starts_on, presence: true
    validates :lat, numericality: { greater_than_or_equal_to: -90, less_than_or_equal_to: 90 }, allow_nil: true
    validates :lng, numericality: { greater_than_or_equal_to: -180, less_than_or_equal_to: 180 }, allow_nil: true
    validate { errors.add(:lat, "Drop the map pin again: it needs both a latitude and a longitude") if lat.nil? != lng.nil? }
    validate { errors.add(:starts_on, "The start date is more than a year in the past. Pick a later date") if starts_on && will_save_change_to_starts_on? && starts_on < Date.current - 365 }

    scope :in_order, -> { order(:starts_on) }
    # The entry in use on a date (the latest that has started).
    scope :on, ->(date) { where(starts_on: ..date).order(starts_on: :desc).limit(1) }
  end

  def pinned? = !lat.nil? && !lng.nil?
  def point = pinned? ? [ lat.to_f, lng.to_f ] : nil
end
