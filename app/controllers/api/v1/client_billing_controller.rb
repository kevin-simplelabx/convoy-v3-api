# Finance > Client Invoices > Billing Details of a client: Billing Name (legal name on invoices, blank = the client's
# name), UEN, billing address, the people who get invoices and the terms (days) (no PO: it lives on bookings and invoices); the client's cancellation policy
# is shown (Change: Managed Clients > Cancellation Policy, V3 F1); When They Pay beside the terms (V3 F2: month | booking |
# before, always one of them; only new bookings take a change) and the Usual Pay Day of a monthly client (V8-B6, reference only). Sites billed as their own entity are edited on the site.
module Api
  module V1
    class ClientBillingController < BaseController
      def show
        authorize :finance, :show?
        render_billing
      end

      # PATCH /finance/billing/:client_id { billing: { billing_name, uen, billing_address, payment_terms_days, payment_timing, pay_day,
      #                                                 billing_contacts: [{ name, email, send_as, attention }] } }
      def update
        authorize :finance, :update?
        attrs = params.expect(billing: [ :billing_name, :uen, :billing_address, :payment_terms_days, :payment_timing, :pay_day,
                                         { billing_contacts: [ %i[name email send_as attention] ] } ])
        Client.transaction do
          client.update!(attrs.except(:billing_contacts))
          ClientBillingContact.replace!(client, attrs[:billing_contacts]) if attrs.key?(:billing_contacts)
        end
        render_billing
      end

      private

      def client = @client ||= policy_scope(Client).kept.find(params[:client_id])

      def cancellation_policy(c)
        resolved = Cancellations::Policy.for_client(c)
        { own: resolved.source == "client", text: resolved.text(gst: Cancellations::Gst.current.on?) }
      end

      def render_billing
        c = client.reload
        render json: { data: { client_id: c.id, name: c.name, kind: c.kind, billing_name: c.billing_name, bill_name: c.bill_name, uen: c.uen, billing_address: c.billing_address,
                               payment_terms_days: c.payment_terms_days, terms_days: c.terms_days,
                               cancellation_policy: cancellation_policy(c), payment: BookingPayments.client_card(c),
                               payment_timings: BookingPayments::TIMINGS.map { |k, v| { value: k, label: v } },
                               billing_contacts: ClientBillingContactBlueprint.render_as_hash(c.billing_contacts) } }
      end
    end
  end
end
