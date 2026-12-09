# The payment groups of the Bookings list (V3 F4; prototype bkpay-os.js bpGrp) worked out in SQL, so the Payment filter and its
# counts never load bookings. The same rules as BookingPayments.status / .group (a spec compares them on the seeded bookings):
#   open    — money owed either way: an invoice with a balance, a refund due or an amount due after a cancellation
#   paid    — Paid, Refunded, or an invoice paid in full;  none — nothing invoiced yet, or a released card payment
#   overdue — Overdue or Balance Due (a pay-before invoice already part paid reads Partly Paid, so it is not overdue)
# Follow-up Due = bookings.follow_up_on has come and the group is open.
#   BookingPayments::Groups.sql(today:) → derived table (booking_id, grp, od) for the current company; used by
#   Booking.payment_filter / Booking.payment_counts.
# If this ever gets slow (very many invoices per company), keep grp / od in columns written next to every invoice, payment and
# cancellation change instead; the spec that compares with the Ruby rules stays the safety net.
module BookingPayments
  module Groups
    FILTERS = %w[not_paid overdue follow_up_due paid].freeze

    module_function

    def sql(today: Date.current)
      company = ActsAsTenant.current_tenant&.id
      ci = company ? "AND ci.company_id = #{company.to_i}" : ""
      b = company ? "WHERE b.company_id = #{company.to_i}" : ""
      ActiveRecord::Base.sanitize_sql_array([ <<~SQL.squish, { today: } ])
        (WITH pairs AS (
          SELECT ci.booking_id, ci.id AS invoice_id FROM client_invoices ci WHERE ci.booking_id IS NOT NULL #{ci}
          UNION
          SELECT bt.booking_id, l.client_invoice_id FROM client_invoice_lines l
            JOIN client_invoices ci ON ci.id = l.client_invoice_id #{ci}
            JOIN trips t ON t.id = l.trip_id JOIN booking_trips bt ON bt.id = t.booking_trip_id
          UNION
          SELECT c.booking_id, l.client_invoice_id FROM client_invoice_line_runs r
            JOIN client_invoice_lines l ON l.id = r.client_invoice_line_id
            JOIN client_invoices ci ON ci.id = l.client_invoice_id #{ci}
            JOIN booking_cancellation_items i ON i.id = r.booking_cancellation_item_id
            JOIN booking_cancellations c ON c.id = i.booking_cancellation_id
        ), inv AS (
          SELECT p.booking_id, ci.due_on, pay.paid,
                 GREATEST(ci.total - pay.paid - cn.credited - fc.credited, 0) AS balance
          FROM pairs p JOIN client_invoices ci ON ci.id = p.invoice_id AND ci.kind = 'invoice' AND ci.status = 'issued'
          CROSS JOIN LATERAL (SELECT COALESCE(SUM(amount), 0) AS paid FROM client_invoice_payments
                               WHERE client_invoice_id = ci.id AND credit_note_id IS NULL) pay
          CROSS JOIN LATERAL (SELECT COALESCE(SUM(total - credit_applied), 0) AS credited FROM client_invoices n
                               WHERE n.invoice_id = ci.id AND n.kind = 'credit_note' AND n.status = 'issued') cn
          CROSS JOIN LATERAL (SELECT COALESCE(SUM(amount), 0) AS credited FROM client_invoice_payments
                               WHERE client_invoice_id = ci.id AND credit_note_id IS NOT NULL) fc
        ), ia AS (
          SELECT booking_id, COUNT(*) AS n, SUM(paid) AS paid, SUM(balance) AS balance,
                 MIN(due_on) FILTER (WHERE balance > 0.005) AS due_on
          FROM inv GROUP BY booking_id
        ), cx AS (
          SELECT c.booking_id,
                 SUM(c.refund_amount) FILTER (WHERE c.refund_amount > 0 AND c.refunded_at IS NULL) AS refund_due,
                 SUM(c.refund_amount) FILTER (WHERE c.refund_amount > 0 AND c.refunded_at IS NOT NULL) AS refunded,
                 SUM(c.due_amount) FILTER (WHERE c.due_amount > 0 AND c.settled_at IS NULL AND NOT EXISTS (
                   SELECT 1 FROM client_invoices f WHERE f.booking_cancellation_id = c.id AND f.kind = 'invoice' AND f.status = 'issued')) AS balance_due
          FROM booking_cancellations c WHERE c.status = 'done' AND c.paid_amount IS NOT NULL GROUP BY c.booking_id
        ), tr AS (
          SELECT booking_id, COUNT(*) = COUNT(*) FILTER (WHERE status IN ('cancelled', 'rejected')) AS all_cancelled
          FROM booking_trips GROUP BY booking_id
        ), cp AS (
          SELECT booking_id, BOOL_OR(kind = 'payment') AS paid,
                 COALESCE(SUM(amount) FILTER (WHERE kind = 'payment'), 0) - COALESCE(SUM(amount) FILTER (WHERE kind = 'refund'), 0) AS left
          FROM booking_payments GROUP BY booking_id
        )
        SELECT b.id AS booking_id,
          CASE WHEN v.released THEN 'none'
               WHEN v.refund_due > 0 OR v.balance_due > 0 THEN 'open'
               WHEN v.refunded > 0 AND v.all_cancelled THEN 'paid'
               WHEN v.card THEN 'paid'
               WHEN v.n = 0 THEN 'none'
               WHEN v.balance <= 0.005 THEN 'paid'
               ELSE 'open' END AS grp,
          (NOT v.released AND v.refund_due <= 0 AND (v.balance_due > 0 OR
             (NOT (v.refunded > 0 AND v.all_cancelled) AND NOT v.card AND v.n > 0 AND v.balance > 0.005 AND v.due_on < :today
              AND (v.timing <> 'before' OR v.paid <= 0)))) AS od
        FROM bookings b JOIN clients cl ON cl.id = b.client_id
        LEFT JOIN ia ON ia.booking_id = b.id LEFT JOIN cx ON cx.booking_id = b.id
        LEFT JOIN tr ON tr.booking_id = b.id LEFT JOIN cp ON cp.booking_id = b.id
        CROSS JOIN LATERAL (SELECT COALESCE(cx.refund_due, 0) AS refund_due, COALESCE(cx.refunded, 0) AS refunded,
                                   COALESCE(cx.balance_due, 0) AS balance_due, COALESCE(tr.all_cancelled, false) AS all_cancelled,
                                   COALESCE(ia.n, 0) AS n, COALESCE(ia.paid, 0) AS paid, COALESCE(ia.balance, 0) AS balance, ia.due_on,
                                   (b.payer = 'self' AND COALESCE(cp.paid, false)) AS card,
                                   (b.payer = 'self' AND COALESCE(cp.paid, false) AND COALESCE(tr.all_cancelled, false) AND cp.left <= 0) AS released,
                                   #{Booking::TIMING_SQL.gsub('bookings.', 'b.').gsub('clients.', 'cl.')} AS timing) v
        #{b}) pay
      SQL
    end
  end
end
