# == Schema Information
#
# Table name: fleet_plan_drafts
# Database name: primary
#
#  id             :bigint           not null, primary key
#  applied_at     :timestamptz
#  effective_from :date             not null
#  lock_version   :integer          default(0), not null
#  name           :string           not null
#  note           :text
#  status         :string           default("draft"), not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  applied_by_id  :bigint
#  company_id     :bigint           not null
#  created_by_id  :bigint
#
# Indexes
#
#  idx_on_company_id_status_effective_from_d0c5c190bd  (company_id,status,effective_from)
#
# Foreign Keys
#
#  fk_rails_...  (applied_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#
# A Plan draft (V4-F3): changes over Live (moves of fixed items between buses, default drivers) that take effect on a date.
# Its base is Live on effective_from when it was started (one item row each); an item not moved follows Live. Applying writes
# the changes into the Scheduler and School Bus from the date (FleetPlan::Apply); an applied draft is read only and kept.
# lock_version: every change to the draft (move, driver, review, edit, apply) checks it (409 when someone else changed it).
class FleetPlanDraft < ApplicationRecord
  include TenantScoped
  audited

  STATUSES = %w[draft applied].freeze

  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :applied_by, class_name: "User", optional: true
  has_many :items, class_name: "FleetPlanDraftItem", inverse_of: :draft, dependent: :delete_all
  has_many :drivers, class_name: "FleetPlanDraftDriver", inverse_of: :draft, dependent: :delete_all
  has_many :requests, class_name: "FleetPlanRequest", inverse_of: :draft, dependent: :restrict_with_error
  has_many :versions, class_name: "FleetPlanVersion", dependent: :nullify

  validates :name, presence: true, length: { maximum: 120 }
  validates :note, length: { maximum: 2000 }
  validates :effective_from, presence: true
  validates :status, inclusion: { in: STATUSES }

  # The list's counts in one query (read by FleetPlanDraftBlueprint).
  scope :with_counts, lambda {
    select("fleet_plan_drafts.*",
           "(SELECT count(*) FROM fleet_plan_draft_items i WHERE i.fleet_plan_draft_id = fleet_plan_drafts.id AND i.moved) AS moves_count",
           "(SELECT count(*) FROM fleet_plan_draft_drivers d WHERE d.fleet_plan_draft_id = fleet_plan_drafts.id) AS drivers_count",
           "(SELECT count(*) FROM fleet_plan_requests r WHERE r.fleet_plan_draft_id = fleet_plan_drafts.id AND r.status = 'pending') AS pending_requests_count")
  }

  def applied? = status == "applied"
end
