# == Schema Information
#
# Table name: school_plan_steps
# Database name: primary
#
#  id             :bigint           not null, primary key
#  at             :timestamptz      not null
#  expect_digest  :string           not null
#  label          :string           not null
#  permission     :string           default("update?"), not null
#  seq            :integer          not null
#  snapshot       :jsonb            not null
#  undone_at      :timestamptz
#  company_id     :bigint           not null
#  routing_run_id :bigint
#  school_plan_id :bigint           not null
#  user_id        :bigint
#
# Indexes
#
#  index_school_plan_steps_on_company_id              (company_id)
#  index_school_plan_steps_on_routing_run_id          (routing_run_id) WHERE (routing_run_id IS NOT NULL)
#  index_school_plan_steps_on_school_plan_id_and_seq  (school_plan_id,seq) UNIQUE
#  index_school_plan_steps_on_user_id                 (user_id) WHERE (user_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (routing_run_id => routing_runs.id) ON DELETE => nullify
#  fk_rails_...  (school_plan_id => school_plans.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# One change made on a School Bus route plan, kept so it can be undone and redone (V8-F1, Plans::Steps). Steps of a
# plan are numbered (seq); the ones not undone are the Undo list (last = next to undo), the undone ones the Redo list
# (first = next to redo). snapshot = the plan to put back when the step is applied next (Plans::Snapshot);
# expect_digest = the digest the plan must have then, else the plan was changed elsewhere and the step is stale.
class SchoolPlanStep < ApplicationRecord
  include TenantScoped

  KEEP = 50
  PERMISSIONS = %w[update? pay_setup? money_setup?].freeze

  belongs_to :plan, class_name: "SchoolPlan", foreign_key: :school_plan_id, inverse_of: :steps
  belongs_to :user, optional: true
  belongs_to :routing_run, optional: true

  validates :label, :seq, :expect_digest, :at, presence: true
  validates :permission, inclusion: { in: PERMISSIONS }

  scope :active, -> { where(undone_at: nil) }
  scope :undone, -> { where.not(undone_at: nil) }

  def undone? = undone_at.present?

  # What the FE keeps for its Undo / Redo buttons.
  def as_meta = { id:, plan_id: school_plan_id, label:, undone: undone? }
end
