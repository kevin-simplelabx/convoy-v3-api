# A line on the Driver app's bell. Pass recipients: (the notices' acknowledgements), openable: (the run ids whose
# Trip Details open now, DriverApp::Runs.openable_ids) and requests: ({ line id => company record } of the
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
  # Important block of the page: a request waiting for an answer, a notice to acknowledge. Everything else is Recent.
  field(:important) do |n, o|
    case n.kind
    when "connection_request" then DriverNotificationBlueprint.request_state(o[:requests]&.dig(n.id)) == "pending"
    when "notice" then n.notice&.kind == "ack" && o[:recipients]&.dig(n.driver_notice_id)&.acknowledged_at.nil?
    else false
    end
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

  # pending (waiting, still inside its 48 hours) | accepted (now or once connected) | declined (by the driver) | expired.
  def self.request_state(member)
    return unless member
    return member.expires_at && member.expires_at <= Time.current ? "expired" : "pending" if member.pending?
    return "expired" if member.expired?

    member.declined? ? "declined" : "accepted"
  end
end
