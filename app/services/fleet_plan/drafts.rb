# Plan drafts (V4-F3): helpers shared by the draft services (FleetPlan::Drafts::*), FleetPlan::Apply and the board.
module FleetPlan
  module Drafts
    module_function

    # A draft takes effect from today up to two years ahead (the board's range).
    def date!(value, today: Date.current)
      date = value.is_a?(Date) ? value : Date.iso8601(value.to_s)
      raise date_error("Pick the date it takes effect, from today on") if date < today
      raise date_error("Pick a date up to two years ahead") if date > today + 2.years

      date
    rescue Date::Error
      raise date_error("Pick the date it takes effect (YYYY-MM-DD)")
    end

    def date_error(message) = ApplicationService::Error.new(message, field: :effective_from)

    # Every change to a draft: refused once applied; checks the version sent (409) and counts it up by one. touch: false = the
    # caller saves the draft itself (one save, so still one step).
    def lock!(draft, lock_version, touch: true)
      raise ApplicationService::Error.new("This draft is applied. It can't change any more", code: "applied") if draft.applied?

      draft.lock_version = lock_version.to_i if lock_version.present?
      draft.touch if touch
    end

    def live(draft, money: false) = Live.call(date: draft.effective_from, money:)

    # The draft's base = Live now (one row per fixed item). Moves are kept for items still in Live (moves: { key => vehicle_id },
    # default the draft's own); a move onto the bus Live has is no move.
    def rebase!(draft, items, moves: nil, now: Time.current)
      moves ||= draft.items.where(moved: true).pluck(:item_key, :vehicle_id).to_h
      draft.items.delete_all
      rows = items.reject(&:one_off).map do |item|
        moved = moves.key?(item.key) && moves[item.key] != item.vehicle_id
        { company_id: draft.company_id, fleet_plan_draft_id: draft.id, item_key: item.key, base_vehicle_id: item.vehicle_id, based_at: now,
          moved:, vehicle_id: moved ? moves[item.key] : nil, created_at: now, updated_at: now }
      end
      FleetPlanDraftItem.insert_all!(rows) if rows.any?
      draft.items.reset
    end
  end
end
