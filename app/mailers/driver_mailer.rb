# Emails to Convoy Driver app drivers: the 6-digit codes of a new phone (Extra Verification), Forgot Password and Add
# Email. Delivered in the background through SendGrid (SENDGRID_API_KEY; logged only without it).
class DriverMailer < ApplicationMailer
  INTRO = {
    "new_device" => "Your Convoy Driver account is logging in on a new phone. Enter this code to confirm it is you:",
    "reset_password" => "Enter this code to set a new password for Convoy Driver:",
    "verify_email" => "Enter this code to confirm this email for your Convoy Driver account:",
    "change_mobile_email" => "Enter this code to change the mobile number of your Convoy Driver account:"
  }.freeze

  def code(email, code, purpose)
    @code = code
    @intro = INTRO.fetch(purpose)
    @minutes = DriverCode::TTL.in_minutes.to_i
    mail to: email, subject: "#{code} is your Convoy Driver code"
  end
end
