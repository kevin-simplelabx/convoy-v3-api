# Where an own bus is kept on days it has no default driver (or its driver has no parking place), from a date (Fleet > Vehicles
# > Depot). Operator buses have none: the operator decides where they park.
# == Schema Information
#
# Table name: vehicle_depots
# Database name: primary
#
#  id            :bigint           not null, primary key
#  address       :text             not null
#  lat           :decimal(10, 7)
#  lng           :decimal(10, 7)
#  starts_on     :date             not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  company_id    :bigint           not null
#  created_by_id :bigint
#  vehicle_id    :bigint           not null
#
# Indexes
#
#  index_vehicle_depots_on_company_id                (company_id)
#  index_vehicle_depots_on_vehicle_id_and_starts_on  (vehicle_id,starts_on) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (vehicle_id => vehicles.id)
#
class VehicleDepot < ApplicationRecord
  include ParkingPlace
  audited associated_with: :vehicle

  belongs_to :vehicle, inverse_of: :depots

  validates :starts_on, uniqueness: { scope: :vehicle_id }
  validate { errors.add(:vehicle, "#{vehicle.plate} is an operator's bus, so the operator decides where it parks. Set a depot on your own buses only") if vehicle && !vehicle.own? }
end
