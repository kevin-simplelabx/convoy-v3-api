# Energy (fuel, or charging for electric) and maintenance (servicing, repairs, tyres) cost per km of one energy type, per size
# band (s up to 15 seats, m 16–35, b 36 and up): the standard, used when a bus has too few records. Petrol buses use the diesel row.
# == Schema Information
#
# Table name: fleet_plan_rates
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  b_energy              :decimal(8, 4)    not null
#  b_maintenance         :decimal(8, 4)    not null
#  energy                :string           not null
#  m_energy              :decimal(8, 4)    not null
#  m_maintenance         :decimal(8, 4)    not null
#  s_energy              :decimal(8, 4)    not null
#  s_maintenance         :decimal(8, 4)    not null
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
  validates :s_energy, :s_maintenance, :m_energy, :m_maintenance, :b_energy, :b_maintenance, numericality: { greater_than_or_equal_to: 0 }
end
