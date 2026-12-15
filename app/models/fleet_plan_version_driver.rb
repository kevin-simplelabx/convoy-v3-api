# == Schema Information
#
# Table name: fleet_plan_version_drivers
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  company_id            :bigint           not null
#  driver_id             :bigint
#  fleet_plan_version_id :bigint           not null
#  vehicle_id            :bigint           not null
#
# Indexes
#
#  idx_on_fleet_plan_version_id_vehicle_id_e9f402cb61  (fleet_plan_version_id,vehicle_id) UNIQUE
#  index_fleet_plan_version_drivers_on_company_id      (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_id => drivers.id)
#  fk_rails_...  (fleet_plan_version_id => fleet_plan_versions.id) ON DELETE => cascade
#  fk_rails_...  (vehicle_id => vehicles.id)
#
# A bus's default driver in a saved plan version (driver nil = none).
class FleetPlanVersionDriver < ApplicationRecord
  include TenantScoped

  belongs_to :version, class_name: "FleetPlanVersion", foreign_key: :fleet_plan_version_id, inverse_of: :drivers
  belongs_to :vehicle
  belongs_to :driver, optional: true
end
