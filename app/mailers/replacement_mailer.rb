# E11: a change of driver and / or vehicle on someone's trip, sent as "<company> via Convoy": from the Replace dialog
# (Replacements::Emails) or, on a booking run that had its Bus Details, by itself (Bookings::BusEmails, V8-B4; logged).
class ReplacementMailer < ApplicationMailer
  include BookingEmailTracked

  def change(replacement, run, email, name, **fields)
    change_fields(run, name, **fields)
    @run_date = replacement.for_run? || replacement.starts_on == replacement.ends_on ? MailFormat.date(run.date) :
      "#{MailFormat.date(run.date)} to #{MailFormat.date(replacement.ends_on)}"
    designed_mail to: email, company: replacement.company
  end

  # The same email for one booking run whose bus or driver changed after Bus Details (any cause: Move, replacement).
  def bus_change(run, email, name, **fields)
    change_fields(run, name, **fields)
    @run_date = MailFormat.date(run.date)
    @old_vehicle ||= "the bus in the Bus Details email"
    designed_mail to: email, company: run.company, template: "change"
  end

  private

  def change_fields(run, name, new_driver: nil, old_driver: nil, new_driver_phone: nil, new_vehicle: nil, old_vehicle: nil, reason: nil)
    @name = name.presence || "there"
    @trip_name = run.decorate.title
    @pickup_time = MailFormat.time(run.start_time, run.company)
    @new_driver = new_driver
    @old_driver = old_driver || "the regular driver"
    @new_driver_phone = new_driver_phone
    @new_vehicle = new_vehicle
    @old_vehicle = old_vehicle
    @reason = reason
  end
end
