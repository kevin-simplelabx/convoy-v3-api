# Plan > Unconfirmed Trips (V5-C2, Q9): trips being discussed with a client, company-wide, shown on Live and every draft (board key
# "p|<id>"). List / add / edit / delete; a card dragged on the board = PATCH { vehicle_id } (changes it at once, on Live and every
# draft; not a draft move). Convert to Trip = GET :id/trip_form, then POST /trips { trip, fleet_plan_unconfirmed_trip_id } (the
# unconfirmed trip is deleted with the trip's create). Every write sends `saved { page: "plan", keys: ["p|<id>"] }`.
module Api
  module V1
    class FleetPlanUnconfirmedTripsController < BaseController
      include WorkspaceWrites
      announces_saves :plan

      before_action :set_record, except: %i[index create]

      # GET /fleet_plan/unconfirmed_trips — every one, in the order they were added (the Unconfirmed (n) list).
      def index
        authorize FleetPlanUnconfirmedTrip
        render_list FleetPlanUnconfirmedTrip.includes(:vehicle, :client, :created_by).order(:created_at, :id), FleetPlanUnconfirmedTripBlueprint
      end

      def show
        render_data @record, FleetPlanUnconfirmedTripBlueprint
      end

      # POST /fleet_plan/unconfirmed_trips { title, client_name, client_id, kind, start_time, end_time, days, from_text, to_text, seats,
      # monthly_price, vehicle_id, note }
      def create
        record = authorize FleetPlanUnconfirmedTrip.new(created_by: current_user)
        save(record, :created)
      end

      # PATCH /fleet_plan/unconfirmed_trips/:id { …, lock_version } — `{ vehicle_id }` alone is the drag (null = Unassigned).
      def update
        save(@record, :ok)
      end

      def destroy
        @record.lock_version = params[:lock_version].to_i if params[:lock_version].present?
        @record.destroy!
        @saved_keys = [ FleetPlan::Unconfirmed.key_for(@record.id) ]
        head :no_content
      end

      # GET /fleet_plan/unconfirmed_trips/:id/trip_form?date= — Convert to Trip: the trip form filled in (date = the Plan date).
      def trip_form
        render json: { data: FleetPlan::UnconfirmedTripForm.call(record: @record, date: plan_date) }
      end

      private

      def set_record
        @record = authorize FleetPlanUnconfirmedTrip.includes(:vehicle, :client, :created_by).find(params[:id])
      end

      def save(record, status)
        attrs = permitted_attributes(record)
        raise ApplicationService::Error.new("That bus is no longer in use. Pick another bus", field: :vehicle_id) if attrs[:vehicle_id].present? && !Vehicle.kept.exists?(attrs[:vehicle_id])
        raise ApplicationService::Error.new("That client is not one of yours. Pick one from the list", field: :client_id) if attrs[:client_id].present? && !Client.kept.managed.exists?(attrs[:client_id])

        record.update!(attrs)
        @saved_keys = [ FleetPlan::Unconfirmed.key_for(record.id) ]
        render_data record, FleetPlanUnconfirmedTripBlueprint, status:
      end

      def plan_date
        day = params[:date].present? ? Date.iso8601(params[:date].to_s) : Date.current
        raise ApplicationService::Error.new("Pick a date from a year back to two years ahead", field: :date) unless day.between?(Date.current - 1.year, Date.current + 2.years)

        day
      rescue Date::Error
        raise ApplicationService::Error.new("Pick a valid date (YYYY-MM-DD)", field: :date)
      end
    end
  end
end
