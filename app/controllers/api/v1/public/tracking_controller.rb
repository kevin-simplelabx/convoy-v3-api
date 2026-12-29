# Trip Tracking page (public, no sign-in): the run a shared link shows, while it is open (link_type run), or a School Run
# Parent Tracking Link (link_type series, Trips::ParentLinkPage); both with the company's time_format. Closed / turned off = 410;
# removed 7 days later = 404.
# Rate limited per IP and per token (config/initializers/rack_attack.rb).
module Api
  module V1
    module Public
      class TrackingController < ApplicationController
        include ErrorHandling

        def show
          link = ActsAsTenant.without_tenant { TrackingLink.includes(:company, :trip).find_by!(token: params[:token]) }
          ActsAsTenant.with_tenant(link.company) do
            Time.use_zone(link.company.timezone) do
              return render_error(:gone, link.scope_series? ? "This link no longer works" : "This tracking link has closed") unless link.open?

              page = link.scope_series? ? Trips::ParentLinkPage.call(link) : run_page(link)
              render json: { data: page.merge("time_format" => link.company.time_format) }
            end
          end
        end

        private

        def run_page(link)
          s = link.snapshot
          now = Time.current
          state = if now < Time.zone.parse(s["starts_at"]) then "upcoming"
          elsif now < Time.zone.parse(s["ends_at"]) then "live"
          else "done"
          end
          s.merge("link_type" => "run", "state" => state, "closes_at" => link.expires_at, "powered_by" => "CONVOY")
        end
      end
    end
  end
end
