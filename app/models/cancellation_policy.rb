# A cancellation policy (V3 F1): the company's (no client, no booking; none saved = Cancellations::DEFAULT), a Managed
# Client's own (Managed Clients > Cancellation Policy, Own Policy), or the copy a booking takes when it is submitted so
# later changes only affect new bookings. Resolved by Cancellations::Policy; rules in Cancellations.
# == Schema Information
#
# Table name: cancellation_policies
# Database name: primary
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  booking_id :bigint
#  client_id  :bigint
#  company_id :bigint           not null
#
# Indexes
#
#  index_cancellation_policies_company        (company_id) UNIQUE WHERE ((client_id IS NULL) AND (booking_id IS NULL))
#  index_cancellation_policies_on_booking_id  (booking_id) UNIQUE WHERE (booking_id IS NOT NULL)
#  index_cancellation_policies_on_client_id   (client_id) UNIQUE WHERE (client_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (booking_id => bookings.id) ON DELETE => cascade
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (company_id => companies.id)
#
class CancellationPolicy < ApplicationRecord
  include TenantScoped
  audited
  has_associated_audits

  MAX_TIERS = 6

  belongs_to :client, optional: true
  belongs_to :booking, optional: true
  has_many :tiers, -> { order(:position, :id) }, class_name: "CancellationPolicyTier", dependent: :delete_all, inverse_of: :policy

  scope :for_company, -> { where(client_id: nil, booking_id: nil) }

  def rules = tiers.map(&:to_rule)

  # The note under the policy dialog (prototype cxPolVals gstNote).
  def self.gst_note(gst)
    return "GST is off in Finance Settings, so fees carry no GST." unless gst.on?

    "GST is on in Finance Settings: % tiers apply to the price incl. GST, a fixed fee is entered incl. GST, and customers see \"incl. GST\"."
  end
end
