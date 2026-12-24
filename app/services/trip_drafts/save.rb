# Saves a New Trip form draft (V5-F3). A new draft needs something worth keeping (the prototype only starts one then); an
# existing draft keeps saving even when the form is emptied, as the prototype does. Rows are cheap, so the limits are small.
module TripDrafts
  class Save < ApplicationService
    def initialize(draft:, form:)
      @draft = draft
      @form = form
    end

    def call
      creating = @draft.new_record?
      raise Error.new("Nothing to save yet. Fill in part of the form first", code: "empty_draft") if creating && !TripDraft.worth_keeping?(@form)
      raise Error.new("You have too many unfinished trips. Delete one, then try again", code: "too_many_drafts") if creating && too_many?

      @draft.form = @form
      @draft.summarize!
      @draft.first_saved_at ||= Time.current
      raise Error.new("The unfinished trip is too big to save (200 KB at most). Shorten the notes or student lists", code: "form_too_big") unless @draft.save
      @draft
    rescue ActiveRecord::RecordNotUnique
      raise Error.new("This draft was already saved by another tab. Start the trip again", code: "id_taken")
    end

    private

    def too_many? = TripDraft.where(user_id: @draft.user_id).count >= TripDraft::MAX_PER_USER
  end
end
