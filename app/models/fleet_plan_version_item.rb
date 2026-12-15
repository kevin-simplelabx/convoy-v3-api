# == Schema Information
#
# Table name: fleet_plan_version_items
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  ends                  :integer
#  item_key              :string           not null
#  kind                  :string           not null
#  monthly_price         :decimal(12, 2)   default(0.0), not null
#  pax                   :integer
#  starts                :integer
#  title                 :string           not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  company_id            :bigint           not null
#  fleet_plan_version_id :bigint           not null
#  vehicle_id            :bigint
#
# Indexes
#
#  idx_on_fleet_plan_version_id_item_key_5146baa980  (fleet_plan_version_id,item_key) UNIQUE
#  index_fleet_plan_version_items_on_company_id      (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (fleet_plan_version_id => fleet_plan_versions.id) ON DELETE => cascade
#  fk_rails_...  (vehicle_id => vehicles.id)
#
# One fixed item in a saved plan version: key, title, kind, times (minutes), bus, revenue a month, passengers.
class FleetPlanVersionItem < ApplicationRecord
  include TenantScoped

  belongs_to :version, class_name: "FleetPlanVersion", foreign_key: :fleet_plan_version_id, inverse_of: :items
  belongs_to :vehicle, optional: true

  validates :item_key, :title, :kind, presence: true
end
