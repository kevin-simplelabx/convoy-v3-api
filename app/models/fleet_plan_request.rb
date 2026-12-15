# == Schema Information
#
# Table name: fleet_plan_requests
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  decided_at          :timestamptz
#  effective_from      :date             not null
#  item_key            :string           not null
#  kind                :string           not null
#  note                :text
#  pay_amount          :decimal(12, 2)
#  pay_basis           :string
#  status              :string           default("pending"), not null
#  title               :string           not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  company_id          :bigint           not null
#  created_by_id       :bigint
#  decided_by_id       :bigint
#  fleet_plan_draft_id :bigint           not null
#  from_vehicle_id     :bigint
#  school_route_id     :bigint
#  to_vehicle_id       :bigint
#  trip_id             :bigint
#
# Indexes
#
#  index_fleet_plan_requests_on_company_id_and_status_and_kind  (company_id,status,kind)
#  index_fleet_plan_requests_on_fleet_plan_draft_id             (fleet_plan_draft_id)
#  index_fleet_plan_requests_on_school_route_id                 (school_route_id)
#  index_fleet_plan_requests_on_trip_id                         (trip_id)
#  index_fleet_plan_requests_pending_by_item                    (company_id,item_key) WHERE ((status)::text = 'pending'::text)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (decided_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (fleet_plan_draft_id => fleet_plan_drafts.id)
#  fk_rails_...  (from_vehicle_id => vehicles.id)
#  fk_rails_...  (school_route_id => school_routes.id)
#  fk_rails_...  (to_vehicle_id => vehicles.id)
#  fk_rails_...  (trip_id => trips.id)
#
# A change from an applied draft that the person applying may not approve (Approvals): kind sb = a School Bus route (a School
# Bus admin: owner, admin or `schools`), mgr = any other fixed trip (a manager: owner, admin, or `vehicles` + `finview`).
# The item stays on its bus until approved; approving writes it from effective_from (today when that has passed).
# pay_amount / pay_basis: the operator pay typed at Apply for a move to an operator bus.
class FleetPlanRequest < ApplicationRecord
  include TenantScoped
  audited

  KINDS = %w[sb mgr].freeze
  STATUSES = %w[pending approved declined].freeze

  belongs_to :draft, class_name: "FleetPlanDraft", foreign_key: :fleet_plan_draft_id, inverse_of: :requests
  belongs_to :trip, optional: true
  belongs_to :school_route, optional: true
  belongs_to :from_vehicle, class_name: "Vehicle", optional: true
  belongs_to :to_vehicle, class_name: "Vehicle", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :decided_by, class_name: "User", optional: true

  validates :item_key, :title, :effective_from, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :pay_basis, inclusion: { in: TripAssignment.pay_bases.keys }, allow_nil: true
  validates :pay_amount, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  scope :pending, -> { where(status: "pending") }

  def pending? = status == "pending"

  # Kinds the user may decide (FleetPlan.approver_kinds).
  scope :for_approver, ->(user) { where(kind: FleetPlan.approver_kinds(user)) }
end
