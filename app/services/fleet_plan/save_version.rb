# Saves Live on a date as a plan version (rows): every fixed item on its bus with its revenue a month, and the default driver of
# each own bus. Called by Apply (auto, with the draft) inside its transaction, after the writes; Save Version of Live is V4-F4.
module FleetPlan
  class SaveVersion < ApplicationService
    def initialize(name:, date:, user:, auto: false, draft: nil, now: Time.current)
      @name = name.to_s.strip.presence || "Version of #{date.iso8601}"
      @date = date
      @user = user
      @auto = auto
      @draft = draft
      @now = now
    end

    def call
      version = FleetPlanVersion.create!(name: @name.truncate(160), date: @date, auto: @auto, draft: @draft, created_by: @user)
      company_id = version.company_id
      items = Live.call(date: @date).map do |item|
        { company_id:, fleet_plan_version_id: version.id, item_key: item.key, title: item.title.to_s.truncate(255), kind: item.kind,
          starts: item.start, ends: item.finish, vehicle_id: item.vehicle_id, monthly_price: item.month&.dig(:revenue) || 0, pax: item.seats_needed,
          created_at: @now, updated_at: @now }
      end
      FleetPlanVersionItem.insert_all!(items) if items.any?
      buses = Vehicle.kept.own.to_a
      drivers = Home.default_drivers(buses, @date)
      rows = buses.map { { company_id:, fleet_plan_version_id: version.id, vehicle_id: it.id, driver_id: drivers[it.id]&.id, created_at: @now, updated_at: @now } }
      FleetPlanVersionDriver.insert_all!(rows) if rows.any?
      version
    end
  end
end
