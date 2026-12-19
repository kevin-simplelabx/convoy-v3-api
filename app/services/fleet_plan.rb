# Plan (Trips > Plan, code name FleetPlan; "plans" already means School Bus route plans): settings, goals per bus, where a bus
# is parked and the cost rules (V4-F1). The rules are ported from the prototype's logic/plan.js (tests in logic/tests.js).
module FleetPlan
  # A bus with more seats than this is "big" (size band of the targets, fixed costs and per-km rates).
  SMALL_MAX_SEATS = 15

  # Fixed cost lines: `months` = what the typed standard covers (a year divided by 12 gives a month); `records` = the line can be
  # taken from the bus's own records (Vehicle Financials, cash basis): `category` = the line there, `window` = months averaged.
  # Inspection and GPS are not kept in Vehicle Financials, so they are standard only.
  LINES = {
    "instalment" => { label: "Instalment", months: 1, records: true, category: "Loan Instalments", window: 3 },
    "insurance" => { label: "Insurance", months: 12, records: true, category: "Insurance Premium (auto)", window: 12 },
    "road_tax" => { label: "Road tax", months: 12, records: true, category: "Road Tax", window: 12 },
    "parking" => { label: "Parking", months: 1, records: true, category: "Parking and ERP", window: 3 },
    "inspection" => { label: "LTA inspection", months: 12, records: false },
    "gps" => { label: "GPS / dashcam", months: 1, records: false },
    "washing" => { label: "Washing", months: 1, records: true, category: "Cleaning", window: 3 }
  }.freeze
  SOURCES = %w[standard records].freeze

  # Energy types of a bus. Petrol (and anything else) is costed as diesel.
  ENERGIES = %w[diesel hybrid electric].freeze
  ENERGY_LABELS = { "diesel" => "Diesel", "hybrid" => "Hybrid", "electric" => "Electric" }.freeze

  # Created with the company's settings row, shown as defaults (the prototype calls them samples).
  TARGET_SMALL = 7500
  TARGET_BIG = 10_000
  STRETCH_PCT = 20
  FIXED_DEFAULTS = {
    "instalment" => { small: 3200, big: 0 }, "insurance" => { small: 2000, big: 0 }, "road_tax" => { small: 600, big: 0 },
    "parking" => { small: 0, big: 0 }, "inspection" => { small: 0, big: 0 }, "gps" => { small: 0, big: 0 }, "washing" => { small: 0, big: 0 }
  }.freeze
  # energy (fuel, or charging) and maintenance per km, by size
  RATE_DEFAULTS = {
    "diesel" => { small: { energy: 0.35, maintenance: 0.08 }, big: { energy: 0.60, maintenance: 0.12 } },
    "hybrid" => { small: { energy: 0.26, maintenance: 0.08 }, big: { energy: 0.45, maintenance: 0.12 } },
    "electric" => { small: { energy: 0.12, maintenance: 0.05 }, big: { energy: 0.25, maintenance: 0.08 } }
  }.freeze

  # Who approves a change in an applied draft (logic/plan.js approval): a School Bus route needs a School Bus admin (`sb`: owner,
  # admin or the `schools` permission); any other fixed trip a manager (`mgr`: owner, admin, or `vehicles` + `finview`, the
  # Operations Manager rights). A Convoy Admin decides nothing.
  def self.approval_kind(item) = item.school_route? ? "sb" : "mgr"

  def self.approver_kinds(user)
    return [] if user.convoy_admin?

    [ ("sb" if user.can?("schools")), ("mgr" if user.can?("vehicles") && user.can?("finview")) ].compact
  end

  # The numbers the rules need, with no database behind them (specs build it directly). fixed: { line => { small:, big:, source: } },
  # rates: { energy => { small: { energy:, maintenance: }, big: { ... } } }, shared: [ { id:, name:, amount: } ] (a month, amount > 0).
  Config = Data.define(:target_small, :target_big, :stretch_pct, :fixed, :rates, :shared) do
    def initialize(shared: [], **rest) = super
    def self.default
      new(target_small: TARGET_SMALL, target_big: TARGET_BIG, stretch_pct: STRETCH_PCT,
          fixed: FIXED_DEFAULTS.transform_values { it.merge(source: "standard") }, rates: RATE_DEFAULTS)
    end

    # Config.default with some values changed: fixed / rates are merged one line / energy at a time.
    def with_settings(fixed: {}, rates: {}, **top)
      with(**top, fixed: self.fixed.merge(fixed.to_h { |k, v| [ k.to_s, self.fixed.fetch(k.to_s).merge(v) ] }),
                  rates: self.rates.merge(rates.to_h { |k, v| [ k.to_s, self.rates.fetch(k.to_s).merge(v) ] }))
    end
  end
end
