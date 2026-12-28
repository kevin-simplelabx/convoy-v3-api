# The one rule for which period of a rate plan (driver pay) or a rate card (client prices) is used, and what the Priority
# and Coverage card shows (V9-R1; port of driver-pay.js cover / covAll / overlaps and bookings.js rcHit / rcPerAll).
# The periods come in order: where several cover a minute, the first one is used. A range past midnight belongs to the
# day it starts, and an end of 23:59 means the end of the day.
# ph: what a public holiday means.
#   :only  driver pay: only PH periods count, plus a period running on from the night before (a PH night runs on too).
#   :also  client prices: the weekday's periods still count, so a PH period must be above them to be used.
# Pure: a period is anything with #days (mon..sun, ph) and #time_spans ([[from, to]] in minutes).
class PeriodPriority
  DAYS = %w[mon tue wed thu fri sat sun ph].freeze
  DAY_END = 1440
  # On the Coverage of client prices a public holiday is shown as a Wednesday, as the prototype does.
  PH_WEEKDAY = "wed".freeze

  # day, from, to (minutes) and the periods covering them, the one used first.
  Slice = Data.define(:day, :from, :to, :periods)
  # used is above other. spans: [{ days:, from:, to: }].
  Overlap = Data.define(:used, :other, :spans) do
    def signature = PeriodPriority.signature(used, other)
  end

  # What makes an overlap the same one as last time: the days and times of both periods.
  def self.signature(used, other)
    [ used, other ].map { |p| "#{(DAYS & p.days).join(',')} #{p.time_spans.sort.map { it.join('-') }.join('+')}" }.join(" > ")
  end

  def initialize(periods, ph:)
    @ph = ph
    @periods = periods.map { |p| [ p, p.days, p.time_spans ] }
  end

  # The period used at a minute of a date (from 1440 on: the next day), or nil. The block says if a date is a public holiday.
  def used(date, minute, &holiday)
    date += minute / DAY_END
    covering(keys(date, &holiday), overnight_keys(date - 1, &holiday), minute % DAY_END).first
  end

  # The week and PH, cut where the covering periods change.
  def slices = @slices ||= DAYS.flat_map { |day| slices_of(day) }

  # [[day, from, to, period or nil]]: the period used, nil = no rate.
  def coverage
    @coverage ||= slices.chunk_while { |a, b| a.day == b.day && a.periods.first.equal?(b.periods.first) }
                        .map { |run| [ run.first.day, run.first.from, run.last.to, run.first.periods.first ] }
  end

  # The period used at a minute of a day of the Coverage.
  def used_on(day, minute) = slices.find { |s| s.day == day && minute >= s.from && minute < s.to }&.periods&.first

  # One Overlap per pair: the period used and each other one covering the same time.
  def overlaps
    pairs = {}
    slices.each do |s|
      s.periods.drop(1).each do |other|
        spans = (pairs[[ s.periods.first, other ].map(&:object_id)] ||= [ s.periods.first, other, [] ]).last
        last = spans.last
        last && last[:day] == s.day && last[:to] == s.from ? last[:to] = s.to : spans << { day: s.day, from: s.from, to: s.to }
      end
    end
    pairs.values.map do |used, other, spans|
      times = spans.group_by { it.slice(:from, :to) }.map { |time, list| { days: list.pluck(:day), **time } }
      Overlap.new(used:, other:, spans: times)
    end
  end

  # Periods with days picked that higher ones cover completely.
  def never_used
    seen = slices.filter_map { it.periods.first }
    @periods.map(&:first).select { |p| p.days.any? && seen.none? { it.equal?(p) } }
  end

  private

  # The names a date goes by, for a range starting on it.
  def keys(date, &holiday)
    weekday = DAYS[date.cwday - 1]
    return [ weekday ] unless holiday&.call(date)

    @ph == :only ? %w[ph] : [ weekday, "ph" ]
  end

  # The same for a range running on from it: a PH night of client prices ends at midnight.
  def overnight_keys(date, &holiday) = @ph == :only ? keys(date, &holiday) : [ DAYS[date.cwday - 1] ]

  def covering(today, yesterday, minute) = @periods.filter_map { |p, days, spans| p if covers?(days, spans, today, yesterday, minute) }

  def covers?(days, spans, today, yesterday, minute)
    spans.any? do |from, to|
      finish = to == DAY_END - 1 ? DAY_END : to
      if from < to
        minute >= from && minute < finish && days.intersect?(today)
      else
        (minute >= from && days.intersect?(today)) || (minute < finish && days.intersect?(yesterday))
      end
    end
  end

  def slices_of(day)
    cuts.each_cons(2).filter_map { |from, to| Slice.new(day:, from:, to:, periods: on_day(day, from)) }
        .chunk_while { |a, b| a.periods.map(&:object_id) == b.periods.map(&:object_id) }
        .map { |run| run.first.with(to: run.last.to) }
  end

  def cuts
    @cuts ||= [ 0, DAY_END, *@periods.flat_map { |_, _, spans| spans.flatten.map { |m| m == DAY_END - 1 ? DAY_END : m } } ].uniq.sort
  end

  # Every period covering a minute of a day of the Coverage, the one used first. The day before a PH counts as PH for pay.
  def on_day(day, minute)
    return covering([ day ], [ day_before(day) ], minute) unless day == "ph" && @ph == :also

    # Weekday periods count on a PH too, so under the one used only the PH periods are listed.
    first, *rest = covering([ PH_WEEKDAY, "ph" ], [ day_before(PH_WEEKDAY) ], minute)
    ph = covering(%w[ph], [], minute)
    [ first, *rest.select { |p| ph.any? { it.equal?(p) } } ].compact
  end

  def day_before(day) = day == "ph" ? "ph" : DAYS[(DAYS.index(day) + 6) % 7]
end
