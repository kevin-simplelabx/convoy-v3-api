# On Shift / Off Shift (V2 prototype 24/11/2026; periods V5-A1): one state per driver, not per company, kept as periods
# (DriverShift). Off shift the phone sends nothing; starting a trip or a disposal puts the driver on shift; a driver on a
# trip (at any company) cannot go off. A driver with nothing in the log is on (the app starts On and does not log it).
# Live Map shows a driver on shift with no vehicle (DriversWithoutVehicle, V4-A4); days and hours: Shifts::Days.
#   .set(account:, on:, at:, source:, event_id:, company:, occurrence:)  change the state: a change older than the last one
#                                        (a phone that was offline) or an event id already stored is ignored
#   .state(account) / .states(ids)       { on:, since: } (since nil = on by default, never logged)
#   .on?(account)
#   .on_a_trip?(account)                 a run started and not ended at any company the driver works for
#   .remember(account, point, company:, prev:)  the latest on-shift position (R16: one row, no history), its device status
#                                        (moving / parked / weak, V5-D2) and the company it was reported under (the picked one:
#                                        Live Map shows the driver there only)
#   .still_here(account, at:, session_id:)  the phone stayed put: no new position
module DriverApp
  module Shift
    DEFAULT = { on: true, since: nil }.freeze

    module_function

    def state(account) = states([ account.id ])[account.id]

    def on?(account) = state(account)[:on]

    # { account_id => { on:, since: } } in two queries: the open period, else the latest closed one.
    def states(account_ids)
      ids = account_ids.compact.uniq
      return {} if ids.empty?

      open = DriverShift.open.where(driver_account_id: ids).pluck(:driver_account_id, :started_at).to_h
      closed = DriverShift.where(driver_account_id: ids - open.keys).where.not(ended_at: nil).group(:driver_account_id).maximum(:ended_at)
      ids.index_with do |id|
        if open.key?(id) then { on: true, since: open[id] }
        elsif closed.key?(id) then { on: false, since: closed[id] }
        else DEFAULT.dup
        end
      end
    end

    # Returns the state. Off during a trip is refused (422, code on_a_trip); the same state again records nothing.
    def set(account:, on:, at:, source: "manual", event_id: nil, company: nil, occurrence: nil)
      account.with_lock do
        shifts = account.shifts
        next state(account) if event_id && shifts.where(start_event_id: event_id).or(shifts.where(end_event_id: event_id)).exists?

        open = shifts.open.first
        last = open || shifts.where.not(ended_at: nil).order(ended_at: :desc).first
        next state(account) if last && at < last.changed_at
        raise ApplicationService::Error.new("You cannot go Off Shift while a trip is under way", code: "on_a_trip") if !on && on_a_trip?(account)

        if on && open.nil?
          shifts.create!(started_at: at, start_source: source, start_event_id: event_id, start_company: company,
                         start_occurrence_id: occurrence&.id, start_occurrence_date: occurrence&.date)
        elsif !on && open
          open.update!(ended_at: at, end_source: source, end_event_id: event_id)
        elsif !on && last.nil?
          shifts.create!(ended_at: at, end_source: source, end_event_id: event_id) # off before anything was logged
        end
        state(account)
      end
    end

    def on_a_trip?(account)
      account.memberships.select { it.status == "active" }.any? do |member|
        ActsAsTenant.with_tenant(member.company) { Runs.on_the_road(member).present? }
      end
    end

    # The newest point of a batch, kept as the driver's place (older ones never move it back). prev = the point before it in
    # the batch (else the stored place) for "moved about 25 m". Never on a trip here: stopped = parked.
    def remember(account, point, company: nil, prev: nil)
      row = account.location || account.build_location
      return if row.recorded_at && row.recorded_at >= point[:at]

      prev ||= row.recorded_at && { at: row.recorded_at, lat: row.lat, lng: row.lng }
      status = LiveMap::DeviceStatus.of(point, source: "phone", on_trip: false, prev:)
      row.update!(lat: point[:lat], lng: point[:lng], gps_signal: point[:gps_signal], recorded_at: point[:at], still_here_at: nil, company_id: company&.id,
                  speed_kmh: point[:speed_kmh], heading: point[:heading], accuracy_m: point[:accuracy_m], approximate: point[:approximate] == true,
                  mock: point[:mock] == true, device_status: status)
    end

    # Also keeps Ops Control's "last seen in the app" fresh (the session's last_seen_at). Returns whether the driver is on.
    def still_here(account, at:, session_id: nil)
      return false unless on?(account)

      row = account.location
      row&.update_columns(still_here_at: [ at, row.still_here_at ].compact.max, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      ActsAsTenant.without_tenant { DriverAppSession.where(id: session_id).update_all(last_seen_at: Time.current) } if session_id # rubocop:disable Rails/SkipsModelValidations
      true
    end
  end
end
