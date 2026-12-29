# Stop photos from the trip drawer (up to 3 per stop, resized to 1280 px); the same photos the trip form shows.
module Api
  module V1
    class TripStopPhotosController < BaseController
      before_action :set_stop

      def create
        photo = authorize @stop.photos.new(file: params.require(:photo), position: @stop.photos.size), policy_class: TripStopPhotoPolicy
        raise ApplicationService::Error, "A stop takes up to #{TripStop::MAX_PHOTOS} photos. Remove one, then add this one" if @stop.photos.size > TripStop::MAX_PHOTOS

        photo.save!
        @shared.share(photo)
        render json: { data: { id: photo.id }.merge(photo.decorate.photo_info) }, status: :created
      end

      def destroy
        @shared.remove(authorize(@shared.find(params[:id]), policy_class: TripStopPhotoPolicy))
        head :no_content
      end

      private

      def set_stop
        @shared = Trips::StopPhotos.new(Trip.kept.find(params[:trip_id]), params[:stop_id])
        @stop = @shared.stop
      end
    end
  end
end
