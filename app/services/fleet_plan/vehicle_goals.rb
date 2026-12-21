# Goals for <plate> (GET /fleet_plan/vehicles/:id/goals): what is set on the bus and what counts: target, stretch, its fixed costs a
# month line by line and its energy / maintenance per km, each with where the figure came from (records first, the standard as the
# backup; source / reason / band / note as the board's break-even breakdown) and `records_summary`. No km here (no plan day), so the
# per-km lines carry the rate and its `note` says only where it came from.
module FleetPlan
  class VehicleGoals < ApplicationService
    def initialize(vehicle:, today: Date.current)
      @vehicle = vehicle
      @today = today
    end

    def call
      config = FleetPlanSetting.current.config
      goal = @vehicle.plan_goal
      seats = @vehicle.seats
      fixed = Rules.fixed_standard(config, goal, seats, records: FixedFromRecords.call(vehicle: @vehicle, today: @today), rental: @vehicle.rented?)
      lines = CostLines.fixed(fixed, @vehicle.plate)
      energy = FuelPerKm.many([ @vehicle ], config:, today: @today).fetch(@vehicle.id)
      maintenance = MaintenancePerKm.many([ @vehicle ], config:, today: @today, energy_types: { @vehicle.id => energy[:energy_type] }).fetch(@vehicle.id)
      per_km = { energy: energy.except(:km).merge(km_window: energy[:km], note: CostLines.energy_why(energy)),
                 maintenance: maintenance.except(:km).merge(km_window: maintenance[:km], note: CostLines.maintenance_why(maintenance, energy[:energy_type])) }
      band = Rules.size(seats)
      { vehicle_id: @vehicle.id, plate: @vehicle.plate, seats:, size: band, size_label: SIZE_BANDS[band][:label],
        own: { target: goal&.target, stretch_pct: goal&.stretch_pct, fixed_monthly: goal&.fixed_monthly, position: goal&.position },
        target: Rules.target(config, goal, seats), stretch: Rules.stretch(config, goal, seats), stretch_pct: goal&.stretch_pct || config.stretch_pct,
        fixed: fixed.merge(parts: lines), per_km:,
        records_summary: CostLines.records_summary(lines + per_km.values) }
    end
  end
end
