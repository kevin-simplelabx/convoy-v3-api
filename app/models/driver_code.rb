# A 6-digit one-time code of the Convoy Driver app, sent to a mobile (SMS) or an email. Purposes:
# - sign_in: by mobile number; the account may not exist yet (the first correct code creates it)
# - new_device: to the verified email, when an account signs in on a phone it has not used before
# - reset_password: Forgot Password, to the email
# - verify_email: Add Email, to the new email
# - confirm: "Confirm it's you" to the account's mobile (turning on biometric log-in from Settings)
# - change_mobile_email: Change Mobile Number, step 1, to the account's verified email
# - change_mobile: Change Mobile Number, step 2, to the new number
# - delete_account: Delete Account, to the account's mobile
# Only an HMAC of the code is kept. It works once, for 30 minutes, with 5 tries; a new code for the same target and
# purpose replaces the older ones. SMS codes are always DriverApp.otp_code (123456) until SMS is set up; email codes are
# random and emailed (DriverMailer).
# == Schema Information
#
# Table name: driver_codes
# Database name: primary
#
#  id                :bigint           not null, primary key
#  attempts          :integer          default(0), not null
#  code_digest       :string           not null
#  expires_at        :timestamptz      not null
#  ip                :string
#  purpose           :string           not null
#  target            :string           not null
#  used_at           :timestamptz
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  driver_account_id :bigint
#
# Indexes
#
#  index_driver_codes_on_driver_account_id                  (driver_account_id)
#  index_driver_codes_on_target_and_purpose_and_created_at  (target,purpose,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#
class DriverCode < ApplicationRecord
  TTL = 30.minutes
  MAX_ATTEMPTS = 5
  PER_HOUR = 5
  SMS = %w[sign_in confirm change_mobile delete_account].freeze

  belongs_to :driver_account, optional: true

  enum :purpose, { sign_in: "sign_in", new_device: "new_device", reset_password: "reset_password",
                   verify_email: "verify_email", confirm: "confirm", change_mobile_email: "change_mobile_email",
                   change_mobile: "change_mobile", delete_account: "delete_account" }, prefix: :for, scopes: false, validate: true

  scope :usable, -> { where(used_at: nil).where("expires_at > ?", Time.current).where("attempts < ?", MAX_ATTEMPTS) }

  # A new code (older unused codes for the same target and purpose stop working). Returns [record, plain code].
  # 422 after PER_HOUR codes an hour for the target and purpose (unless OtpLimits is off).
  def self.issue!(purpose:, target:, account: nil, ip: nil)
    if OtpLimits.on? && where(purpose:, target:, created_at: 1.hour.ago..).count >= PER_HOUR
      raise ApplicationService::Error.new("Too many codes were asked for. Wait an hour, then ask for a new code", code: "too_many_codes")
    end

    code = SMS.include?(purpose.to_s) ? DriverApp.otp_code : format("%06d", SecureRandom.random_number(1_000_000))
    transaction do
      where(purpose:, target:, used_at: nil).update_all(used_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      [ create!(purpose:, target:, driver_account: account, code_digest: digest(code), expires_at: TTL.from_now, ip:), code ]
    end
  end

  # Checks the newest usable code for the target and purpose: the record when right (now used), else 422 "expired" or
  # "not right" (the try is counted). where: how the person got it, for the message ("SMS", "email").
  def self.verify!(purpose:, target:, code:, where: SMS.include?(purpose.to_s) ? "SMS" : "email")
    record = usable.where(purpose:, target:).order(created_at: :desc).first
    raise ApplicationService::Error.new("That code has expired. Ask for a new code", code: "code_expired", field: :code, details: { code: [ "has expired" ] }) unless record
    unless record.check!(code)
      raise ApplicationService::Error.new("That code is not right. Check the code in your #{where} and enter it again", code: "code_wrong", field: :code, details: { code: [ "is not right" ] })
    end

    record
  end

  def self.digest(code) = OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "driver-code:#{code}")

  # True when the code matches (and marks it used); counts the try otherwise.
  def check!(code)
    if ActiveSupport::SecurityUtils.secure_compare(code_digest, self.class.digest(code.to_s.strip))
      update!(used_at: Time.current)
      true
    else
      increment!(:attempts) # rubocop:disable Rails/SkipsModelValidations
      false
    end
  end
end
