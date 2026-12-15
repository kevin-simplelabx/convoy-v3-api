# Energy (fuel, or charging for electric) and maintenance (servicing, repairs, tyres) cost per km of one energy type, for a small
# (up to 15 seats) and a big bus. Petrol buses use the diesel row.
# == Schema Information
#
# Table name: fleet_plan_rates
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  big_energy            :decimal(8, 4)    not null
#  big_maintenance       :decimal(8, 4)    not null
#  energy                :string           not null
#  small_energy          :decimal(8, 4)    not null
#  small_maintenance     :decimal(8, 4)    not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  company_id            :bigint           not null
#  fleet_plan_setting_id :bigint           not null
#
# Indexes
#
#  index_fleet_plan_rates_on_company_id                        (company_id)
#  index_fleet_plan_rates_on_fleet_plan_setting_id_and_energy  (fleet_plan_setting_id,energy) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (fleet_plan_setting_id => fleet_plan_settings.id)
#
class FleetPlanRate < ApplicationRecord
  include TenantScoped
  audited associated_with: :setting

  belongs_to :setting, class_name: "FleetPlanSetting", foreign_key: :fleet_plan_setting_id, inverse_of: :rates

  validates :energy, inclusion: { in: FleetPlan::ENERGIES }
  validates :small_energy, :small_maintenance, :big_energy, :big_maintenance, numericality: { greater_than_or_equal_to: 0 }
end
