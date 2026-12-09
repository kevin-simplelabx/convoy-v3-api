# Convoy Driver app › Switch Vehicle: mark up a handover photo again after it was sent (the pencil on each tile).
module Api
  module V1
    module DriverApp
      class VehicleHandoverPhotosController < BaseController
        before_action :require_membership!

        # PATCH /driver/vehicle/handovers/:handover_id/photos/:id (:id = the photo's id, or its side) { marks, marked (the photo with the marks drawn on it) }
        # → the handover. marks: [] clears the markup.
        def update
          handover = VehicleHandover.where(driver_account_id: current_account.id).find(params[:handover_id])
          photo = handover.photos.find_by(id: params[:id].to_s.match?(/\A\d+\z/) ? params[:id] : nil) || handover.photos.find_by!(side: params[:id])
          attrs = {}
          attrs[:marks] = ::DriverApp::Handover.shapes(params.to_unsafe_h[:marks]) if params.key?(:marks)
          attrs[:marked_photo] = params[:marked] if params[:marked].present?
          photo.update!(attrs)
          render json: { data: DriverHandoverBlueprint.render_as_hash(VehicleHandover.includes(:vehicle, :photos).find(handover.id)) }
        end
      end
    end
  end
end
