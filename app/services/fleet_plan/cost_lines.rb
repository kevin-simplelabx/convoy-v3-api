# The cost lines of a bus's break-even as the (?) breakdown and the Goals for <plate> dialog show them (19/12/2026, prototype
# pnBeVals): each fixed, energy and maintenance line says where its figure came from (`source` records | rental | standard | own),
# why a line is standard (`reason` standard_only | records_off | not_enough_records), the size band of the standard and a `note`
# in the prototype's words. `records_summary` = "n of m cost lines come from this bus's own records" (driver pay, shared costs and
# a bus's own monthly figure are not counted: they have no tag).
module FleetPlan
  module CostLines
    module_function

    REASON_TEXT = { "standard_only" => "standard only", "records_off" => "Use records is off", "not_enough_records" => "not enough records yet" }.freeze

    # fixed: Rules.fixed_standard. Lines { key, label, amount, source, reason, band, window_months, note }.
    def fixed(fixed, plate)
      fixed[:parts].map do |p|
        note = case p[:source]
        when "own" then "Set in Goals for #{plate}"
        when "rental" then "Rental agreement"
        when "records" then "From this bus's records, last #{p[:window_months]} months a month"
        else standard_note(p[:band], p[:reason])
        end
        { key: p[:line], label: p[:source] == "own" ? "Fixed costs (this bus's own figure)" : p[:label], amount: p[:amount], source: p[:source],
          reason: p[:reason], band: p[:band].to_s, window_months: p[:window_months], note: }
      end
    end

    # energy: FuelPerKm result, plan_km: km a month the plan drives.
    def energy(energy, plan_km)
      amount = (plan_km.to_d * energy[:rate]).round(2)
      electric = energy[:energy_type] == "electric"
      { key: "energy", label: electric ? "Charging" : "Fuel", amount:, km: plan_km, rate: energy[:rate], energy_type: energy[:energy_type],
        source: energy[:source], reason: energy[:reason], band: energy[:band].to_s, km_window: energy[:km], fills: energy[:fills],
        window_days: energy[:window_days], note: "#{km(plan_km)} km × #{rate(energy[:rate])}/km · #{energy_why(energy)}" }
    end

    # maintenance: MaintenancePerKm result; energy_type for the standard's wording.
    def maintenance(maintenance, plan_km, energy_type)
      amount = (plan_km.to_d * maintenance[:rate]).round(2)
      { key: "maintenance", label: "Maintenance and tyres", amount:, km: plan_km, rate: maintenance[:rate], source: maintenance[:source],
        reason: maintenance[:reason], band: maintenance[:band].to_s, km_window: maintenance[:km], visits: maintenance[:visits],
        window_days: maintenance[:window_days], note: "#{km(plan_km)} km × #{rate(maintenance[:rate])}/km · #{maintenance_why(maintenance, energy_type)}" }
    end

    # Where a per-km rate came from: "from this bus's fuel log, 1,234 km in 90 days" or "diesel standard for 16–35 seats · not enough records yet".
    def energy_why(energy)
      return standard_note(energy[:band], energy[:reason], "#{ENERGY_LABELS.fetch(energy[:energy_type]).downcase} standard") unless energy[:source] == "records"

      "from this bus's #{energy[:energy_type] == "electric" ? "charging" : "fuel"} log, #{km(energy[:km])} km in #{energy[:window_days]} days"
    end

    def maintenance_why(maintenance, energy_type)
      return standard_note(maintenance[:band], maintenance[:reason], "#{ENERGY_LABELS.fetch(energy_type).downcase} standard") unless maintenance[:source] == "records"

      "from this bus's maintenance records, #{km(maintenance[:km])} km in 6 months"
    end

    def records_summary(lines)
      tagged = lines.select { %w[records rental standard].include?(it[:source]) }
      { from_records: tagged.count { it[:source] != "standard" }, lines: tagged.size }
    end

    def standard_note(band, reason, what = "Standard") = "#{what} for #{SIZE_BANDS.fetch(band.to_sym)[:long]} · #{REASON_TEXT.fetch(reason)}"
    def km(value) = ActiveSupport::NumberHelper.number_to_delimited(value.to_d.round(0).to_i)
    def rate(value) = "S$#{format("%.2f", value.to_d.round(2))}"
  end
end
