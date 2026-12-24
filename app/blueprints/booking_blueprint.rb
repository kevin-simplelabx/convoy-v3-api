# A booking. Default view: a row of the Bookings list. :full: the booking details and the booking form.
class BookingBlueprint < ApplicationBlueprint
  fields :number, :title, :source, :payer, :coordinator_name, :coordinator_org, :coordinator_email, :estimate_amount, :created_at
  field(:coordinator_phone) { |r| PhoneNormalizer.display(r.coordinator_phone) }
  # Booking ID and the booking link (V8-B1): Edit link (change / cancel, last 4 digits) and View-Only link (passengers).
  fields :code, :booking_url, :view_url
  # null on a public request with no client yet; client_name then reads "<organisation or name> (public form)".
  field(:client) { |b| b.client && { id: b.client.id, name: b.client.name, code: b.client.code, kind: b.client.kind } }
  field(:client_name) { |b| b.customer_name }
  field(:client_site) { |b| b.client_site&.slice(:id, :name) }
  field(:tab) { |b| b.tab }
  field(:status_label) { |b| b.status_label }
  field(:kinds) { |b| b.trips.map(&:kind_name).uniq }
  field(:dates) { |b| b.days.map(&:date) }
  field(:trips_count) { |b| b.trips.size }
  # The client's own approval in the Client Portal (read only here): who it waits for, or how it ended. While it waits,
  # the booking can't be changed (can_edit false).
  field(:client_approval) do |b|
    next unless b.approval

    view = Portal::ApprovalView.call(b.approval)
    view.slice(:status, :name, :current_step, :steps_count, :waiting_for, :waiting_text, :decided_at)
  end
  field(:can_edit) { |b| !b.approval&.waiting? }
  # Payment badge (V3 F2): worked out from the booking's invoices and payments. options[:payments]: a list's
  # BookingPayments::Loader results (one batch per page).
  field(:payment) { |b, o| BookingPayments::View.badge(payment_result(b, o)) }

  # Follow up today / since dd/mm (V3 F4): shown under the payment badge when a follow-up is due.
  field(:follow_up) { |b, o| BookingPayments::View.follow_up(b, payment_result(b, o)) }

  def self.payment_result(b, o) = o[:payments]&.[](b.id) || BookingPayments::Loader.one(b)

  view :full do
    fields :client_end_customer_id, :service_for, :po_number, :cost_centre, :notes, :lock_version
    # Who recorded it: a Convoy OS user, or the client user who booked in the Client Portal (created_by_kind).
    field(:created_by) { |b| b.created_by_name || b.created_by&.name }
    field(:created_by_kind) { |b| b.created_by_kind }
    field(:days) do |b|
      b.days.map do |d|
        { id: d.id, date: d.date, trips: BookingTripBlueprint.render_as_hash(d.trips.to_a).map { |t| t.merge(cancellation: Bookings::CancellationView.trip(b, d.trips.find { it.id == t[:id] })) } }
      end
    end
    # Cancellations (V3 F1): the booking's policy, the request waiting, the log (internal: override reason and who),
    # what can be cancelled now (Cancel Booking; Cancel Day on bookings of more than one day; Cancel Trip per trip).
    field(:cancellation) do |b, o|
      gst = o[:gst] || Cancellations::Gst.current
      choices = Bookings::Cancel.choices(b).map(&:key)
      Bookings::CancellationView.booking(b, internal: true, gst:, company: b.company.decorate.display_name)
                                .merge(can_cancel_booking: choices.include?("booking"), cancel_day_ids: choices.grep(/\Aday-/).map { it.delete_prefix("day-").to_i },
                                       cancel_trip_ids: choices.grep(/\Atrip-/).map { it.delete_prefix("trip-").to_i })
    end
    # Payment section (V3 F2): status, When They Pay, the invoices, Issue Invoice / Invoice Extra Trips / Invoice Booking,
    # Record Payment / View Invoice, Mark Refunded / Mark Received.
    field(:payment) { |b, o| BookingPayments::View.os(b, payment_result(b, o)) }
    field(:attachments) { |b| b.attachments.map { |a| { id: a.id }.merge(a.decorate.file_info(:file)) } }
    # Convoy App: the Bill To fund, Book Again source, charter terms, the receipt name of a Personal booking, its payments
    # (paid in the app, never invoiced) and Can't Accept replies to our changes.
    field(:bill_fund) { |b| b.bill_fund&.slice(:id, :name) }
    field(:copied_from) { |b| b.copied_from && { id: b.copied_from.id, number: b.copied_from.number } }
    fields :terms_accepted_at, :receipt_name, :receipt_uen, :receipt_address
    field(:payments) do |b|
      b.payments.map { |p| p.slice(:id, :kind, :method, :method_label, :amount, :card_fee, :reference, :paid_at, :note).merge(charged: p.charged) }
    end
    field(:change_replies) do |b|
      b.change_replies.map { |r| r.slice(:id, :reason, :message, :replied_by_name, :created_at) }
    end
  end
end
