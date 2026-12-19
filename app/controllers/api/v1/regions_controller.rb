# Convoy Admin > Regions: every region with its Open switch and how many driver accounts and companies are in it, plus the
# last change. A closed region shows "Coming soon" in the Driver app and refuses log-in and sign-up codes.
#   GET   /api/v1/regions            → { data: [region], meta: { count, last_change: { region, by, at } | null } }
#   PATCH /api/v1/regions/:code      { open } → { data: region } (422 `last_open`: keep at least one region open)
module Api
  module V1
    class RegionsController < BaseController
      skip_before_action :assign_tenant

      def index
        authorize :platform, :index?
        regions = Country.ordered.includes(:changed_by).to_a
        render json: { data: render_rows(regions), meta: { count: regions.size, last_change: last_change } }
      end

      def update
        authorize :platform, :update?
        region = Country.find_by!(code: params[:code].to_s.upcase)
        Regions::Switch.call(region:, open: ActiveModel::Type::Boolean.new.cast(params.require(:open)), by: current_user)
        render json: { data: render_rows([ region ]).first, meta: { last_change: last_change } }
      end

      private

      def render_rows(regions)
        drivers = DriverAccount.where(country: regions.map(&:code)).group(:country).count
        companies = Company.where(country: regions.map(&:code)).group(:country).count
        regions.map do |r|
          { code: r.code, name: r.name, open: r.open, currency: r.currency, phone_prefix: r.phone_prefix,
            drivers: drivers.fetch(r.code, 0), companies: companies.fetch(r.code, 0),
            changed_by: r.changed_by&.name, changed_at: r.changed_at }
        end
      end

      def last_change
        region = Country.last_change or return nil
        { region: region.code, by: region.changed_by&.name, at: region.changed_at }
      end
    end
  end
end
