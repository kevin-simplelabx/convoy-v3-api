# Convoy App › Stop Photos: the company's open photo requests at the children's stops, and sending up to 3 photos (each
# with an optional arrow) for its review. Any adult of the Family.
module Api
  module V1
    module ConvoyApp
      class SchoolStopPhotosController < SchoolBaseController
        # GET /app/school/stop_photos → [ask]
        def index
          render json: { data: stop_photos.asks }
        end

        # POST /app/school/stop_photos/:id/photos (multipart) { photos[] (1–3), arrows (JSON: [{x, y} | null] per photo), street_view_url }
        #   → 201 { message, ask }
        def create
          out = stop_photos.send!(params[:id], photos: params[:photos], arrows: params[:arrows], street_view_url: params[:street_view_url])
          render json: { data: out }, status: :created
        end

        private

        def stop_photos = ::ConvoyApp::Parents::StopPhotos.new(current_member)
      end
    end
  end
end
