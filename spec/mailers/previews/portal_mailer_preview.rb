# Preview at /rails/mailers/portal_mailer (development).
class PortalMailerPreview < ActionMailer::Preview
  def sign_in_code_first = PortalMailer.sign_in_code(PortalAccount.new(email: "priya@google.com"), "482913", "first")
  def sign_in_code_reset = PortalMailer.sign_in_code(PortalAccount.new(email: "priya@google.com"), "482913", "reset")
end
