# Bus Change Notices (V4-E1, V7-B1): the rule (prototype `logic/plan.js` notice / sendLater / sendHours), who is told, the wording.
# The window is counted to the start of the first changed run:
#   soon  under 1 hour   Send Now (picked) | Don't Send
#   ask   1 h – 7 days   Send Later (picked) | Send Now | Keep Pending | Don't Send
#   opt   over 7 days    nothing unless Notify Now is ticked
# Send Later goes out on a full hour (`send_at`); Keep Pending (no send_at) is sent by Convoy 1 hour before the run.
# Only recurring trips moved in the Scheduler (and Plan applies, V4-F3). One-off trips, dry runs and School Bus routes moved
# in the Scheduler get no notice (window "none").
module BusChangeNotices
  ASK_FROM = 1.hour
  OPT_AFTER = 7.days
  CHOICES = %w[send_now send_later keep_pending dont_send].freeze
  SOON_CHOICES = %w[send_now dont_send].freeze
  CHOICES_TEXT = "Choose Send Now, Send Later, Keep Pending or Don't Send".freeze
  # Send Later: an hour less than this away is skipped, and the hours offered reach this far.
  SEND_LATER_LEAD = 15.minutes
  SEND_LATER_SPAN = 14.days
  URGENT = 6.hours
  AUDIENCE_TEXT = { "driver" => "driver", "riders" => "riders", "parents" => "parents", "client" => "client" }.freeze

  module_function

  def rule(hours)
    return "none" if hours.nil?
    return "opt" if hours > OPT_AFTER.in_hours
    return "ask" if hours >= ASK_FROM.in_hours

    "soon"
  end

  # The next full hour (company time zone) 15 minutes or more away; nil when that is under 1 hour before `first`.
  def send_later(now, first = nil)
    at = now.in_time_zone.beginning_of_hour + 1.hour
    at += 1.hour if at - now < SEND_LATER_LEAD
    at unless first && at > first - ASK_FROM
  end

  # Every hour Send Later can use.
  def send_hours(now, first)
    from = send_later(now, first)
    return [] unless from

    to = [ from + SEND_LATER_SPAN, first && (first - ASK_FROM) ].compact.min
    (0..((to - from) / 1.hour).floor).map { from + it.hours }
  end

  def parse_send_at(value)
    return value unless value.is_a?(String)

    value.present? ? Time.zone.iso8601(value) : nil
  rescue ArgumentError
    raise ApplicationService::Error.new("The time to send cannot be read. Pick a date and an hour", field: :send_at)
  end

  # Why `at` cannot be used for a first run at `first` (nil = no run to check against); nil when it can.
  def send_at_error(at, now:, first: nil)
    from = send_later(now)
    return "Send Later goes out on the hour" unless at == at.in_time_zone.beginning_of_hour
    return "Pick #{TimeText.at(from)} or a later hour" if at < from
    return "Pick an hour that is at least 1 hour before the trip" if first && at > first - ASK_FROM

    "Pick an hour within #{SEND_LATER_SPAN.in_days.to_i} days" if at > from + SEND_LATER_SPAN
  end

  def check_send_at!(at, now:, first: nil)
    error = send_at_error(at, now:, first:)
    raise ApplicationService::Error.new(error, field: :send_at) if error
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

  # "MBC Campus Shuttle on Tue 22 Dec 2026 7:30 AM: now on PD5126A (was PC8841T). Changed in the Scheduler" (Plan: "Changed in Plan")
  def message(company:, title:, scope:, date:, start_time:, from_plate:, to_plate:, source: "scheduler")
    text = "#{title} #{scope == 'later' ? 'from' : 'on'} #{company.format_date(date)} #{company.format_time(start_time)}: now on #{to_plate} (was #{from_plate || 'no bus'})."
    "#{text} #{source == 'scheduler' ? 'Changed in the Scheduler' : 'Changed in Plan'}"
  end

  # What the move dialog shows (MovePreview) for a drop of `occ` on `vehicle`.
  def preview(occ, vehicle, members, now: Time.current)
    trip = occ.trip
    return { window: "none" } unless applies?(trip, occ.vehicle_id, vehicle&.id)

    first = members.min_by(&:starts_at)
    hours = hours_until(first.starts_at, now)
    who = audience(trip:)
    window = rule(hours)
    ask = window == "ask"
    { window:, hours: hours.round(2), first_run_at: first.starts_at, audience: who, audience_text: audience_text(who),
      no_fixed_bus: trip.no_fixed_bus, auto_send_at: ask ? first.starts_at - ASK_FROM : nil,
      send_later_default: ask ? send_later(now, first.starts_at) : nil, send_hours: ask ? send_hours(now, first.starts_at) : [],
      messages: %w[one later].index_with do |scope|
        message(company: occ.company, title: trip.title, scope:, date: first.date, start_time: first.start_time, from_plate: occ.vehicle&.plate, to_plate: vehicle.plate)
      end }
  end
end
