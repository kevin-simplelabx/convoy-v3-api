# Emails to Convoy OS users. Delivered in the background through SendGrid (logged only without SENDGRID_API_KEY).
class UserMailer < ApplicationMailer
  # Forgot Password (E8): the single-use link to the front end's Set a New Password page.
  def reset_password(user, token)
    @name = user.name
    @reset_url = WebLinks.url(:os, "/reset-password", token:)
    @minutes = Devise.reset_password_within.in_minutes.to_i
    designed_mail to: user.email
  end
end
