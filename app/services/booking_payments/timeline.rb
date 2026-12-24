# Payment timeline of a booking, oldest first (V3 F4; prototype bkpay-os.js bpTimeline): invoices issued (or waiting in the
# Invoice Log), sent, payments, credit notes, due dates passed, voids, refunds / amounts due after a cancellation and follow-ups,
# then the next steps as open (hollow) items — the follow-up date, Paid — or "Closed: paid in full / refunded" once settled.
# Nothing is stored for it but the follow-ups: it is worked out on every read.
#   BookingPayments::Timeline.call(booking, result) -> [Hash]   (result = BookingPayments::Loader.one)
# Each item: at (ISO time), date, icon, tone (neutral | info | success | warning | danger), title, sub, by, open (still to
# come), end (the Closed line), view ({ id, kind: invoice | credit_note } for the invoice dialog / read-only print; nil)
module BookingPayments
  class Timeline
    INCLUDES = [ :issued_by, :voided_by, :created_by, :log_item, { payments: %i[recorded_by credit_note], sends: :sent_by } ].freeze

    def self.call(...) = new(...).call

    def initialize(booking, result, today: Date.current)
      @booking = booking
      @result = result
      @today = today
      @items = []
    end

    # Invoices and credit notes the timeline shows (never drafts), for the read-only View of a non-finance user.
    def self.documents(booking)
      ids = Loader.invoice_ids(booking.id)
      invoices = ClientInvoice.where(id: ids, kind: "invoice").where.not(status: "draft").to_a
      notes = ClientInvoice.where(kind: "credit_note").where.not(status: "draft").where("booking_id = ? OR invoice_id IN (?)", booking.id, invoices.map(&:id).presence || [ 0 ]).to_a
      [ invoices, notes ]
    end

    def call
      invoices, notes = self.class.documents(@booking)
      preload = ClientInvoice.where(id: invoices.map(&:id) + notes.map(&:id)).includes(*INCLUDES, :credit_notes).index_by(&:id)
      invoices.map { preload[it.id] }.each { invoice(it) }
      notes.map { preload[it.id] }.each { credit_note(it) }
      cancellations
      follow_ups
      ordered = @items.each_with_index.sort_by { |item, i| [ item[:at], i ] }.map(&:first)
      ordered + next_steps(ordered)
    end

    private

    def money(x) = Cancellations.money(x)
    def day(x) = Company.date_text(x.to_date)

    def add(at, icon, tone, title, by: nil, sub: nil, view: nil)
      time = at.respond_to?(:hour) ? at : at.in_time_zone.beginning_of_day
      @items << { at: time, icon:, tone:, title:, sub: sub.presence, by: by.presence, open: false, end: false, view: }
    end

    def doc_view(doc) = { id: doc.id, kind: doc.kind }
    def made(doc) = doc.log_item&.done? ? "made in the accounting software" : "issued"

    def invoice(inv)
      name = inv.number ? "Invoice #{inv.number}" : "Invoice"
      if inv.todo?
        add(inv.created_at, "pending_actions", "neutral", "#{name} for #{money(inv.total)} waiting in the Invoice Log",
            sub: "Finance makes it in the accounting software and ticks it off")
        return
      end

      add(inv.issued_at || inv.created_at, "receipt_long", "info", "#{name} #{made(inv)}: #{money(inv.total)}#{", due #{day(inv.due_on)}" if inv.due_on}",
          by: inv.issued_by&.shown_name || inv.created_by&.shown_name, sub: inv.period_label, view: doc_view(inv))
      inv.sends.each do |s|
        to = s.to_emails.join(", ")
        add(s.created_at, "outgoing_mail", "info", "#{name} sent to #{to}#{", CC #{s.cc_emails.join(', ')}" if s.cc_emails.any?}", by: s.sent_by&.shown_name)
      end
      inv.payments.each { payment(inv, name, it) }
      if inv.void?
        add(inv.voided_at || inv.created_at, "block", "neutral", "#{name} voided", by: inv.voided_by&.shown_name)
      elsif inv.due_on && inv.due_on < @today && inv.balance > 0.005
        add((inv.due_on + 1).in_time_zone.beginning_of_day, "schedule", "danger", "#{name} overdue: #{money(inv.balance)} not paid by #{day(inv.due_on)}")
      end
    end

    def payment(inv, name, pay)
      if pay.from_credit?
        add(pay.paid_on, "assignment_return", "success", "Credit note #{pay.credit_note&.number} applied to #{inv.number || 'the invoice'}: #{money(pay.amount)}", by: pay.recorded_by&.shown_name)
      else
        ref = pay.reference.presence
        add(pay.paid_on, "payments", "success", "#{money(pay.amount)} received for #{inv.number || 'the invoice'} (#{pay.method}#{" #{ref}" if ref})", by: pay.recorded_by&.shown_name)
      end
    end

    def credit_note(note)
      if note.todo?
        add(note.created_at, "assignment_return", "warning", "Credit note for #{money(note.total)} waiting in the Invoice Log", sub: note.reason)
      else
        add(note.issued_at || note.created_at, "assignment_return", "warning", "Credit note #{note.number} #{made(note)}: #{money(note.total)}",
            by: note.issued_by&.shown_name || note.created_by&.shown_name, sub: note.reason, view: doc_view(note))
        add(note.voided_at || note.created_at, "block", "neutral", "Credit note #{note.number} voided", by: note.voided_by&.shown_name) if note.void?
      end
    end

    # Money left after a prepaid cancellation: refund due / paid back, amount still due / received (not when the fee is on
    # a cancellation fee invoice: that invoice carries it).
    def cancellations
      @booking.cancellations.select { it.done? && !it.paid_amount.nil? }.each do |c|
        at = c.cancelled_at || c.requested_at
        if c.refund_amount.positive?
          add(at, "currency_exchange", "warning", "#{money(c.refund_amount)} to refund after the cancellation")
          add(c.refunded_at, "currency_exchange", "success", "Refund of #{money(c.refund_amount)} paid back#{" (#{c.refund_reference})" if c.refund_reference.present?}", by: c.refunded_by&.name) if c.refunded_at
        end
        next unless c.due_amount.positive? && !@result.fee_invoiced.include?(c.id)

        add(at, "request_quote", "warning", "#{money(c.due_amount)} still to pay after the cancellation")
        add(c.settled_at, "payments", "success", "#{money(c.due_amount)} received", by: c.settled_by&.name) if c.settled_at
      end
    end

    def follow_ups
      @booking.follow_ups.each do |f|
        add(f.created_at, BookingFollowUp::ICONS.fetch(f.how), "neutral", "#{f.how_label}: #{f.note}", by: f.author,
            sub: (f.next_on ? "Follow up again on #{day(f.next_on)}" : nil))
      end
    end

    # The follow-up date still to come, then Paid; or the Closed line once settled.
    def next_steps(done)
      group = BookingPayments.group(@result.status)
      status = @result.status
      last = done.last&.dig(:at) || @today.in_time_zone.beginning_of_day
      if group.paid
        return [ step(last, "task_alt", "success", status.key == "refunded" ? "Closed: refunded" : "Closed: paid in full", closing: true) ]
      end

      steps = []
      nx = @booking.follow_ups.last&.next_on
      if group.open && nx
        due = nx <= @today
        steps << step(nx.in_time_zone.beginning_of_day, "support_agent", due ? "warning" : "neutral", "#{due ? 'Follow-up due' : 'Follow up'} on #{day(nx)}")
      end
      steps << step(nil, group.open && status.key == "refund_due" ? "currency_exchange" : group.open ? "payments" : "schedule", "neutral",
                    group.open ? (status.key == "refund_due" ? "Refunded" : "Paid") : [ status.label, status.sub.presence ].compact.join(": "))
    end

    def step(at, icon, tone, title, closing: false)
      { at:, icon:, tone:, title:, sub: nil, by: nil, open: !closing, end: closing, view: nil }
    end
  end
end
