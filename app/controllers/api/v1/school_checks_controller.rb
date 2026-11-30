# Convoy Admin › Schools to Check: school names parents typed in the Convoy App that are not on Convoy's list, one row per
# tidied name (most parents first), tabs To Check / Done (meta.counts; to_check = the menu count), decision per row.
module Api
  module V1
    class SchoolChecksController < BaseController
      skip_before_action :assign_tenant

      # GET /school_checks?tab=to_check|done
      def index
        authorize :platform, :index?
        tab = params[:tab].presence_in(%w[to_check done]) || "to_check"
        scope = SchoolCheck.where(asks_count: 1..).includes(:directory_school, :decided_by, asks: :app_account).admin_order
        pagy, rows = pagy(tab == "done" ? scope.done : scope.to_check)
        render json: {
          data: SchoolCheckBlueprint.render_as_hash(rows, looks_like: tab == "to_check" ? SchoolChecks::LooksLike.new : nil),
          meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages, tab:,
                  counts: { to_check: SchoolCheck.where(asks_count: 1..).to_check.count, done: SchoolCheck.where(asks_count: 1..).done.count },
                  statuses: SchoolCheck::STATUS_LABELS }
        }
      end

      # PATCH /school_checks/:id { school_check: { status: to_check|added|same|not_school, directory_school_id (same), note } }
      def update
        authorize :platform, :update?
        check = SchoolChecks::Decide.call(check: SchoolCheck.find(params[:id]), params: decide_params, actor: current_user)
        check = SchoolCheck.includes(:directory_school, :decided_by, asks: :app_account).find(check.id)
        render json: { data: SchoolCheckBlueprint.render_as_hash(check, looks_like: (SchoolChecks::LooksLike.new if check.to_check?)) }
      end

      private

      def decide_params = params.expect(school_check: %i[status directory_school_id note])
    end
  end
end
