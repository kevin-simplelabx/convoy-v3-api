# Bus Change Notices (V4-E1): the rule (prototype `logic/plan.js` notice(hours)), who is told, and the wording.
# Hours are counted to the start of the first changed run:
#   under 1 hour   auto  sent at once by Convoy
#   1 h – 7 days   ask   Send Now | Keep Pending | Don't Send (a pending one is sent by Convoy 1 hour before)
#   over 7 days    opt   nothing unless Notify Now is ticked
# Only recurring trips moved in the Scheduler (and Plan applies, V4-F3). One-off trips, dry runs and School Bus routes moved
# in the Scheduler get no notice (rule "none").
module BusChangeNotices
  ASK_FROM = 1.hour
  OPT_AFTER = 7.days
  # Rows for trips this close are flagged (orange edge on the page).
  URGENT = 6.hours
  AUDIENCE_TEXT = { "driver" => "driver", "riders" => "riders", "parents" => "parents", "client" => "client" }.freeze

  module_function

  def rule(hours)
    return "none" if hours.nil?
    return "opt" if hours > OPT_AFTER.in_hours
    return "ask" if hours >= ASK_FROM.in_hours

    "auto"
  end

  def hours_until(at, now = Time.current) = (at - now) / 1.hour

  # Corporate Shuttle = driver, riders, client; School Run = driver, parents, client; other trips = driver, client;
  # School Bus route (Plan) = driver, parents. No Fixed Bus: riders (and parents) are never told.
  def audience(trip: nil, school_route: nil)
    return %w[driver parents] if school_route
    return %w[driver client] if trip.no_fixed_bus

    case trip.kind
    when "corporate_shuttle" then %w[driver riders client]
    when "school_run" then %w[driver parents client]
    else %w[driver client]
    end
  end

  # ["driver", "riders", "client"] -> "Driver, riders and client".
  def audience_text(list)
    words = list.map { AUDIENCE_TEXT.fetch(it) }
    words.to_sentence(two_words_connector: " and ", last_word_connector: " and ").upcase_first
  end

  # Whether a trip's move can carry a notice (before the hours are looked at).
  def applies?(trip, from_vehicle_id, to_vehicle_id)
    trip.present? && trip.recurring? && !trip.dry_run? && to_vehicle_id.present? && from_vehicle_id != to_vehicle_id
  end

  # "MBC Campus Shuttle on Tue 22 Dec 2026 07:30: now on PD5126A (was PC8841T). Changed in the Scheduler" (Plan: "Changed in Plan")
  def message(company:, title:, scope:, date:, start_time:, from_plate:, to_plate:, source: "scheduler")
    text = "#{title} #{scope == 'later' ? 'from' : 'on'} #{company.format_date(date)} #{Clock.hm(start_time)}: now on #{to_plate} (was #{from_plate || 'no bus'})."
    "#{text} #{source == 'scheduler' ? 'Changed in the Scheduler' : 'Changed in Plan'}"
  end

  # What the move dialog shows (MovePreview) for a drop of `occ` on `vehicle`.
  def preview(occ, vehicle, members, now: Time.current)
    trip = occ.trip
    return { rule: "none" } unless applies?(trip, occ.vehicle_id, vehicle&.id)

    first = members.min_by(&:starts_at)
    hours = hours_until(first.starts_at, now)
    who = audience(trip:)
    { rule: rule(hours), hours: hours.round(2), first_run_at: first.starts_at, audience: who, audience_text: audience_text(who),
      no_fixed_bus: trip.no_fixed_bus, auto_send_at: rule(hours) == "ask" ? first.starts_at - ASK_FROM : nil,
      messages: %w[one later].index_with do |scope|
        message(company: occ.company, title: trip.title, scope:, date: first.date, start_time: first.start_time, from_plate: occ.vehicle&.plate, to_plate: vehicle.plate)
      end }
  end
end
