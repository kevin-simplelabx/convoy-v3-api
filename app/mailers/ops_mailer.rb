# Ops Control emails to Convoy OS users: an action alert not acknowledged in time (E12, OpsControl::Escalation).
class OpsMailer < ApplicationMailer
  # Checked again at delivery, so mails queued before the setting went off are dropped (no mail call = nothing sent).
  def escalation(alert, user)
    return unless OpsControl::Escalation.emails?

    run = alert.occurrence.decorate
    @manager_name = user.shown_name
    @alert_name = OpsControl::Escalation::NAMES.fetch(alert.kind, alert.kind.humanize)
    @message = alert.message
    @severity = OpsControl::Escalation::SEVERITY[alert.severity]
    @trip_name = run.title
    @run_date = MailFormat.date(alert.occurrence_date)
    @driver = run.driver_info&.dig(:name)
    @vehicle = run.vehicle&.plate
    @raised_at = MailFormat.time(alert.raised_at, alert.company)
    @minutes_open = ((Time.current - alert.raised_at) / 60).floor
    @alert_url = WebLinks.url(:os, "/ops-control")
    designed_mail to: user.email
  end
end
