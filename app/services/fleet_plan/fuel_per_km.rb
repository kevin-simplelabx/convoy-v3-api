# Energy cost per km of one bus (Plan's running cost): its own log from the last 90 days when it is good enough (3 or more fills,
# or charges for an electric bus, with an odometer reading, over 300 km or more), else the rate for its energy type and size in Plan's
# settings. Maintenance and tyres per km always come from the rate table. The log counts the cost of the entries after the first
# over the km between the first and the last odometer (the first fill only sets the starting point).
#   FleetPlan::FuelPerKm.call(vehicle:, config:, today:) → { energy_type:, energy_rate:, maintenance_rate:, source: log | rate, km:, fills: }
module FleetPlan
  class FuelPerKm < ApplicationService
    WINDOW_DAYS = 90
    MIN_FILLS = 3
    MIN_KM = 300

    # The energy type of a bus: its Energy Type (vehicle.fuel_type); not set = electric when its log has charging and no fuel, else diesel.
    def self.energy_type(vehicle)
      return Rules.energy(vehicle.fuel_type) if vehicle.fuel_type.present?

      type_from_kinds(FuelEntry.where(vehicle_id: vehicle.id).distinct.pluck(:kind))
    end

    # { vehicle_id => result } for many buses in two queries (a Plan board).
    def self.many(vehicles, config:, today: Date.current)
      ids = vehicles.map(&:id)
      entries = FuelEntry.where(vehicle_id: ids, date: (today - WINDOW_DAYS)..).where("odometer > 0").order(:odometer).group_by(&:vehicle_id)
      kinds = FuelEntry.where(vehicle_id: vehicles.reject { it.fuel_type.present? }.map(&:id)).distinct.pluck(:vehicle_id, :kind)
                       .group_by(&:first).transform_values { it.map(&:last) }
      vehicles.to_h do |v|
        type = v.fuel_type.present? ? Rules.energy(v.fuel_type) : type_from_kinds(kinds[v.id] || [])
        [ v.id, new(vehicle: v, config:, today:, entries: entries[v.id] || [], type:).call ]
      end
    end

    def self.type_from_kinds(kinds) = kinds.include?("elec") && (kinds - %w[elec def]).empty? ? "electric" : "diesel"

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
      own = own_log(type)
      { energy_type: type, energy_rate: own ? own[:rate] : table[:energy], maintenance_rate: table[:maintenance],
        source: own ? "log" : "rate", km: own&.dig(:km), fills: own&.dig(:fills) }
    end

    private

    def own_log(type)
      kinds = type == "electric" ? %w[elec] : %w[diesel petrol]
      entries = if @entries then @entries.select { kinds.include?(it.kind) }
      else FuelEntry.where(vehicle_id: @vehicle.id, kind: kinds, date: (@today - WINDOW_DAYS)..).where("odometer > 0").order(:odometer).to_a
      end
      return if entries.size < MIN_FILLS

      km = entries.last.odometer - entries.first.odometer
      cost = entries.drop(1).sum(&:cost)
      { rate: (cost / km).round(4), km:, fills: entries.size } if km >= MIN_KM && cost.positive?
    end
  end
end
