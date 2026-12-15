# On Shift / Off Shift (V2 prototype 24/11/2026): one flag per driver, not per company. Off shift the phone sends nothing;
# starting a trip or a disposal puts the driver on shift; a driver on a trip (at any company) cannot go off. The history
# is kept (DriverShiftEvent). Live Map shows a driver on shift with no vehicle (DriversWithoutVehicle, V4-A4).
#   .set(account:, on:, at:, source:)    change the flag: a change older than the last one (a phone that was offline) is ignored
#   .on_a_trip?(account)                 a run started and not ended at any company the driver works for
#   .remember(account, point, company:)  the latest on-shift position (R16: one row, no history) and the company it was
#                                        reported under (the picked one: Live Map shows the driver there only)
#   .still_here(account, at:, session_id:)  the phone stayed put: no new position
#   .state(account)                      { on:, changed_at: }
module DriverApp
  module Shift
    module_function

    def state(account) = { on: account.on_shift, changed_at: account.shift_changed_at }

    # Returns the state. Off during a trip is refused (422, code on_a_trip); the same state again records nothing.
    def set(account:, on:, at:, source: "manual")
      account.with_lock do
        next state(account) if account.shift_changed_at && at < account.shift_changed_at
        raise ApplicationService::Error.new("You cannot go Off Shift while a trip is under way", code: "on_a_trip") if !on && on_a_trip?(account)
        next state(account) if account.on_shift == on

        account.update_columns(on_shift: on, shift_changed_at: at) # rubocop:disable Rails/SkipsModelValidations
        account.shift_events.create!(on_shift: on, at:, source:)
        state(account)
      end
    end

    def on_a_trip?(account)
      account.memberships.select { it.status == "active" }.any? do |member|
        ActsAsTenant.with_tenant(member.company) { Runs.on_the_road(member).present? }
      end
    end

    # The newest point of a batch, kept as the driver's place (older ones never move it back).
    def remember(account, point, company: nil)
      row = account.location || account.build_location
      return if row.recorded_at && row.recorded_at >= point[:at]

      row.update!(lat: point[:lat], lng: point[:lng], gps_signal: point[:gps_signal], recorded_at: point[:at], still_here_at: nil, company_id: company&.id)
    end

    # Also keeps Ops Control's "last seen in the app" fresh (the session's last_seen_at).
    def still_here(account, at:, session_id: nil)
      return unless account.on_shift

      row = account.location
      row&.update_columns(still_here_at: [ at, row.still_here_at ].compact.max, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      ActsAsTenant.without_tenant { DriverAppSession.where(id: session_id).update_all(last_seen_at: Time.current) } if session_id # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
