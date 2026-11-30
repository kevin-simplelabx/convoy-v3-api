# One Convoy App sign-in (Bearer token allowlist) on one phone (app_phone). A person may be signed in on several phones.
# sign_in_method: how it proved who it is (code, password, biometric); a code or password sign-in is "fresh" for
# FRESH after it was made, enough to turn on Face ID without "Confirm it is you".
# == Schema Information
#
# Table name: app_jwts
# Database name: primary
#
#  id             :bigint           not null, primary key
#  aud            :string
#  exp            :datetime         not null
#  jti            :string           not null
#  last_used_at   :datetime
#  name           :string
#  sign_in_method :string
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  app_account_id :bigint           not null
#  app_phone_id   :bigint
#
# Indexes
#
#  index_app_jwts_on_app_account_id  (app_account_id)
#  index_app_jwts_on_app_phone_id    (app_phone_id)
#  index_app_jwts_on_exp             (exp)
#  index_app_jwts_on_jti             (jti) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => cascade
#  fk_rails_...  (app_phone_id => app_phones.id) ON DELETE => nullify
#
class AppJwt < ApplicationRecord
  FRESH = 10.minutes

  belongs_to :app_account
  belongs_to :app_phone, optional: true
  has_many :devices, class_name: "AppDevice", dependent: :delete_all

  enum :sign_in_method, { code: "code", password: "password", biometric: "biometric" }, prefix: :by, validate: { allow_nil: true }

  # Signed out (or the account deleted): its WebSocket closes.
  after_destroy_commit { Realtime.disconnect(self) }

  scope :expired, -> { where(exp: ...Time.current) }

  def fresh? = (by_code? || by_password?) && created_at > FRESH.ago

  def touch_used!
    update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < 5.minutes.ago # rubocop:disable Rails/SkipsModelValidations
  end
end
