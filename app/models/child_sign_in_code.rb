# A Child Login code (Convoy App > Household > child > Let [first] Sign In): the QR on the parent's phone that the child's
# phone scans (ConvoyApp::ChildLogin). Valid TTL, works once; a new code cancels the child's older open one, so a child has
# at most one open code. The QR text is "CVK1.<token>" (32 random bytes); only an HMAC of it is stored.
# == Schema Information
#
# Table name: child_sign_in_codes
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  cancelled_at        :datetime
#  code_digest         :string           not null
#  expires_at          :datetime         not null
#  used_at             :datetime
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  dependant_id        :bigint           not null
#  household_member_id :bigint
#
# Indexes
#
#  index_child_sign_in_codes_on_code_digest          (code_digest) UNIQUE
#  index_child_sign_in_codes_on_dependant_id         (dependant_id)
#  index_child_sign_in_codes_on_household_member_id  (household_member_id)
#  index_child_sign_in_codes_one_open                (dependant_id) UNIQUE WHERE ((used_at IS NULL) AND (cancelled_at IS NULL))
#
# Foreign Keys
#
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => cascade
#  fk_rails_...  (household_member_id => household_members.id) ON DELETE => nullify
#
class ChildSignInCode < ApplicationRecord
  TTL = 2.minutes
  PREFIX = "CVK1.".freeze

  belongs_to :dependant
  belongs_to :household_member, optional: true

  # Neither used nor cancelled (it may have expired).
  scope :unspent, -> { where(used_at: nil, cancelled_at: nil) }
  scope :live, -> { unspent.where(expires_at: Time.current..) }

  def self.digest(text) = OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "child-sign-in:#{text}")

  # A new code for the child (cancels the open one). Returns [row, qr text]; the text is never stored.
  def self.issue!(dependant, member)
    text = "#{PREFIX}#{SecureRandom.urlsafe_base64(32)}"
    transaction do
      unspent.where(dependant:).update_all(cancelled_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      [ create!(dependant:, household_member: member, code_digest: digest(text), expires_at: TTL.from_now), text ]
    end
  end

  # The row of a scanned text, or nil (not a Convoy code, or unknown).
  def self.lookup(text)
    text = text.to_s.strip
    text.start_with?(PREFIX) ? find_by(code_digest: digest(text)) : nil
  end

  # Spends the code once (safe against two phones scanning at the same moment): true when this call used it.
  def spend!
    self.class.live.where(id:).update_all(used_at: Time.current) == 1 # rubocop:disable Rails/SkipsModelValidations
  end

  # Why a scanned code cannot sign in: "used", "expired" (also cancelled: the parent closed it or opened a newer one), or nil.
  def refusal
    return "used" if used_at
    return "expired" if cancelled_at || expires_at <= Time.current

    nil
  end
end
