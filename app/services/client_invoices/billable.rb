# Client Invoices: what can be billed, by billing entity [client_id, own-billing site_id or nil].
# Who is billed (V7-R1): the trip's billed parties (trip_parties.billed: the client, the End Customer with Bill To V7-G1, or
# a School Run's Who Do You Bill? V7-G2). A run is billed once per party (client_invoice_line_runs unique on run + client);
# with one billed party a run already on an invoice for anyone is not offered again, so runs invoiced before Bill To changed
# stay with the old party (R1-6). V7-G2 split: each party is billed its share of the run (Trips::PayerSplit, own invoice,
# line run split_share); a school closed that day is skipped (it pays nothing); a run billed whole before the trip was
# split (split_share false) stays with that party and is not offered to the others. The site is the trip's own-billing
# site when it belongs to that party.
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
    Fee = Struct.new(:occ, :item, :trip, :date, :start_time, :trip_label, :amount, :text, :hours_before, :split, keyword_init: true) do
      def trip_id = trip&.id
      def line_text = "#{Cancellations.fee_line(date, start_time, text)}#{" (#{trip.title})" if trip&.title.present?}"
    end

    # A run billed to one party: the run (delegated) with that party's amount as its price; split = one share of a split
    # run (V7-G2).
    class BillRun < SimpleDelegator
      attr_reader :party, :price, :split

      def initialize(occ, party, price, split: false)
        super(occ)
        @party = party
        @price = price
        @split = split
      end

      def occ = __getobj__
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
      billed, whole = billed_clients(runs)
      @context = context_for(runs)
      splits = {}
      runs.each do |occ|
        split = splits[occ.trip_revision_id] ||= Trips::PayerSplit.new(occ.trip, @context)
        done = billed[[ occ.id, occ.date ]] || []
        next if done.any? && (!split.split? || whole.include?([ occ.id, occ.date ]))

        split.call(occ.price, occ.date).each do |part|
          party = part.party
          next if part.closed || done.include?(party.client_id) || (@client_id && party.client_id != @client_id)

          site = occ.trip.client_site
          site = nil unless site&.own_billing? && site.client_id == party.client_id
          classify(entity(entities, party.client, site), BillRun.new(occ, party, part.amount, split: split.split?))
        end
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

    # [{ [occurrence_id, date] => [client_id, ...] } on an invoice that is not void, Set of runs billed whole (not as a share)].
    def billed_clients(runs)
      rows = ClientInvoiceLineRun.where(active: true, occurrence_id: runs.map(&:id)).pluck(:occurrence_id, :occurrence_date, :client_id, :split_share)
      [ rows.group_by { |id, date, _, _| [ id, date ] }.transform_values { |list| list.map(&:third) },
        rows.reject(&:last).to_set { |id, date, _, _| [ id, date ] } ]
    end

    # Calendars for the closed-school check of split School Runs (none loaded when no trip is split).
    def context_for(runs)
      split = runs.select { it.trip.school_run? && it.trip.billed_parties.size > 1 }
      return nil if split.empty?

      dates = split.map(&:date)
      Calendars::Context.for(ActsAsTenant.current_tenant || split.first.trip.company, from: dates.min, to: dates.max)
    end

    def scope
      s = TripOccurrence.visible.without_dry_runs.where.not(client_id: nil).where.not(trip_id: nil)
                        .includes(:trip_revision, trip: [ :client_site, :booking_trip, { parties: { client: { cancellation_policy: :tiers } } } ]).chronological
      s = s.where.not(trip_id: Trip.joins(booking_trip: :booking).where(bookings: { payer: "self" }).select(:id))
      s = s.where(trip_id: TripParty.billed.where(client_id: @client_id).select(:trip_id)) if @client_id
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

    # occ: a BillRun (the run, priced for its party).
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

    # A run the client cancelled: the fee by the billed party's policy now, on its share of the price (V7-R1, cinv.js:154),
    # measured from when it was cancelled.
    def cancel_fee(occ)
      return unless occ.cancelled_by_client? && occ.cancelled_at && occ.price.to_d.positive?
      return if occ.trip&.booking_trip&.cancelled? # cancelled from the booking: billed from its cancellation

      client = occ.party.client
      policy = @policies[client.id] ||= Cancellations::Policy.for_client(client)
      f = Cancellations.fee_for(policy.tiers, date: occ.date, time: occ.start_time, price: Cancellations.incl(occ.price, @gst), confirmed: true, at: occ.cancelled_at)
      return unless f.fee.positive?

      Fee.new(occ: occ.occ, trip: occ.trip, date: occ.date, start_time: occ.start_time, trip_label: occ.trip_label, amount: Cancellations.excl(f.fee, @gst),
              text: f.text, hours_before: self.class.hours_before(occ), split: occ.split)
    end
  end
end
