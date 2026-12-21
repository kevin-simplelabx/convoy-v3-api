# Plan (Trips > Plan, code name FleetPlan; "plans" already means School Bus route plans): settings, goals per bus, where a bus
# is parked and the cost rules (V4-F1). The rules are ported from the prototype's logic/plan.js (tests in logic/tests.js).
module FleetPlan
  # Size bands of the targets, fixed costs and per-km rates (19/12/2026, logic/plan.js size): s = up to 15 seats, m = 16–35, b = 36
  # and up (no upper limit: a bus over 55 seats counts as 36–55). `label` is the filters' name, `long` the break-even wording.
  SIZE_BANDS = {
    s: { label: "Up to 15 seats", long: "up to 15 seats", min_seats: 0, max_seats: 15 },
    m: { label: "16–35 seats", long: "16–35 seats", min_seats: 16, max_seats: 35 },
    b: { label: "36–55 seats", long: "36 seats and up", min_seats: 36, max_seats: nil }
  }.freeze
  SIZES = SIZE_BANDS.keys.freeze

  # The fields the FE's filters need on a board column (V6-E2): size band, own / managed / external, the bus's team.
  def self.filter_fields(vehicle)
    band = Rules.size(vehicle.seats)
    team = vehicle.vehicle_team
    { size: band.to_s, size_label: SIZE_BANDS[band][:label], ownership_type: vehicle.ownership,
      team: team && { id: team.id, name: team.name, color: team.color } }
  end

  # Fixed cost lines: `months` = what the typed standard covers (a year divided by 12 gives a month); `records` = the line can be
  # taken from the bus's own records (Vehicle Financials, cash basis): `category` = the line there, `window` = months averaged.
  # Inspection and GPS are not kept in Vehicle Financials, so they are standard only (Use Records never on).
  LINES = {
    "instalment" => { label: "Instalment", months: 1, records: true, category: "Loan Instalments", window: 3 },
    "insurance" => { label: "Insurance", months: 12, records: true, category: "Insurance Premium (auto)", window: 12 },
    "road_tax" => { label: "Road tax", months: 12, records: true, category: "Road Tax", window: 12 },
    "parking" => { label: "Parking", months: 1, records: true, category: "Parking and ERP", window: 3 },
    "inspection" => { label: "LTA inspection", months: 12, records: false },
    "gps" => { label: "GPS / dashcam", months: 1, records: false },
    "washing" => { label: "Washing", months: 1, records: true, category: "Cleaning", window: 3 }
  }.freeze

  # Energy types of a bus. Petrol (and anything else) is costed as diesel.
  ENERGIES = %w[diesel hybrid electric].freeze
  ENERGY_LABELS = { "diesel" => "Diesel", "hybrid" => "Hybrid", "electric" => "Electric" }.freeze

  # Created with the company's settings row, shown as defaults (the prototype calls them samples). TARGET_MID nil = follows the big one.
  TARGET_SMALL = 7500
  TARGET_MID = nil
  TARGET_BIG = 10_000
  STRETCH_PCT = 20
  FIXED_DEFAULTS = {
    "instalment" => { s: 3200, m: 0, b: 0 }, "insurance" => { s: 2000, m: 0, b: 0 }, "road_tax" => { s: 600, m: 0, b: 0 },
    "parking" => { s: 0, m: 0, b: 0 }, "inspection" => { s: 0, m: 0, b: 0 }, "gps" => { s: 0, m: 0, b: 0 }, "washing" => { s: 0, m: 0, b: 0 }
  }.freeze
  # energy (fuel, or charging) and maintenance per km, by size (logic/plan.js EN0)
  RATE_DEFAULTS = {
    "diesel" => { s: { energy: 0.35, maintenance: 0.08 }, m: { energy: 0.48, maintenance: 0.10 }, b: { energy: 0.60, maintenance: 0.12 } },
    "hybrid" => { s: { energy: 0.26, maintenance: 0.08 }, m: { energy: 0.36, maintenance: 0.10 }, b: { energy: 0.45, maintenance: 0.12 } },
    "electric" => { s: { energy: 0.12, maintenance: 0.05 }, m: { energy: 0.18, maintenance: 0.065 }, b: { energy: 0.25, maintenance: 0.08 } }
  }.freeze

  # What counts as enough records for the per-km lines (shown under the Use Records switches).
  ENERGY_RECORDS = { days: 90, min_entries: 3, min_km: 500 }.freeze
  MAINTENANCE_RECORDS = { days: 182, min_visits: 1, min_km: 1000 }.freeze

  # Who approves a change in an applied draft (logic/plan.js approval): a School Bus route needs a School Bus admin (`sb`: owner,
  # admin or the `schools` permission); any other fixed trip a manager (`mgr`: owner, admin, or `vehicles` + `finview`, the
  # Operations Manager rights). A Convoy Admin decides nothing.
  def self.approval_kind(item) = item.school_route? ? "sb" : "mgr"

  def self.approver_kinds(user)
    return [] if user.convoy_admin?

    [ ("sb" if user.can?("schools")), ("mgr" if user.can?("vehicles") && user.can?("finview")) ].compact
  end

  # The numbers the rules need, with no database behind them (specs build it directly). target_mid nil = follows target_big.
  # fixed: { line => { s:, m:, b:, use_records: } }, rates: { energy => { s: { energy:, maintenance: }, m: { ... }, b: { ... } } },
  # shared: [ { id:, name:, amount: } ] (a month, amount > 0). use_records_energy / use_records_maintenance: the per-km switches.
  Config = Data.define(:target_small, :target_mid, :target_big, :stretch_pct, :fixed, :rates, :shared, :use_records_energy, :use_records_maintenance) do
    def initialize(shared: [], target_mid: nil, use_records_energy: true, use_records_maintenance: true, **rest) = super
    def self.default
      new(target_small: TARGET_SMALL, target_mid: TARGET_MID, target_big: TARGET_BIG, stretch_pct: STRETCH_PCT,
          fixed: FIXED_DEFAULTS.to_h { |line, d| [ line, d.merge(use_records: LINES.dig(line, :records)) ] }, rates: RATE_DEFAULTS)
    end

    # Config.default with some values changed: fixed / rates are merged one line / energy at a time.
    def with_settings(fixed: {}, rates: {}, **top)
      with(**top, fixed: self.fixed.merge(fixed.to_h { |k, v| [ k.to_s, self.fixed.fetch(k.to_s).merge(v) ] }),
                  rates: self.rates.merge(rates.to_h { |k, v| [ k.to_s, self.rates.fetch(k.to_s).merge(v) ] }))
    end
  end
end
