# Convoy Driver app › Account › My Vehicle Today (and the plate on Drive), Switch Vehicle and Vehicle History, at the
# company picked for the sign-in.
module Api
  module V1
    module DriverApp
      class VehicleController < BaseController
        before_action :require_membership!

        # GET /driver/vehicle → { current, switches, handovers } — the bus now, the buses to take over later today or tomorrow,
        # and today's handovers.
        def show
          current = ::DriverApp::Vehicles.current(current_membership)
          today = handovers.where(at: Date.current.all_day).to_a
          render json: { data: {
            current: current && DriverVehicleBlueprint.render_as_hash(current.merge(vehicle: current[:vehicle].decorate)),
            switches: ::DriverApp::Vehicles.switches(current_membership).map { switch(it, today) },
            handovers: DriverHandoverBlueprint.render_as_hash(today)
          } }
        end

        # GET /driver/vehicle/history?month=YYYY-MM → the buses driven each day (from the runs) and the handovers
        def history
          month = begin
            params[:month].present? ? Date.strptime(params[:month], "%Y-%m") : Date.current.beginning_of_month
          rescue Date::Error
            raise ::ApplicationService::Error.new("#{params[:month]} is not a month. Pick a month like #{Date.current.strftime('%Y-%m')}", field: :month)
          end
          # Driven = started in the app; a run the job completed without a start is not driven (fe-updates #4).
          runs = ::DriverApp::Runs.scope(current_membership).where(date: month..month.end_of_month).where.not(started_at: nil)
                                  .includes(:vehicle).to_a.select { ::DriverApp::Runs.mine?(it, current_membership) && it.vehicle }
          days = runs.group_by(&:date).sort.map do |date, list|
            { date:, vehicles: list.group_by(&:vehicle).map { |v, l| { id: v.id, plate: v.plate, runs: l.size } } }
          end
          render json: { data: { month: month.strftime("%Y-%m"), days:,
                                 handovers: DriverHandoverBlueprint.render_as_hash(handovers.where(at: month.all_month).to_a) } }
        end

        private

        def handovers
          col = current_membership.is_a?(OperatorDriver) ? :operator_driver_id : :driver_id
          VehicleHandover.where(col => current_membership.id).includes(:vehicle, :photos).order(:at)
        end

        def switch(entry, today)
          { vehicle: DriverVehicleBlueprint.render_as_hash({ vehicle: entry[:vehicle].decorate, since: nil, since_time: nil }),
            starts_at: entry[:starts_at], handover_done: today.any? { it.vehicle_id == entry[:vehicle].id } }
        end
      end
    end
  end
end
