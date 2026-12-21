# Energy cost per km of one bus (Plan's running cost), records first (19/12/2026, prototype pnFuelKm): its own log from the last 90
# days when Use Records is on for energy and the log is good enough (3 or more fills, or charges for an electric bus, with an
# odometer reading, over 500 km or more and a cost), else the standard rate for its energy type and size in Plan's settings. The log
# counts the cost of the entries after the first over the km between the first and the last odometer (the first fill only sets
# the starting point). Maintenance per km is FleetPlan::MaintenancePerKm.
#   FleetPlan::FuelPerKm.call(vehicle:, config:, today:)
#   → { energy_type:, rate:, source: records | standard, reason: nil | records_off | not_enough_records, band:, km:, fills:, window_days: 90 }
module FleetPlan
  class FuelPerKm < ApplicationService
    WINDOW_DAYS = ENERGY_RECORDS[:days]
    MIN_FILLS = ENERGY_RECORDS[:min_entries]
    MIN_KM = ENERGY_RECORDS[:min_km]

    # The energy type of a bus: its Energy Type (vehicle.fuel_type); not set = electric when its log has charging and no fuel, else diesel.
    def self.energy_type(vehicle)
      return Rules.energy(vehicle.fuel_type) if vehicle.fuel_type.present?

      type_from_kinds(FuelEntry.where(vehicle_id: vehicle.id).distinct.pluck(:kind))
    end

    # { vehicle_id => result } for many buses in two queries (a Plan board); the log is not read when Use Records is off.
    def self.many(vehicles, config:, today: Date.current)
      ids = vehicles.map(&:id)
      entries = config.use_records_energy ? log(ids, today).group_by(&:vehicle_id) : {}
      kinds = FuelEntry.where(vehicle_id: vehicles.reject { it.fuel_type.present? }.map(&:id)).distinct.pluck(:vehicle_id, :kind)
                       .group_by(&:first).transform_values { it.map(&:last) }
      vehicles.to_h do |v|
        type = v.fuel_type.present? ? Rules.energy(v.fuel_type) : type_from_kinds(kinds[v.id] || [])
        [ v.id, new(vehicle: v, config:, today:, entries: entries[v.id] || [], type:).call ]
      end
    end

    def self.type_from_kinds(kinds) = kinds.include?("elec") && (kinds - %w[elec def]).empty? ? "electric" : "diesel"

    # Fills and charges with an odometer in the window (AdBlue never counts), lowest odometer first.
    def self.log(vehicle_ids, today)
      FuelEntry.where(vehicle_id: vehicle_ids, date: (today - WINDOW_DAYS)..).where.not(kind: "def").where("odometer > 0").order(:odometer).to_a
    end

    # entries / type: already loaded (many); else read here.
    def initialize(vehicle:, config:, today: Date.current, entries: nil, type: nil)
      @vehicle = vehicle
      @config = config
      @today = today
      @entries = entries
      @type = type
    end

    def call
      type = @type || self.class.energy_type(@vehicle)
      table = Rules.per_km(@config, type, @vehicle.seats)
      own = own_log(type) if @config.use_records_energy
      reason = if own then nil elsif @config.use_records_energy then "not_enough_records" else "records_off" end
      { energy_type: type, rate: own ? own[:rate] : table[:energy], source: own ? "records" : "standard", reason:, band: table[:band],
        km: own&.dig(:km), fills: own&.dig(:fills), window_days: WINDOW_DAYS }
    end

    private

    # Electric buses count charging only; any other bus every fill but charging.
    def own_log(type)
      entries = (@entries || self.class.log([ @vehicle.id ], @today)).select { (it.kind == "elec") == (type == "electric") }
      return if entries.size < MIN_FILLS

      km = entries.last.odometer - entries.first.odometer
      cost = entries.drop(1).sum(&:cost)
      { rate: (cost / km).round(4), km:, fills: entries.size } if km >= MIN_KM && cost.positive?
    end
  end
end
