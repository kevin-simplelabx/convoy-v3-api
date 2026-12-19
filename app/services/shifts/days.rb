# A driver's shift periods as days (V5-A1), in the current time zone (the company's): each day with its pieces and the
# minutes on shift, newest day first; only days that have a piece. A period past midnight is split (Q1b): the hours
# after midnight count on the next day. An open period counts to now. Periods with no start (an Off with no On before
# it) are left out. `window` (a Time range) clips the periods first: the dates asked for, a company's membership.
#   Shifts::Days.new(periods, now:, window:).call { |piece, period| extra keys } →
#     [{ date, periods [{ from, to, continues, continued, started_by, ended_by }], total_minutes }]
#     to nil = still on; continues = runs past midnight (to is that midnight); continued = carried over from the day before;
#     started_by / ended_by = the period's source on the piece that holds its start / end (manual | trip_start | …)
module Shifts
  class Days
    def initialize(periods, now: Time.current, window: nil)
      @periods = periods.select(&:started_at)
      @now = now
      @window = window
    end

    def call
      pieces = @periods.flat_map { |period| split(period).each { |piece| piece.merge!(yield(piece, period)) if block_given? } }
      pieces.group_by { it[:date] }.sort_by { |date, _| date }.reverse.map do |date, list|
        list = list.sort_by { it[:from] }
        { date:, periods: list.map { it.except(:date, :minutes) }, total_minutes: list.sum { it[:minutes] } }
      end
    end

    private

    def split(period)
      from = period.started_at
      to = period.ended_at || @now
      from, to = [ from, @window.begin ].compact.max, [ to, @window.end ].compact.min if @window
      return [] if to < from || (to == from && period.ended_at)

      out = []
      day_from = from
      loop do
        midnight = (day_from.to_date + 1).in_time_zone
        last = to <= midnight
        piece_to = last ? to : midnight
        open = last && period.ended_at.nil? && to == @now
        started = day_from == period.started_at
        ended = last && to == period.ended_at
        out << { date: day_from.to_date, from: day_from, to: open ? nil : piece_to, continues: !last, continued: day_from != from,
                 started_by: started ? period.start_source : nil, ended_by: ended ? period.end_source : nil, minutes: ((piece_to - day_from) / 60).floor }
        break if last

        day_from = midnight
      end
      out
    end
  end
end
