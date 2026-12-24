# Account › Email (Complete My Profile step 2): an email and password so the driver can sign in without the SMS code
# ("protects your account if your number is recycled"). A new email is not verified until the code emailed to it is
# entered (verify); only a verified email gets the new-device code. Changing them later needs the current password; a new
# password logs the other phones out (as Change Password).
module DriverApp
  class SetEmail < ApplicationService
    def initialize(jwt:, email:, password: nil, password_confirmation: nil, current_password: nil, ip: nil)
      @jwt = jwt
      @account = jwt.driver_account
      @email = email
      @password = password
      @password_confirmation = password_confirmation
      @current_password = current_password
      @ip = ip
    end

    # Returns the plain email code when one was sent (nil when the email did not change).
    def call
      if @account.password_set? && !@account.valid_password?(@current_password.to_s)
        raise Error.new("Your current password is not right. Check it and enter it again", code: "wrong_password", field: :current_password, details: { current_password: [ "is not right" ] })
      end
      raise Error.new("Enter your email", field_code: "required", field: :email, details: { email: [ "can't be blank" ] }) if @email.blank?
      raise Error.new("Enter a password for your account", field_code: "required", field: :password, details: { password: [ "can't be blank" ] }) if @password.blank? && !@account.password_set?

      @account.assign_attributes(email: @email)
      @account.email_verified_at = nil if @account.email_changed?
      if @password.present?
        @account.assign_attributes(password: @password, password_confirmation: @password_confirmation || @password, password_set_at: Time.current)
      end
      new_password = @password.present? && @account.password_set_at_was.present?
      @account.transaction do
        @account.save!
        ShareProfile.call(account: @account)
        SignOutOthers.call(account: @account, keep: @jwt) if new_password
      end
      self.class.send_code(@account, ip: @ip) unless @account.email_verified?
    end

    # The code to the account's (unverified) email. Returns the plain code.
    def self.send_code(account, ip: nil)
      raise Error.new("Add your email first, then ask for a code", code: "email_needed") if account.email.blank?
      raise Error.new("#{account.email} is already verified, so you do not need a code", code: "already_verified") if account.email_verified?

      _record, code = DriverCode.issue!(purpose: :verify_email, target: account.email, account:, ip:)
      DriverMailer.code(account.email, code, "verify_email").deliver_later
      code
    end

    def self.verify(account, code:)
      raise Error.new("#{account.email} is already verified, so you do not need a code", code: "already_verified") if account.email_verified?

      DriverCode.verify!(purpose: :verify_email, target: account.email.to_s, code:)
      account.update!(email_verified_at: Time.current)
    end
  end
end
