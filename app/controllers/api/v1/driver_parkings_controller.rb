# Fleet > Drivers > View Details > Parks the Bus At: where this driver keeps the bus overnight, from a date. History by `starts_on`; an
# entry on the same date replaces the old one, nothing is deleted. Plan starts the bus's day here when the driver is its default driver.
module Api
  module V1
    class DriverParkingsController < BaseController
      before_action :set_driver

      # GET /drivers/:driver_id/parkings — oldest first; meta.current = the entry in use today (null = none).
      def index
        authorize DriverParking
        render_history @driver.parkings.includes(:created_by).to_a
      end

      # POST { address, lat, lng, starts_on } — lat / lng are the pin of a picked search result (both or neither).
      def create
        entry = @driver.parkings.find_or_initialize_by(starts_on: params.require(:starts_on))
        replaced = entry.persisted?
        entry.assign_attributes(parking_params.merge(created_by: current_user, company_id: @driver.company_id))
        authorize(entry).save!
        render json: { data: ParkingPlaceBlueprint.render_as_hash(entry, today: Date.current), meta: { replaced: } }, status: replaced ? :ok : :created
      end

      private

      def set_driver = @driver = Driver.kept.find(params[:driver_id])

      def parking_params = params.permit(:address, :lat, :lng).to_h.transform_values(&:presence)

      def render_history(entries)
        ends = entries.each_cons(2).to_h { |a, b| [ a.id, b.starts_on - 1 ] }
        today = Date.current
        current = entries.reverse.find { it.starts_on <= today }
        render json: { data: ParkingPlaceBlueprint.render_as_hash(entries, ends:, today:), meta: { current_id: current&.id } }
      end
    end
  end
end
