# Bus Service Requests (Convoy OS requests.js): mid-year deadlines on working days (weekends and public holidays off),
# the parent's start in words, the tags and the year the Requests page opens on.
module BusRequests
  Mid = Data.define(:start, :ack_days, :plan_weeks)
  OPEN = [ "Requested", "Under Review", "Not Agreed" ].freeze
  ACTIONABLE = [ "Requested", "Under Review", "Waitlisted" ].freeze
  OPEN_FARE = [ *OPEN, "Waitlisted" ].freeze
  WAITLIST_REASONS = [ "Route full", "New area", "Awaiting bus" ].freeze
  DECLINE_REASONS = [ "Outside service area", "Not eligible", "Duplicate application", "Other" ].freeze

  # Working days around today, public holidays read once.
  class Days
    def initialize(today = Date.current)
      @off = PublicHoliday.between(today - 400, today + 400).pluck(:date).to_set
    end

    def working?(d) = !d.saturday? && !d.sunday? && !@off.include?(d)

    def add(d, n)
      n.times { d = next_working(d + 1) }
      d
    end

    def next_working(d)
      d += 1 until working?(d)
      d
    end

    # Working days from a to b: positive when b is later.
    def diff(a, b)
      return -diff(b, a) if b < a

      ((a + 1)..b).count { working?(it) }
    end
  end

  module_function

  # One decision at a time on a school's requests: they take seats on the same buses and change the same plans. Inside the
  # caller's transaction. A request answered since it was read is refused.
  def lock!(school, reqs)
    lock_school!(school)
    now = BusRequest.where(id: reqs.map(&:id)).pluck(:id, :status).to_h
    changed = reqs.find { now[it.id] != it.status } or return
    raise ApplicationService::Error.new("#{changed.child_name}'s request was changed a moment ago. Open it again", code: "changed")
  end

  def lock_school!(school) = School.where(id: school.id).lock("FOR NO KEY UPDATE").pick(:id)

  # The weekdays a child takes the CCA bus: as asked, else the days the school's CCA bus runs (the Convoy App only asks yes or no).
  def cca_days(req)
    return [] unless req.cca || req.cca_days.any?

    req.cca_days.presence || req.academic_year&.bus_sessions&.find(&:cca)&.days.presence || (1..5).to_a
  end

  # The year's registration: when service starts, days to acknowledge, weeks to answer (first school day, 3, 3 by default).
  def mid_settings(year)
    return Mid.new(start: nil, ack_days: 3, plan_weeks: 3) unless year

    reg = year.registration
    Mid.new(start: reg&.service_starts_on || SchoolRegistrations.first_day(year), ack_days: [ reg&.ack_days || 3, 1 ].max,
            plan_weeks: [ reg&.plan_weeks || 3, 1 ].max)
  end

  # A new service request sent once its year's service had started (or flagged mid-year by the app).
  def mid?(req, set)
    return false unless req.kind == "new" || (req.kind == "svc" && req.adds)

    req.mid || (set.start.present? && req.submitted_at.to_date >= set.start)
  end

  # { stage: ack | answer, by:, left: (working days, negative once overdue), tone: ok | soon | over }, or nil.
  def clock(req, set, today, days)
    return unless mid?(req, set)

    sent = req.submitted_at.to_date
    at = lambda do |by, soon|
      left = today > by ? -days.diff(by, today) : days.diff(today, by)
      { by:, left:, tone: today > by ? "over" : left <= soon ? "soon" : "ok" }
    end
    case req.status
    when "Requested" then { stage: "ack" }.merge(at.(days.add(sent, set.ack_days), 0))
    when "Under Review" then { stage: "answer" }.merge(at.(req.answer_by || days.next_working(days.add(sent, set.ack_days) + (set.plan_weeks * 7)), 3))
    end
  end

  # The answer date offered when acknowledging: the usual planning time from today, on a working day.
  def answer_default(today, set, days) = days.next_working(today + (set.plan_weeks * 7))

  def start_text(req)
    d = Company.date_text(req.start_on)
    why = req.fixed_why
    case req.start_when
    when "asap" then "As soon as possible"
    when "first" then "From the first school day, #{d}"
    when "fixed" then "From #{d} at the earliest#{" (#{why})" if why.present?}"
    when "pref" then "From #{d}, earlier is fine"
    else d ? "From #{d}" : "Not given"
    end
  end

  # Later than the family asked (preferred, fixed or first day), so the parent is told why.
  def start_late?(req, date) = %w[pref fixed first].include?(req.start_when) && req.start_on.present? && date.present? && date > req.start_on

  # '' when a start date is fine, else why not (a fixed date cannot start earlier).
  def start_error(req, date)
    return unless req.start_when == "fixed" && req.start_on && date && date < req.start_on

    "The family needs the bus from #{Company.date_text(req.start_on)} at the earliest#{" (#{req.fixed_why})" if req.fixed_why.present?}"
  end

  def tags(req, set)
    req.tags + [ ("New" if (req.source == "app" && !req.renew) || (req.source != "app" && !req.school_rider_id)),
                 ("Mid-Year" if mid?(req, set)), ("Fixed Start" if req.start_when == "fixed"),
                 { "app" => "From the App", "sample" => "Sample" }[req.source] ].compact
  end

  # The year the Requests page opens on: the one after this year, else the last.
  def default_year(years, today = Date.current)
    i = years.index { it.starts_on <= today && today <= it.ends_on }
    (i && years[i + 1]) || years.last
  end

  # book: Fare::Book of the school, shared by the rows of a list.
  def row(req, set, clock, check = nil, book: Fare::Book.new(req.school))
    last = req.events.last
    { id: req.id, code: req.code, kind: req.kind, source: req.source, status: req.live_status, tone: BusRequest::TONES[req.live_status],
      child_name: req.child_name, level: req.level, am: req.am, pm: req.pm, cca: req.cca, parent_name: req.parent_name,
      parent_phone: PhoneNormalizer.display(req.parent_phone), parent_email: req.parent_email, postal: req.postal, lat: req.lat, lng: req.lng, located: !req.lat.nil?,
      submitted_at: req.submitted_at,
      tags: tags(req, set), renew: req.renew, start_when: req.start_when, start_on: req.start_on, start_text: start_text(req), reason: req.reason,
      deadline: clock, check: check&.except(:sessions), offer_by: req.offer&.answer_by, quote_amount: req.offer&.amount,
      hours_left: (req.live_status == "Accepted" && (by = req.offer&.answer_by) ? [ ((by - Time.current) / 3600).ceil, 0 ].max : nil),
      status_label: req.waiting_for_parent? ? "Waiting for Parent" : req.live_status, end_action: end_of(req),
      change: (change(req) unless req.kind == "new"), fare: Fare.change(req, book:), places: places(req), on_plan: on_plan(req), tell: Telling.json(req),
      rider: req.school_rider && { id: req.school_rider.id, rid: req.school_rider.rid },
      family: req.family && { id: req.family.id, code: req.family.code, name: req.family.name },
      last_event: last && { at: last.at, by: last.by_name, text: last.text }, can: can(req, set) }
  end

  # What the user may do with a request (the buttons of its drawer), also on every row.
  def can(req, set)
    st = req.live_status
    mid = mid?(req, set)
    accept = req.kind == "new" && Accept::ELIGIBLE.include?(st) && st != "Lapsed"
    { acknowledge: mid && req.status == "Requested", move_answer: mid && req.status == "Under Review",
      waitlist: req.kind == "new" && ACTIONABLE.include?(st) && st != "Waitlisted",
      decline: req.kind == "new" ? ACTIONABLE.include?(st) : [ "Requested", "Under Review" ].include?(st),
      accept:, reoffer: req.kind == "new" && st == "Lapsed",
      record_payment: %w[Accepted Lapsed].include?(st) && req.first_bill.present? && !req.first_bill.paid?,
      confirm_change: %w[adr svc].include?(req.kind) && OPEN.include?(st), confirm_stop: req.kind == "stop" && st == "Requested",
      not_agreed: req.kind == "adr" && st == "Not Agreed", end_rider: end_of(req).present?, tell_now: Telling.json(req)&.dig(:can_tell_now) || false }
  end

  # The bus of each session once accepted or confirmed (BusRequestSession picked_*): the seat held, then where the plan put the child.
  # kind: fits (joins a stop) | new (a new stop) | off (comes off this bus).
  def places(req)
    req.sessions.select(&:picked?).sort_by(&:session).map do |s|
      off = s.operation == "leave"
      { session: s.session, operation: s.operation, route_id: s.picked_route_id, route: s.picked_route_label, kind: off ? "off" : s.picked_joins_stop ? "fits" : "new",
        stop: off ? nil : s.picked_stop_name || Sessions.stop_name(req, s.session), place: s.picked_place, delta_minutes: s.picked_net_minutes }
    end
  end

  # See on Route Plans: the plan and route to open once the change is written, for its first session.
  def on_plan(req)
    return unless req.planned_ok

    s = req.sessions.select { it.picked? && it.picked_route }.min_by(&:session) or return
    { session: s.session, date: Sessions.starts(req, Sessions.date(req)), plan_id: s.picked_route.school_plan_id, route_id: s.picked_route_id }
  end

  def detail(req, today = Date.current)
    set = mid_settings(req.academic_year)
    days = Days.new(today)
    clock = clock(req, set, today, days)
    mid = mid?(req, set)
    check = Check.new(req.school, today:).live(req)
    can_accept = req.kind == "new" && Accept::ELIGIBLE.include?(req.live_status) && req.live_status != "Lapsed"
    base = Fare.base(req) if req.kind != "stop" && OPEN_FARE.include?(req.live_status)
    row(req, set, clock, check).merge(
      academic_year: req.academic_year&.key, address: req.address, km: req.km,
      dropoff: req.dropoff_postal && { address: req.dropoff_address, postal: req.dropoff_postal, lat: req.dropoff_lat, lng: req.dropoff_lng },
      cca_from: req.cca_from, app_family: req.household_id.present?, registration_bill: (b = req.registration_bill) && { id: b.id, number: b.number, paid: req.fee_paid },
      estimate: req.estimate, fix_why: req.fix_why, fix_note: req.fix_note, class_name: req.class_name, student_no: req.student_no,
      birth_date: req.birth_date, medical: req.medical, cca_days: req.cca_days, fee_paid: req.fee_paid, policy_version: req.policy_version,
      ack: req.acked_at && { at: req.acked_at, by: req.acked_by&.name, answer_by: req.answer_by, note: req.ack_note, plan_weeks: req.ack_plan_weeks,
                             moves: req.answer_moves.map { { from: it.from_date, to: it.to_date, reason: it.reason, at: it.moved_at, by: it.moved_by&.name } } },
      answer_default: (answer_default(today, set, days) if mid && req.status == "Requested"),
      route_fit: check && check[:sessions],
      quote: req.offer && offer_json(req.offer),
      fare_offers: req.fare_offers.map { offer_json(it) },
      fare_check: (fare_check(base) if base),
      quote_default: (quote_default(req, set, check, today, days, base) if can_accept),
      first_bill: (b = req.first_bill) && { id: b.id, number: b.number, period: b.period_label, subtotal: b.subtotal, gst: b.gst_amount, total: b.total,
                                            status: b.paid? ? "paid" : "open", issued_on: b.issued_on, due_at: b.due_at,
                                            paid_at: (p = b.payments.reject(&:voided?).last)&.created_at, method: p&.method },
      planned: req.planned_at && { at: req.planned_at, ok: req.planned_ok, lines: req.plan_lines },
      events: req.events.reverse.map { { at: it.at, by: it.by_name, text: it.text } }
    )
  end

  # A fare of the request's log: what was offered (source office) or accepted with the request (source app), and the answer.
  def offer_json(o)
    { id: o.id, source: o.source, amount: o.amount, base: o.base, cca_amount: o.cca_amount, unit: o.unit, reason: o.reason, note: o.note, from_on: o.from_on, by: o.offered_by&.name,
      at: o.offered_at, answer_by: o.answer_by, accepted_amount: o.accepted_amount, accepted_at: o.accepted_at, declined_at: o.declined_at,
      different_stops: o.different_stops }
  end

  # The fare of Bus Fares now, while a fare can still be decided: the amount, the tier and prices of each place, and how two
  # places add up. `text` alone when there is none (staff enter the fare).
  def fare_check(base)
    q = base[:quote]
    { suggested: base[:amount], amount: q&.amount, fare: q&.fare, cca: q&.cca, unit: base[:unit], different_stops: q&.rule, parts: q&.parts, rule_text: q&.rule_text, places: q&.places || [], text: base[:text] }
  end

  # Change of Address / Service / Stop Service: what changes and when.
  def change(req)
    { effective_on: req.effective_on, current_fare: req.current_fare, agree: req.agree, waiting_for_parent: req.waiting_for_parent?,
      old_address: req.old_address, new_address: [ req.address, (req.postal.present? && !req.address.to_s.include?(req.postal) ? "S#{req.postal}" : nil) ].compact_blank.join(", "),
      new_stop: req.new_stop, from_service: BusRequest.service_text(req.old_am, req.old_pm, req.old_cca), to_service: BusRequest.service_text(req.am, req.pm, req.cca),
      adds: req.adds, last_on: req.last_on, stop_reason: (req.stop_reason if req.kind == "stop"), notice: req.notice_n && { n: req.notice_n, unit: req.notice_unit },
      earliest_on: req.earliest_on, early: req.early, pay_to: req.pay_to, confirmed_at: req.confirmed_at, confirm_note: req.confirm_note,
      ended_on: req.ended_on }
  end

  # What the Accept dialog starts from: the Bus Fares quote (with the Route Fit summary) and the start date.
  def quote_default(req, set, check, today, days, b)
    start = req.start_on || set.start
    { amount: b[:amount], unit: b[:unit], text: [ ("Route Fit: #{check[:summary]}" if check && check[:sessions].present?), b[:text] ].compact.join(". "),
      start_on: start.present? && start > today ? start : days.next_working(today + 1), estimate: req.estimate }
  end

  END_ACTIONS = { "lapsed" => [ "Remove from Rider List", "Offer lapsed", "The first invoice was not paid in time. Take the child off the rider list" ],
                  "withdrawn" => [ "Remove from Rider List", "Withdrawn", "The parent withdrew before paying. Take the child off the rider list" ],
                  "stop" => [ "End Rider", "Leaving", "The last day has passed. End the rider" ],
                  "adr" => [ "End Rider", "Leaving", "The service stopped from the move date. End the rider" ],
                  "declined" => [ "End Rider", "Not renewed", "The renewal was declined and the new year has started. End the rider" ] }.freeze

  # A request whose child should come off the rider list: { end: (last day on the list), why:, button:, label:, text: }, else nil.
  # The company ends the rider with one click; nothing leaves by itself.
  def end_of(req, today = Date.current)
    return if req.ended_at || req.school_rider.nil?

    st = req.live_status
    e = if req.kind == "new" && !req.renew && (st == "Lapsed" || (st == "Withdrawn" && req.first_bill && !req.first_bill.paid?))
          { end: today - 1, why: st == "Lapsed" ? "lapsed" : "withdrawn" }
    elsif req.kind == "stop" && %w[Stopping Stopped].include?(st) && req.last_on && req.last_on < today
          { end: req.last_on, why: "stop" }
    elsif req.kind == "adr" && st == "Stopped" && req.effective_on && req.effective_on <= today
          { end: req.effective_on - 1, why: "adr" }
    elsif req.kind == "new" && req.renew && st == "Declined" && req.start_on && req.start_on <= today
          { end: req.start_on - 1, why: "declined" }
    end
    e && e.merge(%i[button label text].zip(END_ACTIONS[e[:why]]).to_h)
  end

  # What a request needs from the company today (bell, strip, 08:00 email): { kind: end | adr | stop | svc | mid, rank: (0 overdue,
  # 1 soon, 2 waiting), by:, clock:, end: }, else nil.
  def needs(req, set, today, days)
    if (e = end_of(req, today))
      return { kind: "end", rank: 1, by: e[:end], end: e }
    end

    st = req.live_status
    return (st == "Requested" ? { kind: "adr", rank: 2, by: req.effective_on } : nil) if req.kind == "adr"
    return (st == "Requested" ? { kind: "stop", rank: 2, by: req.last_on } : nil) if req.kind == "stop"
    return (st == "Requested" ? { kind: "svc", rank: 2, by: req.effective_on } : nil) if req.kind == "svc" && !req.adds

    c = clock(req, set, today, days)
    return if c.nil? || (c[:stage] == "answer" && c[:tone] == "ok")

    { kind: req.kind == "svc" ? "svc" : "mid", rank: { "over" => 0, "soon" => 1 }.fetch(c[:tone], 2), by: c[:by], clock: c }
  end

  # A deadline in words: "Acknowledge by Tue 27/10", "… today", "… was due …", with working days left when soon.
  def deadline_text(c)
    what = c[:stage] == "ack" ? "Acknowledge" : "Answer"
    day = c[:by].strftime("%a %d/%m")
    return "#{what} was due #{day}" if c[:tone] == "over"
    return "#{what} today" if c[:left].zero?

    "#{what} by #{day}#{", #{c[:left]} working #{c[:left] == 1 ? 'day' : 'days'} left" if c[:tone] == 'soon'}"
  end
end
