# Runs for drivers and admins (today, tomorrow, a date or a range; by driver, vehicle, trip, status), the drawer
# detail, and what can be done to one run.
module Api
  module V1
    class OccurrencesController < BaseController
      include WorkspaceWrites
      announces_saves :scheduler

      before_action :set_occurrence, except: %i[index list]

      # GET /occurrences?date= | from=&to= &driver_id= &operator_driver_id= &vehicle_id= &trip_id= &status= &unassigned=1
      def index
        authorize TripOccurrence
        scope = policy_scope(TripOccurrence).visible.includes(*OccurrenceWindow::INCLUDES)
        scope = filter(scope)
        render_page scope.chronological, TripOccurrenceBlueprint
      end

      # GET /occurrences/list?from=&to= &q= &kind= &operator= &status_group= &sort= — the Trips page (meta: chip counts, filter menus).
      def list
        authorize TripOccurrence, :index?
        search = RunSearch.new(policy_scope(TripOccurrence), params)
        render_page search.call, TripOccurrenceBlueprint, view: :list, meta: search.facets
      end

      def show
        authorize @occ
        render_drawer @occ
      end

      # PATCH { lock_version, by_client } — by_client: cancelled at the client's request.
      def cancel = act(:cancel?) { |e| e.cancel!(by_client: ActiveModel::Type::Boolean.new.cast(params[:by_client]) || false) }
      def restore = act(:restore?) { |e| e.restore! }
      # PATCH /occurrences/:id/end { lock_version } — Force End Trip.
      def end_run = act(:end?) { |e| e.force_end! }

      # PATCH /occurrences/:id/office_done { done, lock_version } — the Completed switch (Missed / Assigned After Start).
      def office_done = act(:office_done?) { |e| e.office_done!(ActiveModel::Type::Boolean.new.cast(params.require(:done))) }

      # POST /occurrences/:id/issue { reason } raises; DELETE clears.
      def issue = act(:issue?) { |e| e.raise_issue!(params.require(:reason)) }
      def clear_issue = act(:issue?) { |e| e.clear_issue! }

      # GET /occurrences/:id/move_preview?vehicle_id= — choices, warnings and cost to prefill before a drop.
      def move_preview
        authorize @occ, :show?
        render json: { data: Occurrences::MovePreview.call(occurrence: @occ, vehicle: target_vehicle) }
      end

      # POST /occurrences/:id/move { vehicle_id (empty = Unassigned), scope: one | later, cost, cost_basis, lock_version,
      #   notice: send_now | send_later | keep_pending | dont_send (Bus Change Notice), send_at (Send Later's full hour), notify_now } — meta.notice = the notice written.
      # School route runs: { vehicle_id, scope: one | range | perm, starts_on, ends_on, arranged_by, daily_rate, deduct, reason, lock_version }
      def move
        authorize @occ, :move?
        ensure_not_held!(group_keys(@occ), page: :scheduler)
        return move_route if @occ.school_route_id

        move = Occurrences::Move.new(occurrence: @occ, vehicle: target_vehicle, scope: params.require(:scope), user: current_user,
                                     cost: params[:cost], cost_basis: params[:cost_basis], lock_version: params[:lock_version],
                                     notice: params[:notice], send_at: params[:send_at], notify_now: params[:notify_now])
        moved = move.call
        @saved_keys = moved.map { it.decorate.key }
        notice = move.notice && BusChangeNoticeBlueprint.render_as_hash(move.notice.decorate)
        render json: { data: TripOccurrenceBlueprint.render_as_hash(moved.map(&:decorate)), meta: { notice: } }
      end

      # POST /occurrences/:id/tracking_link — a public link to this run (Trip Tracking page ?trk=token).
      def tracking_link
        authorize @occ, :share?
        link = Occurrences::ShareTracking.call(@occ, current_user)
        render json: { data: { token: link.token, expires_at: link.expires_at, api_path: "/api/v1/public/tracking/#{link.token}" } }, status: :created
      end

      # POST /occurrences/:id/parent_link — the Parent Tracking Link of a recurring School Run (one per trip × slot, the same
      # link while it is on); 422 not_series for any other run.
      def parent_link
        authorize @occ, :share?
        link = Trips::ShareParentLink.call(@occ, current_user)
        render json: { data: parent_link_json(link) }, status: :created
      end

      # DELETE /occurrences/:id/parent_link — Turn Off Parent Link: stops working at once (410); sharing again = new token.
      def turn_off_parent_link
        authorize @occ, :share?
        TrackingLink.series_for(@occ)&.turn_off!
        head :no_content
      end

      # GET /occurrences/:id/passengers — Passenger List (School Run).
      def passengers
        authorize @occ, :show?
        render json: { data: SchoolRuns::Passengers.call(@occ) }
      end

      # PATCH /occurrences/:id/passengers/:key { mark: boarded | alighted | not_boarded | expected }
      def mark_passenger
        authorize @occ, :move?
        Occurrences::MarkPassengers.call(occ: @occ, marks: [ { key: params[:key], state: params.require(:mark) } ],
                                         by: current_user.name, source: "office")
        render json: { data: SchoolRuns::Passengers.call(@occ) }
      end

      # PATCH /occurrences/:id/regular_bus — Back to Regular Bus.
      def regular_bus = act(:move?) { |e| e.reset_vehicle! }

      # PATCH /occurrences/:id/time { start_time, scope: today (This Date Only) | from_here (Every Run From, trips only) | reset, lock_version }
      #   today also takes note (Why the Time Changed, optional).
      def time
        act(:time?) do |e|
          ensure_not_held!([ @occ.decorate.key ])
          case params.require(:scope)
          when "today" then e.shift_today!(params.require(:start_time), note: params[:note])
          when "from_here" then e.change_from_here!(params.require(:start_time))
          when "reset" then e.reset_time!
          else raise ActionController::BadRequest, "scope must be today, from_here or reset"
          end
        end
      end

      # PATCH /occurrences/:id/time_note { note } — Why the Time Changed (This Date Only); blank clears it.
      def time_note = act(:time?) { |e| e.time_note!(params.fetch(:note)) }

      # POST /occurrences/:id/time_files (multipart: file) — a file with the time change (image, PDF, Word; up to 5, 5 MB each).
      def add_time_file = act(:time?, status: :created) { |e| e.add_time_file!(params.require(:file)) }

      # DELETE /occurrences/:id/time_files/:file_id
      def remove_time_file = act(:time?) { |e| e.remove_time_file!(params[:file_id]) }

      private

      # The run and the runs that move with it (what a drag holds).
      def group_keys(occ) = Occurrences::Members.on_date(occ).map { it.decorate.key }.push(occ.decorate.key).uniq

      def target_vehicle = params[:vehicle_id].presence && Vehicle.kept.find(params[:vehicle_id])

      def move_route
        occ = SchoolRoutes::Move.call(occurrence: @occ, vehicle: target_vehicle, scope: params.require(:scope), user: current_user,
                                      starts_on: params[:starts_on], ends_on: params[:ends_on], arranged_by: params[:arranged_by].presence || "operator",
                                      daily_rate: params[:daily_rate], deduct: params.fetch(:deduct, true), reason: params[:reason],
                                      lock_version: params[:lock_version])
        @saved_keys = [ occ.decorate.key ]
        render json: { data: TripOccurrenceBlueprint.render_as_hash([ occ.decorate ]) }
      end

      def set_occurrence
        @occ = policy_scope(TripOccurrence).includes(*OccurrenceWindow::INCLUDES, :issue_raised_by, { status_changes: :by_user }).find(params[:id])
      end

      def act(query, status: :ok)
        authorize @occ, query
        yield Occurrences::Edit.new(@occ, current_user, lock_version: params[:lock_version])
        @saved_keys = [ @occ.decorate.key ]
        render_drawer @occ.reload, status:
      end

      # The drawer shows the whole trip: load it with everything it needs.
      def parent_link_json(link) = { token: link.token, valid_until: link.valid_until, api_path: "/api/v1/public/tracking/#{link.token}" }

      def render_drawer(occ, status: :ok)
        occ.read_from(Trip.with_discarded.includes(*Trip::FULL_INCLUDES).find(occ.trip_id)) if occ.trip_id
        render_data occ, TripOccurrenceBlueprint, view: :drawer, status:, user: current_user
      end

      def filter(scope)
        scope = scope.on(Date.parse(params[:date])) if params[:date].present?
        scope = scope.between(Date.parse(params[:from]), Date.parse(params[:to])) if params[:from].present? && params[:to].present?
        %i[driver_id operator_driver_id vehicle_id trip_id client_id].each { |k| scope = scope.where(k => params[k]) if params[k].present? }
        scope = scope.where(status: params[:status]) if params[:status].present?
        scope = scope.unassigned if ActiveModel::Type::Boolean.new.cast(params[:unassigned])
        scope
      end
    end
  end
end
