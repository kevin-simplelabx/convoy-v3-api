# Templates are built from mail_designs/ (bin/rails mail:build); each mailer sets one instance variable per design field.
class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAIL_FROM", "Convoy <no-reply@convoy.sg>")
  layout "mailer"

  helper do
    # Absolute URL of a design image (public/mail, copied there by bin/rails mail:build).
    def mail_image_url(name)
      ActionDispatch::Http::URL.full_url_for(ActionMailer::Base.default_url_options.merge(path: "/mail/#{name}"))
    end
  end

  private

  # mail with the subject of the design (<action>_subject.text.erb, built from subject.txt).
  def designed_mail(to:)
    subject = render_to_string(template: "#{mailer_name}/#{action_name}_subject", formats: [ :text ], layout: false)
    mail(to:, subject: subject.squish)
  end
end
