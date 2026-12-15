# One fixed cost line of Plan's standard (instalment, insurance, road tax, parking, LTA inspection, GPS / dashcam, washing): the
# amount for a small / big bus (a month, or a year for insurance, road tax and inspection) and whether the line takes the standard
# or each bus's own records. Inspection and GPS are standard only.
# == Schema Information
#
# Table name: fleet_plan_fixed_lines
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  big_amount            :decimal(12, 2)   default(0.0), not null
#  line                  :string           not null
#  small_amount          :decimal(12, 2)   default(0.0), not null
#  source                :string           default("standard"), not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  company_id            :bigint           not null
#  fleet_plan_setting_id :bigint           not null
#
# Indexes
#
#  index_fleet_plan_fixed_lines_on_company_id                      (company_id)
#  index_fleet_plan_fixed_lines_on_fleet_plan_setting_id_and_line  (fleet_plan_setting_id,line) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (fleet_plan_setting_id => fleet_plan_settings.id)
#
class FleetPlanFixedLine < ApplicationRecord
  include TenantScoped
  audited associated_with: :setting

  belongs_to :setting, class_name: "FleetPlanSetting", foreign_key: :fleet_plan_setting_id, inverse_of: :fixed_lines

  validates :line, inclusion: { in: FleetPlan::LINES.keys }
  validates :source, inclusion: { in: FleetPlan::SOURCES }
  validates :small_amount, :big_amount, numericality: { greater_than_or_equal_to: 0 }
  validate { errors.add(:source, "is not available for #{FleetPlan::LINES[line][:label]}: it is not kept in Vehicle Financials") if source == "records" && FleetPlan::LINES.dig(line, :records) == false }
end
