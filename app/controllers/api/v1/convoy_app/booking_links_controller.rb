# Convoy App › Bookings › Add a Booking (V8-B3): add someone's booking by its Booking ID (ConvoyApp::Bookings::Add). It then
# shows in the person's Personal account of its company (linked: true). Unknown IDs count per account like the public link
# (BookingLinks::Misses: 20 an hour, then 429), so IDs can't be guessed from the app either.
module Api
  module V1
    module ConvoyApp
      class BookingLinksController < BookingBaseController
        before_action :refuse_guessing

        # GET /app/bookings/link/preview?code= → { code, company, route, first_date, days_count, trips_count, status,
        #   status_label, last4_needed, locked, locked_until }
        def preview
          render json: { data: add.preview }
        end

        # POST /app/bookings/link { code, last4 } → booking detail (201), in its Personal account (detail.account)
        def create
          acc, booking = add.call
          render json: { data: within(acc) { detail(acc, booking) } }, status: :created
        end

        private

        def add = ::ConvoyApp::Bookings::Add.new(app_account: current_account, code: params.require(:code), last4: params[:last4], misses_key:)

        def misses_key = "app-#{current_account.id}"

        def refuse_guessing
          return unless BookingLinks::Misses.blocked?(misses_key)

          wait = BookingLinks::Misses.retry_after
          response.set_header("Retry-After", wait.to_s)
          render_error(:too_many_requests, "Too many unknown Booking IDs. Try again in #{(wait / 60.0).ceil} minutes", code: "too_many_requests",
                                           details: { retry_after: wait })
        end
      end
    end
  end
end
