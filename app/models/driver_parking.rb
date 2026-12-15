# Where a driver keeps the bus overnight, from a date (Fleet > Drivers > Parks the Bus At). Plan starts a bus's day here when
# the driver is the bus's default driver. Kept apart from the driver's own home address. Own drivers only.
# == Schema Information
#
# Table name: driver_parkings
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
#  driver_id     :bigint           not null
#
# Indexes
#
#  index_driver_parkings_on_company_id               (company_id)
#  index_driver_parkings_on_driver_id_and_starts_on  (driver_id,starts_on) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (driver_id => drivers.id)
#
class DriverParking < ApplicationRecord
  include ParkingPlace
  audited associated_with: :driver

  belongs_to :driver, inverse_of: :parkings

  validates :starts_on, uniqueness: { scope: :driver_id }
end
