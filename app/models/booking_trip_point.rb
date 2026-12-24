# A point of a booking trip, way there (out) or way back (back): pick-up, drop-off or both, a note for the driver.
# == Schema Information
#
# Table name: booking_trip_points
# Database name: primary
#
#  id              :bigint           not null, primary key
#  address         :string
#  address_by_hand :boolean          default(FALSE), not null
#  lat             :decimal(10, 7)
#  leg             :string           default("out"), not null
#  lng             :decimal(10, 7)
#  name            :string           not null
#  note            :text
#  path_after      :decimal(10, 7)   default([]), not null, is an Array
#  place_address   :text
#  place_lat       :decimal(10, 7)
#  place_lng       :decimal(10, 7)
#  place_name      :string
#  position        :integer          not null
#  use             :string           default("both"), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  booking_trip_id :bigint           not null
#  company_id      :bigint           not null
#
# Indexes
#
#  idx_on_booking_trip_id_leg_position_9ccf998ef7  (booking_trip_id,leg,position) UNIQUE
#  index_booking_trip_points_on_company_id         (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (booking_trip_id => booking_trips.id)
#  fk_rails_...  (company_id => companies.id)
#
class BookingTripPoint < ApplicationRecord
  include TenantScoped
  # V7-R6: road pins to the next point of the same leg (path_after, vias); V7-F1 wires the booking forms and approval.
  include RoutePath
  # V8-R3 / C1: the exact spot, the place picked (Reset Pin), address_by_hand; one note, for the driver.
  include PlaceFields

  USES = %w[pu do both].freeze

  belongs_to :trip, class_name: "BookingTrip", foreign_key: :booking_trip_id, inverse_of: :points

  validates :leg, inclusion: { in: %w[out back] }
  validates :use, inclusion: { in: USES }
  validates :name, presence: true

  def self.flip(use) = { "pu" => "do", "do" => "pu" }.fetch(use, "both")
end
