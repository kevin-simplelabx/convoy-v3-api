# Public Booking Form page (V7-E2; public, no sign-in): convoy.sg/<slug>/booking reads the form, prices the trips and
# sends a request into the company's Bookings. Never answers anything about the company's clients or bookings.
# An old short name: GET answers { redirect_to } only; estimate / requests still work, so a page left open keeps working.
# Preview (?preview=1 with the Bearer token of a user of that company): the form also while closed; requests are checked
# and never saved. Throttled per IP and per short name on production (config/initializers/rack_attack.rb).
module Api
  module V1
    module Public
      class BookingFormsController < ApplicationController
        include ErrorHandling

        before_action :set_form
        around_action :in_company, except: :show

        # GET /public/booking_forms/:slug[?preview=1] → PublicBookingForms::Page, or { redirect_to } for an old short name.
        def show
          return render json: { data: { redirect_to: @form.slug } } if @old

          in_company { render json: { data: PublicBookingForms::Page.new(@form, preview: preview?).to_h } }
        end

        # POST /public/booking_forms/:slug/estimate { days: [{ date, trips: [...] }] } → { trips: [{ day, trip, priced, amount }], total, all_priced, note }
        def estimate
          refuse_closed!
          render json: { data: PublicBookingForms::Estimate.call(form: @form, params: estimate_params) }
        end

        # POST /public/booking_forms/:slug/requests (multipart: booking = JSON text, files[] up to 5 x 5 MB; or JSON without files)
        # → 201 { reference, code, booking_url, view_url, email, sent_text }; a preview → 200 { preview: true, saved: false } after every check.
        def requests
          result = PublicBookingForms::Submit.call(form: @form, params: request_params, files: Array(params[:files]), preview: preview?)
          return render json: { data: { preview: true, saved: false, reference: nil, code: nil } } if result.preview

          booking = result.booking
          render json: { data: { reference: result.reference, code: booking.code, booking_url: booking.booking_url, view_url: booking.view_url, email: result.email,
                                 sent_text: "#{@form.company.decorate.display_name} will check your request and reply to #{result.email}." } },
                 status: :created
        end

        private

        def set_form
          @form, @old = PublicBookingForm.for_slug(params[:slug])
          render_error(:not_found, "This booking page does not exist. Check the link", code: "not_found") if @form.nil?
        end

        def in_company(&)
          ActsAsTenant.with_tenant(@form.company) { Time.use_zone(@form.company.timezone, &) }
        end

        def refuse_closed!
          return if @form.enabled || preview?

          raise ApplicationService::Error.new("Online booking is closed for now. Please contact #{@form.company.decorate.display_name} directly to book", code: "form_closed")
        end

        # A signed-in user of this company (Convoy Admin: the company picked for the sign-in) opening the preview.
        def preview?
          return @preview if defined?(@preview)

          jwt = ActiveModel::Type::Boolean.new.cast(params[:preview]) && Auth::FindToken.call(token: request.authorization.to_s[/\ABearer\s+(\S+)\z/i, 1])
          user = jwt && jwt.user
          @preview = !!user&.active_for_authentication? && (user.convoy_admin? ? jwt.company_id : user.company_id) == @form.company_id
        end

        def estimate_params
          params.permit(days: [ :date, { trips: PublicBookingForms::RequestParams::TRIP_PERMIT } ])
        end

        def request_params
          raw = params.require(:booking)
          raw = ActionController::Parameters.new(JSON.parse(raw)) if raw.is_a?(String)
          raw.permit(*PublicBookingForms::RequestParams::PERMIT)
        rescue JSON::ParserError
          raise ActionController::BadRequest, "booking is not valid JSON"
        end
      end
    end
  end
end
