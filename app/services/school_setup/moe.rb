# Set Up School Bus › Calendar › MOE Calendar (prototype sbwMoe): the four terms of a year and the holidays inside them,
# read from the built-in MOE School Calendar row (V8-R5: the row is the only source of MOE dates; Convoy Admin keeps it).
# Holidays = the company's public holidays + the one-day MOE days off (Teachers' Day, Youth Day...) inside the terms.
# nil when the row does not have the four terms of that year.
module SchoolSetup
  module Moe
    module_function

    # The years a person may pick (this year and next) that the calendar has.
    def years(today = Date.current, cal = Calendar.moe)
      [ today.year, today.year + 1 ].select { calendar(it, cal) }
    end

    # Every pickable year's calendar (one read of the row).
    def all(today = Date.current, cal = Calendar.moe) = years(today, cal).map { calendar(it, cal) }

    def calendar(year, cal = Calendar.moe)
      return unless cal

      span = Date.new(year)..Date.new(year, 12, 31)
      days = cal.days.select { span.cover?(it.starts_on) }
      terms = days.select(&:term?).sort_by(&:starts_on).map { { starts_on: it.starts_on, ends_on: it.ends_on } }
      return unless terms.size == 4

      { year:, label: "Term", terms:, holidays: holidays(year, days, terms) }
    end

    def holidays(year, days, terms)
      inside = ->(d) { terms.any? { d.between?(it[:starts_on], it[:ends_on]) } }
      public = PublicHoliday.in_year(year).order(:date).map { { name: it.name, starts_on: it.date, ends_on: it.date, public_holiday_id: it.id } }
      taken = public.to_set { it[:starts_on] }
      school = days.select { it.off? && it.starts_on == it.ends_on && taken.exclude?(it.starts_on) }
                   .map { { name: it.label.presence || it.kind_name, starts_on: it.starts_on, ends_on: it.starts_on, public_holiday_id: nil } }
      (public + school).select { inside.(it[:starts_on]) }.sort_by { [ it[:starts_on], it[:name] ] }
    end
  end
end
