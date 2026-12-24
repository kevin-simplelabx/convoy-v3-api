# Live changed since this draft > Review: one decision on one change (logic/mixins/plan.js pnSince).
#   keep   (a moved item) Keep My Plan: the draft keeps the bus it had (its move, or the base bus as a move) over the new Live
#   take   (a moved item) Take Live: the draft's move is dropped, the item follows Live
#   add    (a new fixed item in Live) Add to Draft
#   noted  (an item no longer in Live) Noted: its row is removed
# Each one takes Live now as the item's base, so the change leaves the list.
module FleetPlan
  module Drafts
    class Review < ApplicationService
      DECISIONS = %w[keep take add noted].freeze

      def initialize(draft:, key:, decision:, lock_version: nil, now: Time.current)
        @draft = draft
        @key = key.to_s
        @decision = decision.to_s
        @lock_version = lock_version
        @now = now
      end

      def call
        raise Error.new("Choose Keep My Plan, Take Live, Add to Draft or Noted", field: :decision) unless DECISIONS.include?(@decision)

        FleetPlanDraft.transaction do
          Drafts.lock!(@draft, @lock_version)
          state = DraftState.new(@draft, Drafts.live(@draft))
          since = state.since
          case @decision
          when "keep", "take" then decide_moved(since[:moved].find { it.key == @key })
          when "add" then add(since[:added].find { it.key == @key })
          else note(since[:removed].find { it.item_key == @key })
          end
        end
      end

      private

      def not_listed! = raise(Error.new("This change is not in the list any more. Reload the review", code: "not_listed"))

      def decide_moved(change)
        not_listed! unless change
        row = change.row
        if @decision == "keep"
          to = row.moved ? row.vehicle_id : row.base_vehicle_id
          row.assign_attributes(moved: to != change.to, vehicle_id: to != change.to ? to : nil)
        else
          row.assign_attributes(moved: false, vehicle_id: nil)
        end
        row.update!(base_vehicle_id: change.to, based_at: @now, live_decision: @decision)
        row
      end

      def add(item)
        not_listed! unless item
        @draft.items.create!(company_id: @draft.company_id, item_key: item.key, base_vehicle_id: item.vehicle_id, based_at: @now, live_decision: "added")
      end

      def note(row)
        not_listed! unless row
        row.destroy!
      end
    end
  end
end
