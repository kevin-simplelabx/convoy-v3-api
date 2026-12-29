class TripDecorator < ApplicationDecorator
  DAY_NAMES = %w[Sun Mon Tue Wed Thu Fri Sat].freeze

  def trip_id = object.trip_id_on(starts_on)

  # Repeat pattern in words: Every day, Every weekday, Weekends, Mon Wed Fri; nil for one-off trips.
  def repeat_text
    return nil unless recurring?
    return "Every day" if days == (0..6).to_a
    return "Every weekday" if days == (1..5).to_a
    return "Weekends" if days == [ 0, 6 ]

    days.map { |d| DAY_NAMES[d] }.join(" ")
  end

  # Service days as the prototype's dayText: "Daily", "Mon to Fri", "Mon, Wed, Fri" (0 = Sunday).
  def self.days_text(days)
    d = days.map(&:to_i).uniq.sort
    return "Daily" if d.size == 7
    return "Mon to Fri" if d == [ 1, 2, 3, 4, 5 ]
    return "Mon to Sat" if d == [ 1, 2, 3, 4, 5, 6 ]

    d.slice_when { |a, b| b != a + 1 }.map { |r| r.size >= 3 ? "#{DAY_NAMES[r.first]} to #{DAY_NAMES[r.last]}" : r.map { DAY_NAMES[it] }.join(", ") }.join(", ")
  end

  def days_text = self.class.days_text(days)

  def ends_next_day = end_time.to_i >= 1440

  # A Dry Run's block (trip form, drawer, Scheduler card): purpose, deadline, the stops asked for a photo and the trip it
  # copies. nil on every other kind. Reads dry_run, its source_trip and stops (preload them).
  def dry_run_info
    d = object.dry_run or return nil

    src = d.source_trip
    { goal: d.goal, goal_name: d.goal_name, photo_mode: d.photo_mode, due_at: d.due_at, note: d.note,
      photo_stops: object.stops.select(&:photo_asked).map { { id: it.line_id, position: it.position, name: it.name } },
      source: src && { trip_id: src.id, trip_no: src.trip_id_on(src.starts_on), title: src.title, discarded: src.discarded? },
      briefed_at: d.briefed_at, done_at: d.done_at, results_updated_at: d.results_updated_at }
  end

  # The dates of the revision this trip stands on (V9-R2); reads the trip's revisions (preloaded with the full trip).
  def version_info
    now = object.trip_revision
    nxt = object.trip_revisions.select { it.normal? && it.valid_from > now.valid_from }.min_by(&:valid_from)
    { from: [ now.valid_from, starts_on ].max, until: now.one_day? ? now.valid_from : (nxt ? nxt.valid_from - 1 : last_date), one_day: now.one_day?,
      changes_on: nxt&.valid_from }
  end

  # Vehicles required in words: 2 x 23-seater, 1 x 13-seater.
  def vehicles_required_text = vehicle_requirements.map(&:label).join(", ")

  def route_text = [ pick_up&.name, drop_off&.name ].compact.uniq.join(" to ")
end
