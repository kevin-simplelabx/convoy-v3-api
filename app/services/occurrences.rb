# Occurrence engine: Generator (what the rows should be), Sync (write them), Partitions, Fleet; rules in .notes/domains/occurrences.md.
module Occurrences
  # Vehicle, its driver on the date (at the run's start minute), its operator and the operator cost when the bus is not ours
  # (the trip's budget for one run, Trip#run_operator_cost; a shuttle's per day / month budget is only a pre-fill, Q4).
  # `minutes` = the run's length, for a per hour budget (default: the trip's).
  def self.vehicle_attrs(fleet, trip, vehicle_id, date, minute = nil, minutes: nil)
    driver = vehicle_id && fleet.driver_on(vehicle_id, date, minute)
    {
      vehicle_id:, driver_id: driver.is_a?(Driver) ? driver.id : nil,
      operator_driver_id: driver.is_a?(OperatorDriver) ? driver.id : nil, operator_id: fleet.operator_of(vehicle_id),
      operator_cost: vehicle_id && trip && !fleet.own?(vehicle_id) ? trip.run_operator_cost(*minutes) : nil
    }
  end
end
