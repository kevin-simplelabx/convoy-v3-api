# == Schema Information
#
# Table name: fleet_plan_draft_items
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  based_at            :timestamptz      not null
#  item_key            :string           not null
#  live_decision       :string
#  moved               :boolean          default(FALSE), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  base_vehicle_id     :bigint
#  company_id          :bigint           not null
#  fleet_plan_draft_id :bigint           not null
#  vehicle_id          :bigint
#
# Indexes
#
#  idx_on_fleet_plan_draft_id_item_key_bde2bd3910  (fleet_plan_draft_id,item_key) UNIQUE
#  index_fleet_plan_draft_items_on_company_id      (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (base_vehicle_id => vehicles.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (fleet_plan_draft_id => fleet_plan_drafts.id) ON DELETE => cascade
#  fk_rails_...  (vehicle_id => vehicles.id)
#
# One fixed item of a draft's base (FleetPlan::Live key): the bus Live had (base_vehicle_id, at based_at) and, when `moved`, the bus
# the draft puts it on (vehicle_id nil = Unassigned). Not moved = the item follows Live. live_decision = the last review of a Live
# change on it (keep: Keep My Plan, take: Take Live, added: Add to Draft; noted rows are deleted).
class FleetPlanDraftItem < ApplicationRecord
  include TenantScoped
  audited associated_with: :draft

  DECISIONS = %w[keep take added noted].freeze

  belongs_to :draft, class_name: "FleetPlanDraft", foreign_key: :fleet_plan_draft_id, inverse_of: :items
  belongs_to :base_vehicle, class_name: "Vehicle", optional: true
  belongs_to :vehicle, optional: true

  validates :item_key, presence: true, uniqueness: { scope: :fleet_plan_draft_id }
  validates :live_decision, inclusion: { in: DECISIONS }, allow_nil: true
  validates :vehicle_id, absence: true, unless: :moved
end
