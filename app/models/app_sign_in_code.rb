# A 6-digit one-time code for the Convoy App, sent to a mobile or email. Purposes:
# - login: Log In, Mobile tab (an account has the mobile)
# - sign_up: Create Account step 2 (no account has the mobile / email; the right code creates it)
# - work: Log In, Work tab (logs in, or creates the account when no one has the work email)
# - new_device: the second code to the account's other personal contact on a phone it has not used before
# - reset: Forgot Password, to the personal email
# - confirm: "Confirm it is you", to the current contact (before a change, or turning on Face ID)
# - change: to a mobile / email being added (Mobile and Emails, Create Account step 4)
# Only an HMAC of the code is kept. It works once, for 10 minutes, with 5 tries; a new code replaces older ones for the
# same target, purpose and account. Codes to an email are random (ConvoyApp.email_code) and emailed (AppMailer.code, E7);
# codes to a mobile are always ConvoyApp.otp_code (123456) and not sent until SMS goes out.
# == Schema Information
#
# Table name: app_sign_in_codes
# Database name: primary
#
#  id             :bigint           not null, primary key
#  attempts       :integer          default(0), not null
#  code_digest    :string           not null
#  expires_at     :datetime         not null
#  ip             :string
#  purpose        :string           not null
#  target         :string           not null
#  used_at        :datetime
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  app_account_id :bigint
#
# Indexes
#
#  index_app_sign_in_codes_on_target_and_created_at  (target,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => cascade
#
class AppSignInCode < ApplicationRecord
  TTL = 10.minutes
  MAX_ATTEMPTS = 5
  PER_HOUR = 5

  belongs_to :app_account, optional: true

  enum :purpose, %w[login sign_up work new_device reset confirm change].index_by(&:itself), prefix: :for, scopes: false, validate: true

  scope :usable, -> { where(used_at: nil).where("expires_at > ?", Time.current).where("attempts < ?", MAX_ATTEMPTS) }

  # A new code for the target (older unused ones stop working), emailed when the target is an email; 422 after 5 codes an
  # hour (OtpLimits). Returns the record.
  def self.issue!(target, purpose:, account: nil, ip: nil)
    if OtpLimits.on? && where(target:, created_at: 1.hour.ago..).count >= PER_HOUR
      raise ApplicationService::Error.new("Too many codes were asked for. Wait an hour, then ask for a new code", code: "too_many_codes")
    end

    email = target.include?("@")
    code = email ? ConvoyApp.email_code : ConvoyApp.otp_code
    record = transaction do
      where(target:, purpose:, app_account_id: account&.id, used_at: nil).update_all(used_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      create!(target:, purpose:, app_account: account, code_digest: digest(code), expires_at: TTL.from_now, ip:)
    end
    AppMailer.code(target, code, purpose.to_s).deliver_later if email
    record
  end

  def self.digest(code) = OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "app-code:#{code}")

  # Checks the latest usable code of the target (for this purpose / account); raises the message the screen shows.
  def self.check!(target, code, purpose:, account: nil)
    record = usable.where(target:, purpose:, app_account_id: account&.id).order(created_at: :desc).first
    raise ApplicationService::Error.new("That code has expired. Ask for a new code", code: "code_expired", field: :code) unless record
    raise ApplicationService::Error.new("That code is not right. Check the code you were sent and enter it again", code: "code_wrong", field: :code, details: { code: [ "is not right" ] }) unless record.check!(code)

    record
  end

  # True when the code matches (and marks it used, once: two requests with the same code can't both pass); counts the
  # try otherwise.
  def check!(code)
    if ActiveSupport::SecurityUtils.secure_compare(code_digest, self.class.digest(code.to_s.strip))
      self.class.where(id:, used_at: nil).update_all(used_at: Time.current) == 1 # rubocop:disable Rails/SkipsModelValidations
    else
      increment!(:attempts) # rubocop:disable Rails/SkipsModelValidations
      false
    end
  end
end
