# Trips > Bookings: tabs Pending, Approved, Rejected, Cancelled, Completed with search; booking details; Record Booking / Save
# Changes; the estimate of a trip while the form is open.
module Api
  module V1
    class BookingsController < BaseController
      LIST_INCLUDES = [ :client, :client_site, :days, :cancellations, :payments, { trips: :day, approval: ::Portal::Approval::INCLUDES } ].freeze
      FULL_INCLUDES = [ :client, :client_site, :created_by, :attachments, :bill_fund, :copied_from, :payments, :change_replies, :invoices, { follow_ups: :by },
                        { cancellation_policy: :tiers, cancellations: %i[items resolved_by override_by refunded_by settled_by] },
                        { approval: ::Portal::Approval::INCLUDES },
                        { trips: :day, days: { trips: [ :day, :points, :standbys, :approved_by, :rejected_by, { vehicles: :vehicle_type },
                                                        { changes_made: :changed_by }, { scheduler_trips: [] } ] } } ].freeze

      # A booking with everything the details page shows, approved trips marked Assigned / Unassigned.
      def self.load(scope, id)
        booking = scope.includes(*FULL_INCLUDES).find(id)
        Bookings::Assignment.load!(booking.days.flat_map(&:trips) + booking.trips.to_a)
        booking
      end

      # GET /bookings?tab=all|pending|approved|rejected|cancelled|completed &payment=not_paid|overdue|follow_up_due|paid &q= — newest
      # first; a payment filter without a tab uses All. meta.counts: the tabs (follow the payment filter); meta.payment_counts: the filters.
      def index
        authorize Booking
        base = policy_scope(Booking)
        payment = BookingPayments::Groups::FILTERS.include?(params[:payment]) ? params[:payment] : nil
        tab = [ "all", *Booking::TABS ].include?(params[:tab]) ? params[:tab] : (payment ? "all" : "pending")
        filtered = base.payment_filter(payment)
        scope = (tab == "all" ? filtered : filtered.in_tab(tab)).search(params[:q]).includes(*LIST_INCLUDES).order(created_at: :desc, number: :desc)
        pagy, records = pagy(scope)
        Bookings::Assignment.load!(records)
        render json: { data: BookingBlueprint.render_as_hash(records, payments: BookingPayments::Loader.call(records)),
                       meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages, tab:, payment:,
                               counts: Booking.tab_counts(filtered), payment_counts: Booking.payment_counts(base) } }
      end

      def show
        render_booking authorize(find)
      end

      # POST { booking: {..., days: [{ date, trips: [...] }]} }
      def create
        booking = Bookings::Save.call(booking: authorize(Booking.new), params: booking_params, actor: current_user)
        render_booking booking, status: :created
      end

      # PATCH { booking: {...whole booking, days and trips with ids}, lock_version }
      def update
        booking = Bookings::Save.call(booking: authorize(find), params: booking_params, actor: current_user, lock_version: params[:lock_version])
        render_booking booking
      end

      # POST /bookings/estimate { client_id, date, trip: {...} } — the trip card's estimate while editing.
      def estimate
        authorize Booking
        client = policy_scope(Client).kept.find(params.require(:client_id))
        trip = Bookings::TripBuilder.call(BookingTrip.new, params.require(:trip).permit(*Bookings::TripBuilder::PERMIT))
        result = Bookings::Estimate.call(client:, trip:, date: Date.iso8601(params.require(:date)))
        render json: { data: { amount: result.amount, lines: result.lines, without_rate: result.without_rate, distance_note: result.distance_note, card: result.card&.slice(:id, :name) } }
      end

      # POST /bookings/:id/issue_invoice — pay before the trip: Issue Invoice (the confirmed trips not invoiced yet), or
      # Invoice Extra Trips (a separate invoice for trips confirmed after the first). meta: the invoice made.
      def issue_invoice
        booking = authorize(find_for_invoicing, :update?)
        invoice = Bookings::Invoicing.issue!(booking:, user: current_user)
        render json: { data: BookingBlueprint.render_as_hash(self.class.load(policy_scope(Booking), booking.id), view: :full),
                       meta: { invoice_id: invoice.id, invoice_number: invoice.number, due_on: invoice.due_on, in_invoice_log: invoice.todo? } }
      end

      # POST /bookings/:id/invoice_booking — after the trip, per booking: a draft from the booking's runs once its trips are
      # done (the open draft when there is one). Returns the invoice, as GET /finance/invoices/:id, for the invoice dialog.
      def invoice_booking
        booking = authorize(find_for_invoicing, :update?)
        invoice = Bookings::Invoicing.draft!(booking:, user: current_user)
        render_data ClientInvoice.includes(ClientInvoicesController::INCLUDES).find(invoice.id), ClientInvoiceBlueprint, view: :detail, manual: FinanceSetting.manual?
      end

      private

      def find = policy_scope(Booking).find(params[:id])
      def find_for_invoicing = policy_scope(Booking).includes(*Bookings::Invoicing::INCLUDES).find(params[:id])
      def booking_params = params.require(:booking).permit(*Bookings::Save::PERMIT)

      def render_booking(booking, status: :ok)
        render_data self.class.load(policy_scope(Booking), booking.id), BookingBlueprint, view: :full, status:
      end
    end
  end
end
