# JSON of a booking's cancellations (V3 F1) for Convoy OS (internal: the override reason, who lowered the fee, the
# Accounting Steps link) and for customers (Client Portal, Convoy App: never the internal reason, never who in the office
# lowered it). One entry per request or cancellation, newest first, with its trips (tier, policy fee, final fee) and what
# happens to the money. Also the booking's policy (its copy, or the client's now on older bookings) and each trip's line.
module Bookings
  module CancellationView
    module_function

    # The cancellation section of a booking: policy, the request waiting, the log. company: the transport company's name.
    def booking(booking, internal:, gst:, company: nil)
      policy = Cancellations::Policy.for_booking(booking)
      waiting = booking.cancellations.select(&:open?)
      {
        policy: { text: policy.text(gst: gst.on?), copied: policy.copied, source: policy.source,
                  note: policy.copied ? "Policy taken when the booking was made" : "No copy on this older booking: #{policy.source == 'client' ? 'the client’s own' : 'the company’s'} policy now" },
        request_waiting: waiting.any? ? {
          ids: waiting.map(&:id), requested_by_name: waiting.first.requested_by_name, requested_at: waiting.first.requested_at,
          source: waiting.first.source, trips_count: waiting.sum { it.items.size }, policy_fee: waiting.sum(0.to_d, &:policy_fee),
          text: "#{waiting.first.requested_by_name} asked to cancel #{n_trips(waiting.sum { it.items.size })} on " \
                "#{Company.date_text(waiting.first.requested_at.to_date, booking.company)} in #{where(waiting.first.source)}. " \
                "Policy fee #{money(waiting.sum(0.to_d, &:policy_fee), gst.on?)}. The trips stay booked until #{company || 'the company'} confirms."
        } : nil,
        log: booking.cancellations.sort_by { [ it.cancelled_at || it.requested_at, it.id ] }.reverse.map { entry(it, internal:, company:) }
      }
    end

    def entry(row, internal:, company: nil)
      done = row.is_cancellation?
      out = {
        id: row.id, kind: row.kind, status: row.status, source: row.source, source_label: BookingCancellation::SOURCE_LABELS[row.source],
        scope: row.scope, booking_day_id: row.booking_day_id, booking_trip_id: row.booking_trip_id,
        requested_by_name: row.requested_by_name, requested_by_kind: row.requested_by_kind, requested_at: row.requested_at, reason: row.reason, note: row.note,
        how: row.how, how_label: BookingCancellation::HOW_LABELS[row.how],
        # Customers see the company, never the staff member, for what the office did.
        cancelled_by_name: internal || row.cancelled_by_id.nil? ? row.cancelled_by_name : company, cancelled_at: row.cancelled_at,
        items: row.items.map { item(it) }, value: row.value, policy_fee: row.policy_fee, fee: row.fee,
        fee_type: done ? row.fee_type : (row.policy_fee.positive? ? "policy" : "none"), gst_on: row.gst_on,
        paid_amount: row.paid_amount, billing: row.billing, refund_amount: row.refund_amount, due_amount: row.due_amount, bill_to_name: row.bill_to_name,
        request_id: row.request_id, answered_at: row.resolved_at,
        summary: summary(row, company)
      }
      if internal
        out[:override] = row.override_kind && { kind: row.override_kind, reason: row.override_reason, by: row.override_by&.name, at: row.override_at }
        out[:answered_by] = row.resolved_by&.name
        out[:resolution_note] = row.resolution_note
        out[:accounting] = done && row.items.any?(&:confirmed)
      end
      out
    end

    def item(i)
      { booking_trip_id: i.booking_trip_id, date: i.trip_date, start_time: i.start_time_hm, label: i.label, pickup: i.pickup, dropoff: i.dropoff,
        price: i.price, confirmed: i.confirmed, tier: i.confirmed ? i.tier_text : "Free, not confirmed yet", policy_fee: i.policy_fee, fee: i.final_fee }
    end

    # The customer's line for a cancellation: the final fee, "reduced from" / "waived by", then the money.
    def summary(row, company)
      gst = row.gst_on
      return "Cancellation requested, waiting for #{company || 'the company'}. Fee if confirmed #{money(row.policy_fee, gst)}." if row.open?
      return "Cancellation not accepted: the trips stay booked." if row.declined?
      return "Confirmed." if row.accepted?

      fee = row.fee.to_d
      parts = [ fee.positive? ? "Cancellation fee #{money(fee, gst)}" : "No cancellation fee" ]
      parts << "reduced from #{money(row.policy_fee, gst)}" if row.fee_type == "reduced"
      parts << "fee waived by #{company || 'the company'}" if row.fee_type == "waived"
      money_line = case row.billing
      when "next_invoice" then "Charged on your next invoice."
      when "refund" then "You paid #{Cancellations.money(row.paid_amount)} for these trips: #{Cancellations.money(row.refund_amount)} will be refunded."
      when "refund_full" then row.paid_amount.to_d.positive? ? "You paid #{Cancellations.money(row.paid_amount)} for these trips: refunded in full." : nil
      when "due" then "You paid #{Cancellations.money(row.paid_amount)} for these trips: #{Cancellations.money(row.due_amount)} is still due."
      end
      [ "#{parts.join(', ')}.", money_line ].compact.join(" ")
    end

    # The line under a trip: requested (fee if confirmed) or cancelled (the fee kept), nil when neither.
    def trip(booking, trip)
      rows = booking.cancellations.reject(&:declined?).reject(&:accepted?)
      row = rows.reverse.find { |r| r.items.any? { it.booking_trip_id == trip.id } } or return nil

      i = row.items.find { it.booking_trip_id == trip.id }
      gst = row.gst_on
      if row.open?
        { status: "requested", policy_fee: i.policy_fee, tier: i.tier_text,
          text: "Cancellation requested by #{row.requested_by_name}. Fee if confirmed #{money(i.policy_fee, gst)} (#{i.tier_text})" }
      else
        tier = i.confirmed ? i.tier_text : "Free, not confirmed yet"
        { status: "cancelled", policy_fee: i.policy_fee, fee: i.final_fee, tier:,
          text: "Cancelled #{Company.date_text(row.cancelled_at.to_date)} by #{row.cancelled_by_name}. Cancellation fee #{money(i.final_fee, gst)} (#{tier})" \
                "#{", policy fee #{Cancellations.money(i.policy_fee)}" if i.final_fee.to_d < i.policy_fee}" }
      end
    end

    # "the office" (recorded in Convoy OS), "the Client Portal", "the Convoy App".
    def where(source)
      label = BookingCancellation::SOURCE_LABELS[source]
      label.start_with?("the ") ? label : "the #{label}"
    end

    def money(x, gst_on) = "#{Cancellations.money(x)}#{' incl. GST' if gst_on}"
    def n_trips(n) = n == 1 ? "1 trip" : "#{n} trips"
  end
end
