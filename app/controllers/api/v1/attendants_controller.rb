# Fleet & People > Crew > Bus Attendants and Partners > Managed Bus Attendants (V8-D1): the list (?kind=own | managed;
# none = both, for the pickers), a record, add / change / delete (delete purges files and usual points), and files: add,
# remove, and a 5-minute link for a file (the only way to open an NRIC file; logged).
module Api
  module V1
    class AttendantsController < BaseController
      INCLUDES = [ :employer_operator, :nric_files, :licence_files, :other_files, { usual_pickup: :photos, usual_dropoff: :photos } ].freeze

      before_action :set_attendant, except: %i[index create]

      def index
        authorize Attendant
        scope = policy_scope(Attendant).kept.includes(*INCLUDES)
        scope = scope.where(kind: params[:kind]) if Attendant::KINDS.include?(params[:kind])
        render_page scope.ransack(ransack_params).result.order(:name, :id), AttendantBlueprint
      end

      def show
        authorize @attendant
        render_attendant
      end

      def create
        @attendant = authorize Attendant.new(permitted_attributes(Attendant))
        @attendant.save!
        render_attendant status: :created
      end

      def update
        authorize @attendant
        @attendant.update!(permitted_attributes(@attendant))
        render_attendant
      end

      def destroy
        authorize(@attendant).discard!
        head :no_content
      end

      # POST /attendants/:id/files { kind: nric | licence | other, file }
      def add_file
        authorize @attendant, :files?
        kind = params.require(:kind).to_s
        unless Attendant::FILE_ROLES.key?(kind)
          raise ApplicationService::Error.new("Pick the kind of file: nric, licence or other", code: "invalid", field: "kind")
        end
        nric_allowed! if kind == "nric"
        @attendant.files_of(kind).create!(file: params.require(:file))
        render_attendant status: :created
      end

      # DELETE /attendants/:id/files/:file_id
      def remove_file
        authorize @attendant, :files?
        file = attendant_file
        nric_allowed! if file.role == "nric"
        file.destroy!
        render_attendant
      end

      # POST /attendants/:id/files/:file_id/link → { url, expires_at }. NRIC: 5 minutes, written to the access log.
      def file_link
        authorize @attendant, :link?
        file = attendant_file
        if file.sensitive?
          nric_allowed!
          FileAccessLog.create!(attachment: file, user: current_user, event: "link", at: Time.current)
        end
        render json: { data: { id: file.id, url: file.decorate.file_url(:file), expires_at: Download.ttl_for(file).from_now } }
      end

      private

      def set_attendant
        @attendant = policy_scope(Attendant).kept.includes(*INCLUDES).find(params[:id])
      end

      def attendant_file
        Attachment.where(attachable: @attendant, role: Attendant::FILE_ROLES.keys).find(params[:file_id])
      end

      def nric_allowed!
        return if policy(@attendant).nric?

        raise ApplicationService::Forbidden.new("NRIC files are turned off for this company. Ask Convoy to turn them on", code: "nric_files_off") unless @attendant.company_nric_files?

        raise Pundit::NotAuthorizedError
      end

      def render_attendant(status: :ok)
        @attendant = Attendant.includes(*INCLUDES).find(@attendant.id) unless action_name == "show"
        render_data @attendant, AttendantBlueprint, view: :full, nric: policy(@attendant).nric?, status:
      end
    end
  end
end
