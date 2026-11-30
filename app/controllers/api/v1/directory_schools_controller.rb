# Convoy Admin › Schools to Check › Listed School picker: Convoy's school directory (searched like the Convoy App's school
# field when q is given), by name.
module Api
  module V1
    class DirectorySchoolsController < BaseController
      skip_before_action :assign_tenant

      # GET /directory_schools?q= → [ { id, name, other_names, source } ]
      def index
        authorize :platform, :index?
        scope = params[:q].present? ? DirectorySchool.matching(params[:q]) : DirectorySchool.kept
        pagy, rows = pagy(scope.order(:name, :id))
        render json: { data: rows.map { it.slice(:id, :name, :other_names, :source) },
                       meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages } }
      end
    end
  end
end
