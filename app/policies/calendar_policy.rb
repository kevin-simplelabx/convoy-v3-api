# Calendars and public holidays (Settings > Calendars, Change a Day on the Scheduler): everyone in the company reads
# them (trips follow them); users with the vehicles or finance permission change them. A calendar used by trips
# can't be deleted (checked in the controller with a message). V8-C4: a built-in calendar (MOE School Calendar) and its
# days are read only for every company (403); Convoy Admin changes them under /admin/calendars/moe/days.
class CalendarPolicy < ApplicationPolicy
  private

  def write? = super && (user.can?(:vehicles) || user.can?(:finance)) && !built_in?

  def built_in? = record.is_a?(Calendar) && record.built_in?
end
