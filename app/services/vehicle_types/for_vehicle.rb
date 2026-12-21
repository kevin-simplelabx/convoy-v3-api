# The one rule for a bus's vehicle type (prototype fleet.js vtSuggest / vtOf): the type picked on the bus, else the
# one suggested from its seats. Every place that matches a bus to a type uses it (driver pay, dry runs, Plan's
# unconfirmed trips, tyre layout, Vehicle Types counts). Load the types once per request with `.types` and pass them in.
module VehicleTypes
  module ForVehicle
    module_function

    # The company's turned-on types, in list order. A picked type stays on its bus even when turned off (`.of`).
    def types(company = ActsAsTenant.current_tenant) = VehicleType.enabled_for(company).to_a

    # The type for a number of seats among `types` (turned-on ones), never a VIP type: the same seats, else a range
    # holding them, else the smallest bigger one, else the biggest. nil when seats are unknown.
    def suggest(seats, types)
      n = seats.to_i
      return nil unless n.positive?

      list = types.reject(&:vip)
      list.find { it.seats == n } || list.find { it.min_seats && it.holds?(n) } ||
        list.select { it.seats >= n }.min_by(&:seats) || list.max_by(&:seats)
    end

    # [type, suggested?] of a bus: its picked type (even when turned off), else the suggestion ([nil, false] when none).
    def of(vehicle, types)
      return [ nil, false ] unless vehicle

      if vehicle.vehicle_type_id
        picked = types.find { it.id == vehicle.vehicle_type_id } || vehicle.vehicle_type
        return [ picked, false ] if picked
      end
      type = suggest(vehicle.seats, types)
      [ type, !type.nil? ]
    end

    def type_of(vehicle, types) = of(vehicle, types).first
  end
end
