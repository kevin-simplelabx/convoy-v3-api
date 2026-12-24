# A booking's status in the app's words (Convoy App bkSt / bkAll): from its trips, the client's approval and cancel requests.
#   cancelled — every trip cancelled; cxreq — an open request to cancel the booking (the rest of it); changed — the
#   company changed a trip (Accept Changes / Can't Accept); past (no trip left from today): completed (every confirmed
#   trip's runs completed by the driver or the office), not_completed (V8-A2: a run was not), else rejected; pending — waiting for the client's approver, or (no approval / Personal) for the company; approved —
#   the approval is done and the company has not confirmed yet; ongoing — confirmed with a bus on the road today;
#   confirmed. Trip status: pending, approved, changed, confirmed, live, done, not_completed (its day passed, or its runs are
#   over, with a run not completed), declined, cancelled, cancel_requested.
module ConvoyApp
  module Bookings
    module Status
      TRIP_LABELS = { "pending" => "Pending", "approved" => "Approved", "changed" => "Changed", "confirmed" => "Confirmed", "live" => "On the way",
                      "done" => "Completed", "not_completed" => "Not Completed", "declined" => "Declined", "cancelled" => "Cancelled", "cancel_requested" => "Cancel Requested" }.freeze
      TRIP_TONES = { "pending" => "warning", "approved" => "info", "changed" => "warning", "confirmed" => "success", "live" => "warning",
                     "done" => "neutral", "not_completed" => "warning", "declined" => "danger", "cancelled" => "danger", "cancel_requested" => "warning" }.freeze

      module_function

      def booking(b, runs, today = Date.current)
        trips = b.trips.to_a
        return "cancelled" if trips.all?(&:cancelled?)
        return "cxreq" if b.cancellations.any? { it.open? && it.for_booking? }
        return "changed" if trips.any?(&:awaiting_ack?)

        open = trips.reject { it.cancelled? || it.rejected? }
        return past(trips, runs) if open.none? { it.date >= today }
        return approval_done?(b) ? "approved" : "pending" if open.any? { it.pending? || it.awaiting_client? }

        open.any? { it.date == today && runs.live?(it) } ? "ongoing" : "confirmed"
      end

      def trip(t, b, runs, today = Date.current)
        return "cancelled" if t.cancelled?
        return "declined" if t.rejected?
        return "cancel_requested" if b.cancellations.any? { |r| r.open? && r.items.any? { it.booking_trip_id == t.id } }
        return "changed" if t.awaiting_ack?
        return "pending" if t.awaiting_client?
        return approval_done?(b) ? "approved" : "pending" if t.pending?
        return "done" if runs.completed?(t) && (t.date < today || runs.for(t).any?)
        return "not_completed" if t.date < today || runs.ended?(t)

        t.date == today && runs.live?(t) ? "live" : "confirmed"
      end

      def past(trips, runs)
        approved = trips.select(&:approved?)
        return "rejected" if approved.empty?

        approved.all? { runs.completed?(it) } ? "completed" : "not_completed"
      end

      def tab(status) = TABS.find { |_, list| list.include?(status) }&.first

      # The client's approver signed off (the trips now wait for the company).
      def approval_done?(b) = b.approval&.status == "ok"
    end
  end
end
