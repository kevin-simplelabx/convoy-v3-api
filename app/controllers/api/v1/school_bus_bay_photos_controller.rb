# School Bus Bay photos: add one (multipart photo; up to 3, images only, shrunk to 1200 px wide) or remove one. Answers the
# whole card. Stops & Route Plans editing permission.
module Api
  module V1
    class SchoolBusBayPhotosController < BaseController
      before_action :set_school

      # POST /schools/:school_id/bus_bay/photos (multipart: photo)
      def create
        render_data service.add_photo(params[:photo]), SchoolBusBayBlueprint, status: :created
      end

      # DELETE /schools/:school_id/bus_bay/photos/:id
      def destroy
        render_data service.remove_photo(params[:id]), SchoolBusBayBlueprint
      end

      private

      def set_school
        @school = authorize policy_scope(School).includes(:bus_bay).find(params[:school_id]), :update_bus_bay?
      end

      def service = Schools::BusBay.new(school: @school, actor: current_user)
    end
  end
end
