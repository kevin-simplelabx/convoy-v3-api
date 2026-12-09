# Bookings > Cancellation Policy (V3 F1): the company's policy (none saved = free 48 hours or more before, 50% less than
# 48 hours before, full on the day). Every new booking takes a copy of its client's policy, so a change only affects new bookings.
module Api
  module V1
    class CancellationPoliciesController < BaseController
      # GET /cancellation_policy → { own, source, text, tiers: [{ when, hours, fee, value, text }], gst_on, gst_note }
      def show
        authorize CancellationPolicy
        render_policy
      end

      # PATCH /cancellation_policy { tiers: [{ when: hours | day, hours, fee: pct | amount, value }] }
      def update
        authorize CancellationPolicy
        Cancellations::Save.call(tiers: params.require(:tiers))
        render_policy
      end

      private

      def render_policy
        gst = Cancellations::Gst.current
        render json: { data: Cancellations::Policy.as_json(Cancellations::Policy.company, gst: gst.on?).merge(gst_on: gst.on?, gst_note: CancellationPolicy.gst_note(gst)) }
      end
    end
  end
end
