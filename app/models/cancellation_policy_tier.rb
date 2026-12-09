# One tier of a cancellation policy: "under X hours" before pick-up (hours) or "on the day" (on_the_day), charging a % of
# the trip price incl. GST (fee_kind pct) or a fixed S$ fee entered incl. GST (fee_kind amount).
# == Schema Information
#
# Table name: cancellation_policy_tiers
# Database name: primary
#
#  id                     :bigint           not null, primary key
#  amount                 :decimal(12, 2)
#  fee_kind               :string           default("pct"), not null
#  hours                  :integer
#  on_the_day             :boolean          default(FALSE), not null
#  pct                    :integer
#  position               :integer          default(0), not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  cancellation_policy_id :bigint           not null
#  company_id             :bigint           not null
#
# Indexes
#
#  index_cancellation_policy_tiers_hours          (cancellation_policy_id,hours) UNIQUE WHERE (hours IS NOT NULL)
#  index_cancellation_policy_tiers_on_company_id  (company_id)
#  index_cancellation_policy_tiers_on_policy      (cancellation_policy_id,position)
#  index_cancellation_policy_tiers_one_day        (cancellation_policy_id) UNIQUE WHERE on_the_day
#
# Foreign Keys
#
#  fk_rails_...  (cancellation_policy_id => cancellation_policies.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#
class CancellationPolicyTier < ApplicationRecord
  include TenantScoped
  audited associated_with: :policy

  belongs_to :policy, class_name: "CancellationPolicy", foreign_key: :cancellation_policy_id, inverse_of: :tiers

  enum :fee_kind, { pct: "pct", amount: "amount" }, prefix: :fee_in, validate: true

  def to_rule = Cancellations::Tier.new(hours:, day: on_the_day, pct: (pct if fee_in_pct?), amount: (amount if fee_in_amount?))
end
