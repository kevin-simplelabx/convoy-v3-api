# What's new for the Driver app and the Convoy App (public, no sign-in: the apps ask before and after sign-in, and it holds
# only the notes of live releases). Throttled per IP in config/initializers/rack_attack.rb.
#   GET /api/v1/apps/:app/releases?up_to=1.0.1&lang=zh-Hans
module Api
  module V1
    module Public
      class AppReleasesController < ApplicationController
        include ErrorHandling

        LANGUAGES = AppReleaseItem::LANGUAGES.keys.freeze

        def index
          app = params[:app]
          return render_error(:not_found, "Not found") unless AppRelease::APPS.key?(app)

          up_to = params[:up_to].presence
          limit = AppRelease.parse_version(up_to) if up_to
          return render_error(:unprocessable_content, "#{up_to} is not a version. Send up_to as three numbers like 1.0.1", code: "invalid", fields: [ { field: "up_to", code: "invalid", message: "#{up_to} is not a version. Send up_to as three numbers like 1.0.1" } ]) if up_to && !limit

          lang = params[:lang].presence_in(LANGUAGES) || "en"
          rows = live_releases(app).select { limit.nil? || (it[:parts] <=> limit) <= 0 }
          expires_in 1.minute, public: true
          render json: { data: rows.map { present(it, lang) }, meta: { app:, up_to:, lang:, count: rows.size } }
        end

        private

        # Every live release of the app, newest first, with all languages. Cached until a release of that app is saved.
        def live_releases(app)
          Rails.cache.fetch(AppRelease.cache_key_for(app)) do
            AppRelease.where(app:).live.newest_first.includes(:items).map do |r|
              { version: r.version, parts: r.version_parts, build: r.build, release_date: r.release_date.iso8601,
                items: r.items.map { |i| i.slice(:icon, *AppReleaseItem::TEXT_COLUMNS).symbolize_keys } }
            end
          end
        end

        def present(release, lang)
          suffix = AppReleaseItem::LANGUAGES.fetch(lang)
          items = release[:items].map do |i|
            { icon: i[:icon], title: i[:"title_#{suffix}"].presence || i[:title_en], line: i[:"line_#{suffix}"].presence || i[:line_en] }
          end
          release.slice(:version, :build, :release_date).merge(items:)
        end
      end
    end
  end
end
