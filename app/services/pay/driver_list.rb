# HR > Drivers (and the driver lists of Earnings and Points): active own drivers with their bus today and its vehicle
# type (picked on the bus, else suggested from its seats: VehicleTypes::ForVehicle), age, the pay scheme and Pay Rate Override in force today, and a warning when the scheme's rate plan
# has no rate for the type that pays today's jobs (the override's type when it pays `as`, else the bus's).
module Pay
  class DriverList < ApplicationService
    def initialize(drivers:, date: Date.current)
      @drivers = drivers.to_a
      @date = date
    end

    def call
      ids = @drivers.map(&:id)
      buses = VehicleDriverSchedule.current_on(@date).where(driver_id: ids).includes(vehicle: :vehicle_type).index_by(&:driver_id)
      schemes = DriverPayScheme.on(@date).where(driver_id: ids).includes(pay_scheme: { rate_plan: { periods: :rates } }).index_by(&:driver_id)
      with_rows = DriverPayScheme.where(driver_id: ids).distinct.pluck(:driver_id).to_set
      overrides = DriverPayRateOverride.on(@date).where(driver_id: ids).includes(:vehicle_type).index_by(&:driver_id)
      types = VehicleTypes::ForVehicle.types
      default = PayScheme.kept.includes(rate_plan: { periods: :rates }).find_by(is_default: true)

      @drivers.map do |d|
        bus = buses[d.id]&.vehicle
        scheme = with_rows.include?(d.id) ? schemes[d.id]&.pay_scheme : default
        bus_type = VehicleTypes::ForVehicle.type_of(bus, types)
        override = overrides[d.id]
        paying = override && !override.at_least? ? override.vehicle_type_id : bus_type&.id
        { driver: d, vehicle: bus, scheme:, vehicle_type: bus_type, override:, warning: Pay::DriverList.rate_warning(scheme, paying) }
      end
    end

    # { plan { id, name }, scheme { id, name }, vehicle_type { id, name } } when the scheme's rate plan has no rates for
    # the type (its jobs are paid S$0), else nil.
    def self.missing_rate(scheme, type_id)
      plan = scheme&.rate_plan
      return nil if plan.nil? || type_id.nil?
      return nil if plan.periods.any? { |p| p.rates.any? { |r| r.vehicle_type_id == type_id && r.per_trip } }

      type = VehicleType.find(type_id)
      { plan: { id: plan.id, name: plan.name }, scheme: { id: scheme.id, name: scheme.name }, vehicle_type: { id: type.id, name: type.name } }
    end

    # "Rate plan Standard of Basic + Trips has no rates for Coach, so these jobs are paid S$0"
    def self.rate_warning(scheme, type_id) = missing_rate(scheme, type_id)&.then { |m| warning_text(m) }

    # A new assignment starts today, or the day after the latest start when that is today or later (one a day).
    def self.next_start(rows, today = Date.current)
      last = rows.map(&:starts_on).max
      last && last >= today ? last + 1 : today
    end

    def self.warning_text(m) = "Rate plan #{m[:plan][:name]} of #{m[:scheme][:name]} has no rates for #{m[:vehicle_type][:name]}, so these jobs are paid S$0"
  end
end
