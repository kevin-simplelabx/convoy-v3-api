# Convoy App › Cancel (sheet cx; V3 F1): what can still be cancelled, the cancellation fee by the booking's policy, and
# sending it (Bookings::Cancel). Scopes (HTML bkScopes): the Whole Booking (Rest of the Booking once a part has gone), each
# day, each trip — only trips not cancelled, declined or already asked about, not started or under way.
# Fee: trips the company has not confirmed are free and cancelled at once (a prepaid booking gets their share back);
# confirmed trips become a request the company confirms in Convoy OS, each with the fee of the policy tier that applies
# now (the booking's copy of the policy, else its client's) on the trip's price incl. GST. Shown before sending and kept
# on the request. Inside `within`.
module ConvoyApp
  module Bookings
    class Cancel < ApplicationService
      Scope = Data.define(:key, :label, :trips)

      def self.scopes(booking, runs, now: Time.current)
        items = booking.days.flat_map { |d| d.trips.select { cancellable?(it, booking, runs, now) } }
        return [] if items.empty?

        all = booking.trips.size
        out = [ Scope.new(key: "booking", label: items.size < all ? "Rest of the Booking" : "Whole Booking", trips: items) ]
        if items.size > 1 && booking.days.size > 1
          booking.days.each_with_index do |d, i|
            list = items.select { it.booking_day_id == d.id }
            out << Scope.new(key: "day-#{d.id}", label: "Day #{i + 1} | #{d.date.strftime('%a %-d %b')}", trips: list) if list.any?
          end
        end
        if items.size > 1
          items.each do |t|
            next unless t.day.trips.size > 1 || booking.days.size == 1

            out << Scope.new(key: "trip-#{t.id}", label: "#{t.kind_name} | #{t.date.strftime('%a %-d %b')} #{TimeText.hm(t.start_time)}", trips: [ t ])
          end
        end
        out
      end

      def self.cancellable?(trip, booking, runs, now) = ::Bookings::Cancel.cancellable?(booking, trip, now, runs)

      # { fee, fee_text, rows: [{ trip_id, label, tier, fee }], policy_text, note, confirmed } for some trips.
      def self.quote(account, booking, trips, _runs, now: Time.current)
        gst = ::Cancellations::Gst.current
        policy = ::Cancellations::Policy.for_booking(booking)
        items = ::Bookings::Cancel.items(booking, trips, at: now, policy:, gst:)
        confirmed = items.select(&:confirmed)
        fee = confirmed.sum(0.to_d, &:fee).round(2)
        tc = account.tc
        prepaid = booking.paid_by_self?
        note = if confirmed.any?
          "#{tc} confirms the cancellation and the cancellation fee#{'; the rest goes back to your card or PayNow' if prepaid}. The buses stay booked until then."
        elsif prepaid
          "Cancelled straight away; what you paid for it is refunded in full."
        else
          "Cancelled straight away. #{tc}#{' and your approver' if booking.approval && !Bookings.added?(account, booking)} are told."
        end
        { fee:, fee_text: "#{::Cancellations.money(fee)}#{' incl. GST' if gst.on?}", confirmed: confirmed.any?, note:,
          policy_text: policy.text(gst: gst.on?), policy_copied: policy.copied,
          rows: items.map { { trip_id: it.trip.id, label: "#{it.trip.kind_name} | #{it.trip.date.strftime('%a %-d %b')} #{TimeText.hm(it.trip.start_time)}",
                              tier: it.confirmed ? it.text : "Free, not confirmed yet", fee: it.fee } } }
      end

      def initialize(account:, booking:, scope:, reason:, note: nil, now: Time.current)
        @account = account
        @booking = booking
        @key = scope.to_s
        @reason = reason.to_s
        @note = note
        @now = now
      end

      # -> { cancelled: [trip ids], requested: request or nil }
      def call
        raise Error.new("Pick a reason for cancelling", field: :reason, code: "not_in_list") unless BookingCancellation::REASONS.include?(@reason)

        runs = Runs.load([ @booking ], now: @now)
        scope = self.class.scopes(@booking, runs, now: @now).find { it.key == @key } or
          raise Error.new("This can't be cancelled in the app any more. Call #{@account.tc} for changes on the day", code: "not_cancellable")
        kind, id = @key.split("-")
        choice = ::Bookings::Cancel::Choice.new(key: @key, scope: kind, day: (@booking.days.find { it.id == id.to_i } if kind == "day"),
                                                trip: (@booking.trips.find { it.id == id.to_i } if kind == "trip"), trips: scope.trips)
        result = ::Bookings::Cancel.call(booking: @booking, choice:, actor:, source: "app", mode: "request", reason: @reason, note: @note, at: @now)
        { cancelled: result.done.flat_map { it.items.map(&:booking_trip_id) }, requested: result.request }
      end

      private

      def actor = @account.personal? || @booking.paid_by_self? ? @account.app_account : @account.client_user
    end
  end
end
