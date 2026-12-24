# Edit Draft: name, note, Takes Effect On. A new date takes a new base from Live on that date (moves of items still in Live
# are kept; driver changes are kept).
module FleetPlan
  module Drafts
    class Update < ApplicationService
      def initialize(draft:, attributes:, lock_version: nil)
        @draft = draft
        @attrs = attributes.to_h.symbolize_keys
        @lock_version = lock_version
      end

      def call
        FleetPlanDraft.transaction do
          Drafts.lock!(@draft, @lock_version, touch: false)
          @draft.name = @attrs[:name].to_s.strip if @attrs.key?(:name)
          raise Error.new("Give the draft a name", field: :name) if @draft.name.blank?

          @draft.note = @attrs[:note].to_s.strip.presence if @attrs.key?(:note)
          date = @attrs.key?(:effective_from) ? Drafts.date!(@attrs[:effective_from]) : @draft.effective_from
          moved = date != @draft.effective_from
          @draft.effective_from = date
          @draft.changed? ? @draft.save! : @draft.touch
          Drafts.rebase!(@draft, Drafts.live(@draft)) if moved
          @draft
        end
      end
    end
  end
end
