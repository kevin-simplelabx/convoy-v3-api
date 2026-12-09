# Emails to Convoy Driver app drivers: the 6-digit codes of a new phone (Extra Verification), Forgot Password and Add
# Email. Delivered in the background through SendGrid (SENDGRID_API_KEY; logged only without it).
class DriverMailer < ApplicationMailer
  # The design's `reason` values (E1): each has its own first line.
  PURPOSES = %w[new_device reset_password verify_email change_mobile_email].freeze

  def code(email, code, purpose)
    raise ArgumentError, "unknown purpose #{purpose}" unless PURPOSES.include?(purpose)

    @code = code
    @reason = purpose
    @minutes = DriverCode::TTL.in_minutes.to_i
    designed_mail to: email
  end
end
