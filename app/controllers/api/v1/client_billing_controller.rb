# Finance > Client Invoices > Billing Details of a client: Billing Name (legal name on invoices, blank = the client's
# name), UEN, billing address, the people who get invoices, terms (days) and default PO; the client's cancellation policy
# is shown (Change: Managed Clients > Cancellation Policy, V3 F1); When They Pay beside the terms (V3 F2: month | booking |
# before, empty = the default for the client's kind; only new bookings take a change). Sites billed as their own entity are edited on the site.
module Api
  module V1
    class ClientBillingController < BaseController
      def show
        authorize :finance, :show?
        render_billing
      end

      # PATCH /finance/billing/:client_id { billing: { billing_name, uen, billing_address, payment_terms_days, payment_timing, default_po,
      #                                                 billing_contacts: [{ name, email, send_as, attention }] } }
      def update
        authorize :finance, :update?
        attrs = params.expect(billing: [ :billing_name, :uen, :billing_address, :payment_terms_days, :payment_timing, :default_po,
                                         { billing_contacts: [ %i[name email send_as attention] ] } ])
        Client.transaction do
          client.update!(attrs.except(:billing_contacts, :payment_timing))
          client.update!(payment_timing: attrs[:payment_timing].presence) if attrs.key?(:payment_timing)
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
                               payment_terms_days: c.payment_terms_days, terms_days: c.terms_days, default_po: c.default_po,
                               cancellation_policy: cancellation_policy(c), payment: BookingPayments.client_card(c),
                               payment_timings: BookingPayments::TIMINGS.map { |k, v| { value: k, label: v } },
                               billing_contacts: ClientBillingContactBlueprint.render_as_hash(c.billing_contacts) } }
      end
    end
  end
end
