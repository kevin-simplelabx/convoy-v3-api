# A saved plan version as a read-only board (View in Version History): an Unassigned column, then a column per bus that carried an
# item or had a default driver in the snapshot (own buses by their manual order, then operator buses by plate), each with its
# default driver, cards and revenue a month. The snapshot keeps revenue, not costs, so there are no cost parts or gaps: Compare with
# Live (Versions::Compare) is the way to see what changed since. Reads only the version's rows.
#   FleetPlan::Versions::Board.call(version:) → Hash (the `data` of GET /fleet_plan/versions/:id)
module FleetPlan
  module Versions
    class Board < ApplicationService
      def initialize(version:)
        @version = version
      end

      def call
        items = @version.items.order(:starts, :ends, :id).to_a
        drivers = @version.drivers.includes(driver: :kyc_profile).index_by(&:vehicle_id)
        vehicles = Vehicle.where(id: items.filter_map(&:vehicle_id) | drivers.keys).includes(:operator, :plan_goal, :vehicle_team).to_a
        by_bus = items.group_by(&:vehicle_id)
        columns = [ unassigned(by_bus[nil]), *vehicles.sort_by { [ it.own? ? 0 : 1, it.plan_goal&.position || Float::INFINITY, it.plate ] }.map { column(it, by_bus[it.id], drivers[it.id]) } ]
        { version: FleetPlanVersionBlueprint.render_as_hash(@version), read_only: true, columns:, cards: items.map { card(it) },
          totals: { cards: items.size, revenue: items.sum(0.to_d, &:monthly_price).round(2), unassigned: by_bus[nil]&.size || 0 } }
      end

      private

      def unassigned(list) = { id: nil, unassigned: true, card_keys: keys(list), revenue: revenue(list) }

      def column(vehicle, list, driver)
        d = driver&.driver
        { id: vehicle.id, unassigned: false, plate: vehicle.plate, seats: vehicle.seats, **FleetPlan.filter_fields(vehicle), below_break_even: nil, make: vehicle.make, model: vehicle.model,
          ownership: vehicle.own? ? "own" : "operator", archived: vehicle.discarded?, operator: vehicle.operator&.slice(:id, :name),
          driver: d && { id: d.id, name: d.name }, card_keys: keys(list), revenue: revenue(list) }
      end

      def card(item)
        ids = Live.parse_key(item.item_key) || {}
        { key: item.item_key, title: item.title, kind: item.kind, trip_id: ids[:trip_id], school_route_id: ids[:route_id],
          start: item.starts, end: item.ends, start_hm: Clock.hm(item.starts), end_hm: Clock.hm(item.ends),
          vehicle_id: item.vehicle_id, revenue_month: item.monthly_price, pax: item.pax }
      end

      def keys(list) = (list || []).map(&:item_key)
      def revenue(list) = (list || []).sum(0.to_d, &:monthly_price).round(2)
    end
  end
end
