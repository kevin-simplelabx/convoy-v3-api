# Preview at /rails/mailers (development), on the seeded SimpleDrive data.
class OpsMailerPreview < ActionMailer::Preview
  def escalation = SeededPreview.with { OpsMailer.escalation(OpsAlert.last!, User.find_by!(email: "ops@simpledrive.sg")) }
end
