# Route changes (V9-R3): what changed for the people on a trip or a School Bus route, from when, and who is told when. One
# record per change, one job that sends it (.notes/domains/route-changes.md). Written by Edit Trip, Every Run From and Import Route List (Trips::SaveFrom), later by
# School Bus requests and plan changes (V9-E2 / E3). A change of bus alone is not one: Bus Change Notices.
#   Shape    a trip or route as the people on it know it, as a plain hash (the base snapshot)
#   Diff     two shapes → the list of changes (port of logic/trip-changes.js)
#   Record   writes the change of a save: merges into one still unsent, works out the times to tell
#   Tell     sends what is due: driver (bell + push), riders and parents (Convoy App alerts)
#   SendDue  RouteChangeTellJob, every minute: what is due, and the reminder at 5 PM the day before
# Who has seen it (V9-D1 / D2):
#   FirstDays  the first day of the changes drivers know, with its runs
#   OnRun      a change on one run: old times and places, new points, who joins, moves, leaves
#   Knows      Got It in the Driver app, Mark as Told by the office
#   NotSeen    what the office must chase: from 5 PM the day before until the trip starts
#   Dialog     Convoy OS › Route Changes
module RouteChanges
  # Told on the last working day before the change, at this time (company time): no weekend, no public holiday.
  TELL_AT = 9.hours
  # The evening before: reminded when they have not seen it.
  REMIND_AT = 17.hours

  module_function

  # The last working day before the date at 9:00 AM; nil when that has passed.
  def last_working_day_at(date, now: Time.current)
    holidays = PublicHoliday.where(date: (date - 30)...date).pluck(:date).to_set
    day = (1..30).map { date - it }.find { !it.on_weekend? && holidays.exclude?(it) } or return
    at = day.in_time_zone + TELL_AT
    at if at > now
  end

  # The trip as this run has it.
  def shape_on(run)
    return Shape.of_route(run.school_route, run.date) unless run.trip_id

    Shape.of(TripRevision.includes(:trip, *Shape::ROWS).find(run.trip_revision_id).trip)
  end

  # The changes of a trip still shown on it, newest first.
  def of_trip(trip_id) = RouteChange.where(trip_id:).includes(:items, :created_by, trips: %i[driver operator_driver]).order(id: :desc).limit(10)

  # The change's lines, written again only when they differ.
  def write_items(change, items)
    rows = items.map { { kind: it[:kind], params: it[:params].as_json } }
    return if change.items.map { { kind: it.kind, params: it.params } } == rows

    change.items.delete_all
    change.items.reset
    rows.each_with_index { |row, i| change.items.create!(company_id: change.company_id, position: i, **row) }
  end

  # A driver has this change on their run: one row per driver of the trip, kept when it is sent again.
  def mark_told(change, member, run, now)
    change.trips.find_or_initialize_by(member).update!(occurrence_id: run.id, occurrence_date: run.date, sent_at: now)
  end

  # A run under way whose points ahead moved, are new or have a new time: its own line and sound ("Next stop moved").
  # stops: OnRun#ahead.
  def notify_driving(member, told, stops)
    order = stops.sort_by.with_index { |s, i| [ s[:kind] == "time" ? 1 : 0, i ] }
    other = told.items.reject { it[:kind].in?(%w[time stop_moved stop_added]) }.map { it.slice(:kind) }
    change = { id: told.change.id, trip: told.change.title, from: told.run.date }
    DriverNotification.create!(company_id: told.change.company_id, **member, kind: "route.changed_now", text_key: "route_changed_now",
                               params: { changes: [ change ], stops: order.map { it.merge(at: Clock.minutes(it[:at]), was_at: Clock.minutes(it[:was_at])) }, other: },
                               occurrence_id: told.run.id, occurrence_date: told.run.date)
  end

  # One bell line + push for a driver, opening the earliest changed run. told: [Tell::Told].
  def notify_driver(member, told, text_key)
    first = told.min_by { it.run.starts_at }
    # The line says the new start and how many of each: no student's name is copied into it.
    brief = ->(item) { item[:kind].in?(%w[time date]) ? item : item.slice(:kind) }
    lines = told.map { { id: it.change.id, trip: it.change.title, from: it.change.from_on, one_day: it.change.one_day, items: it.items.map(&brief) } }
    DriverNotification.create!(company_id: first.change.company_id, **member, kind: "route.changed", text_key:, params: { changes: lines },
                               occurrence_id: first.run.id, occurrence_date: first.run.date)
  end

  # { driver_id: } / { operator_driver_id: } of a run; nil without a driver.
  def member_of(run)
    if run.driver_id then { driver_id: run.driver_id } elsif run.operator_driver_id then { operator_driver_id: run.operator_driver_id } end
  end
end
