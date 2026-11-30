# Convoy App › child form › School: search Convoy's school directory as the parent types (Set Up Your Family step 2 and
# Household › Add a Child / edit).
module Api
  module V1
    module ConvoyApp
      class SchoolsController < BaseController
        # GET /app/schools?q=bedok gr → { data: [ { id, name, levels } ] (max 6), meta: { count, typed } }
        def index
          result = ::ConvoyApp::SchoolSearch.new(params[:q]).call
          render json: { data: result[:rows], meta: { count: result[:count], typed: result[:typed] } }
        end
      end
    end
  end
end
