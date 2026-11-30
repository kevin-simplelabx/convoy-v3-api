# A phone a Convoy Driver app account has signed in on, known by the device id the app makes and keeps (only its
# SHA-256 is stored). Signing in from a phone the account has no row for asks for an email code first (new device).
# The biometric log-in key lives here, not on the sign-in: it stays when the driver signs in on another phone, and ends
# when turned off, on Log Out of All Other Devices (other phones), a password change or reset, or account deletion.
# Biometric key and challenge: BiometricKey.
# == Schema Information
#
# Table name: driver_phones
# Database name: primary
#
#  id                   :bigint           not null, primary key
#  biometric_enabled_at :timestamptz
#  biometric_public_key :text
#  challenge_digest     :string
#  challenge_expires_at :timestamptz
#  country              :string
#  device_digest        :string           not null
#  last_signed_in_at    :timestamptz
#  name                 :string
#  platform             :string
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  driver_account_id    :bigint           not null
#
# Indexes
#
#  index_driver_phones_on_driver_account_id_and_device_digest  (driver_account_id,device_digest) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#
class DriverPhone < ApplicationRecord
  include BiometricKey

  belongs_to :driver_account
  has_many :jwts, class_name: "DriverJwt", dependent: :nullify

  enum :platform, { ios: "ios", android: "android" }, validate: { allow_nil: true }

  def self.digest(device_id) = Digest::SHA256.hexdigest("driver-device:#{device_id.to_s.strip}")

  # The account's row for this device id, or nil (never seen; blank id).
  def self.find_for(account, device_id)
    device_id.present? ? account.phones.find_by(device_digest: digest(device_id)) : nil
  end

  # The row for this device id, created on first sign-in. Returns the phone.
  def self.remember!(account, device_id, name: nil, platform: nil, country: nil)
    phone = account.phones.find_or_initialize_by(device_digest: digest(device_id))
    phone.update!(name: name.to_s.strip.truncate(100).presence || phone.name, platform: platform.presence || phone.platform,
                  country:, last_signed_in_at: Time.current)
    phone
  rescue ActiveRecord::RecordNotUnique
    retry
  end
end
