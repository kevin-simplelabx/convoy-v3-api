# New Trip form drafts of the signed-in user (V5-F3). The client makes the uuid; PUT creates or replaces the draft.
# A draft goes when its trip is created (POST /trips { trip_draft_id }) or on DELETE; it never expires.
module Api
  module V1
    class TripDraftsController < BaseController
      # GET /trip_drafts — own drafts, newest first, summary only (no form).
      def index
        authorize TripDraft
        render_list policy_scope(TripDraft).newest_first, TripDraftBlueprint
      end

      # GET /trip_drafts/:id — with the form.
      def show
        render_data authorize(find), TripDraftBlueprint, view: :full
      end

      # PUT /trip_drafts/:id { form: {...} } — 201 the first time, 200 after. 422: empty_draft, form_too_big, too_many_drafts, id_taken.
      def update
        draft = find_or_build
        authorize draft, draft.new_record? ? :create? : :update?
        TripDrafts::Save.call(draft:, form: form_param)
        render_data draft, TripDraftBlueprint, view: :full, status: draft.previously_new_record? ? :created : :ok
      end

      def destroy
        authorize(find).destroy!
        head :no_content
      end

      private

      def find = policy_scope(TripDraft).find(params[:id])

      def find_or_build
        raise ActiveRecord::RecordNotFound unless params[:id].match?(TripDraft::UUID)

        policy_scope(TripDraft).find_by(id: params[:id]) || TripDraft.new(id: params[:id], user: current_user, company: current_company)
      end

      def form_param = params.require(:draft).permit(form: {}).fetch(:form, {}).to_h
    end
  end
end
