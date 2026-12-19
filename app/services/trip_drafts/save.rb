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
      raise Error.new("Nothing to save yet", code: "empty_draft") if creating && !TripDraft.worth_keeping?(@form)
      raise Error.new("Too many unfinished trips: delete one first", code: "too_many_drafts") if creating && too_many?

      @draft.form = @form
      @draft.summarize!
      @draft.first_saved_at ||= Time.current
      raise Error.new("The form is too big (200 KB at most)", code: "form_too_big") unless @draft.save
      @draft
    rescue ActiveRecord::RecordNotUnique
      raise Error.new("This draft id is already used", code: "id_taken")
    end

    private

    def too_many? = TripDraft.where(user_id: @draft.user_id).count >= TripDraft::MAX_PER_USER
  end
end
