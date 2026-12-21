# Maintenance cost per km of a bus from its own records (19/12/2026, prototype pnMntKm): the maintenance done in the last 6 months
# (182 days: completed visits, their line items with GST) over the km driven in them, from the highest odometer reading less the
# lowest (readings of those visits and of every fuel or charging entry in the window). Enough = 1+ completed visit, a cost above 0
# and 1,000+ km; else the standard rate for its energy type and size (also when Use Records is off for maintenance).
#   FleetPlan::MaintenancePerKm.many(vehicles, config:, energy_types:, today:) → { vehicle_id => { rate:, source: records | standard,
#     reason: nil | records_off | not_enough_records, band:, km:, visits:, window_days: 182 } }, three queries for all buses.
module FleetPlan
  class MaintenancePerKm
    WINDOW_DAYS = MAINTENANCE_RECORDS[:days]
    MIN_VISITS = MAINTENANCE_RECORDS[:min_visits]
    MIN_KM = MAINTENANCE_RECORDS[:min_km]

    # energy_types { vehicle_id => diesel | hybrid | electric } (FuelPerKm worked them out); missing = diesel.
    def self.many(vehicles, config:, energy_types: {}, today: Date.current)
      own = config.use_records_maintenance ? records(vehicles.map(&:id), today) : {}
      vehicles.to_h do |v|
        table = Rules.per_km(config, energy_types[v.id], v.seats)
        found = own[v.id]
        reason = if found then nil elsif config.use_records_maintenance then "not_enough_records" else "records_off" end
        [ v.id, { rate: found ? found[:rate] : table[:maintenance], source: found ? "records" : "standard", reason:, band: table[:band],
                  km: found&.dig(:km), visits: found&.dig(:visits), window_days: WINDOW_DAYS } ]
      end
    end

    # { vehicle_id => { rate:, km:, visits: } } for the buses whose records are enough.
    def self.records(ids, today)
      from = today - WINDOW_DAYS
      visits = MaintenanceVisit.completed.where(vehicle_id: ids, date: from..today).includes(:lines).to_a.group_by(&:vehicle_id)
      return {} if visits.empty?

      fuel = FuelEntry.where(vehicle_id: visits.keys, date: from..today).where("odometer > 0").group(:vehicle_id).pluck(:vehicle_id, Arel.sql("MIN(odometer)"), Arel.sql("MAX(odometer)"))
                      .to_h { |id, lo, hi| [ id, [ lo, hi ] ] }
      visits.filter_map do |id, list|
        cost = list.sum(0.to_d, &:total)
        readings = list.filter_map { it.odometer if it.odometer.to_i.positive? } + fuel.fetch(id, [])
        next if list.size < MIN_VISITS || !cost.positive? || readings.size < 2

        km = readings.max - readings.min
        [ id, { rate: (cost / km).round(4), km:, visits: list.size } ] if km >= MIN_KM
      end.to_h
    end
  end
end
