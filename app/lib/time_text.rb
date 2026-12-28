# Clock times inside texts the server writes (emails, push, bell lines, booking pages, errors), in the reader's Time Format
# (V9-A1, prototype `logic/format.js` hmD / hmX and `logic/clock.js`). Data stays "HH:MM" (Clock.hm) or ISO; exports too.
#   12-hour  8:30 AM · 12:00 PM · 12:00 AM      24-hour  08:30 · 12:00 · 00:00      12-hour, Chinese  上午8:30
# The space before AM / PM does not break (nor does 上午 / 下午), so a time never runs over two lines.
module TimeText
  FORMATS = %w[12 24].freeze
  DEFAULT = "12".freeze
  SPACE = " ".freeze
  JOINER = "⁠".freeze

  module_function

  # The format of whoever reads the current answer: the driver's or Convoy App account's own (set by their base
  # controllers), else the company's.
  def reader(company = ActsAsTenant.current_tenant) = Current.time_format || company&.time_format || DEFAULT

  # Minutes after midnight (or "HH:MM"); from 1440 on it is the next day: "1:00 AM +1".
  def hm(minutes, format = reader, locale: nil)
    m = Clock.minutes(minutes) or return
    "#{clock(m, format, locale:)}#{next_day(m)}"
  end

  # A moment, in the current time zone.
  def at(time, format = reader, seconds: false, locale: nil)
    return if time.nil?

    t = time.in_time_zone
    clock((t.hour * 60) + t.min, format, seconds: (t.sec if seconds), locale:)
  end

  # "8:00–8:45 AM", "11:30 AM–12:15 PM", "11:00 PM–1:00 AM +1": AM or PM once in the same half of the day, +1 once.
  def range(from, to, format = reader, locale: nil)
    a, b = Clock.minutes(from), Clock.minutes(to)
    return hm(a || b, format, locale:) if a.nil? || b.nil?

    start, finish = clock(a, format, locale:), clock(b, format, locale:)
    start += next_day(a).to_s if a / 1440 != b / 1440
    if format != "24" && a / 720 == b / 720
      chinese?(locale) ? finish = digits(b) : start = digits(a)
    end
    "#{start}–#{finish}#{next_day(b)}"
  end

  def clock(minutes, format, seconds: nil, locale: nil)
    sec = Kernel.format(":%02d", seconds) if seconds
    return "#{Clock.hm(minutes)}#{sec}" if format == "24"

    pm = minutes % 1440 >= 720
    return "#{pm ? '下' : '上'}#{JOINER}午#{JOINER}#{digits(minutes)}#{sec}" if chinese?(locale)

    "#{digits(minutes)}#{sec}#{SPACE}#{pm ? 'PM' : 'AM'}"
  end

  def digits(minutes) = Kernel.format("%d:%02d", ((minutes % 720) / 60).nonzero? || 12, minutes % 60)
  def next_day(minutes) = (" +#{minutes / 1440}" if minutes >= 1440)
  def chinese?(locale) = locale.to_s.start_with?("zh")
end
