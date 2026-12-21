# Loads the platform vehicle types from config/presets/vehicle_types.yml (seed 01, also run on production) and retires
# built-in types taken off the list (V6-A3: Double Decker `dd`). A retired type that a trip, booking, bus, type request
# or driver's Pay Rate Override uses stays as a custom type (Convoy Admin can remove it later); otherwise its rows that
# only offer or price it (rate cards, pay rate plans, Bookable Vehicles, turned-off flags) go and the type is deleted.
# Saved simulator templates on it lose their type. Safe to run again.
module VehicleTypes
  class SyncPreset < ApplicationService
    PRESET = Rails.root.join("config/presets/vehicle_types.yml")
    USES = [ TripVehicleRequirement, BookingTripVehicle, Vehicle, VehicleTypeRequest, DriverPayRateOverride ].freeze
    PRICES = [ RateCardRate, RateCardAmount, RateCardVehicleType, PayRate, PayRatePlanVehicleType, ClientBookableVehicleType, DisabledVehicleType ].freeze

    def initialize(list = YAML.load_file(PRESET))
      @list = list
    end

    # { kept: [keys kept as custom], removed: [keys deleted] }
    def call
      @list.each_with_index do |t, i|
        VehicleType.unscoped.find_or_initialize_by(key: t["key"])
                   .update!(name: t["name"], seats: t["seats"], min_seats: t["min"], vip: t["vip"] || false, body_seats: t["body"],
                            tyre_layout: t["tyres"], position: i, custom: false)
      end
      gone = VehicleType.unscoped.where(custom: false).where.not(key: @list.pluck("key")).to_a
      ActsAsTenant.without_tenant do
        gone.partition { used?(it) }.then do |kept, removed|
          kept.each { it.update!(custom: true) }
          removed.each { remove(it) }
          { kept: kept.map(&:key), removed: removed.map(&:key) }
        end
      end
    end

    private

    def used?(type) = USES.any? { it.unscoped.exists?(vehicle_type_id: type.id) }

    def remove(type)
      VehicleType.transaction do
        PRICES.each { it.unscoped.where(vehicle_type_id: type.id).delete_all }
        PaySimulatorTemplate.unscoped.where(vehicle_type_id: type.id).update_all(vehicle_type_id: nil) # rubocop:disable Rails/SkipsModelValidations
        type.destroy!
      end
    end
  end
end
