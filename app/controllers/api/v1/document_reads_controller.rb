# Read a file or a message with Claude in the background: POST returns 202 with the read; poll GET until done, failed or
# cancelled. V8-E2: GET shows `progress` while it reads; POST /document_reads/:id/cancel = Stop.
module Api
  module V1
    class DocumentReadsController < BaseController
      def create
        read = authorize DocumentRead.new(params.permit(:kind, :file, :input_text, :prefer, :context).merge(user: current_user))
        # Import Route List is a paid add-on: 403 like the route list endpoints (a trip_fill read only asks whether it is a list).
        if read.kind == "route_list" && !current_company.route_list_import_enabled?
          raise ApplicationService::Forbidden.new(Ai::Readers::TripFill::IMPORT_OFF, code: :route_list_import_off)
        end
        read.save!
        render_data read, DocumentReadBlueprint, status: :accepted
      end

      def show
        render_data authorize(find_read).expire_if_stuck!, DocumentReadBlueprint
      end

      # Stop: only the user who started the read; a read that already ended is returned as it is.
      def cancel
        render_data authorize(find_read).cancel!, DocumentReadBlueprint
      end

      private

      def find_read = policy_scope(DocumentRead).find(params[:id])
    end
  end
end
