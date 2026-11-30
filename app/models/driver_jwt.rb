# One Convoy Driver app sign-in (Bearer token allowlist): the phone it is on, how it was made (code, password, biometric),
# and the company membership picked for it with that company's app session (what Ops Control reads as "signed in to the
# Driver app"). A driver may be signed in on several phones (Account Security › Logged-in Devices).
# == Schema Information
#
# Table name: driver_jwts
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  aud                   :string
#  country               :string
#  exp                   :datetime         not null
#  jti                   :string           not null
#  last_used_at          :datetime
#  name                  :string
#  sign_in_method        :string
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  driver_account_id     :bigint           not null
#  driver_app_session_id :bigint
#  driver_id             :bigint
#  driver_phone_id       :bigint
#  operator_driver_id    :bigint
#
# Indexes
#
#  index_driver_jwts_on_driver_account_id   (driver_account_id)
#  index_driver_jwts_on_driver_id           (driver_id)
#  index_driver_jwts_on_driver_phone_id     (driver_phone_id)
#  index_driver_jwts_on_exp                 (exp)
#  index_driver_jwts_on_jti                 (jti) UNIQUE
#  index_driver_jwts_on_operator_driver_id  (operator_driver_id)
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id)
#  fk_rails_...  (driver_app_session_id => driver_app_sessions.id) ON DELETE => nullify
#  fk_rails_...  (driver_id => drivers.id) ON DELETE => nullify
#  fk_rails_...  (driver_phone_id => driver_phones.id) ON DELETE => nullify
#  fk_rails_...  (operator_driver_id => operator_drivers.id) ON DELETE => nullify
#
class DriverJwt < ApplicationRecord
  belongs_to :driver_account
  belongs_to :driver, optional: true
  belongs_to :operator_driver, optional: true
  belongs_to :driver_app_session, optional: true
  belongs_to :driver_phone, optional: true
  has_one :device, class_name: "DriverDevice", dependent: :delete

  # Set on the sign-in that cancelled a scheduled account deletion, so the session answer can say so.
  attr_accessor :deletion_cancelled

  # Signed out (or kicked by a sign-in on another phone): its WebSocket closes.
  after_destroy_commit { Realtime.disconnect(self) }

  # How the sign-in proved who it is. A code or password sign-in is "fresh" for FRESH after it was made: enough to turn on
  # biometric log-in without another code.
  enum :sign_in_method, { code: "code", password: "password", biometric: "biometric" }, prefix: :by, validate: { allow_nil: true }
  FRESH = 10.minutes

  scope :expired, -> { where(exp: ...Time.current) }
  scope :live, -> { where(exp: Time.current..) }

  def fresh? = (by_code? || by_password?) && created_at > FRESH.ago

  # The picked membership (in any company), or nil.
  def membership = ActsAsTenant.without_tenant { driver || operator_driver }

  # Its key ("driver-4"), read from the ids so no company is needed.
  def membership_key
    if driver_id then "driver-#{driver_id}"
    elsif operator_driver_id then "operator_driver-#{operator_driver_id}"
    end
  end

  def touch_used!
    update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < 5.minutes.ago # rubocop:disable Rails/SkipsModelValidations
  end
end
