# A bus's own Plan goals (Goals for <plate>): target a month, stretch goal as a % above the target, fixed costs a month for this bus
# and its place in the manual bus order. Empty = the company's size default; a row with nothing set is removed.
# == Schema Information
#
# Table name: fleet_plan_vehicle_goals
# Database name: primary
#
#  id            :bigint           not null, primary key
#  fixed_monthly :decimal(12, 2)
#  position      :integer
#  stretch_pct   :decimal(5, 2)
#  target        :decimal(12, 2)
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  company_id    :bigint           not null
#  vehicle_id    :bigint           not null
#
# Indexes
#
#  index_fleet_plan_vehicle_goals_on_company_id  (company_id)
#  index_fleet_plan_vehicle_goals_on_vehicle_id  (vehicle_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (vehicle_id => vehicles.id)
#
class FleetPlanVehicleGoal < ApplicationRecord
  include TenantScoped
  audited associated_with: :vehicle

  belongs_to :vehicle, inverse_of: :plan_goal

  validates :target, :stretch_pct, :fixed_monthly, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true

  def blank_goal? = target.nil? && stretch_pct.nil? && fixed_monthly.nil? && position.nil?
end
