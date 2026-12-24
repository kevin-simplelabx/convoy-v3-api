class CalendarDayPolicy < CalendarPolicy
  private

  def built_in? = !!record.calendar&.built_in?
end
