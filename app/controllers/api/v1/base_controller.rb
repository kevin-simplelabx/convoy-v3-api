# Base for every API endpoint: signed-in user (Authorization: Bearer <JWT>), company (tenant) scoping, company timezone, Pundit, JSON errors.
module Api
  module V1
    class BaseController < ApplicationController
      include ErrorHandling
      include Paginated
      include Pundit::Authorization

      set_current_tenant_through_filter

      before_action :authenticate!
      before_action :assign_tenant
      around_action :use_company_time_zone
      after_action :verify_authorized

      private

      def authenticate!
        raise Unauthenticated unless current_user&.active_for_authentication?
      end

      # The sign-in (allowlist row) of the request's Bearer token.
      def current_jwt
        return @current_jwt if defined?(@current_jwt)

        @current_jwt = Auth::FindToken.call(token: request.authorization.to_s[/\ABearer\s+(\S+)\z/i, 1])
      end

      def current_user = current_jwt&.user

      # A company user works in their own company; a Convoy Admin in the company picked for this sign-in.
      def current_company
        return @current_company if defined?(@current_company)

        @current_company =
          if current_user.nil? then nil
          elsif current_user.convoy_admin? then current_jwt.company
          else current_user.company
          end
      end

      def assign_tenant
        set_current_tenant(current_company)
        Current.user = current_user if current_user.is_a?(User)
      end

      def use_company_time_zone(&)
        Time.use_zone(current_company&.timezone || Time.zone, &)
      end

      def render_data(object, blueprint, status: :ok, **options)
        render json: { data: blueprint.render_as_hash(present(object), **options) }, status:
      end

      # Decorate a record or collection when its model has a decorator.
      def present(object)
        model = object.respond_to?(:klass) ? object.klass : object.class
        model.respond_to?(:decorator_class?) && model.decorator_class? ? object.decorate : object
      end
    end
  end
end
