# Booking payment follow-up (V3 F4): follow-ups on the BP-* bookings of 99p, one booking per case:
#   BP-AWAITING  Awaiting Payment, follow-up date today        → "Follow up today", in the bell
#   BP-OVERDUE   Overdue, two follow-ups, date 3 days ago      → "Follow up since dd/mm", in the bell
#   BP-PART      Partly Paid, date 5 days ago (finance's note) → due, in the bell
#   BP-DUE-NOW   Due Now, date in 3 days                       → not due yet (hollow "Follow up on …" step)
#   BP-PAID      Paid, two follow-ups                          → timeline ends "Closed: paid in full", never due
#   BP-REFUNDED  Refunded, one follow-up                       → "Closed: refunded"
# Idempotent: a booking that already has a follow-up is left alone. The service validates "today or later", so each entry is
# made for today and then back-dated like a real history.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  finance = User.find_by!(email: "finance@simpledrive.sg")
  today = Date.current

  add = lambda do |po, entries|
    booking = Booking.find_by(po_number: po) or next
    next if booking.follow_ups.exists?

    entries.each do |days_ago, user, how, note, next_in|
      row = BookingFollowUps::Create.call(booking:, user:, how:, note:, next_on: next_in && today)
      at = Time.current - days_ago.days
      row.update_columns(created_at: at, updated_at: at, next_on: next_in && today + next_in)
      booking.update_columns(follow_up_on: next_in && today + next_in)
    end
  end

  add.("BP-AWAITING", [ [ 2, ops, "call", "Spoke to Aileen: invoice is with their finance team", 0 ] ])
  add.("BP-OVERDUE", [ [ 6, ops, "email", "Sent a reminder with the invoice attached", -4 ],
                       [ 4, ops, "call", "Left a voicemail with accounts payable", -3 ] ])
  add.("BP-PART", [ [ 7, finance, "wa", "Half paid by PayNow; the rest comes after the event", -5 ] ])
  add.("BP-DUE-NOW", [ [ 0, ops, "meet", "Met the coordinator on site; payment goes out Friday", 3 ] ])
  add.("BP-PAID", [ [ 9, ops, "email", "Asked for the payment date", 3 ], [ 5, finance, "call", "Confirmed the transfer is done", nil ] ])
  add.("BP-REFUNDED", [ [ 1, finance, "call", "Told the client the refund is on its way", nil ] ])
end

puts "Booking follow-ups: due today, since, not due yet, closed (paid, refunded) on the BP-* bookings"
