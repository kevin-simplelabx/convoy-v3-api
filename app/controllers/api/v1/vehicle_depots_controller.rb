# Fleet > Vehicles > a vehicle's record > Depot: where an own bus is kept on days it has no default driver (or its driver has no parking
# place), from a date. Same history rules as a driver's parking. meta.home = where the bus parks on `date` (default today) and why:
# source driver ("today this bus parks where <driver> parks"), vehicle (this depot) or company (the Company Depot); null = nowhere set.
module Api
  module V1
    class VehicleDepotsController < BaseController
      before_action :set_vehicle

      # GET /vehicles/:vehicle_id/depots?date=
      def index
        authorize VehicleDepot
        entries = @vehicle.depots.includes(:created_by).to_a
        today = Date.current
        ends = entries.each_cons(2).to_h { |a, b| [ a.id, b.starts_on - 1 ] }
        current = entries.reverse.find { it.starts_on <= today }
        render json: { data: ParkingPlaceBlueprint.render_as_hash(entries, ends:, today:), meta: { current_id: current&.id, home: home(date) } }
      end

      # POST { address, lat, lng, starts_on }
      def create
        entry = @vehicle.depots.find_or_initialize_by(starts_on: params.require(:starts_on))
        replaced = entry.persisted?
        entry.assign_attributes(depot_params.merge(created_by: current_user, company_id: @vehicle.company_id))
        authorize(entry).save!
        render json: { data: ParkingPlaceBlueprint.render_as_hash(entry, today: Date.current), meta: { replaced:, home: home(Date.current) } }, status: replaced ? :ok : :created
      end

      private

      def set_vehicle = @vehicle = Vehicle.kept.own.find(params[:vehicle_id])

      def depot_params = params.permit(:address, :lat, :lng).to_h.transform_values(&:presence)

      def date
        params[:date].present? ? Date.iso8601(params[:date]) : Date.current
      rescue Date::Error
        raise ApplicationService::Error.new("Enter the date like 2026-12-15", field: :date)
      end

      def home(on)
        place = FleetPlan::Home.call(vehicle: @vehicle, date: on)
        place && place.to_h.merge(pinned: place.pinned?)
      end
    end
  end
end
