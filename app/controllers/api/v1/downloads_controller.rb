# Serves private CarrierWave files behind a signed, expiring token (see Download); the link needs no Bearer header.
module Api
  module V1
    class DownloadsController < BaseController
      skip_before_action :authenticate!
      skip_after_action :verify_authorized

      # Only these open in the browser; anything else (HTML, SVG, ...) downloads, so an upload can never run as a page on
      # the API origin. nosniff stops the browser guessing past the stored type.
      INLINE_TYPES = %w[application/pdf image/png image/jpeg image/gif image/webp image/heic image/heif].freeze

      def show
        file = Download.resolve(params[:token])
        raise ActiveRecord::RecordNotFound if file.blank? || file.path.blank? || !file.file.exists?

        Download.log_open(params[:token])

        type = file.content_type.to_s.split(";").first.to_s.strip.downcase
        response.headers["X-Content-Type-Options"] = "nosniff"
        options = { type: file.content_type, disposition: INLINE_TYPES.include?(type) ? :inline : :attachment, filename: file.file.filename }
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
