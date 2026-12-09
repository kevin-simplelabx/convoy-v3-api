# The payment status of many bookings in four queries (a list page; no N+1): the issued invoices of each booking (made for
# it, or a month-end / per-trip invoice with a line of one of its Scheduler trips or cancellation fees), their payments and
# credit notes. The bookings must come with client, trips, cancellations and payments loaded. Invoices waiting in the
# Invoice Log (Manual invoicing, V3 F3) never count; they only say one is waiting (todo). Credit notes count what was not
# applied to another invoice (a cancellation fee invoice paid from the credit).
#   BookingPayments::Loader.call(bookings, today:) -> { booking_id => Result }
module BookingPayments
  class Loader
    # timing (month | booking | before), facts (issued invoices), invoices (added up, or nil), cx (refunds / due), status,
    # todo (an invoice waits in the Invoice Log), fee_invoiced (cancellation ids whose fee is on an issued fee invoice).
    Result = Data.define(:timing, :facts, :invoices, :cx, :status, :todo, :fee_invoiced)

    PAIRS_SQL = <<~SQL.squish.freeze
      SELECT ci.booking_id, ci.id FROM client_invoices ci WHERE ci.booking_id IN (:ids)
      UNION
      SELECT bt.booking_id, l.client_invoice_id FROM client_invoice_lines l
        JOIN trips t ON t.id = l.trip_id JOIN booking_trips bt ON bt.id = t.booking_trip_id WHERE bt.booking_id IN (:ids)
      UNION
      SELECT c.booking_id, l.client_invoice_id FROM client_invoice_line_runs r
        JOIN client_invoice_lines l ON l.id = r.client_invoice_line_id
        JOIN booking_cancellation_items i ON i.id = r.booking_cancellation_item_id
        JOIN booking_cancellations c ON c.id = i.booking_cancellation_id WHERE c.booking_id IN (:ids)
    SQL

    def self.call(bookings, today: Date.current) = new(bookings, today).call
    def self.one(booking, today: Date.current) = call([ booking ], today:).fetch(booking.id)

    # Ids of every invoice (any status) tied to the booking: made for it, or carrying a line of its Scheduler trips or fees.
    def self.invoice_ids(booking_id)
      ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array([ PAIRS_SQL, { ids: [ booking_id ] } ])).map { it[1].to_i }.uniq
    end

    def initialize(bookings, today)
      @bookings = bookings.to_a
      @today = today
    end

    def call
      facts = load_facts
      @bookings.to_h do |b|
        ids = @pairs[b.id] || []
        list = ids.filter_map { facts[it] }.sort_by(&:id)
        [ b.id, result(b, list, ids.any? { @todo.include?(it) }) ]
      end
    end

    private

    def result(booking, facts, todo)
      timing = booking.payment_timing_now
      inv = BookingPayments.aggregate(facts)
      cx = BookingPayments.cx_money(booking.cancellations, fee_invoiced: @fee_invoiced)
      trips = booking.trips.to_a
      all_cancelled = trips.any? && trips.all? { it.cancelled? || it.rejected? }
      status = BookingPayments.status(timing:, inv:, today: @today, cx:, all_cancelled:, card: card(booking, all_cancelled), todo:)
      Result.new(timing:, facts:, invoices: inv, cx:, status:, todo:, fee_invoiced: @fee_invoiced)
    end

    # Convoy App personal bookings (paid in the app): paid, or released once every trip went and the money is back.
    def card(booking, all_cancelled)
      return unless booking.paid_by_self? && booking.payments.any?(&:payment?)

      all_cancelled && Bookings::Prepaid.left(booking) <= 0 ? "released" : "paid"
    end

    def load_facts
      ids = @bookings.map(&:id)
      @todo = Set.new
      @fee_invoiced = Set.new
      return @pairs = {} if ids.empty?

      rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array([ PAIRS_SQL, { ids: } ]))
      @pairs = rows.group_by { it[0].to_i }.transform_values { |r| r.map { it[1].to_i }.uniq }
      invoice_ids = @pairs.values.flatten.uniq
      return {} if invoice_ids.empty?

      rows = ClientInvoice.where(id: invoice_ids, kind: "invoice", status: %w[issued todo]).pluck(:id, :status, :number, :total, :due_on, :booking_cancellation_id)
      todo, issued = rows.partition { it[1] == "todo" }
      @todo = todo.to_set(&:first)
      @fee_invoiced = issued.filter_map(&:last).to_set
      ids = issued.map(&:first)
      # Paid from a credit note (a cancellation fee invoice) is a credit, not money received.
      paid = ClientInvoicePayment.received.where(client_invoice_id: ids).group(:client_invoice_id).sum(:amount)
      from_credit = ClientInvoicePayment.where(client_invoice_id: ids).where.not(credit_note_id: nil).group(:client_invoice_id).sum(:amount)
      notes = ClientInvoice.where(invoice_id: ids, kind: "credit_note", status: "issued").group(:invoice_id).sum(Arel.sql("total - credit_applied"))
      credited = (notes.keys | from_credit.keys).index_with { notes[it].to_d + from_credit[it].to_d }
      issued.to_h do |id, _status, number, total, due_on, _cx|
        [ id, Fact.new(id:, number:, total: total.to_d, paid: paid[id].to_d, credited: credited[id].to_d, due_on:) ]
      end
    end
  end
end
