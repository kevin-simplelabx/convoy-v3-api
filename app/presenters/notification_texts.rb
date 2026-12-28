# The words of the bell / inbox lines (V9-R6): one public method per text_key, returning [title, body] from the line's
# params. Params hold data: times in minutes after midnight, dates and days ("today" / "tomorrow" as told, else the date) as
# ISO, amounts, plates, names. A new sentence = a method here + the writer sends `text_key` and `params`.
module NotificationTexts
  # The day as told to the reader when the line was written: "today", "tomorrow", else the ISO date.
  def self.day(date, today = Date.current)
    case date when today then "today" when today + 1 then "tomorrow" else date.iso8601 end
  end

  # Minutes after midnight of a moment, for a line's params.
  def self.minutes(time) = time&.in_time_zone&.then { (it.hour * 60) + it.min }
end
