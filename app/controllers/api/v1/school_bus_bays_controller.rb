# School Bus › Schools › a school › Bus Bay tab: the School Bus Bay card (name, Street View link, where to wait, photos).
# Read by everyone who opens the school; changes need Stops & Route Plans (Convoy Admin view only). The FE saves on every change.
module Api
  module V1
    class SchoolBusBaysController < BaseController
      # GET /schools/:school_id/bus_bay
      def show
        school = authorize find_school, :show?
        render_data Schools::BusBay.for(school), SchoolBusBayBlueprint
      end

      # PUT /schools/:school_id/bus_bay { bus_bay: { name, street_view_url, where_to_wait } } (any of them)
      def update
        school = authorize find_school, :update_bus_bay?
        bay = Schools::BusBay.new(school:, actor: current_user).save(params.expect(bus_bay: Schools::BusBay::FIELDS))
        render_data bay, SchoolBusBayBlueprint
      end

      private

      def find_school = policy_scope(School).includes(bus_bay: [ :photos, :updated_by ]).find(params[:school_id])
    end
  end
end
