# A draft laid over Live on its date (logic/plan.js place / since / changes): where each fixed item goes, what the draft changes,
# what changed in Live since the draft's base, and the default drivers. Pure (reads the draft's rows and the Live items given).
#   state = FleetPlan::DraftState.new(draft, live_items)   # live_items: FleetPlan::Live.call(date: draft.effective_from, ...)
#   state.place!                    sets each item's vehicle_id to the draft's bus (live_vehicle_id + moved kept on the item)
#   state.changes                   [Change] items the draft puts on another bus than Live has now (a move back is no change)
#   state.since                     { moved: [Since], added: [item], removed: [row] } Live vs the draft's base
#   state.drivers(current)          { vehicle_id => driver_id } current (Home.default_drivers ids) with the draft's changes
#   state.driver_changes(current)   [DriverChange] incl. a driver moved off another bus (implied: that bus is left with none)
module FleetPlan
  class DraftState
    Change = Data.define(:item, :from, :to) do
      def key = item.key
    end
    Since = Data.define(:item, :row, :from, :to) do
      def key = item.key
    end
    DriverChange = Data.define(:vehicle_id, :from, :to, :implied)

    attr_reader :draft, :rows, :live

    def initialize(draft, items)
      @draft = draft
      @rows = draft.items.to_a.index_by(&:item_key)
      @items = items.reject(&:one_off)
      @live = @items.to_h { [ it.key, it.vehicle_id ] }
    end

    # The draft's bus for an item: its move, else Live.
    def vehicle_for(key)
      row = @rows[key]
      row&.moved ? row.vehicle_id : @live[key]
    end

    def place!
      @items.each do |item|
        item.live_vehicle_id = @live[item.key]
        item.vehicle_id = vehicle_for(item.key)
        item.moved = item.vehicle_id != item.live_vehicle_id
      end
      self
    end

    def changes
      @items.filter_map do |item|
        to = vehicle_for(item.key)
        Change.new(item:, from: @live[item.key], to:) if to != @live[item.key]
      end
    end

    def since
      moved = @items.filter_map do |item|
        row = @rows[item.key] or next
        Since.new(item:, row:, from: row.base_vehicle_id, to: @live[item.key]) if row.base_vehicle_id != @live[item.key]
      end
      { moved:, added: @items.reject { @rows.key?(it.key) }, removed: @rows.values.reject { @live.key?(it.item_key) } }
    end

    def since_count = since.values.sum(&:size)

    def drivers(current)
      changes = driver_changes(current)
      current.merge(changes.to_h { [ it.vehicle_id, it.to ] })
    end

    def driver_changes(current)
      explicit = draft.drivers.to_a.reject { it.driver_id == current[it.vehicle_id] }
      set = draft.drivers.to_a.to_h { [ it.vehicle_id, it.driver_id ] }
      taken = set.values.compact.to_set
      implied = current.filter_map do |vehicle_id, driver_id|
        DriverChange.new(vehicle_id:, from: driver_id, to: nil, implied: true) if driver_id && taken.include?(driver_id) && !set.key?(vehicle_id)
      end
      explicit.map { DriverChange.new(vehicle_id: it.vehicle_id, from: current[it.vehicle_id], to: it.driver_id, implied: false) } + implied
    end
  end
end
