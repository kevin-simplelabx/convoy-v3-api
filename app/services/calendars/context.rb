# Which dates a trip runs and how its times move, from the company's public holidays and calendars
# (port of logic/calendars.js). Built once for a date range, then asked many times without queries.
module Calendars
  class Context
    # One date on one calendar: off = label of the day off (nil when it runs), ns = No School, work = Working Holiday,
    # shifts = the days that move times (early, late, shift).
    Day = Struct.new(:off, :ns, :work, :shifts)
    Cal = Data.define(:observed_holidays, :morning_time, :afternoon_time, :days)

    attr_reader :holidays

    # Context for a company and range: loads its holidays and calendar days once. Whole months are loaded, because
    # monthly prices are spread over every run day of the month.
    def self.for(company, from:, to:)
      from = from.beginning_of_month
      to = to.end_of_month
      holidays = PublicHoliday.where(company:, date: from..to).to_h { |h| [ h.date, h ] }
      # V8-C4: the company's calendars + the built-in ones (MOE); terms move no run.
      cals = Calendar.usable_by(company).to_a
      days = CalendarDay.unscoped.where(calendar_id: cals.map(&:id)).where.not(kind: "term").overlapping(from, to).to_a.group_by(&:calendar_id)
      calendars = cals.to_h do |c|
        [ c.id, Cal.new(c.observed_holidays, c.morning_time, c.afternoon_time, expand(days[c.id] || [], from, to)) ]
      end
      new(holidays:, calendars:, observed_holidays: company.observed_holidays)
    end

    # { date => Day } for a calendar's entries within from..to.
    def self.expand(entries, from, to)
      map = Hash.new { |h, d| h[d] = Day.new(nil, false, false, []) }
      entries.each do |x|
        ([ x.starts_on, from ].max..[ x.ends_on, to ].min).each do |d|
          day = map[d]
          if x.off? then day.off ||= x.label.presence || x.kind_name
          elsif x.work? then day.work = true
          else day.shifts << x
          end
          day.ns = true if x.ns?
        end
      end
      map.default_proc = nil
      map
    end

    def initialize(holidays: {}, calendars: {}, observed_holidays: "off")
      @holidays = holidays
      @calendars = calendars
      @observed_holidays = observed_holidays
    end

    def holiday?(date) = @holidays.key?(date)

    # Does a trip skip the date because it is a public holiday? A Working Holiday on its calendar runs;
    # an observed holiday runs when the calendar (or the company, for trips without one) treats it as a working day.
    def skips_public_holiday?(skip, calendar_id, date)
      holiday = @holidays[date]
      return false unless skip && holiday

      cal = @calendars[calendar_id]
      return false if cal&.days&.dig(date)&.work
      return false if holiday.observed && (cal ? cal.observed_holidays : @observed_holidays) == "work"

      true
    end

    # Label of the calendar's day off, or nil when the calendar runs that day.
    def day_off(calendar_id, date) = calendar_id && @calendars[calendar_id]&.days&.dig(date)&.off

    def no_school?(calendar_id, date) = !!(calendar_id && @calendars[calendar_id]&.days&.dig(date)&.ns)

    # Is a trip starting at start_min heading to school (the morning side)? A School Run's own direction wins, never the
    # time of day; otherwise the regular session it starts nearer to.
    def morning?(calendar_id, start_min, direction = nil)
      return direction == "to_school" if direction.present?

      cal = @calendars[calendar_id]
      am, pm = cal ? [ cal.morning_time, cal.afternoon_time ] : [ 450, 810 ]
      (start_min || 480) < (pm > am ? (am + pm) / 2.0 : 720)
    end

    # Minutes a trip starting at start_min moves on a date: Changed Times move every trip,
    # Early Dismissal afternoon (home) trips, Late Arrival morning (to_school) trips.
    def time_shift(calendar_id, date, start_min, direction = nil)
      day = calendar_id && @calendars[calendar_id]&.days&.dig(date)
      return 0 if day.nil? || day.off || day.shifts.empty?

      am = morning?(calendar_id, start_min, direction)
      day.shifts.sum do |x|
        if x.shift? then x.shift_minutes.to_i
        elsif x.early? && !am then x.time_change
        elsif x.late? && am then x.time_change
        else 0
        end
      end
    end

    # Does a recurring pattern run on the date? (weekday, public holidays, calendar days off; not the date range)
    def runs_on?(days:, skip_public_holidays:, calendar_id:, date:)
      days.include?(date.wday) && !skips_public_holiday?(skip_public_holidays, calendar_id, date) && !day_off(calendar_id, date)
    end

    # Does a trip's pattern run on the date? V7-G2: a School Run with 2+ schools runs when at least one of them is open,
    # each by its own calendar (prototype runsOn); cals = trip.school_calendar_ids, passed when asked in a loop. Its weekdays
    # are those of the revision in force on the date (V9-R2), unless given.
    def pattern_runs_on?(trip, date, cals = trip.school_calendar_ids, days: trip.days_on(date))
      return runs_on?(days:, skip_public_holidays: trip.skip_public_holidays, calendar_id: trip.calendar_id, date:) unless cals

      cals.any? { runs_on?(days:, skip_public_holidays: trip.skip_public_holidays, calendar_id: it, date:) }
    end

    # Is a school of a School Run closed on the date by its own calendar (calendar_id)? A one-off trip never is.
    def school_closed?(trip, calendar_id, date)
      trip.recurring? && !runs_on?(days: trip.days_on(date), skip_public_holidays: trip.skip_public_holidays, calendar_id:, date:)
    end

    # Dates between from and to (inclusive) on which a trip runs. A one-off trip gives its own date when inside.
    def trip_dates(trip, from, to)
      return (from..to).cover?(trip.starts_on) ? [ trip.starts_on ] : [] unless trip.recurring?

      first = [ from, trip.starts_on ].max
      last = trip.last_date ? [ to, trip.last_date ].min : to
      return [] if first > last

      cals = trip.school_calendar_ids
      (first..last).select { |d| pattern_runs_on?(trip, d, cals) }
    end

    # Dates a recurring trip would run on (its weekdays, inside its dates) but the calendar skips, with why:
    # { date => "Public holiday: Deepavali" | the calendar's day off label }.
    def trip_skips(trip, from, to)
      return {} unless trip.recurring?

      first = [ from, trip.starts_on ].max
      last = trip.last_date ? [ to, trip.last_date ].min : to
      return {} if first > last

      cals = trip.school_calendar_ids || [ trip.calendar_id ]
      (first..last).each_with_object({}) do |d, out|
        next unless trip.days_on(d).include?(d.wday)

        # V7-G2: with 2+ schools the run is skipped only when every school is off (each school's reason, once).
        why = cals.map { skip_reason(trip.skip_public_holidays, it, d) }
        out[d] = why.uniq.join(" | ") if why.all?
      end
    end

    # Why a date is skipped on a calendar: the public holiday, or the calendar's day off; nil when it runs.
    def skip_reason(skip, calendar_id, date)
      return "Public holiday: #{@holidays[date].name}" if skips_public_holiday?(skip, calendar_id, date)

      day_off(calendar_id, date)
    end

    # No School days in the range that fall on the trip's weekdays inside its dates (runs lost to the calendar).
    def no_school_days(trip, from, to)
      first = [ from, trip.starts_on ].max
      last = trip.last_date ? [ to, trip.last_date ].min : to
      return 0 if first > last || trip.calendar_id.nil?

      (first..last).count { |d| trip.days_on(d).include?(d.wday) && no_school?(trip.calendar_id, d) }
    end

    # Date of the n-th run from start (End: After N occurrences). calendar_ids: a School Run's schools (V7-G2: any open).
    def nth_run_date(start, days:, count:, skip_public_holidays:, calendar_id:, calendar_ids: nil, limit: 3660)
      return nil if start.nil? || days.empty? || count.to_i < 1

      seen = 0
      cals = calendar_ids || [ calendar_id ]
      (start..start + limit).each do |d|
        next unless cals.any? { runs_on?(days:, skip_public_holidays:, calendar_id: it, date: d) }

        seen += 1
        return d if seen >= count
      end
      nil
    end
  end
end
