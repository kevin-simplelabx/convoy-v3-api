# A booking's invoice or credit note for people without Finance (V3 F4): the View on the payment timeline, read only (the
# printable invoice). Finance opens the same document in the invoice dialog (GET /finance/invoices/:id).
module Api
  module V1
    class BookingInvoicesController < BaseController
      # GET /bookings/:booking_id/invoices/:id — only a document the booking's payment timeline shows (404 otherwise).
      def show
        booking = policy_scope(Booking).find(params[:booking_id])
        authorize booking, :show?
        shown = BookingPayments::Timeline.documents(booking).flatten.find { it.id == params[:id].to_i } or raise ActiveRecord::RecordNotFound
        render_data ClientInvoice.includes(ClientInvoicesController::INCLUDES).find(shown.id), ClientInvoiceBlueprint, view: :detail, manual: FinanceSetting.manual?
      end
    end
  end
end
