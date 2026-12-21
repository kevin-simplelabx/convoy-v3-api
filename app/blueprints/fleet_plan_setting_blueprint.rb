# Plan > Goals and Costs in three size bands (`size_bands`: s up to 15 seats, m 16–35, b 36 and up). Records first: each bus's own
# records come first, these figures are the standard (the backup). target_mid null = the 16–35 band follows target_big (`targets`
# = what counts). fixed: the amount a month per band, or a year when `per` is "year"; `use_records` (`records_available` false =
# standard only, never on) and `records_window` (months of records averaged). rates: energy and maintenance per km by energy type
# and band, with the two Use Records switches and what counts as enough records (`records_rules`).
class FleetPlanSettingBlueprint < ApplicationBlueprint
  fields :target_small, :target_mid, :target_big, :stretch_pct, :use_records_energy, :use_records_maintenance
  field(:targets) { |s| FleetPlan::SIZES.to_h { [ it, FleetPlan::Rules.target(s.config, nil, FleetPlan::SIZE_BANDS[it][:min_seats]) ] } }
  field(:size_bands) { FleetPlan::SIZE_BANDS.map { |key, b| { key:, label: b[:label], long_label: b[:long], min_seats: b[:min_seats], max_seats: b[:max_seats] } } }

  field(:fixed) do |s|
    s.fixed_lines.map do |l|
      meta = FleetPlan::LINES.fetch(l.line)
      { line: l.line, label: meta[:label], per: meta[:months] == 12 ? "year" : "month", s: l.s_amount, m: l.m_amount, b: l.b_amount,
        use_records: l.use_records, records_available: meta[:records], records_window: meta[:window] }
    end
  end
  # The standard fixed costs a month of each band ("Standard fixed costs a month: ... up to 15 seats, ... for 16–35, ... for 36–55").
  field(:standard_total_month) { |s| FleetPlan::Rules.standard_total_month(s.config) }

  field(:rates) do |s|
    s.rates.map do |r|
      { energy: r.energy, label: FleetPlan::ENERGY_LABELS.fetch(r.energy),
        **FleetPlan::SIZES.to_h { [ it, { energy: r[:"#{it}_energy"], maintenance: r[:"#{it}_maintenance"] } ] } }
    end
  end
  field(:records_rules) { { energy: FleetPlan::ENERGY_RECORDS, maintenance: FleetPlan::MAINTENANCE_RECORDS } }

  # Shared Fixed Costs: a month for the whole company, split equally over the own buses that run trips on the board day.
  field(:shared) { |s| s.shared_costs.map { { id: it.id, name: it.name, amount: it.amount } } }
  field(:shared_total) { |s| s.shared_costs.sum(0.to_d, &:amount) }

  # The company depot (`companies.depot_address`, also shown to drivers): a bus with no parking place of its own starts and ends its day here.
  field(:depot) do |s|
    c = s.company
    { address: c.depot_address, lat: c.depot_lat, lng: c.depot_lng, pinned: !c.depot_lat.nil? && !c.depot_lng.nil? }
  end

  field(:can_edit) { |_, options| options[:can_edit] }
end
