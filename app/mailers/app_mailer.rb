# Emails to Convoy App people. Delivered in the background; until SMTP is set up they are only logged.
class AppMailer < ApplicationMailer
  # A mobile number that was on this account was verified by someone else (numbers get reissued) and moved to them.
  def identity_moved(email, mobile)
    @mobile = mobile
    mail to: email, subject: "#{mobile} moved off your Convoy account"
  end

  # Change Personal Email: the old email is told, in case it was not the person ("We told …, in case it was not you").
  def email_changed(email, new_email)
    @email = email
    @new_email = new_email
    mail to: email, subject: "The email of your Convoy account was changed"
  end

  # Delete Account was asked: removed after 30 days unless they sign in again.
  def delete_requested(email, on)
    @on = on
    mail to: email, subject: "Your Convoy account will be deleted"
  end
end
