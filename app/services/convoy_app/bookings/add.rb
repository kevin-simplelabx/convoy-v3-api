# Convoy App › Bookings › Add a Booking (V8-B3; prototype addBkV, logic/bk-link.js): a person adds someone's booking by its
# Booking ID (typed, or a pasted …/booking/ID link). The booking then shows in their Personal account of its company
# (app_booking_links, Bookings.visible), where they read, track, cancel and accept changes as with their own bookings.
#   preview — what was found (company, route, first date, days, trips, status) and whether the last 4 digits are needed.
#   call    — adds it: the ID alone when the account's mobile is the one used to book (last 8 digits), else the last 4
#             digits of that mobile with the booking link's lock (BookingLinks::Guard: 5 wrong → 1 hour, shared with the
#             link). Returns [account, booking].
# Refused: a view-only ID, an unknown ID, a booking already in the person's lists, a booking that is over (after its last
# trip's day). Adding does not close the web link.
module ConvoyApp
  module Bookings
    class Add < ApplicationService
      STATUS = { "received" => "pending", "part" => "pending", "confirmed" => "confirmed", "changed" => "changed", "declined" => "rejected",
                 "cxreq" => "cxreq", "cancelled" => "cancelled", "done" => "completed" }.freeze

      def initialize(app_account:, code:, last4: nil, misses_key: nil, now: Time.current)
        @person = app_account
        @input = code
        @last4 = last4
        @misses_key = misses_key
        @now = now
      end

      def preview
        found do |b|
          same = same_phone?(b)
          first = b.trips.min_by { [ it.date, it.start_time.to_i, it.id ] }
          state = ::BookingLinks::Page.new(b, view_only: true, now: @now).state
          status = STATUS[state]
          { code: b.code, company: { name: b.company.decorate.display_name, logo: b.company.decorate.logo_info },
            route: route(first), first_date: first&.date, days_count: b.days.size, trips_count: b.trips.size,
            status:, status_label: LABELS[status], last4_needed: !same,
            locked: !same && ::BookingLinks::Guard.locked?(b, @now), locked_until: (b.link_locked_until if !same && ::BookingLinks::Guard.locked?(b, @now)) }
        end
      end

      def call
        found do |b|
          unless same_phone?(b)
            raise Error.new("This booking has no mobile number to check. Ask #{b.company.decorate.display_name} to send you the booking", code: "contact_company", field: :code) if ::BookingLinks::Guard.last4(b).nil?

            ::BookingLinks::Guard.check!(b, @last4, now: @now, locked_what: "Adding this booking is")
          end
          begin
            AppBookingLink.transaction(requires_new: true) { AppBookingLink.create!(app_account: @person, booking: b) }
          rescue ActiveRecord::RecordNotUnique
            already!
          end
          [ Bookings.personal(@person).find { it.company.id == b.company_id }, b ]
        end
      end

      private

      # The booking of the ID, inside its company (tenant + time zone), checked for everything but the mobile.
      def found
        code = BookingCodes.normalize(@input)
        raise Error.new("The Booking ID has 8 letters and numbers", code: "invalid_code", field: :code) unless BookingCodes::FORMAT.match?(code)

        booking = ActsAsTenant.without_tenant { ::Booking.unscoped.find_by(code:) }
        unless booking && booking.company.active?
          view = ActsAsTenant.without_tenant { ::Booking.unscoped.exists?(view_code: code) }
          raise Error.new("This ID is view only. Ask for the Booking ID", code: "view_only", field: :code) if view

          ::BookingLinks::Misses.add(@misses_key) if @misses_key
          raise Error.new("No booking with this ID. Check the Booking ID in the booking email", code: "not_found", field: :code)
        end

        Parents.within(booking.company) do
          b = ::Booking.includes(*::BookingLinks::Page::INCLUDES).find(booking.id)
          already! if mine?(b)
          if ::BookingLinks::Page.over?(b, Date.current)
            last = ::BookingLinks::Page.last_day(b)
            raise Error.new("This booking is over#{" (last trip #{Company.date_text(last, b.company)})" if last}", code: "over", field: :code)
          end
          yield b
        end
      end

      # Already added, or one of the person's own bookings in any of their accounts.
      def mine?(b)
        return true if AppBookingLink.exists?(app_account_id: @person.id, booking_id: b.id)

        Bookings.find!(@person, b.id)
        true
      rescue ActiveRecord::RecordNotFound
        false
      end

      def already! = raise(Error.new("This booking is already in your list", code: "already_added", field: :code))

      def same_phone?(b) = ::BookingLinks::Guard.same_phone?(b, @person.identities.select(&:mobile?).map(&:value))

      # "Bishan MRT Station to Gardens by the Bay", or "By the hour from Suntec City" (prototype addBkRow title).
      def route(trip)
        return nil unless trip

        names = trip.out_points.map { it.name.to_s.split(",").first.to_s.strip }.compact_blank
        return "By the hour from #{names.first}" if trip.disposal? || names.size < 2

        "#{names.first} to #{names.last}"
      end
    end
  end
end
