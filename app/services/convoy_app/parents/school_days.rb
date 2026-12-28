# A school's calendar as the Convoy App shows it (port of the HTML's osCal with Convoy.feed.yearDay): per date nil (a normal
# school day, or a weekend) or a Day: public_holiday, school_holiday (a holiday, or between terms), no_school (an
# operating-day gap) or changed (a special day: Early Dismissal, Late Arrival…; the bus still runs). bus_day? is the School
# Bus rule of Occurrences::RouteGenerator (a school day of the year covering the date; no year = Monday to Friday) and,
# as the HTML, never a public holiday. Read inside the school's company.
module ConvoyApp
  module Parents
    class SchoolDays
      Day = Data.define(:date, :kind, :label, :sub, :bus) do
        def bus? = kind == "changed"
      end

      # kind => [label, what the time means, the bus line]
      SPECIAL = { "early_dismissal" => [ "Early Dismissal", "School ends", "The afternoon bus leaves earlier" ],
                  "late_dismissal" => [ "Late Dismissal", "School ends", "The afternoon bus leaves later" ],
                  "early_arrival" => [ "Early Arrival", "School starts", "The morning bus comes earlier" ],
                  "late_arrival" => [ "Late Arrival", "School starts", "The morning bus comes later" ],
                  "other" => [ "Changed Times", nil, "Bus times change" ] }.freeze
      NO_BUS = "No bus".freeze

      def initialize(school, from, to)
        @years = school.academic_years.where(starts_on: ..to, ends_on: from..).includes(:terms, :holidays, :special_days).to_a
        @holidays = PublicHoliday.where(date: from..to).index_by(&:date)
      end

      def bus_day?(date)
        return false if @holidays[date]

        year = year_of(date)
        year ? year.school_day?(date) : date.cwday <= 5
      end

      def day(date)
        if (ph = @holidays[date])
          return Day.new(date:, kind: "public_holiday", label: ph.name.presence || "Public Holiday", sub: "Public holiday", bus: NO_BUS)
        end

        year = year_of(date)
        return if year.nil? || weekend?(date)
        return Day.new(date:, kind: "no_school", label: "No School", sub: "#{Date::DAYNAMES[date.wday]} is not a school day", bus: NO_BUS) unless year.operating_days.include?(date.cwday)

        if (h = year.holidays.find { it.covers?(date) })
          return Day.new(date:, kind: "school_holiday", label: h.name, sub: "School holiday", bus: NO_BUS)
        end
        return Day.new(date:, kind: "school_holiday", label: "School Holidays", sub: "Between terms", bus: NO_BUS) unless year.terms.any? { it.covers?(date) }

        special(date, year)
      end

      # Weekdays with an entry, in order.
      def days(from, to) = (from..to).reject { weekend?(it) }.filter_map { day(it) }

      # Coming Up: one row per run of weekdays with the same entry (weekends inside a run do not break it), as the HTML.
      def runs(from, to)
        list = []
        open = false
        (from..to).each do |d|
          next if weekend?(d)

          x = day(d)
          last = list.last
          if x.nil? then open = false
          elsif open && [ last[:kind], last[:label], last[:sub] ] == [ x.kind, x.label, x.sub ] then last[:to] = d
          else
            list << { from: d, to: d, kind: x.kind, label: x.label, sub: x.sub, bus: x.bus }
            open = true
          end
        end
        list
      end

      private

      def weekend?(date) = date.saturday? || date.sunday?

      def year_of(date) = @years.find { it.starts_on <= date && date <= it.ends_on }

      def special(date, year)
        sp = year.special_days.find { it.date == date } or return
        label, lead, bus = SPECIAL.fetch(sp.kind)
        sub = [ (lead && sp.time && "#{lead} #{TimeText.hm(sp.time)}"), sp.description.presence ].compact.join(" | ")
        Day.new(date:, kind: "changed", label:, sub:, bus:)
      end
    end
  end
end
