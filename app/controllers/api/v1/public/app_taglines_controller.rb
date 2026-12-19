# Convoy App splash taglines (public: the splash runs before any sign-in answer is back, and the list is the same for everyone).
# Active rows in bank order; the internal `reference` is never sent. The app keeps the list and picks on the phone.
#   GET /api/v1/app/taglines → { data: [{ code, audience, tagline, min_age, max_age, signature }], meta: { count } }
module Api
  module V1
    module Public
      class AppTaglinesController < ApplicationController
        include ErrorHandling

        def index
          rows = Rails.cache.fetch(AppTagline::CACHE_KEY) do
            AppTagline.active.in_bank_order.map { it.slice(:code, :audience, :tagline, :min_age, :max_age, :signature).symbolize_keys }
          end
          return unless stale?(etag: rows, public: true)

          expires_in 5.minutes, public: true
          render json: { data: rows, meta: { count: rows.size } }
        end
      end
    end
  end
end
