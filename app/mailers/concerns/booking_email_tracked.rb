# Mailers whose booking emails are logged (V8-R4): Bookings::Emails queues them as `.with(delivery_id:)`, and the row is
# stamped once the mail is delivered (or filtered by MailGuard).
module BookingEmailTracked
  extend ActiveSupport::Concern

  included do
    after_deliver { BookingEmailDelivery.delivered(params[:delivery_id], message) if params&.dig(:delivery_id) }
  end
end
