# The public booking link (V8-B2; no sign-in): convoy.sg/booking/<Booking ID> for the booker (see, cancel, accept changes)
# and convoy.sg/view/<view-only ID> for passengers (status, trips, buses). The ID is found across all companies, then
# everything runs in the booking's company. The link works until the end of the last trip's day (company time), then
# 410 over. Cancel / accept ask for the last 4 digits of the booker's mobile (BookingLinks::Guard); a view-only ID never
# changes anything (403 view_only). Not indexed by search engines and never sent on as a referrer. Throttled per IP on
# production (config/initializers/rack_attack.rb); unknown IDs are also limited per IP (BookingLinks::Misses).
module Api
  module V1
    module Public
      class BookingLinksController < ApplicationController
        include ErrorHandling

        before_action :privacy_headers
        before_action :refuse_guessing

        # GET /public/bookings/:code → the booker's page (BookingLinks::Page)
        def show
          in_booking(:code) { |b| render json: { data: page(b) } }
        end

        # GET /public/view/:view_code → the view-only page
        def view
          in_booking(:view_code) { |b| render json: { data: page(b, view_only: true) } }
        end

        # POST /public/bookings/:code/cancel { scope: booking | day-<id> | trip-<id>, why, last4 } → the page
        # (meta: cancelled_trip_ids, request_id). Not confirmed: cancelled at once, no fee; confirmed: a request with the
        # fee worked out now, which the company confirms.
        def cancel
          in_booking(:code) do |b|
            BookingLinks::Guard.check!(b, params[:last4])
            choice = Bookings::Cancel.choice(b, params.require(:scope), link: true)
            result = Bookings::Cancel.call(booking: b, choice:, actor: nil, source: "link", mode: "request", reason: params[:why],
                                           requested_by_name: b.coordinator_name)
            render json: { data: page(b, reload: true), meta: { cancelled_trip_ids: result.done.flat_map { it.items.map(&:booking_trip_id) }, request_id: result.request&.id } }
          end
        end

        # POST /public/bookings/:code/accept { last4 } → the page. Accepts every trip the company changed ("Booking Link").
        def accept
          in_booking(:code) do |b|
            BookingLinks::Guard.check!(b, params[:last4])
            trips = b.trips.select(&:awaiting_ack?)
            raise ApplicationService::Error.new("There are no changes to accept. Reload the page", code: "no_changes") if trips.empty?

            Booking.transaction do
              trips.each { Bookings::TripAction.call(trip: it, action: "acknowledge", actor: nil, how: "Booking Link", by_name: b.coordinator_name) }
            end
            render json: { data: page(b, reload: true) }
          end
        end

        # POST /public/view/:view_code/cancel | accept → 403 view_only (404 for an unknown ID).
        def view_only
          in_booking(:view_code) { refuse_view_only }
        end

        private

        # The booking of the ID in the path (any company), run in its company; a view-only ID on cancel / accept is 403.
        def in_booking(column)
          id = BookingCodes.normalize(params[column == :code ? :code : :view_code])
          booking = BookingCodes::FORMAT.match?(id) ? ActsAsTenant.without_tenant { find_any(column, id) } : nil
          return refuse_view_only if booking.nil? && column == :code && !request.get? && view_code?(id)
          return not_found if booking.nil?

          ActsAsTenant.with_tenant(booking.company) do
            Time.use_zone(booking.company.timezone) do
              booking = Booking.includes(*BookingLinks::Page::INCLUDES).find(booking.id)
              return over(booking, column == :view_code) if BookingLinks::Page.over?(booking)

              yield booking
            end
          end
        end

        def find_any(column, id) = Booking.unscoped.find_by(column => id)
        def view_code?(id) = BookingCodes::FORMAT.match?(id) && ActsAsTenant.without_tenant { Booking.unscoped.exists?(view_code: id) }

        # reload: after a change (cancel / accept), loaded again with everything the page reads.
        def page(booking, view_only: false, reload: false)
          booking = Booking.includes(*BookingLinks::Page::INCLUDES).find(booking.id) if reload
          BookingLinks::Page.new(booking, view_only:).to_h
        end

        def not_found
          BookingLinks::Misses.add(request.remote_ip)
          render_error(:not_found, "No booking with this ID. Check the link in your email", code: "not_found")
        end

        def refuse_view_only
          render_error(:forbidden, "This link is view only. Use the Edit link from the booking email to change or cancel the booking", code: "view_only")
        end

        # After the last trip's day: the page says the booking is over (the booker's also says whom to contact).
        def over(booking, view_only)
          last = BookingLinks::Page.last_day(booking)
          company = booking.company.decorate.display_name
          phone = PhoneNormalizer.display(booking.company.ops_phone).presence
          details = { last_day: last }
          details[:company] = { name: company, phone:, email: booking.company.ops_email.presence } unless view_only
          render_error(:gone, "This booking is over. Last trip: #{last && Company.date_text(last, booking.company)}." \
                              "#{" Questions? Contact #{company}#{" on #{phone}" if phone}." unless view_only}", code: "over", details:)
        end

        def refuse_guessing
          return unless BookingLinks::Misses.blocked?(request.remote_ip)

          wait = BookingLinks::Misses.retry_after
          response.set_header("Retry-After", wait.to_s)
          render_error(:too_many_requests, "Too many unknown booking IDs. Try again in #{(wait / 60.0).ceil} minutes", code: "too_many_requests",
                                           details: { retry_after: wait })
        end

        def privacy_headers
          response.set_header("X-Robots-Tag", "noindex, nofollow")
          response.set_header("Referrer-Policy", "no-referrer")
          response.set_header("Cache-Control", "no-store")
        end
      end
    end
  end
end
