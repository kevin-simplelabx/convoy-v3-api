# The words of one line of a route change (RouteChanges::Diff item) in the reader's Time Format: { kind, text, was, note }.
# `was` is shown struck through, null when there is nothing old to show. The same words as the prototype's trip-changes.js.
class RouteChangeText
  DAYS = %w[Sun Mon Tue Wed Thu Fri Sat].freeze
  WEEKDAYS = [ 1, 2, 3, 4, 5 ].freeze
  KINDS = %w[date days time hours run run_times run_added run_removed stop_moved stop_added stop_removed return_stops order joins moves leaves
             standby flight notes].freeze
  FLIGHT = { "flight_number" => "Flight", "flight_time" => "Flight time", "terminal" => "Terminal" }.freeze

  def self.lines(items, time_format = TimeText.reader) = items.map { new(it[:kind], it[:params], time_format).call }

  # "Mon to Fri", "Mon, Wed", "Every day"
  def self.days(list)
    list = list.map(&:to_i).sort_by { it.zero? ? 7 : it }
    return "Every day" if list.size == 7

    list == WEEKDAYS ? "Mon to Fri" : list.map { DAYS[it] }.join(", ")
  end

  # "5 min earlier", "1 h 10 min later"
  def self.shift(was, now)
    minutes = (now - was).abs
    span = minutes < 60 ? "#{minutes} min" : [ "#{minutes / 60} h", ("#{minutes % 60} min" if minutes % 60 != 0) ].compact.join(" ")
    "#{span} #{now < was ? 'earlier' : 'later'}"
  end

  # "Wed 10 Feb"
  def self.date(value) = value.to_date.strftime("%a %-d %b")

  # "2 new students, 1 stop moved, new times": the counts of a change in one line (route-change.js `text`), or its times alone.
  def self.summary(items, people: "student")
    count = items.map { it[:kind].to_s }.tally
    some = ->(kind, one, many) { n = count[kind].to_i and (n == 1 ? one : "#{n} #{many}" if n.positive?) }
    parts = [ some.("joins", "1 new #{people}", "new #{people}s"), some.("leaves", "1 leaves", "leave"), some.("moves", "1 changes stop", "change stop"),
              some.("stop_added", "1 new stop", "new stops"), some.("stop_moved", "1 stop moved", "stops moved"), some.("stop_removed", "1 stop taken off", "stops taken off"),
              ("stops in another order" if count["order"]), ("return stops changed" if count["return_stops"]),
              ("new times" if count.values_at("time", "run", "run_times", "run_added", "run_removed").any?), ("other days" if count["days"]),
              ("a new date" if count["date"]), ("other hours" if count["hours"]), ("standby" if count["standby"]), ("flight details" if count["flight"]), ("notes" if count["notes"]) ]
    parts.compact.join(", ").upcase_first
  end

  def initialize(kind, params, time_format)
    @kind = kind.to_s
    @p = params.to_h.deep_symbolize_keys
    @format = time_format
  end

  def call
    raise KeyError, "no words for #{@kind}" unless KINDS.include?(@kind)

    text, was, note = send(@kind)
    { kind: @kind, text:, was:, note: }
  end

  private

  attr_reader :p

  def date = [ self.class.date(p[:now]), self.class.date(p[:was]), "New date" ]
  def days = [ self.class.days(p[:now]), self.class.days(p[:was]), "Days it runs" ]

  def time
    by = self.class.shift(p[:was], p[:now])
    [ "#{p[:stop] ? "Stop #{p[:stop]}, " : 'Start '}#{hm(p[:now])}", hm(p[:was]), p[:whole] ? "Every stop #{by}" : by ]
  end

  def hours = [ count_hours(p[:now]), count_hours(p[:was]), "How long" ]
  def run = [ "#{hm(p[:now])} run", hm(p[:was]), way(self.class.shift(p[:was], p[:now])) ]
  def run_times = [ "#{hm(p[:at])} run", nil, way("Stop times changed") ]
  def run_added = [ "#{hm(p[:at])} run", nil, way("New") ]
  def run_removed = [ "#{hm(p[:at])} run", nil, way("Taken off") ]
  def stop_moved = [ p[:name], p[:was], "Stop moved" ]
  def stop_added = [ p[:name], nil, [ "New stop", hm(p[:at]) ].compact.join(", ") ]
  def stop_removed = [ p[:name], nil, "Stop taken off" ]
  def return_stops = [ "Return stops", nil, "Changed" ]
  def order = [ p[:name], nil, "Now stop #{p[:now]}, was stop #{p[:was]}" ]
  def joins = [ who, nil, "New student, #{stop}" ]
  def moves = [ who, nil, "Changes stop, to #{stop}" ]
  def leaves = [ who, nil, "Leaves" ]
  def standby = [ place(p[:now]) || "No standby", place(p[:was]), "Standby" ]
  def flight = [ flight_value(p[:now]), flight_value(p[:was]), FLIGHT.fetch(p[:what]) ]
  def notes = [ "Notes", nil, { "changed" => "Changed", "added" => "Added", "removed" => "Taken off" }.fetch(p[:how]) ]

  def hm(minutes) = TimeText.hm(minutes, @format)
  def way(text) = [ ("Direction #{p[:direction]}" if p[:direction]), text ].compact.join(", ")
  def who = [ p[:name], p[:class] ].compact_blank.join(" ")
  def stop = p[:stop] || "stop #{p[:place]}"
  def flight_value(value) = p[:what] == "flight_time" ? hm(value) : value.presence

  def count_hours(value)
    number = value.to_f == value.to_i ? value.to_i : value.to_f
    "#{number} hour#{'s' unless number == 1}"
  end

  def place(standby)
    standby && "#{standby[:place] || 'At the first stop'}, #{standby[:minutes]} min before"
  end
end
