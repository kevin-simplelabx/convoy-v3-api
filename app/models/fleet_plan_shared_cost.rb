# One Shared Fixed Cost of Plan (office rent, ops staff, software): `amount` a month for the whole company, split equally over the own
# buses that run trips on the board day (FleetPlan::Board). A blank name is saved as "Shared cost"; an amount of 0 counts for nothing.
# == Schema Information
#
# Table name: fleet_plan_shared_costs
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  amount                :decimal(12, 2)   default(0.0), not null
#  name                  :string           not null
#  position              :integer          default(0), not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  company_id            :bigint           not null
#  fleet_plan_setting_id :bigint           not null
#
# Indexes
#
#  index_fleet_plan_shared_costs_on_company_id             (company_id)
#  index_fleet_plan_shared_costs_on_fleet_plan_setting_id  (fleet_plan_setting_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (fleet_plan_setting_id => fleet_plan_settings.id)
#
class FleetPlanSharedCost < ApplicationRecord
  include TenantScoped
  audited associated_with: :setting

  DEFAULT_NAME = "Shared cost".freeze

  belongs_to :setting, class_name: "FleetPlanSetting", foreign_key: :fleet_plan_setting_id, inverse_of: :shared_costs

  before_validation { self.name = name.to_s.squish.presence || DEFAULT_NAME }
  validates :amount, numericality: { greater_than_or_equal_to: 0 }
end
