# Compare with Live for a saved version: the version against Live now on the version's date. Items on another bus (`moved`),
# items only in the version (`removed`: the trip ended or was cancelled since), items only in Live (`added`), default drivers that
# differ, and revenue a month gained or lost per bus going from the version to Live now. Live is worked out as for the board
# (FleetPlan::Live, layers 1–2), so a date in the past compares with the pattern as it stands today.
#   FleetPlan::Versions::Compare.call(version:) → Hash
module FleetPlan
  module Versions
    class Compare < ApplicationService
      def initialize(version:)
        @version = version
      end

      def call
        live = Live.call(date: @version.date).index_by(&:key)
        saved = @version.items.index_by(&:item_key)
        moved, added, removed = [], [], []
        saved.each do |key, item|
          now = live[key]
          if now.nil? then removed << { item:, from: item.vehicle_id, to: nil }
          elsif now.vehicle_id != item.vehicle_id then moved << { item:, from: item.vehicle_id, to: now.vehicle_id, revenue: now.month&.dig(:revenue) || item.monthly_price }
          end
        end
        live.each { |key, now| added << { live: now, to: now.vehicle_id } unless saved.key?(key) }
        drivers = driver_changes
        load_names(moved, added, removed, drivers)
        { version_id: @version.id, date: @version.date, today: Date.current,
          moved: moved.map { move(it) }, added: added.map { add(it) }, removed: removed.map { remove(it) },
          drivers: drivers.map { driver(it) }, buses: buses(saved, live),
          counts: { moved: moved.size, added: added.size, removed: removed.size, drivers: drivers.size, same: saved.size - moved.size - removed.size } }
      end

      private

      DriverChange = Data.define(:vehicle_id, :from, :to)

      def driver_changes
        saved = @version.drivers.to_h { [ it.vehicle_id, it.driver_id ] }
        buses = Vehicle.kept.own.where(id: saved.keys).to_a
        now = Home.default_drivers(buses, @version.date).transform_values(&:id)
        buses.filter_map { DriverChange.new(it.id, saved[it.id], now[it.id]) if saved[it.id] != now[it.id] }
      end

      def load_names(moved, added, removed, drivers)
        ids = (moved + added + removed).flat_map { [ it[:from], it[:to] ] } + drivers.map(&:vehicle_id)
        @vehicles = Vehicle.includes(:operator).where(id: ids.compact.uniq).index_by(&:id)
        @drivers = Driver.where(id: drivers.flat_map { [ it.from, it.to ] }.compact.uniq).index_by(&:id)
      end

      def vehicle(id)
        v = id && @vehicles[id]
        v && { id: v.id, plate: v.plate, ownership: v.own? ? "own" : "operator", operator: v.operator&.name }
      end

      def move(row)
        i = row[:item]
        { key: i.item_key, title: i.title, kind: i.kind, start_hm: Clock.hm(i.starts), end_hm: Clock.hm(i.ends),
          from: vehicle(row[:from]), to: vehicle(row[:to]), revenue_month: row[:revenue] }
      end

      def add(row)
        l = row[:live]
        { key: l.key, title: l.title, kind: l.kind, start_hm: Clock.hm(l.start), end_hm: Clock.hm(l.finish), to: vehicle(row[:to]), revenue_month: l.month&.dig(:revenue) }
      end

      def remove(row)
        i = row[:item]
        { key: i.item_key, title: i.title, kind: i.kind, start_hm: Clock.hm(i.starts), end_hm: Clock.hm(i.ends), from: vehicle(row[:from]), revenue_month: i.monthly_price }
      end

      def driver(change)
        person = ->(id) { (d = id && @drivers[id]) ? { id: d.id, name: d.name } : nil }
        { vehicle: vehicle(change.vehicle_id)&.slice(:id, :plate), from: person.(change.from), to: person.(change.to) }
      end

      # Revenue a month per bus: in the version, in Live now, and the change (Live − version), only where it differs.
      def buses(saved, live)
        was = saved.values.group_by(&:vehicle_id).transform_values { |l| l.sum(0.to_d, &:monthly_price) }
        now = live.values.group_by(&:vehicle_id).transform_values { |l| l.sum(0.to_d) { it.month&.dig(:revenue).to_d } }
        ids = (was.keys | now.keys)
        @vehicles.merge!(Vehicle.includes(:operator).where(id: ids.compact - @vehicles.keys).index_by(&:id))
        ids.filter_map do |id|
          change = (now[id] || 0).to_d - (was[id] || 0).to_d
          next if change.abs < 0.005

          { vehicle: vehicle(id), version_revenue: (was[id] || 0).to_d.round(2), live_revenue: (now[id] || 0).to_d.round(2), revenue_change: change.round(2) }
        end
      end
    end
  end
end
