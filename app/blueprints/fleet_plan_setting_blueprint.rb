# Plan > Goals and Costs. fixed: the amount a month for a small / big bus, or a year when `per` is "year"; source standard | records
# (`records_available` false = standard only). rates: energy and maintenance per km by energy type.
class FleetPlanSettingBlueprint < ApplicationBlueprint
  fields :target_small, :target_big, :stretch_pct
  field(:small_max_seats) { FleetPlan::SMALL_MAX_SEATS }

  field(:fixed) do |s|
    s.fixed_lines.map do |l|
      meta = FleetPlan::LINES.fetch(l.line)
      { line: l.line, label: meta[:label], per: meta[:months] == 12 ? "year" : "month", small: l.small_amount, big: l.big_amount, source: l.source, records_available: meta[:records] }
    end
  end

  field(:rates) do |s|
    s.rates.map do |r|
      { energy: r.energy, label: FleetPlan::ENERGY_LABELS.fetch(r.energy),
        small: { energy: r.small_energy, maintenance: r.small_maintenance }, big: { energy: r.big_energy, maintenance: r.big_maintenance } }
    end
  end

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
