# Where an own bus starts and ends its day on a date (Plan's first and last legs): the default driver's parking place in use that
# day, else the bus's own depot, else the company depot (Plan > Goals and Costs). Operator buses have none (the operator decides),
# so they get nil. A place with no map pin is still returned (`pinned?` false): its distances are not counted.
#   FleetPlan::Home.call(vehicle:, date:)   → Place or nil
#   FleetPlan::Home.many(vehicles, date)    → { vehicle_id => Place or nil } in a few queries (a Plan board)
module FleetPlan
  class Home < ApplicationService
    # source: driver | vehicle | company. who: the driver's name / "Depot" / "Company depot"; label: how the screen names it
    # ("Alex's parking": the name in brackets when the driver's name has one, else the name; "Depot"; "Company depot"); driver_id: whose parking it is (source driver).
    Place = Data.define(:source, :who, :label, :address, :lat, :lng, :starts_on, :driver_id) do
      def pinned? = !lat.nil? && !lng.nil?
      def point = pinned? ? [ lat.to_f, lng.to_f ] : nil
    end

    # drivers: { vehicle_id => Driver } already worked out (Home.default_drivers), else read here.
    def self.many(vehicles, date, drivers: nil) = new(vehicle: nil, date:, vehicles:, drivers:).call_many

    # The driver in force on the date on each bus (the latest schedule that has started, as Vehicle#default_driver_on), in two queries.
    def self.default_drivers(vehicles, date)
      latest = VehicleDriverSchedule.where(vehicle_id: vehicles.map(&:id), starts_on: ..date).order(:starts_on, :start_time).group_by(&:vehicle_id).transform_values(&:last)
      drivers = Driver.includes(:kyc_profile).where(id: latest.values.filter_map(&:driver_id)).index_by(&:id)
      latest.transform_values { drivers[it.driver_id] }.compact
    end

    def initialize(vehicle:, date:, vehicles: nil, drivers: nil)
      @vehicles = vehicles || [ vehicle ]
      @date = date
      @drivers = drivers
    end

    def call = call_many.values.first

    def call_many
      own = @vehicles.select(&:own?)
      driver_of = @drivers || self.class.default_drivers(own, @date)
      parkings = DriverParking.where(driver_id: driver_of.values.map(&:id), starts_on: ..@date).order(:starts_on).group_by(&:driver_id).transform_values(&:last)
      depots = VehicleDepot.where(vehicle_id: own.map(&:id), starts_on: ..@date).order(:starts_on).group_by(&:vehicle_id).transform_values(&:last)
      company = company_depot
      @vehicles.to_h do |v|
        next [ v.id, nil ] unless v.own?

        driver = driver_of[v.id]
        parking = driver && parkings[driver.id]
        place = if parking then from_parking(parking, driver)
        elsif depots[v.id] then from_depot(depots[v.id])
        else company
        end
        [ v.id, place ]
      end
    end

    private

    def from_parking(parking, driver)
      Place.new(source: "driver", who: driver.name, label: "#{driver.name[/\(([^)]+)\)/, 1] || driver.name}'s parking", address: parking.address,
                lat: parking.lat, lng: parking.lng, starts_on: parking.starts_on, driver_id: driver.id)
    end

    def from_depot(depot)
      Place.new(source: "vehicle", who: "Depot", label: "Depot", address: depot.address, lat: depot.lat, lng: depot.lng, starts_on: depot.starts_on, driver_id: nil)
    end

    def company_depot
      company = ActsAsTenant.current_tenant
      return if company.nil? || company.depot_address.blank?

      Place.new(source: "company", who: "Company depot", label: "Company depot", address: company.depot_address, lat: company.depot_lat, lng: company.depot_lng,
                starts_on: nil, driver_id: nil)
    end
  end
end
