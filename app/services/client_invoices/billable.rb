# Client Invoices: what can be billed, by billing entity [client_id, own-billing site_id or nil].
# Month mode (Ready to Invoice): runs of the month up to today. Trip mode (Invoice Now): every run of one trip, also future.
# A run is billed when it has a client price, no issue raised (month mode) and is not on an invoice that is not void.
# Cancellation fees (V3 F1, replacing the late-cancellation cut-off):
# - a Scheduler run the client cancelled is charged by the client's cancellation policy (its own, else the company's),
#   measured from when it was cancelled, on the run's price incl. GST; no fee, nothing to bill. A run of a booking trip
#   cancelled from the booking is skipped: the booking cancellation carries its fee;
# - a booking cancellation's trips (postpaid) with a final fee: the fee confirmed then (booking_cancellation_items).
# Fees are incl. GST; the amounts here are before GST when prices are quoted before GST (Finance Settings).
# Other cancelled runs are not billed. Runs that can't be billed are listed with why. Runs of a prepaid booking (paid in
# the Convoy App: Personal, Pay Myself) are settled there and never billed here.
# When They Pay (V3 F2): runs of a booking paid before the trip are on the booking's own invoice, never here; runs of a
# booking invoiced per booking are left off the month-end (Invoice Booking takes them: booking mode, runs up to today).
# Fee items of a prepaid cancellation (paid_amount set) are settled on the booking, never here.
module ClientInvoices
  class Billable < ApplicationService
    # A cancellation fee to bill: a run (occ) or a booking cancellation item; trip: the Scheduler trip it belongs to (nil
    # for a booking trip that never got one); amount before GST when prices are quoted before GST.
    Fee = Struct.new(:occ, :item, :trip, :date, :start_time, :trip_label, :amount, :text, :hours_before, keyword_init: true) do
      def trip_id = trip&.id
      def line_text = "#{Cancellations.fee_line(date, start_time, text)}#{" (#{trip.title})" if trip&.title.present?}"
    end

    Entity = Struct.new(:client, :site, :bill, :fees, :blocked, keyword_init: true) do
      def key = [ client.id, site&.id ]
      def amount = bill.sum(0.to_d, &:price) + fees.sum(0.to_d, &:amount)
      def name = site ? "#{site.billing_name || client.name} | #{site.name}" : client.name
      def trips_count = (bill.map(&:trip_id) + fees.map { it.trip_id || "b#{it.item.booking_trip_id}" }).uniq.size
    end

    def initialize(month: nil, trip: nil, booking: nil, client_id: nil, today: Date.current)
      @month = month&.beginning_of_month
      @trip = trip
      @booking = booking
      @client_id = client_id
      @today = today
    end

    def call
      @gst = Cancellations::Gst.current
      @policies = {}
      entities = {}
      runs = scope.to_a
      billed = ClientInvoiceLineRun.where(active: true, occurrence_id: runs.map(&:id)).pluck(:occurrence_id, :occurrence_date).to_set
      runs.each do |occ|
        next if billed.include?([ occ.id, occ.date ])

        site = occ.trip&.client_site
        site = nil unless site&.own_billing?
        classify(entity(entities, occ.client, site), occ)
      end
      fee_items.each do |item|
        booking = item.cancellation.booking
        site = booking.client_site&.own_billing? ? booking.client_site : nil
        trip = item.booking_trip.scheduler_trips.min_by(&:id)
        entity(entities, booking.client, site).fees << Fee.new(item:, trip:, date: item.trip_date, start_time: item.start_time,
                                                               trip_label: trip&.label || item.label, amount: Cancellations.excl(item.final_fee, @gst),
                                                               text: item.tier_text)
      end
      entities.values.reject { |e| e.bill.empty? && e.fees.empty? && e.blocked.empty? }
    end

    private

    def entity(list, client, site) = list[[ client.id, site&.id ]] ||= Entity.new(client:, site:, bill: [], fees: [], blocked: [])

    def scope
      s = TripOccurrence.visible.without_dry_runs.where.not(client_id: nil).includes({ client: { cancellation_policy: :tiers } }, trip: [ :client_site, :booking_trip ]).chronological
      s = s.where.not(trip_id: Trip.joins(booking_trip: :booking).where(bookings: { payer: "self" }).select(:id))
      s = s.where(client_id: @client_id) if @client_id
      return s.where(trip_id: Trip.joins(:booking_trip).where(booking_trips: { booking_id: @booking.id }).select(:id)).where(date: ..@today) if @booking

      s = s.where.not(trip_id: Trip.joins(booking_trip: { booking: :client }).where("#{Booking::TIMING_SQL} IN (?)", skipped_timings).select(:id))
      return s.where(trip_id: @trip.id) if @trip

      s.between(@month, [ @month.end_of_month, @today ].min)
    end

    # Bookings whose runs are not billed here: paid before the trip always; per booking on the month-end (Invoice Now on
    # one trip still can).
    def skipped_timings = @trip ? %w[before] : %w[before booking]

    # Postpaid booking cancellation items with a fee, not billed yet (by trip date, as runs are).
    def fee_items
      s = BookingCancellationItem.where("booking_cancellation_items.final_fee > 0")
                                 .joins(cancellation: { booking: :client }).merge(BookingCancellation.is_cancellation)
                                 .where(bookings: { payer: "client" }, booking_cancellations: { paid_amount: nil })
                                 .where.not(id: ClientInvoiceLineRun.where(active: true).where.not(booking_cancellation_item_id: nil).select(:booking_cancellation_item_id))
                                 .includes(booking_trip: :scheduler_trips, cancellation: { booking: %i[client client_site] })
                                 .order(:trip_date, :start_time, :id)
      s = s.where(bookings: { client_id: @client_id }) if @client_id
      return s.where(bookings: { id: @booking.id }) if @booking

      s = s.where.not("#{Booking::TIMING_SQL} IN (?)", skipped_timings)
      if @trip
        return BookingCancellationItem.none unless @trip.booking_trip_id

        return s.where(booking_trip_id: @trip.booking_trip_id)
      end

      s.where(trip_date: @month..[ @month.end_of_month, @today ].min)
    end

    def classify(e, occ)
      if occ.cancelled?
        fee = cancel_fee(occ)
        e.fees << fee if fee
      elsif occ.price.to_d <= 0
        e.blocked << [ occ, "No client price on the trip" ]
      elsif occ.issue_raised_at && !@trip
        e.blocked << [ occ, "An issue is raised on this run" ]
      else
        e.bill << occ
      end
    end

    # Hours before the start the run was cancelled, rounded ("cancelled 3 h before").
    def self.hours_before(occ) = occ.cancelled_at && [ ((occ.starts_at - occ.cancelled_at) / 3600.0).round, 0 ].max

    # A run the client cancelled: the fee by the client's policy now, measured from when it was cancelled.
    def cancel_fee(occ)
      return unless occ.cancelled_by_client? && occ.cancelled_at && occ.price.to_d.positive?
      return if occ.trip&.booking_trip&.cancelled? # cancelled from the booking: billed from its cancellation

      policy = @policies[occ.client_id] ||= Cancellations::Policy.for_client(occ.client)
      f = Cancellations.fee_for(policy.tiers, date: occ.date, time: occ.start_time, price: Cancellations.incl(occ.price, @gst), confirmed: true, at: occ.cancelled_at)
      return unless f.fee.positive?

      Fee.new(occ:, trip: occ.trip, date: occ.date, start_time: occ.start_time, trip_label: occ.trip_label, amount: Cancellations.excl(f.fee, @gst),
              text: f.text, hours_before: self.class.hours_before(occ))
    end
  end
end
