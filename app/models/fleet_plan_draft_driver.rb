# == Schema Information
#
# Table name: fleet_plan_draft_drivers
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  company_id          :bigint           not null
#  driver_id           :bigint
#  fleet_plan_draft_id :bigint           not null
#  vehicle_id          :bigint           not null
#
# Indexes
#
#  idx_on_fleet_plan_draft_id_vehicle_id_b4b25e83ac  (fleet_plan_draft_id,vehicle_id) UNIQUE
#  index_fleet_plan_draft_drivers_on_company_id      (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_id => drivers.id)
#  fk_rails_...  (fleet_plan_draft_id => fleet_plan_drafts.id) ON DELETE => cascade
#  fk_rails_...  (vehicle_id => vehicles.id)
#
# A bus's default driver from the draft's date (driver nil = no default driver). Own buses only. Applying writes it as a
# VehicleDriverSchedule entry from that date.
class FleetPlanDraftDriver < ApplicationRecord
  include TenantScoped
  audited associated_with: :draft

  belongs_to :draft, class_name: "FleetPlanDraft", foreign_key: :fleet_plan_draft_id, inverse_of: :drivers
  belongs_to :vehicle
  belongs_to :driver, optional: true

  validates :vehicle_id, uniqueness: { scope: :fleet_plan_draft_id }
end
