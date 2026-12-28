# Invoices made for a booking (V3 F2; prototype bkpay-os.js bpIssue / bpAuto / bpDraft), by When They Pay:
# - before the trip: Issue Invoice bills every confirmed trip not on an invoice yet, issued at once (numbered), one line
#   per trip at its estimate, due 7 days after the invoice and no later than 3 days before the first trip (at once when
#   booked less than 3 days ahead). Trips confirmed after the first invoice go on a separate invoice (Invoice Extra Trips);
#   an issued invoice is never changed. It also happens by itself once every trip is decided (auto!, after approve,
#   decline, cancel);
# - after the trip, per booking: Invoice Booking makes a draft from the booking's runs (and fees) once its trips are done.
# Bookings paid in the Convoy App (payer self) are never invoiced. Manual invoicing (V3 F3): the invoice is a record waiting
# in the Invoice Log (no number) instead of issued; trips on it count as invoiced (no second invoice for them).
# Credit notes / cancellation fee invoices made for a cancellation (Bookings::CancellationDocuments) are not the booking's
# own invoices here (extra trips, Invoice Booking).
#   Bookings::Invoicing.issue!(booking:, user:)       -> ClientInvoice (raises when nothing is left)
#   Bookings::Invoicing.auto!(booking:, user:)        -> ClientInvoice or nil
#   Bookings::Invoicing.draft!(booking:, user:)       -> ClientInvoice (draft; the open draft when there is one)
module Bookings
  module Invoicing
    module_function

    DECIDING = %w[pending awaiting_ack awaiting_client].freeze
    INCLUDES = [ :invoices, { client: :billing_contacts, client_site: :billing_contacts, trips: %i[day points] } ].freeze

    # Confirmed trips not on an active invoice line yet.
    def left_trips(booking)
      billed = ClientInvoiceLineRun.where(active: true, booking_trip_id: booking.trips.map(&:id)).pluck(:booking_trip_id).to_set
      booking.trips.select { it.approved? && !billed.include?(it.id) }.sort_by { [ it.date, it.start_time, it.position ] }
    end

    def decided?(booking) = booking.trips.none? { DECIDING.include?(it.status) }

    # The booking's own invoices (not void / draft): issued or waiting in the Invoice Log; not cancellation documents.
    def own_invoices(booking) = booking.invoices.select { it.invoice? && (it.issued? || it.todo?) && !it.booking_cancellation_id }

    # Before the trip: Issue Invoice can be used (something confirmed is not invoiced yet).
    def can_issue?(booking) = booking.pay_before? && left_trips(booking).any?

    # After the trip, per booking: every trip decided, the confirmed ones done (their day has gone), nothing invoiced yet.
    def can_draft?(booking, today: Date.current)
      return false unless booking.paid_by_client? && booking.payment_timing_now == "booking"

      trips = booking.trips.to_a
      trips.any?(&:approved?) && decided?(booking) && trips.select(&:approved?).all? { it.date < today } && own_invoices(booking).none?
    end

    def issue!(booking:, user:, today: Date.current)
      raise ApplicationService::Error, "This booking is paid after the trip, so there is no invoice to issue before it" unless booking.pay_before?

      Booking.transaction do
        booking = Booking.lock.includes(*INCLUDES).find(booking.id)
        trips = left_trips(booking)
        raise ApplicationService::Error, "Every confirmed trip of this booking is already invoiced" if trips.empty?

        create_before!(booking, trips, user, today)
      end
    end

    # Once nothing is left to decide: invoice the confirmed trips not invoiced yet (pay before the trip).
    def auto!(booking:, user:, today: Date.current)
      booking = Booking.includes(*INCLUDES).find(booking.id)
      return unless booking.pay_before? && decided?(booking) && left_trips(booking).any?

      issue!(booking:, user: user.is_a?(User) ? user : nil, today:)
    end

    def draft!(booking:, user:, today: Date.current)
      open = booking.invoices.find { it.invoice? && it.draft? }
      return open if open
      raise ApplicationService::Error, "Invoice Booking is for clients billed after the trip, per booking. Check the client's billing details" unless booking.paid_by_client? && booking.payment_timing_now == "booking"
      raise ApplicationService::Error, "Nothing to invoice yet: the trips are not done. Invoice the booking after the last trip" unless can_draft?(booking, today:)

      site = booking.client_site&.own_billing? ? booking.client_site : nil
      ClientInvoices::Draft.call(client: booking.client, site:, booking:, user:)
    end

    def create_before!(booking, trips, user, today)
      extra = own_invoices(booking).any?
      first = trips.map(&:date).min
      due = BookingPayments.due_before(today, first)
      site = booking.client_site&.own_billing? ? booking.client_site : nil
      settings = FinanceSetting.current
      invoice = ClientInvoice.create!(company_id: booking.company_id, client: booking.client, client_site: site, booking:, created_by: user,
                                      **ClientInvoices::Draft.bill_to(booking.client, site), po: booking.po_number.presence,
                                      period_from: first, period_to: trips.map(&:date).max, terms_days: (due - today).to_i,
                                      gst_on: settings.gst_on, gst_rate: settings.gst_rate, gst_mode: settings.gst_mode,
                                      notes: "Pay before the trip: due #{Company.date_text(due)}.#{' More trips on this booking.' if extra}")
      trips.each_with_index { |t, i| add_line(invoice, booking, t, i + 1) }
      invoice.lines.reset
      invoice.recalculate!
      ClientInvoices::Issue.call(invoice:, user:, date: today, due_on: due, settings:, sub: "Pay before the trip",
                                 title: "#{extra ? 'Invoice the extra trips on booking' : 'Invoice booking'} #{booking.number}, due #{Company.date_text(due)}",
                                 audit: extra ? "Issued for the extra trips on #{booking.number}" : "Issued for #{booking.number}")
    end

    def add_line(invoice, booking, trip, position)
      points = trip.out_points
      route = [ points.first&.name, (points.last&.name if points.size > 1 && !trip.disposal?) ].compact.join(" to ")
      line = invoice.lines.create!(position:, source: "booking_trip", ref: booking.number, quantity: 1, unit_price: trip.estimate_amount, amount: trip.estimate_amount,
                                   description: "#{trip.kind_name}, #{Company.date_text(trip.date)} #{Company.time_text(trip.start_time)}",
                                   details: route.presence, period_text: Company.date_text(trip.date))
      line.runs.create!(booking_trip: trip, start_time: trip.start_time, trip_label: trip.label, amount: trip.estimate_amount)
    end
  end
end
