# Dashboard (Company Dashboard, permission dash; V7-C2 by role): the cards the user's role may see, their layout (the
# user's own, else what their role starts with in this company, else the standard one), the figures of each card for a
# period, and View As / Customise of a role for people who may manage users. A card the viewer may not see comes back
# locked, with no figures.
module Api
  module V1
    class DashboardController < BaseController
      before_action { authorize :dashboard, :show? }
      before_action(only: %i[roles role]) { authorize :dashboard, :roles? }
      before_action(only: %i[save_role reset_role]) { authorize :dashboard, :manage_roles? }

      # GET /dashboard?period=today|d7|d30|month|last_month&widgets[]=otp&as_role=opsmgr — the figures of the cards.
      def show
        render json: { data: Dashboard::Widgets.new(user: current_user, period: params[:period], view:).call(params[:widgets]) }
      end

      # GET /dashboard/widgets?as_role= — sections and cards (default sizes) of the view, for Customise.
      def widgets
        render json: { data: { role: role_json, sections: Dashboard::Catalogue::SECTIONS, widgets: Dashboard::Catalogue.for(view),
                               cols: Dashboard::Catalogue::COLS, max_pages: Dashboard::Catalogue::MAX_PAGES } }
      end

      # GET /dashboard/layout — the user's layout: their own when saved, else their role's.
      def layout
        render_layout
      end

      # PUT /dashboard/layout { pages: [{ name, items: [{ widget, x, y, cols, rows }] }], period? } — the user's own cards.
      def save_layout
        no_convoy_admin!
        pages = DashboardPages.clean(params.require(:pages)) { view.shows?(it) }
        attrs = { pages: }
        attrs[:period] = params[:period] if params.key?(:period)
        record.update!(attrs)
        render_layout
      end

      # PATCH /dashboard/layout { period, page } — the period picked and the page open; the cards keep following the role.
      def update_layout
        no_convoy_admin!
        record.update!(params.permit(:period, :page).to_h)
        render_layout
      end

      # DELETE /dashboard/layout — Reset: back to the role's cards and period.
      def reset_layout
        no_convoy_admin!
        DashboardLayout.where(user: current_user).delete_all
        render_layout
      end

      # GET /dashboard/roles — the roles that can be viewed and customised, and whether the company changed each one.
      def roles
        saved = DashboardRoleLayout.includes(:updated_by).index_by(&:role)
        render json: { data: Dashboard::Roles::VIEWABLE.map { |id| role_row(id, saved[id]) } }
      end

      # GET /dashboard/roles/:role — what the role starts with (View As); cards the viewer may not see are locked.
      def role
        render_role
      end

      # PUT /dashboard/roles/:role { period, pages } — Customise in View As: what everyone in the role starts with.
      def save_role
        pages = DashboardPages.clean(params.require(:pages)) { view.shows?(it) }
        rec = DashboardRoleLayout.find_or_initialize_by(role: view.role)
        rec.update!(period: params.require(:period), pages:, updated_by: current_user)
        render_role
      end

      # DELETE /dashboard/roles/:role — back to the standard start of the role.
      def reset_role
        DashboardRoleLayout.where(role: view.role).destroy_all
        render_role
      end

      private

      def view = @view ||= Dashboard::View.new(current_user, as_role: params[:role] || params[:as_role])

      def no_convoy_admin!
        raise ApplicationService::Error, "View only. Convoy Admin cannot change company data" if current_user.convoy_admin?
      end

      def record = DashboardLayout.find_or_initialize_by(user: current_user)

      def role_json = { id: view.role, name: view.role_name, as: view.as? }

      def role_row(id, rec)
        { id:, name: Dashboard::Roles.name_of(id), saved: rec.present?, updated_at: rec&.updated_at, updated_by: rec&.updated_by&.shown_name }
      end

      def render_layout
        saved = DashboardLayout.find_by(user: current_user)
        start = Dashboard::Roles.start(view)
        own = saved&.pages
        render json: { data: { role: role_json, pages: own ? Dashboard::Roles.cut(own, view) : start["pages"], period: saved&.period || start["period"],
                               page: saved&.page || 0, saved: own.present?, follows_role: own.nil?, role_saved: start["saved"],
                               updated_at: saved&.updated_at } }
      end

      def render_role
        start = Dashboard::Roles.start(view)
        render json: { data: { role: role_json, period: start["period"], pages: start["pages"], saved: start["saved"],
                               updated_at: start["updated_at"], updated_by: start["updated_by"] } }
      end
    end
  end
end
