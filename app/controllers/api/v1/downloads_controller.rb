# Serves private CarrierWave files behind a signed, expiring token (see Download); the link needs no Bearer header.
module Api
  module V1
    class DownloadsController < BaseController
      skip_before_action :authenticate!
      skip_after_action :verify_authorized

      def show
        file = Download.resolve(params[:token])
        raise ActiveRecord::RecordNotFound if file.blank? || file.path.blank? || !file.file.exists?

        options = { type: file.content_type, disposition: :inline, filename: file.file.filename }
        # Disk storage streams the file; S3 (production) reads the object (uploads are at most 10 MB).
        if file.file.is_a?(CarrierWave::SanitizedFile)
          send_file file.path, **options
        else
          send_data file.read, **options
        end
      end
    end
  end
end
