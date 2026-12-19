# Live Ops (Today > Right Now > Live Ops, V5-D1): the views the user can see as tabs in their order (own private ones + every
# shared one), add / edit / delete a view (anyone who can see it: Q10b), the user's tab order and last tab, the clients a view
# can watch, one view's board today (filters, KPIs, Needs Attention, tabs, rows, map) and the trip drawer.
module Api
  module V1
    class LiveViewsController < BaseController
      before_action :set_view, only: %i[show update destroy board run]

      # GET /live_views — in the user's tab order (views not in it go last, oldest first); meta.last_view_id = the tab to open.
      def index
        authorize LiveView
        pref = current_pref
        views = policy_scope(LiveView).includes(:client, :created_by).order(:created_at, :id).to_a
        order = pref&.view_ids || []
        views = views.sort_by.with_index { |v, i| [ order.index(v.id) || (order.size + i), i ] }
        last = views.find { it.id == pref&.last_view_id } || views.first
        render json: { data: LiveViewBlueprint.render_as_hash(views, user: current_user),
                       meta: { count: views.size, last_view_id: last&.id, view_ids: views.map(&:id) } }
      end

      def show
        render_data @view, LiveViewBlueprint, user: current_user
      end

      # POST /live_views { client_id, name (blank = the client's name), share me | all } — opens on it next time.
      def create
        view = authorize LiveView.new(created_by: current_user)
        view.update!(permitted_attributes(view))
        remember_last(view)
        render_data view, LiveViewBlueprint, status: :created, user: current_user
      end

      # PATCH /live_views/:id { client_id, name, share, lock_version }
      def update
        @view.update!(permitted_attributes(@view))
        render_data @view, LiveViewBlueprint, user: current_user
      end

      # DELETE /live_views/:id (?lock_version=) — only the view goes; trips are not changed.
      def destroy
        @view.lock_version = params[:lock_version].to_i if params[:lock_version].present?
        @view.destroy!
        head :no_content
      end

      # PUT /live_views/prefs { view_ids: [..] (tab order), last_view_id } — either may be left out; ids the user can't see are dropped.
      def prefs
        authorize LiveView, :prefs?
        pref = current_pref || LiveViewPref.new(user: current_user)
        visible = policy_scope(LiveView).pluck(:id)
        pref.view_ids = Array(params[:view_ids]).map(&:to_i) & visible if params.key?(:view_ids)
        pref.last_view_id = visible.include?(params[:last_view_id].to_i) ? params[:last_view_id].to_i : nil if params.key?(:last_view_id)
        pref.save!
        render json: { data: { view_ids: pref.view_ids, last_view_id: pref.last_view_id } }
      end

      # GET /live_views/clients — corporate and school clients a view can watch, with trips today.
      def clients
        authorize LiveView, :clients?
        render json: { data: LiveViews::Clients.call }
      end

      # GET /live_views/:id/board?kinds[]=&routes[]=&vehicle_ids[]=(id | none)&site_ids[]=&tab=all|attention|running|not_started|ended
      def board
        data = LiveViews::Board.call(view: @view, filters: filter_params, tab: params[:tab])
        render json: { data: { view: LiveViewBlueprint.render_as_hash(@view, user: current_user) }.merge(data), meta: { now: Time.current } }
      end

      # GET /live_views/:id/runs/:key — the trip drawer (key = the run's Scheduler key, e.g. t12|2026-12-20|0|1|1).
      def run
        render json: { data: LiveViews::RunDetail.call(view: @view, key: params[:key]), meta: { now: Time.current } }
      end

      private

      def set_view
        @view = authorize policy_scope(LiveView).includes(:client, :created_by).find(params[:id])
      end

      def current_pref = LiveViewPref.find_by(user: current_user)

      def remember_last(view)
        pref = current_pref || LiveViewPref.new(user: current_user)
        pref.update!(last_view_id: view.id, view_ids: pref.view_ids.empty? ? [] : pref.view_ids + [ view.id ])
      end

      def filter_params
        LiveViews::Board::FILTERS.index_with { |k| Array(params[k]).map(&:to_s) }
      end
    end
  end
end
