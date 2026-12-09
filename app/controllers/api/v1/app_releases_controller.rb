# Convoy Admin > App Releases: what's new in each version of the Driver app / Convoy App, one list per app.
# The apps read the live ones through Public::AppReleasesController.
module Api
  module V1
    class AppReleasesController < BaseController
      skip_before_action :assign_tenant

      def index
        authorize :platform, :index?
        app = params[:app].presence_in(AppRelease::APPS.keys) || "driver"
        releases = AppRelease.where(app:).newest_first.includes(:created_by, :updated_by, :items)
        live = releases.find(&:live?)
        render json: {
          data: AppReleaseBlueprint.render_as_hash(releases),
          meta: { app:, count: releases.size, in_app_now: live && { version: live.version, release_date: live.release_date },
                  apps: AppRelease::APPS, statuses: AppRelease::STATUSES, icons: AppReleaseItem::ICONS,
                  languages: AppReleaseItem::LANGUAGE_LABELS, max_items: AppRelease::MAX_ITEMS }
        }
      end

      def create
        authorize :platform, :create?
        release = AppReleases::Save.call(release: AppRelease.new, attributes: release_params.merge(app: params.dig(:app_release, :app)),
                                         items: item_params, user: current_user)
        render_data release, AppReleaseBlueprint, status: :created
      end

      def update
        authorize :platform, :update?
        release = AppReleases::Save.call(release: AppRelease.find(params[:id]), attributes: release_params, items: item_params, user: current_user)
        render_data release, AppReleaseBlueprint
      end

      def destroy
        authorize :platform, :destroy?
        AppRelease.find(params[:id]).destroy!
        head :no_content
      end

      private

      def permitted = params.expect(app_release: [ :version, :build, :release_date, :status, { items: [ [ :icon, *AppReleaseItem::TEXT_COLUMNS ] ] } ])

      # The app of a release cannot change after it is added
      def release_params = permitted.except(:items).to_h.symbolize_keys

      def item_params = Array(permitted[:items]).map { it.to_h.symbolize_keys }
    end
  end
end
