# Cancel a whole booking, one day or one trip (V3 F1; prototype Convoy.cancel.apply + cxDo), from every channel:
#   Convoy OS cancelling for the client (mode done: the client phoned; Asked By, How, Their Reason; Policy Fee, Reduce Fee
#   or Waive Fee with an internal reason), the Client Portal, the Convoy App and the public booking link (V8-B2: no
#   sign-in, no actor, the booker's name) (mode request).
# Trips not confirmed yet are cancelled at once with no fee. Confirmed trips: in the Client Portal / Convoy App they become a
# request with the policy fee measured now (the trips stay booked until Convoy OS confirms it: Bookings::Cancel.confirm);
# in Convoy OS they are cancelled with the final fee, split over the trips. Cancelling confirmed trips cancels their
# Scheduler runs not started yet (as cancelled by the client). Money: billed after the trip (the fee goes on the next
# Client Invoice from the cancellation items) or prepaid (refund the balance, full refund, or the fee still due).
# The fee comes from the booking's policy (Cancellations::Policy.for_booking) on each trip's price incl. GST.
module Bookings
  class Cancel < ApplicationService
    # trip, price (incl. GST), fee (policy fee then), text (tier), confirmed.
    Item = Data.define(:trip, :price, :fee, :text, :confirmed)
    # A choice in the cancel dialogs: key booking | day-<id> | trip-<id>, the trips it would cancel now.
    Choice = Data.define(:key, :scope, :day, :trip, :trips)
    Result = Data.define(:done, :request) do
      def all = [ *done, request ].compact
    end

    # The fee kinds Convoy OS can choose when it cancels or confirms.
    FEE_KINDS = %w[policy reduce waive].freeze

    class << self
      # The Scheduler runs of the booking's confirmed trips (to tell a trip under way).
      def runs(booking, now) = ConvoyApp::Bookings::Runs.load([ booking ], now:)

      # Why a trip cannot be cancelled now: cancelled, requested (an open request has it), done (its day has gone or its
      # runs ended), live (pick-up time passed or a bus is on the road); nil = it can be. Rejected trips: "rejected".
      def state(booking, trip, now, runs)
        return "rejected" if trip.rejected?
        return "cancelled" if trip.cancelled?
        return "requested" if requested_ids(booking).include?(trip.id)
        return "done" if trip.date < now.to_date || runs&.ended?(trip)
        # The pick-up time is the cancel cut-off; the run itself is on the road only once the driver started it (V8-A2).
        return "live" if runs&.live?(trip) || now >= trip.date.in_time_zone + trip.start_time.minutes

        nil
      end

      def requested_ids(booking) = booking.cancellations.select(&:open?).flat_map { it.items.map(&:booking_trip_id) }.to_set

      def cancellable?(booking, trip, now, runs)
        return false if state(booking, trip, now, runs)

        Cancellations.can_cancel(date: trip.date, time: trip.start_time, confirmed: trip.approved?, now:).ok
      end

      # The choices of the cancel dialogs: the whole booking (the rest of it once a part has gone), each day (bookings of
      # more than one day), each trip; only trips that can be cancelled now. A public request with no client yet is
      # declined in Convoy OS, not cancelled (V7-R8c); on the booking link its booker may cancel it (link: true, V8-B2:
      # nothing can be confirmed without a client, so it goes at once with no fee).
      def choices(booking, now: Time.current, runs: self.runs(booking, now), link: false)
        return [] if booking.client_id.nil? && !link

        open = booking.days.flat_map { |d| d.trips.sort_by(&:position).select { cancellable?(booking, it, now, runs) } }
        return [] if open.empty?

        list = [ Choice.new(key: "booking", scope: "booking", day: nil, trip: nil, trips: open) ]
        if booking.days.size > 1
          booking.days.each do |d|
            trips = open.select { it.booking_day_id == d.id }
            list << Choice.new(key: "day-#{d.id}", scope: "day", day: d, trip: nil, trips:) if trips.any?
          end
        end
        open.each { list << Choice.new(key: "trip-#{it.id}", scope: "trip", day: nil, trip: it, trips: [ it ]) }
        list
      end

      def choice(booking, key, now: Time.current, runs: self.runs(booking, now), link: false)
        if booking.client_id.nil? && !link
          raise ApplicationService::Error.new("This request has no client yet: decline it, or pick the client first", code: "client_required")
        end

        choices(booking, now:, runs:, link:).find { it.key == key.to_s } or
          raise ApplicationService::Error.new("This can't be cancelled any more: it has gone, is under way or a cancellation is already waiting", code: "not_cancellable")
      end

      # Each trip with its price incl. GST and the fee if cancelled at `at`.
      def items(booking, trips, at:, policy: Cancellations::Policy.for_booking(booking), gst: Cancellations::Gst.current)
        trips.map do |t|
          price = Cancellations.incl(t.estimate_amount, gst)
          f = Cancellations.fee_for(policy.tiers, date: t.date, time: t.start_time, price:, confirmed: t.approved?, at:)
          Item.new(trip: t, price:, fee: f.fee, text: f.text, confirmed: t.approved?)
        end
      end

      # What was prepaid for these trips; nil = billed after the trip. Paid in the Convoy App (Personal, Pay Myself): what
      # each trip paid. Pay before the trip (V3 F2, prototype cxPaid): what was paid on the booking's own invoices, shared
      # by price over its trips but the declined ones (0 when nothing is paid yet: the fee is then still due).
      def paid_for(booking, trips)
        return trips.sum(0.to_d, &:paid_share).round(2) if booking.paid_by_self?
        return nil unless booking.pay_before?

        paid = invoice_paid(booking)
        return 0.to_d unless paid.positive?

        gst = Cancellations::Gst.current
        price = ->(t) { Cancellations.incl(t.estimate_amount, gst) }
        all = booking.trips.reject(&:rejected?).sum(0.to_d) { price.(it) }
        value = trips.sum(0.to_d) { price.(it) }
        all.positive? ? [ value, paid * value / all ].min.round(2) : 0.to_d
      end

      # Payments received on the booking's own issued invoices (not a cancellation fee invoice, not paid from a credit note).
      def invoice_paid(booking)
        ClientInvoicePayment.received.joins(:client_invoice)
                            .where(client_invoices: { booking_id: booking.id, kind: "invoice", status: "issued", booking_cancellation_id: nil }).sum(:amount)
      end

      # Who the booking is billed to: the site billed as its own entity, the client, or the person who paid (or who sent a
      # public request with no client yet).
      def bill_to(booking)
        return booking.receipt_name.presence || booking.created_by_name || booking.coordinator_name if booking.paid_by_self?
        return booking.coordinator_org.presence || booking.coordinator_name if booking.client.nil?

        site = booking.client_site
        site&.own_billing? ? site.billing_name.presence || booking.client.bill_name : booking.client.bill_name
      end

      # The dialog's sums: policy fee of the confirmed trips, the final fee after Reduce / Waive, prepaid, billing.
      def quote(booking, items, override: nil)
        conf = items.select(&:confirmed)
        policy_fee = conf.sum(0.to_d, &:fee)
        fee = final_fee(policy_fee, override)
        paid = conf.any? ? paid_for(booking, conf.map(&:trip)) : nil
        { policy_fee:, fee:, paid:, value: items.sum(0.to_d, &:price), billing: conf.any? ? Cancellations.billing(fee, paid) : nil }
      end

      # Override { kind: policy | reduce | waive, amount, reason }: reduce needs a fee below the policy fee; reduce and
      # waive need the internal reason. Nothing to lower when the policy fee is 0.
      def check_override(policy_fee, override)
        kind = override&.dig(:kind).to_s.presence || "policy"
        raise ApplicationService::Error.new("Pick Policy Fee, Reduce Fee or Waive Fee", field: :fee_kind) unless FEE_KINDS.include?(kind)
        return nil if kind == "policy" || !policy_fee.positive?
        raise ApplicationService::Error.new("Enter the reason for the lower fee (internal, never shown to the customer)", field_code: "required", field: :internal_reason) if override[:reason].to_s.strip.empty?

        if kind == "reduce"
          amount = BigDecimal(override[:amount].to_s, exception: false)
          raise ApplicationService::Error.new("Enter a fee below the policy fee of #{Cancellations.money(policy_fee)}", field: :amount) unless amount && amount >= 0 && amount < policy_fee

          return { kind:, amount: amount.round(2), reason: override[:reason].to_s.strip }
        end
        { kind:, amount: 0.to_d, reason: override[:reason].to_s.strip }
      end

      def final_fee(policy_fee, override) = override ? override[:amount] : policy_fee

      # What happens to the money, for the dialog (prototype cxCanVals billTxt).
      def billing_text(booking, confirmed, quote)
        return "No fee: nothing to bill." unless confirmed

        fee = quote[:fee]
        m = ->(x) { Cancellations.money(x) }
        if quote[:paid].nil?
          return "Billed after the trip: the cancelled trips come off the next invoice." unless fee.positive?

          return "Billed after the trip: the fee goes on #{bill_to(booking)}’s next invoice; the cancelled trips come off."
        end
        case quote[:billing].billing
        when "refund_full" then "Prepaid #{m.(quote[:paid])}: full refund."
        when "refund" then "Prepaid #{m.(quote[:paid])}: fee invoice #{m.(fee)}, refund the balance #{m.(quote[:billing].refund)}."
        else "Prepaid #{m.(quote[:paid])}: fee invoice #{m.(fee)}, #{m.(quote[:billing].due)} still due."
        end
      end

      # Convoy OS confirms a customer's request: the trips it asked about that can still go, with the fees measured when it
      # was asked; Policy Fee, Reduce Fee or Waive Fee.
      def confirm(request:, user:, override: nil, at: Time.current)
        new(booking: request.booking, choice: nil, actor: user, source: request.source, mode: "done", override:, at:, request:).call
      end

      # Convoy OS keeps the trips: the request is declined (the customer is told).
      def decline(request:, user:, note: nil)
        Booking.transaction do
          booking = Booking.lock.find(request.booking_id)
          request = booking.cancellations.find(request.id)
          raise ApplicationService::Error, "This request is #{request.status} already. Reload the booking" unless request.open?

          request.update!(status: "declined", resolved_at: Time.current, resolved_by: user, resolution_note: note.to_s.squish.presence)
          ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Bookings.call(booking:, kind: "cancel_declined", request:) }
          request
        end
      end
    end

    # choice: from .choice (nil when confirming a request). actor: User (Convoy OS), ClientUser (Client Portal, a school
    # account in the Convoy App), AppAccount (Convoy App) or nil (booking link). source: os | portal | app | link.
    # mode: done | request. requested_by_name / how: who asked and how (Convoy OS cancelling for the client; on the link
    # the booker's name). override: Reduce / Waive.
    def initialize(booking:, choice:, actor:, source:, mode:, reason: nil, note: nil, how: nil, requested_by_name: nil, override: nil,
                   at: Time.current, request: nil)
      @booking = booking
      @choice = choice
      @actor = actor
      @source = source.to_s
      @mode = mode.to_s
      @reason = reason.to_s.squish.presence
      @note = note.to_s.squish.presence
      @how = how.to_s.presence
      @asked_by = requested_by_name.to_s.squish.presence
      @override = override&.to_h&.symbolize_keys
      @at = at
      @request = request
    end

    def call
      Booking.transaction do
        @booking = Booking.lock.find(@booking.id) # one change at a time per booking: two confirms cannot both cancel and refund
        @booking = Booking.includes(:client, :client_site, :payments, { cancellation_policy: :tiers, cancellations: :items },
                                    trips: [ :day, :points, :scheduler_trips ], days: :trips).find(@booking.id)
        @gst = Cancellations::Gst.current
        items = @request ? request_items : choice_items
        raise Error.new("Nothing here can be cancelled now", code: "not_cancellable") if items.empty?

        free, confirmed = items.partition { !it.confirmed }
        done = []
        done << cancel_free(free) if free.any?
        request = nil
        if confirmed.any?
          @mode == "request" ? request = record_request(confirmed) : done << cancel_confirmed(confirmed)
        end
        @booking.trips.reset
        @booking.update!(estimate_amount: @booking.estimate_total, updated_at: Time.current) unless @booking.paid_by_self?
        Invoicing.auto!(booking: @booking, user: @actor) if done.any? # pay before the trip: the rest may be decided now (V3 F2)
        Result.new(done:, request:).tap { Emails.cancellation(it.all, customer: !os? && @request.nil?) }
      end
    end

    private

    def scope = @request&.scope || @choice.scope
    def scope_day = @request ? @request.booking_day : @choice.day
    def scope_trip = @request ? @request.booking_trip : @choice.trip
    def os? = @source == "os"
    def link? = @source == "link"
    def why = [ @reason, @note ].compact.join(": ").presence
    def by_name = link? ? @asked_by : name_of_actor
    def name_of_actor = @actor.is_a?(AppAccount) ? @actor.display_name : (@actor.respond_to?(:shown_name) ? @actor.shown_name : @actor.name)

    def choice_items
      raise ArgumentError, "Only Convoy OS cancels confirmed trips at once" if @mode == "done" && !@actor.is_a?(User)
      raise Error.new("Enter who asked to cancel", field_code: "required", field: :requested_by_name) if os? && @asked_by.nil?
      raise Error.new("Pick how they asked: Phone, Email, WhatsApp or In person", field_code: "required", field: :how) if os? && !BookingCancellation.hows.key?(@how)

      trips = @booking.trips.select { |t| @choice.trips.any? { it.id == t.id } }
      runs = self.class.runs(@booking, @at)
      trips.select! { self.class.cancellable?(@booking, it, @at, runs) }
      self.class.items(@booking, trips, at: @at, gst: @gst)
    end

    # The request's trips still approved, with the price and fee kept when it was asked.
    def request_items
      @request = @booking.cancellations.find { it.id == @request.id } or raise ActiveRecord::RecordNotFound
      raise Error, "This request is #{@request.status} already. Reload the booking" unless @request.open?

      trips = @booking.trips.index_by(&:id)
      @request.items.filter_map do |i|
        t = trips[i.booking_trip_id]
        next unless t&.approved?

        Item.new(trip: t, price: i.price, fee: i.policy_fee, text: i.tier_text, confirmed: true)
      end
    end

    # A cancellation log row with its items. extra: the fields of its kind.
    def log!(items, finals: nil, **extra)
      row = @booking.cancellations.new(company_id: @booking.company_id, scope:, booking_day: (scope_day if scope == "day"),
                                       booking_trip: (scope_trip if scope == "trip"), source: @source, gst_on: @gst.on?,
                                       value: items.sum(0.to_d, &:price), policy_fee: items.select(&:confirmed).sum(0.to_d, &:fee), **extra)
      items.each_with_index do |it, i|
        t = it.trip
        row.items.build(company_id: @booking.company_id, booking_trip: t, trip_date: t.date, start_time: t.start_time, label: t.kind_name,
                        pickup: t.out_points.first&.name, dropoff: (t.out_points.last&.name unless t.disposal?), price: it.price,
                        policy_fee: it.fee, tier_text: it.text, confirmed: it.confirmed, final_fee: finals&.at(i))
      end
      row
    end

    def asked(row)
      if @request
        row.assign_attributes(requested_at: @request.requested_at, requested_by_name: @request.requested_by_name, reason: @request.reason, note: @request.note,
                              how: @request.how, requested_by_id: @request.requested_by_id, requested_by_client_user_id: @request.requested_by_client_user_id,
                              requested_by_app_account_id: @request.requested_by_app_account_id)
      else
        row.stamp_actor(:requested, os? ? nil : @actor, name: os? || link? ? @asked_by : nil)
        row.assign_attributes(requested_at: @at, reason: @reason, note: @note, how: (@how if os?))
      end
      row
    end

    # Not confirmed yet: cancelled at once, no fee; a prepaid booking gets what they paid back; an approval left with
    # nothing to approve is closed; the company is told when the customer did it.
    def cancel_free(items)
      trips = items.map(&:trip)
      trips.each do |t|
        t.cancel
        t.update!(cancelled_at: @at)
      end
      paid = self.class.paid_for(@booking, trips)
      b = Cancellations.billing(0, paid)
      row = asked(log!(items, finals: items.map { 0.to_d }, kind: "cancellation", status: "done", fee: 0, paid_amount: paid, billing: b.billing,
                                                            refund_amount: b.refund, bill_to_name: self.class.bill_to(@booking), cancelled_at: @at))
      row.stamp_actor(:cancelled, @actor, name: (@asked_by if link?))
      row.save!
      app_refunded(row, Prepaid.refund!(booking: @booking, trips:, note: "Cancelled before it was confirmed"))
      close_approval
      unless os?
        what = trips.size == @booking.trips.size ? "the booking" : trips.map { "the #{it.kind_name} on #{it.date.strftime('%a %-d/%-m')}" }.join(", ")
        Notify.call(booking: @booking, trip: (trips.first if trips.one?), kind: "client_cancelled", actor_name: by_name, at: @at,
                    message: "#{by_name} cancelled #{what} #{BookingCancellation.where_text(@source)} (not confirmed yet)#{": #{why}" if why}")
      end
      row
    end

    # Paid in the Convoy App: the refund is made at once (simulated), so the cancellation is marked refunded with it (V3 F2).
    def app_refunded(row, refund)
      row.update!(refunded_at: refund.paid_at, refund_reference: refund.reference) if refund && row.refund_amount.positive?
    end

    def close_approval
      approval = @booking.approval
      return unless approval&.waiting? && @booking.trips.reload.none?(&:awaiting_client?)

      approval.update!(status: "none", decided_at: @at)
    end

    # Confirmed, from the Client Portal / Convoy App: a request with the policy fee as of now; the trips stay booked.
    def record_request(items)
      row = asked(log!(items, kind: "request", status: "open"))
      row.save!
      what = case scope
      when "trip" then "the trip on #{scope_trip.date.strftime('%a %-d/%-m')}"
      when "day" then scope_day.date.strftime("%a %-d/%-m")
      else "the booking"
      end
      Notify.call(booking: @booking, trip: (scope_trip if scope == "trip"), kind: "cancel_request", actor_name: row.requested_by_name, at: @at,
                  message: "#{row.requested_by_name} asks to cancel #{what}#{": #{row.reason}" if row.reason}")
      row
    end

    # Convoy OS cancels confirmed trips (for the client, or confirming a request): the final fee split over the trips,
    # their Scheduler runs cancelled, the money worked out, a prepaid booking refunded the balance.
    def cancel_confirmed(items)
      policy_fee = items.sum(0.to_d, &:fee)
      override = self.class.check_override(policy_fee, @override)
      fee = self.class.final_fee(policy_fee, override)
      finals = Cancellations.split(fee, items.map { { fee: it.fee, price: it.price } })
      trips = items.map(&:trip)
      paid = self.class.paid_for(@booking, trips)
      b = Cancellations.billing(fee, paid)
      row = asked(log!(items, finals:, kind: "cancellation", status: "done", fee:, paid_amount: paid, billing: b.billing, refund_amount: b.refund,
                                      due_amount: b.due, bill_to_name: self.class.bill_to(@booking), cancelled_at: @at, request: @request,
                                      override_kind: override&.dig(:kind), override_reason: override&.dig(:reason),
                                      override_by: (@actor if override), override_at: (@at if override)))
      row.stamp_actor(:cancelled, @actor)
      row.save!
      trips.each do |t|
        t.scheduler_trips.select(&:kept?).each { cancel_runs(it) }
        t.cancel
        t.update!(cancelled_at: @at)
      end
      @request&.update!(status: "accepted", resolved_at: @at, resolved_by: @actor)
      CancellationDocuments.call(cancellation: row, user: @actor) # credit note + fee invoice, or Invoice Log items (V3 F3)
      app_refunded(row, Prepaid.refund!(booking: @booking, trips:, fee:, now: @at,
                                        note: "Cancellation confirmed#{" (cancellation fee #{Cancellations.money(fee)})" if fee.positive?}"))
      ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Bookings.call(booking: @booking, kind: "cancelled", request: row) }
      row
    end

    # Runs not started yet are cancelled as cancelled by the client when they asked (Client Invoices bills the fee from
    # the cancellation items, not from these runs); a trip with no runs yet is removed.
    def cancel_runs(trip)
      runs = TripOccurrence.where(trip:).visible.to_a
      if runs.empty?
        trip.discard!
        Occurrences::Sync.call(trips: [ trip ], from: Date.current)
      else
        at = [ @request&.requested_at || @at, @at ].min
        runs.select { |r| r.scheduled? && r.starts_at > @at }.each { |r| Occurrences::Edit.new(r, @actor).cancel!(by_client: true, at:, source: @source) }
      end
    end
  end
end
