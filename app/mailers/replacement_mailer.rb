# E11: a change of driver and / or vehicle on someone's trip (Replacements::Emails), sent as "<company> via Convoy".
class ReplacementMailer < ApplicationMailer
  def change(replacement, run, email, name, new_driver: nil, old_driver: nil, new_driver_phone: nil, new_vehicle: nil, old_vehicle: nil, reason: nil)
    @name = name.presence || "there"
    @trip_name = run.decorate.title
    @run_date = replacement.for_run? || replacement.starts_on == replacement.ends_on ? MailFormat.date(run.date) :
      "#{MailFormat.date(run.date)} to #{MailFormat.date(replacement.ends_on)}"
    @pickup_time = Clock.hm(run.start_time)
    @new_driver = new_driver
    @old_driver = old_driver || "the regular driver"
    @new_driver_phone = new_driver_phone
    @new_vehicle = new_vehicle
    @old_vehicle = old_vehicle
    @reason = reason
    designed_mail to: email, company: replacement.company
  end
end
