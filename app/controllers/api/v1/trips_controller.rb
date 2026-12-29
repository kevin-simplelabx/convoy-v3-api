# Trips (trip templates). Filters: kind, client_id, vehicle_id, from / to (trips that may run in the range), q (title,
# client, label or a Trip ID).
module Api
  module V1
    class TripsController < BaseController
      include WorkspaceWrites
      announces_saves :scheduler

      FULL = Trip::FULL_INCLUDES
      # The list's second order: the time the trip first ran at (one value per trip, so pages stay in order).
      FIRST_START = "(SELECT r.start_time FROM trip_revisions r WHERE r.trip_id = trips.id AND NOT r.one_day ORDER BY r.valid_from LIMIT 1) ASC, trips.id".freeze

      def index
        authorize Trip
        render_page filtered.order(starts_on: :desc).order(Arel.sql(FIRST_START)), TripBlueprint
      end

      # ?date=: the trip as it runs on that date (V9-R2), a one-day change included; without it, as it is now.
      def show
        trip = authorize kept.includes(*FULL).find(params[:id])
        trip = trip.on(iso_date(params[:date])) if params[:date].present?
        render_data trip, TripBlueprint, view: :full
      end

      # POST { trip: {...}, return_trip: {...}, trip_draft_id, fleet_plan_unconfirmed_trip_id } — trip_draft_id (V5-F3): that draft is
      # deleted with the create; fleet_plan_unconfirmed_trip_id (V5-C2, Convert to Trip): that Plan unconfirmed trip too.
      # return_trip makes a two-way Ad Hoc / Charter trip.
      def create
        trip = authorize Trip.new
        ensure_school_run_on! if trip_params[:kind] == "school_run"
        ensure_corporate_shuttle_on! if trip_params[:kind] == "corporate_shuttle"
        result = Trips::Save.call(trip:, attributes: trip_params, return_attributes: return_params, user: current_user, save_contact:,
                                   trip_draft_id: params[:trip_draft_id], unconfirmed_trip_id: params[:fleet_plan_unconfirmed_trip_id])
        announce_saved_unconfirmed(params[:fleet_plan_unconfirmed_trip_id])
        render json: {
          data: TripBlueprint.render_as_hash(present(reload(result.trip)), view: :full),
          meta: { return_trip: result.return_trip && TripBlueprint.render_as_hash(present(reload(result.return_trip)), view: :full),
                  contact: result.contact && ClientContactBlueprint.render_as_hash(result.contact) }
        }, status: :created
      end

      def update
        trip = authorize kept.includes(*FULL).find(params[:id])
        ensure_school_run_on! if trip.school_run? || trip_params[:kind] == "school_run"
        ensure_corporate_shuttle_on! if trip_params[:kind] == "corporate_shuttle" && !trip.corporate_shuttle?
        result = Trips::SaveFrom.call(trip:, attributes: trip_params, user: current_user, save_contact:)
        render json: { data: TripBlueprint.render_as_hash(present(reload(trip)), view: :full),
                       meta: { contact: result.contact && ClientContactBlueprint.render_as_hash(result.contact) } }
      end

      # Soft delete: future runs go (or are marked removed when something hangs on them); past runs stay.
      def destroy
        trip = authorize(kept.find(params[:id]))
        Trip.transaction do
          trip.discard!
          Occurrences::Sync.call(trips: [ trip ], from: Date.current)
        end
        head :no_content
      end

      # POST /trips/:id/dry_run { date, start_time, vehicle_id, goal, photo_mode, due_at, note } — Create Dry Run (V4-D1).
      # meta.occurrences: the new runs with their lock_version (Undo = DELETE /trips/:id of the dry run).
      def dry_run
        source = authorize kept.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(params[:id])
        trip = Trips::CreateDryRun.call(source:, params: params.permit(TripPolicy::CREATE_DRY_RUN), user: current_user)
        runs = TripOccurrence.where(trip_id: trip.id).visible.chronological
        render json: { data: TripBlueprint.render_as_hash(present(reload(trip)), view: :full),
                       meta: { occurrences: runs.map { { id: it.id, date: it.date, key: it.decorate.key, lock_version: it.lock_version } } } },
               status: :created
      end

      # GET /trips/next_number — the Trip ID a new trip would get (New Trip header). Reserves nothing; informational only.
      def next_number
        authorize Trip, :create?
        render json: { data: { trip_id: Trip.next_trip_id } }
      end

      # GET /trips/:id/prices?date= — what each vehicle slot (and each run of a shuttle) earns on a date.
      def prices
        trip = authorize kept.includes(*FULL).find(params[:id]), :show?
        date = params[:date].present? ? Date.parse(params[:date]) : trip.starts_on
        ctx = Calendars::Context.for(current_company, from: date.beginning_of_month, to: date.end_of_month)
        trip = trip.on(date)
        pricer = Pricing::TripPrice.new(trip, ctx)
        slots = (1..trip.vehicles_count).to_a
        rows = if trip.corporate_shuttle?
                 trip.runs.flat_map { |run| slots.map { |n| { run: run.key, slot_no: n, amount: pricer.run_price(slot: n, date:, run:) } } }
        else
                 slots.map { |n| { run: nil, slot_no: n, amount: pricer.run_price(slot: n, date:) } }
        end
        render json: { data: rows, meta: { date:, total: rows.sum { |r| r[:amount] } } }
      end

      private

      # Convert to Trip (V5-C2): the Plan boards drop the unconfirmed trip's card.
      def announce_saved_unconfirmed(id)
        return if id.blank?

        Realtime.workspace_saved(company_id: current_company.id, page: "plan", user: current_user, keys: [ FleetPlan::Unconfirmed.key_for(id.to_i) ])
      end

      # School Run is a paid add-on: 403 when Convoy Admin has it off for the company.
      def ensure_school_run_on!
        raise Pundit::NotAuthorizedError, "School Run is not enabled for this company" unless current_company.school_run_enabled?
      end

      # Corporate Shuttle add-on off: no new shuttles (422). Editing a shuttle that already exists stays allowed.
      def ensure_corporate_shuttle_on!
        raise ApplicationService::Error.new("Corporate Shuttle is not switched on for your company. Pick another trip type, or ask Convoy to switch it on", field: :kind) unless current_company.corporate_shuttle_enabled?
      end

      def kept = policy_scope(Trip).kept

      def iso_date(value)
        Date.iso8601(value.to_s)
      rescue Date::Error
        raise ApplicationService::Error.new("Enter the date like 2026-11-02", field: :date)
      end

      def reload(trip) = kept.includes(*FULL).find(trip.id)

      def filtered
        scope = kept.includes(:client, Trip.shape(:vehicle_requirements, :stops)).search(params[:q])
        scope = scope.where(kind: params[:kind]) if params[:kind].present?
        scope = scope.where(client_id: params[:client_id]) if params[:client_id].present?
        scope = scope.where(id: TripVehicleSlot.where(vehicle_id: params[:vehicle_id]).select(:trip_id)) if params[:vehicle_id].present?
        scope = scope.active_between(Date.parse(params[:from]), Date.parse(params[:to])) if params[:from].present? && params[:to].present?
        scope
      end

      def trip_params = params.require(:trip).permit(policy(Trip).permitted_attributes)

      # { save_contact: { kind: contractor | requestor | contact } }: also saves that typed contact to the client's Contacts.
      def save_contact = params[:save_contact].presence&.permit(:kind)

      def return_params
        params[:return_trip].presence && params.require(:return_trip).permit(TripPolicy::RETURN)
      end
    end
  end
end
