# The Priority and Coverage card of a rate plan or a rate card: the order (the first period covering a time is used), the
# week it gives, the times with no rate, and the overlaps with whether someone has checked them.
# Also for one being edited (owner not saved): checks_of = the saved one, pairs = the overlaps checked while editing.
module RatePeriods
  class Summary < ApplicationService
    DAY_NAMES = { "mon" => "Mon", "tue" => "Tue", "wed" => "Wed", "thu" => "Thu", "fri" => "Fri", "sat" => "Sat", "sun" => "Sun", "ph" => "PH" }.freeze

    def initialize(owner:, checks_of: owner, pairs: [])
      @periods = owner.periods.sort_by(&:position)
      @priority = owner.period_priority
      @checks_of = checks_of
      @pairs = pairs
    end

    def call
      overlaps = @priority.overlaps.map { |o| overlap(o) }
      { order:, coverage:, gaps: self.class.gaps(@priority), overlaps:, unchecked_overlaps: overlaps.count { !it[:checked] } }
    end

    # [{ day, from, to }] with no period, so no rate.
    def self.gaps(priority) = priority.coverage.filter_map { |day, from, to, p| { day:, **time(from, to) } if p.nil? }
    def self.time(from, to) = { from: Clock.hm(from), to: to == PeriodPriority::DAY_END ? "24:00" : Clock.hm(to) }

    private

    def order
      never = @priority.never_used
      @periods.map { |p| { period_id: p.id, position: p.position, name: name(p), col: p.col, days_text: days_text(p.days), never_used: never.any? { it.equal?(p) } } }
    end

    def coverage
      @priority.coverage.group_by(&:first).map do |day, spans|
        { day:, spans: spans.map { |_, from, to, p| { **time(from, to), period_id: p&.id, position: p&.position } } }
      end
    end

    def overlap(o)
      { used_id: o.used.id, used_position: o.used.position, other_id: o.other.id, other_position: o.other.position,
        text: "#{name(o.used)} and #{name(o.other)} both cover #{times_text(o.spans)}. #{name(o.used)} is used",
        times: o.spans.map { |t| { days: t[:days], **time(t[:from], t[:to]) } }, checked: checked?(o) }
    end

    def checked?(o)
      return true if drafted.any? { |used, other| used.equal?(o.used) && other.equal?(o.other) }

      signatures[[ o.used.id, o.other.id ]] == o.signature
    end

    def drafted = @drafted ||= RatePeriods.pairs_of(@periods, @pairs)
    def signatures = @signatures ||= @checks_of.nil? || @checks_of.new_record? ? {} : @checks_of.period_checks.to_h { [ [ it.used_period_id, it.other_period_id ], it.signature ] }

    def name(period) = period.name.presence || "Period #{period.position + 1}"
    def time(...) = self.class.time(...)

    # "Sun 12:00 AM to 6:00 AM and 7:00 PM to midnight; Mon to Fri all day", three groups at most.
    def times_text(times)
      groups = times.group_by { days_text(it[:days]) }
      text = groups.first(3).map { |days, list| "#{days} #{list.map { |t| clock_text(t[:from], t[:to]) }.join(' and ')}" }.join("; ")
      groups.size > 3 ? "#{text} and #{groups.size - 3} more" : text
    end

    def clock_text(from, to)
      return "all day" if from.zero? && to == PeriodPriority::DAY_END

      "#{Company.time_text(from)} to #{to == PeriodPriority::DAY_END ? 'midnight' : Company.time_text(to)}"
    end

    # "Mon to Fri, Sun, PH": days in a row are joined, PH never is.
    def days_text(days)
      week = PeriodPriority::DAYS.first(7)
      runs = (week & days).chunk_while { |a, b| week.index(b) == week.index(a) + 1 }.flat_map do |run|
        run.size > 2 ? "#{DAY_NAMES[run.first]} to #{DAY_NAMES[run.last]}" : DAY_NAMES.values_at(*run)
      end
      runs << DAY_NAMES["ph"] if days.include?("ph")
      runs.join(", ").presence || "No days picked"
    end
  end
end
