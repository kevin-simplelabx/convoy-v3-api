# A phone a Convoy App account has signed in on, known by the device id the app makes and keeps (only its SHA-256 is
# stored). Logging in on a phone the account has no row for asks for a second code to the account's other personal
# contact (ConvoyApp::NewDevice). The Face ID / fingerprint key lives here, not on the sign-in: it stays across Sign Out
# and sign-ins on other phones, and ends when turned off, on a password change (other phones) or reset (every phone), or
# when the account is deleted. Key and challenge: BiometricKey.
# == Schema Information
#
# Table name: app_phones
# Database name: primary
#
#  id                   :bigint           not null, primary key
#  biometric_enabled_at :timestamptz
#  biometric_public_key :text
#  challenge_digest     :string
#  challenge_expires_at :timestamptz
#  device_digest        :string           not null
#  last_signed_in_at    :timestamptz
#  name                 :string
#  platform             :string
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  app_account_id       :bigint           not null
#
# Indexes
#
#  index_app_phones_biometric                            (device_digest) WHERE (biometric_public_key IS NOT NULL)
#  index_app_phones_on_app_account_id_and_device_digest  (app_account_id,device_digest) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => cascade
#
class AppPhone < ApplicationRecord
  include BiometricKey

  belongs_to :app_account
  has_many :jwts, class_name: "AppJwt", dependent: :nullify

  enum :platform, { ios: "ios", android: "android" }, validate: { allow_nil: true }

  def self.digest(device_id) = Digest::SHA256.hexdigest("app-device:#{device_id.to_s.strip}")

  # The account's row for this device id, or nil (never seen; blank id).
  def self.find_for(account, device_id)
    device_id.present? ? account.phones.find_by(device_digest: digest(device_id)) : nil
  end

  # The row for this device id, created on the first sign-in from it. Returns the phone.
  def self.remember!(account, device)
    phone = account.phones.find_or_initialize_by(device_digest: digest(device.id))
    phone.update!(name: device.name.to_s.strip.truncate(100).presence || phone.name, platform: device.platform.presence || phone.platform,
                  last_signed_in_at: Time.current)
    phone
  rescue ActiveRecord::RecordNotUnique
    retry
  end
end
