# Set Up School Bus › Calendar › MOE Calendar (prototype sbwMoe): the four MOE terms of a year worked out from the
# March, June, September and Year-End holidays of the MOE preset (config/presets/moe_school_holidays.yml), and the
# holidays inside the terms: the company's public holidays and the one-day MOE school holidays. nil when the preset
# does not have that year.
module SchoolSetup
  module Moe
    BREAKS = [ "March Holidays", "June Holidays", "September Holidays", "Year-End Holidays" ].freeze

    module_function

    # The years a person may pick (this year and next) that the preset has.
    def years(today = Date.current) = [ today.year, today.year + 1 ].select { calendar(it) }

    def calendar(year)
      rows = Calendar::MOE_PRESET.select { it["from"].start_with?(year.to_s) }
      breaks = BREAKS.map { |name| rows.find { it["label"] == name } }
      return if breaks.any?(&:nil?)

      terms = breaks.each_with_index.map do |h, i|
        from = i.zero? ? Date.new(year, 1, 2) : Date.iso8601(breaks[i - 1]["to"]) + 1
        { starts_on: weekday(from, 1), ends_on: weekday(Date.iso8601(h["from"]) - 1, -1) }
      end
      { year:, label: "Term", terms:, holidays: holidays(year, rows, terms) }
    end

    def holidays(year, rows, terms)
      inside = ->(d) { terms.any? { d.between?(it[:starts_on], it[:ends_on]) } }
      public = PublicHoliday.in_year(year).order(:date).map { { name: it.name, starts_on: it.date, ends_on: it.date, public_holiday_id: it.id } }
      taken = public.to_set { it[:starts_on] }
      school = rows.select { it["to"].blank? || it["to"] == it["from"] }.filter_map do |r|
        d = Date.iso8601(r["from"])
        { name: r["label"], starts_on: d, ends_on: d, public_holiday_id: nil } unless taken.include?(d)
      end
      (public + school).select { inside.(it[:starts_on]) }.sort_by { [ it[:starts_on], it[:name] ] }
    end

    def weekday(date, dir)
      date += dir while date.saturday? || date.sunday?
      date
    end
  end
end
