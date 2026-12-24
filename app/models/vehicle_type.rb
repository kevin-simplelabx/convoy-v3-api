# == Schema Information
#
# Table name: vehicle_types
# Database name: primary
#
#  id          :bigint           not null, primary key
#  body_seats  :integer
#  custom      :boolean          default(FALSE), not null
#  key         :string           not null
#  min_seats   :integer
#  name        :string           not null
#  position    :integer          default(0), not null
#  seats       :integer          not null
#  tyre_layout :string           default("1-1"), not null
#  vip         :boolean          default(FALSE), not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_vehicle_types_on_key  (key) UNIQUE
#
# Platform vehicle type (Car 4 seats, Minibus 9–11, MPV VIP 6, Coach 45...). Only Convoy adds or removes them; built-in
# types (seeded) stay, custom ones (added by hand or from a company's request) can be removed while no trip or bus uses
# them. A type can be a seat range (min_seats..seats), a VIP layout (never suggested from seats, picked on the bus), and
# sit on a bigger body (body_seats: Premium Coach 23 on a 45-seat body; size, picture and Standard Rates follow the body).
# Each bus's type: VehicleTypes::ForVehicle.
class VehicleType < ApplicationRecord
  TYRE_LAYOUTS = {
    "1-1" => "2 axles, 1 tyre each side (4 tyres)",
    "1-2" => "2 axles, front 1 and rear 2 each side (6 tyres)",
    "1-1-2" => "3 axles, front and middle 1, rear 2 each side (8 tyres)",
    "1-2-2" => "3 axles, front 1, two rear axles 2 each side (10 tyres)"
  }.freeze

  has_many :disabled_vehicle_types, dependent: :destroy
  has_many :trip_vehicle_requirements, dependent: :restrict_with_error
  has_many :requests, class_name: "VehicleTypeRequest", dependent: :nullify
  has_many :vehicles, dependent: :restrict_with_error

  validates :key, presence: true, uniqueness: true, format: { with: /\A[a-z0-9_]+\z/ }
  validates :name, presence: true
  validates :seats, numericality: { only_integer: true, greater_than: 0 }
  validates :tyre_layout, inclusion: { in: TYRE_LAYOUTS.keys }
  validates :min_seats, numericality: { only_integer: true, greater_than: 0, less_than: :seats, message: "The fewest seats (%{value}) must be below the seats. Enter a smaller number" },
                        allow_nil: true, if: :seats
  validates :body_seats, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  normalizes :min_seats, :body_seats, with: ->(v) { v.to_i.positive? ? v.to_i : nil }

  default_scope { order(:position, :seats) }

  # Types the current company has not turned off.
  scope :enabled_for, ->(company) { where.not(id: DisabledVehicleType.where(company:).select(:vehicle_type_id)) }

  # "9–11 seats", "13 seats".
  def seats_text = "#{"#{min_seats}–" if min_seats}#{seats} seats"

  # "Minibus | 9–11 seats" (lists), "Minibus 9–11 seats" (one line).
  def label = "#{name} | #{seats_text}"
  def short = "#{name} #{seats_text}"

  # Seats of the body (size, default picture, Standard Rates step): body_seats, else seats.
  def body = body_seats || seats

  def holds?(n) = n.present? && (min_seats || seats) <= n && n <= seats

  # The type in booking forms and short lists.
  def brief = { id:, name:, seats:, min_seats:, vip:, short: }

  def tyre_text = TYRE_LAYOUTS[tyre_layout]

  # Same name (any case) and seats.
  def self.matching(name, seats) = unscoped.where("LOWER(name) = ?", name.to_s.squish.downcase).find_by(seats:)

  # "Luxury Coach", 27 → "luxury_coach_27" (with a number added when taken).
  def self.free_key(name, seats)
    base = "#{name.to_s.parameterize(separator: '_')}_#{seats}"
    key = base
    n = 1
    key = "#{base}_#{n += 1}" while unscoped.exists?(key:)
    key
  end

  def enabled_for?(company)
    !disabled_vehicle_types.exists?(company:)
  end
end
