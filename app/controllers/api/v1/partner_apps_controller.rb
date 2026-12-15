# Convoy Admin > Content > Partner Apps: the apps main contractors ask our drivers to use. Every signed-in OS user reads
# the list (the trip form's Which App); only Convoy Admin changes it. active: false hides an app from new trips.
module Api
  module V1
    class PartnerAppsController < BaseController
      skip_before_action :assign_tenant

      def index
        authorize PartnerApp
        apps = PartnerApp.order(:name)
        apps = apps.active if ActiveModel::Type::Boolean.new.cast(params[:active])
        render_list apps, PartnerAppBlueprint
      end

      def create
        app = PartnerApp.new(app_params)
        authorize app
        app.save!
        render_data app, PartnerAppBlueprint, status: :created
      end

      def update
        app = authorize PartnerApp.find(params[:id])
        app.update!(app_params)
        render_data app, PartnerAppBlueprint
      end

      def destroy
        app = authorize(PartnerApp.find(params[:id]))
        ActsAsTenant.without_tenant { app.destroy! } # refused while any company's trip uses it
        head :no_content
      end

      private

      def app_params = params.expect(partner_app: %i[name android_package ios_app_id ios_url_scheme active])
    end
  end
end
