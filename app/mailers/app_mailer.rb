# Emails to Convoy App people. Delivered in the background through SendGrid (logged only without SENDGRID_API_KEY).
class AppMailer < ApplicationMailer
  # The design's `reason` values (E7; AppSignInCode purposes that can go to an email): each has its own first line.
  CODE_PURPOSES = %w[sign_up work new_device reset confirm change].freeze

  # A one-time code (AppSignInCode) sent to an email.
  def code(email, code, purpose)
    raise ArgumentError, "unknown purpose #{purpose}" unless CODE_PURPOSES.include?(purpose)

    @code = code
    @reason = purpose
    @minutes = AppSignInCode::TTL.in_minutes.to_i
    designed_mail to: email
  end

  # A mobile number that was on this account was verified by someone else (numbers get reissued) and moved to them.
  def identity_moved(email, mobile)
    @mobile = mobile
    designed_mail to: email
  end

  # Change Personal Email: the old email is told, in case it was not the person ("We told …, in case it was not you").
  def email_changed(email, new_email)
    @old_email = email
    @new_email = new_email
    designed_mail to: email
  end

  # Delete Account was asked: removed after 30 days unless they sign in again.
  def delete_requested(email, on)
    @delete_on = on.strftime("%-d %b %Y")
    designed_mail to: email
  end
end
