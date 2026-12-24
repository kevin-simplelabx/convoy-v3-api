# Vehicles, with the Scheduler's filters: ownership[] (own managed external), size[] (sedan mpv small medium large),
# tags[], vip, team_id, q (plate, make, model, driver, operator), sort (type | smallest | largest).
# meta.facets gives the counts for the filter chips (teams: chips of the Vehicles pages, by the ownership picked).
module Api
  module V1
    class VehiclesController < BaseController
      def index
        authorize Vehicle
        search = VehicleSearch.new(kept, params)
        render_page search.call, VehicleBlueprint, vehicle_types: VehicleTypes::ForVehicle.types, meta: { facets: search.facets, external_cap: }
      end

      # The vehicle record (list row fields plus upcoming driver changes, fuel and financials summaries).
      def show
        render_record authorize(kept.find(params[:id]))
      end

      # POST { vehicle: {...}, rental: {...}, document_read_id, use_anyway, operator_vehicle }. Vehicles > Add is an own bus
      # (ownership_type owned | rental, rental details in `rental`); Operator Vehicles > Add sends operator_vehicle: true
      # and needs vehicle.operator_id (no rental there). Create and update answer the record, as show does.
      def create
        vehicle = authorize Vehicle.new(vehicle_params)
        if operator_vehicle? && vehicle.operator_id.blank?
          raise ApplicationService::Error.new("Pick the operator this bus belongs to", field: :operator_id, details: { operator_id: [ "Pick the operator this bus belongs to" ] })
        end

        save_with_rental vehicle
        render_record vehicle, status: :created
      end

      def update
        vehicle = authorize kept.find(params[:id])
        vehicle.assign_attributes(params.fetch(:vehicle, {}).permit(policy(Vehicle).permitted_attributes)) # the vehicle part may be left out (rental only)
        save_with_rental vehicle
        render_record vehicle
      end

      # Delete Vehicle: refused while the bus still has runs or workshop visits from now on.
      def destroy
        Vehicles::Remove.call(vehicle: authorize(kept.find(params[:id])))
        head :no_content
      end

      # POST /vehicles/external { plate, seats, make, model, driver_name, driver_phone, company: {name, phone, paynow_uen} }
      # New External Vehicle from the Scheduler: the hiring company is matched by name or created; with no name the bus
      # gets a record of its own until it is named.
      def create_external
        authorize Vehicle, :create_external?
        vehicle = ExternalVehicles::Create.call(params: external_params, company: current_company, user: current_user)
        render_data vehicle, VehicleBlueprint, status: :created
      end

      private

      def kept = policy_scope(Vehicle).kept

      # External Vehicles: slots used against the company's cap.
      def external_cap
        used = Vehicle.external.kept.count
        limit = current_company.external_vehicle_cap
        { used:, limit:, left: [ limit - used, 0 ].max }
      end

      def vehicle_params = params.expect(vehicle: policy(Vehicle).permitted_attributes)

      def render_record(vehicle, status: :ok)
        fuel = vehicle.own? ? FuelStatsPresenter.summary(FuelVehicleStats.new.call([ vehicle.id ])[vehicle.id]) : nil
        render_data vehicle, VehicleBlueprint, view: :record, vehfin: current_user.can?(:vehfin), fuel:, status:
      end

      def operator_vehicle? = ActiveModel::Type::Boolean.new.cast(params[:operator_vehicle])

      def save_with_rental(vehicle)
        read = params[:document_read_id].presence && policy_scope(DocumentRead).find(params[:document_read_id])
        Vehicle.transaction do
          Vehicles::ApplyRental.call(vehicle:, params: params.fetch(:rental, {}).permit(*Vehicles::ApplyRental::PERMITTED), document_read: read,
                                     use_anyway: ActiveModel::Type::Boolean.new.cast(params[:use_anyway]))
          previous = (Operator.find_by(id: vehicle.operator_id_was) if vehicle.operator_id_changed?)
          vehicle.save!
          ExternalVehicles::NameCompany.call(from: previous, into: vehicle.operator) if previous&.name_unknown? && vehicle.operator
        end
      end

      def external_params
        params.permit(:plate, :seats, :make, :model, :driver_name, :driver_phone, :vehicle_id, :submission_id,
                      company: %i[name phone paynow_uen cost_per_trip cost_per_day valid_until])
      end
    end
  end
end
