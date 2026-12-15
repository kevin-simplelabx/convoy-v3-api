# == Schema Information
#
# Table name: fleet_plan_versions
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  auto                :boolean          default(FALSE), not null
#  date                :date             not null
#  name                :string           not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  company_id          :bigint           not null
#  created_by_id       :bigint
#  fleet_plan_draft_id :bigint
#
# Indexes
#
#  index_fleet_plan_versions_on_company_id_and_created_at  (company_id,created_at)
#  index_fleet_plan_versions_on_fleet_plan_draft_id        (fleet_plan_draft_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (fleet_plan_draft_id => fleet_plan_drafts.id) ON DELETE => nullify
#
# A saved version of the plan (Version History): every fixed item on its bus and each bus's default driver on `date`. Saved each
# time a draft is applied (auto, with the draft) and by Save Version of Live (V4-F4). Rows, never changed after they are written.
class FleetPlanVersion < ApplicationRecord
  include TenantScoped
  audited

  belongs_to :draft, class_name: "FleetPlanDraft", foreign_key: :fleet_plan_draft_id, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :items, class_name: "FleetPlanVersionItem", inverse_of: :version, dependent: :delete_all
  has_many :drivers, class_name: "FleetPlanVersionDriver", inverse_of: :version, dependent: :delete_all

  validates :name, presence: true, length: { maximum: 160 }
  validates :date, presence: true

  # The list's counts in one query (read by FleetPlanVersionBlueprint).
  scope :with_counts, lambda {
    select("fleet_plan_versions.*",
           "(SELECT count(*) FROM fleet_plan_version_items i WHERE i.fleet_plan_version_id = fleet_plan_versions.id) AS items_count",
           "(SELECT count(*) FROM fleet_plan_version_drivers d WHERE d.fleet_plan_version_id = fleet_plan_versions.id) AS drivers_count")
  }
end
