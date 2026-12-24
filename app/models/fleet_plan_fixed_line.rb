# One fixed cost line of Plan's standard (instalment, insurance, road tax, parking, LTA inspection, GPS / dashcam, washing): the
# amount per size band (s up to 15 seats, m 16–35, b 36 and up; a month, or a year for insurance, road tax and inspection) and
# Use Records (on: each bus's own records come first, the standard is the backup). Inspection and GPS are standard only.
# == Schema Information
#
# Table name: fleet_plan_fixed_lines
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  b_amount              :decimal(12, 2)   default(0.0), not null
#  line                  :string           not null
#  m_amount              :decimal(12, 2)   default(0.0), not null
#  s_amount              :decimal(12, 2)   default(0.0), not null
#  use_records           :boolean          default(TRUE), not null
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
  validates :use_records, inclusion: { in: [ true, false ] }
  validates :s_amount, :m_amount, :b_amount, numericality: { greater_than_or_equal_to: 0 }
  validate { errors.add(:use_records, "Use Records is not available for #{FleetPlan::LINES[line][:label]} because it is not kept in records. Turn it off") if use_records && FleetPlan::LINES.dig(line, :records) == false }
end
