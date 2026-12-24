# Bus Change Notices page (V4-E1, Plan & Dispatch > Bus Change Notices): every notice about a bus change on a fixed trip, from
# the Scheduler (and Plan, V4-F3). Pending ones can be sent (one, many), delayed to another hour or dropped (Don't Send). A Convoy Admin reads only
# (meta.can_act false).
module Api
  module V1
    class BusChangeNoticesController < BaseController
      # GET /bus_change_notices?tab=&sent_by=&source=&window=&q=&page=
      def index
        authorize BusChangeNotice
        query = BusChangeNoticesQuery.new(params)
        render_page query.rows, BusChangeNoticeBlueprint, meta: query.meta.merge(can_act: policy(BusChangeNotice).send_many?)
      end

      # POST /bus_change_notices/send { ids: [] } — meta.skipped = ids already sent, closed, over or unknown.
      def send_many
        authorize BusChangeNotice
        result = BusChangeNotices::SendMany.call(ids: params.require(:ids), user: current_user)
        render json: { data: BusChangeNoticeBlueprint.render_as_hash(result[:sent].map(&:decorate)), meta: { sent_count: result[:sent].size, skipped: result[:skipped] } }
      end

      # POST /bus_change_notices/delay { ids: [], send_at: full hour | null (Keep Pending) }
      def delay
        authorize BusChangeNotice
        raise ActionController::ParameterMissing, :send_at unless params.key?(:send_at)

        result = BusChangeNotices::Delay.call(ids: params.require(:ids), send_at: params[:send_at], user: current_user)
        render json: { data: BusChangeNoticeBlueprint.render_as_hash(result[:delayed].map(&:decorate)),
                       meta: { delayed_count: result[:delayed].size, skipped: result[:skipped] } }
      end

      # POST /bus_change_notices/:id/drop — Don't Send (status not_sent); 422 not_pending when it was already decided.
      def drop
        notice = BusChangeNotice.find(params[:id])
        authorize notice
        render_data BusChangeNotices::Drop.call(notice:, user: current_user), BusChangeNoticeBlueprint
      end
    end
  end
end
