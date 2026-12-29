# A line on the Driver app's bell. Pass recipients: (the notices' acknowledgements), openable: (the run ids whose
# Trip Details open now, DriverApp::Runs.openable_ids), changes: ({ route change id => { seen_at:, open: } }, DriverApp::ChangeMarks#states) and requests: ({ line id => company record } of the
# connection requests).
class DriverNotificationBlueprint < Blueprinter::Base
  identifier :id
  fields :kind, :title, :body

  field(:at) { |n| n.created_at }
  field(:read) { |n| n.read_at.present? }
  field(:run) do |n, o|
    n.occurrence_id && { id: n.occurrence_id, date: n.occurrence_date, open: o[:openable]&.include?(n.occurrence_id) || false }
  end
  field(:vehicle) { |n| n.vehicle && { id: n.vehicle.id, plate: n.vehicle.plate, make: n.vehicle.make, model: n.vehicle.model, first: n.first_vehicle } }
  # Important block of the page: a request waiting for an answer, a notice to acknowledge, a route change
  # without Got It until its first day is over, a stop moved on the way until OK. Everything else is Recent.
  field(:important) do |n, o|
    case n.kind
    when "connection_request" then DriverNotificationBlueprint.request_state(o[:requests]&.dig(n.id)) == "pending"
    when "notice" then n.notice&.kind == "ack" && o[:recipients]&.dig(n.driver_notice_id)&.acknowledged_at.nil?
    when "route.changed" then DriverNotificationBlueprint.changes_of(n, o).any? { it[:open] }
    when "route.changed_now" then n.read_at.nil? && n.occurrence_date >= Date.current - 1
    else false
    end
  end
  # V9-D1: the changes of a route.changed / route.changed_now line; View Changes opens Plan on `from`. stops: route.changed_now
  # only, the points still ahead for the card "Next stop moved" (times "HH:MM").
  field(:route_changes) do |n, o|
    DriverNotificationBlueprint.changes_of(n, o).map { it.except(:open) } if n.kind.start_with?("route.changed")
  end
  field(:stops) do |n|
    next unless n.kind == "route.changed_now"

    n.params["stops"].map { it.symbolize_keys.merge(at: Clock.hm(it["at"]), was_at: Clock.hm(it["was_at"])) }
  end
  field(:request) do |n, o|
    m = n.kind == "connection_request" && o[:requests]&.dig(n.id)
    next unless m

    c = m.company.decorate
    { key: DriverMembership.key(m), state: DriverNotificationBlueprint.request_state(m),
      company: { id: c.id, name: c.name, display_name: c.display_name, logo: c.logo_info, verified: m.company.verified? },
      requested_by: m.requested_by&.shown_name, sent_at: m.invited_at, expires_at: m.expires_at, answered_at: m.pending? ? nil : m.responded_at }
  end
  field(:notice) do |n, o|
    next unless n.notice

    r = o[:recipients]&.dig(n.driver_notice_id)
    { id: n.notice.id, kind: n.notice.kind, acknowledged_at: r&.acknowledged_at }
  end

  # [{ id, from, seen_at, open }]; a line written before V9-D1 has no ids: none.
  def self.changes_of(line, options)
    line.params.fetch("changes", []).filter_map do |c|
      c["id"] && { id: c["id"], from: c["from"], seen_at: nil, open: false }.merge(options.dig(:changes, c["id"]) || {})
    end
  end

  # pending (waiting, still inside its 48 hours) | accepted (now or once connected) | declined (by the driver) | expired.
  def self.request_state(member)
    return unless member
    return member.expires_at && member.expires_at <= Time.current ? "expired" : "pending" if member.pending?
    return "expired" if member.expired?

    member.declined? ? "declined" : "accepted"
  end
end
