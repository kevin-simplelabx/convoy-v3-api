# Outgoing email: SendGrid SMTP when SENDGRID_API_KEY is set (staging / production, a Kamal secret), else nothing is
# sent (dev: logged only). Sender "Convoy" (MAIL_FROM; hello@convoy.sg is the SendGrid-verified sender). MailGuard keeps
# staging mail to the MAIL_ONLY_TO domains.
ActiveSupport.on_load(:action_mailer) do
  unless Rails.env.test?
    if ENV["SENDGRID_API_KEY"].present?
      self.delivery_method = :smtp
      self.smtp_settings = {
        address: "smtp.sendgrid.net", port: 587, domain: ENV.fetch("APP_HOST", "convoy.sg"), authentication: :plain,
        enable_starttls_auto: true, user_name: "apikey", password: ENV["SENDGRID_API_KEY"]
      }
    else
      self.delivery_method = :test
    end
  end
  register_interceptor(MailGuard)
end
