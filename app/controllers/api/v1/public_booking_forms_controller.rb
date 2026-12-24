# Plan & Dispatch > Client Requests > Public Booking Form (V7-E1): the company's settings of its public page.
module Api
  module V1
    class PublicBookingFormsController < BaseController
      # GET /public_booking_form — the defaults until the first save.
      def show
        authorize PublicBookingForm
        render_settings(PublicBookingForm.current)
      end

      # PATCH /public_booking_form { enabled, slug, rate_card_id, show_estimate, vehicle_type_ids: [] } — only what is sent.
      def update
        authorize PublicBookingForm
        render_settings(PublicBookingForms::Save.call(params: form_params, user: current_user))
      end

      private

      def form_params = params.permit(:enabled, :slug, :rate_card_id, :show_estimate, vehicle_type_ids: [])

      def render_settings(form)
        settings = PublicBookingForms::Settings.new(form)
        render json: { data: PublicBookingFormBlueprint.render_as_hash(settings, can_edit: policy(PublicBookingForm).update?) }
      end
    end
  end
end
