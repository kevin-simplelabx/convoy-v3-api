# Live changed since this draft (n) > Review: each fixed item whose bus in Live is not the draft's base any more (moved), new fixed
# items (added) and items no longer in Live (removed), with where the change came from (`origin`):
#   scheduler   a From This Date On move / Assign page (the assignment's author), or an edit of the trip (its last audit)
#   school_bus  a regular bus change of the route (its author)
#   plan        written by applying (or approving) another draft: { draft: { id, name } }
module FleetPlan
  module Drafts
    class LiveChanges < ApplicationService
      def initialize(draft:)
        @draft = draft
      end

      def call
        items = Drafts.live(@draft)
        since = DraftState.new(@draft, items).since
        rows = since[:moved].map { moved(it) } + since[:added].map { added(it) } + since[:removed].map { removed(it) }
        fill_people(rows)
        rows
      end

      private

      def moved(change)
        row = change.row
        item_json(change.item).merge(change: "moved", base_vehicle: vehicle(change.from), live_vehicle: vehicle(change.to),
                                     draft_vehicle: row.moved ? vehicle(row.vehicle_id) : nil, draft_moved: row.moved,
                                     origin: origin(change.item, row.based_at))
      end

      def added(item)
        item_json(item).merge(change: "added", base_vehicle: nil, live_vehicle: vehicle(item.vehicle_id), draft_vehicle: nil, draft_moved: false,
                              origin: item.trip ? { from: "scheduler", by_id: item.trip.created_by_id, at: item.trip.created_at } : { from: "school_bus" })
      end

      def removed(row)
        parts = Live.parse_key(row.item_key) || {}
        record = parts[:route_id] ? SchoolRoute.find_by(id: parts[:route_id]) : Trip.find_by(id: parts[:trip_id])
        { key: row.item_key, source: parts[:route_id] ? "route" : "trip", title: record&.title || (parts[:route_id] ? "A school route" : "A trip"),
          kind: parts[:route_id] ? "school_bus" : record&.kind, change: "removed", base_vehicle: vehicle(row.base_vehicle_id), live_vehicle: nil,
          draft_vehicle: nil, draft_moved: row.moved, origin: nil }
      end

      def item_json(item)
        { key: item.key, source: item.source, title: item.title, kind: item.kind, kind_name: item.kind_name,
          trip_id: item.trip&.id, school_route_id: item.route&.id, start_hm: Clock.hm(item.start), end_hm: Clock.hm(item.finish) }
      end

      # The latest write after the item's base was taken.
      def origin(item, since)
        if item.route
          change = item.route.vehicle_changes.select { it.created_at > since }.max_by(&:created_at)
          return { from: "school_bus" } unless change

          return from_draft(change.fleet_plan_draft_id, change.created_by_id, change.created_at)
        end

        a = item.trip.assignments.select { it.created_at > since && it.covers?(item.row.trip_run_id, item.slot_no) }.max_by(&:created_at)
        return from_draft(a.fleet_plan_draft_id, a.created_by_id, a.created_at) if a

        audit = Audited::Audit.where(auditable: item.trip).or(Audited::Audit.where(associated: item.trip)).where(created_at: since..).order(:created_at).last
        { from: "scheduler", by_id: audit&.user_id, at: audit&.created_at }
      end

      def from_draft(draft_id, by_id, at)
        return { from: "scheduler", by_id:, at: } unless draft_id

        { from: "plan", by_id:, at:, draft: drafts[draft_id] }
      end

      def drafts = @drafts ||= FleetPlanDraft.pluck(:id, :name).to_h { |id, name| [ id, { id:, name: } ] }

      def vehicle(id)
        return nil unless id

        v = (@vehicles ||= {})[id] ||= Vehicle.find_by(id:)
        v && { id: v.id, plate: v.plate }
      end

      # by_id → by { id, name } in one query; removed rows have no origin.
      def fill_people(rows)
        users = User.where(id: rows.filter_map { it.dig(:origin, :by_id) }).index_by(&:id)
        rows.each do |r|
          next unless r[:origin]

          by = users[r[:origin].delete(:by_id)]
          r[:origin][:by] = by && { id: by.id, name: by.name }
        end
      end
    end
  end
end
