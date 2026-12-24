# Plan > Version History (V4-F4): Save Version of Live (with a name), the list (a version is also saved by every Apply, `auto`),
# View (a read-only board) and Compare with Live. Versions are snapshots: never changed or deleted.
module Api
  module V1
    class FleetPlanVersionsController < BaseController
      # GET /fleet_plan/versions?auto=0|1&page= — newest first.
      def index
        authorize FleetPlanVersion
        scope = FleetPlanVersion.with_counts.includes(:created_by, :draft)
        scope = scope.where(auto: ActiveModel::Type::Boolean.new.cast(params[:auto])) if params[:auto].present?
        render_page scope.order(created_at: :desc, id: :desc), FleetPlanVersionBlueprint
      end

      # GET /fleet_plan/versions/:id — the read-only board.
      def show
        render json: { data: FleetPlan::Versions::Board.call(version: find_version) }
      end

      # GET /fleet_plan/versions/:id/compare — the version against Live now on its date.
      def compare
        render json: { data: FleetPlan::Versions::Compare.call(version: find_version) }
      end

      # POST /fleet_plan/versions { name, date } — Save Version of Live on `date` (default today).
      def create
        authorize FleetPlanVersion
        name = params[:name].to_s.strip
        raise ApplicationService::Error.new("Give the version a name", code: "name_required", field: :name) if name.empty?

        version = FleetPlanVersion.transaction { FleetPlan::SaveVersion.call(name:, date: plan_date, user: current_user) }
        render_data version, FleetPlanVersionBlueprint, status: :created
      end

      private

      def find_version
        FleetPlanVersion.includes(:created_by, :draft).find(params[:id]).tap { authorize it }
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
