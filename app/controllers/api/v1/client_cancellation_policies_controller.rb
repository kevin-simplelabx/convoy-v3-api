# Managed Clients > a client > Cancellation Policy (V3 F1): Company Policy (the company's) or Own Policy (its own tiers,
# softer terms for a contract client for example). Existing bookings keep the policy they were made under.
module Api
  module V1
    class ClientCancellationPoliciesController < BaseController
      before_action :set_client

      # GET /clients/:client_id/cancellation_policy → { own, source, text, tiers, company_text, gst_on, gst_note }
      def show
        authorize @client, :show?
        render_policy
      end

      # PATCH /clients/:client_id/cancellation_policy { own: true, tiers: [...] } | { own: false } (follow the company's)
      def update
        authorize @client, :update?
        Cancellations::Save.call(client: @client, own: params.require(:own), tiers: params[:tiers])
        render_policy
      end

      private

      def set_client = @client = policy_scope(Client).kept.find(params[:client_id])

      def render_policy
        @client.reload
        gst = Cancellations::Gst.current
        resolved = Cancellations::Policy.for_client(@client)
        render json: { data: Cancellations::Policy.as_json(resolved, gst: gst.on?, own: resolved.source == "client")
                                                  .merge(company_text: Cancellations::Policy.company.text(gst: gst.on?), gst_on: gst.on?, gst_note: CancellationPolicy.gst_note(gst)) }
      end
    end
  end
end
