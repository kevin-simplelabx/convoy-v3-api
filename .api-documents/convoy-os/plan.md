# Plan (Trips > Plan) — settings, goals, parking places and cost rules (API Guide)

**Trips > Plan** (code name FleetPlan; `plans` already means School Bus route plans, so every path here starts with
`/fleet_plan`) plans the fixed routes of the fleet on the buses. V4-F1: what the **Goals and Costs** window saves, the goals of
one bus, where a bus parks, and the cost rules (sections 1–4). V4-F2: the **Live board** for a day (cards, columns, gaps, legs,
money, totals) and **Best Bus for This Trip** (sections 6–7). V4-F3: **drafts** (moves, driver changes, Live changed since this
draft, Compare with Live), **Apply Draft** and **Approvals** (sections 8–10). V4-F4: **Version History** (Save Version, View, Compare with Live), the shared **bus order** and the **Notices** button (sections 11–13). V5-C2: **Unconfirmed Trips** and **Convert to Trip** (section 15). V6-E1: Goals and Costs in **three size bands** and **records first** with a Use Records switch per line (sections 1, 2, 4, 6.3). V6-E2: filter fields on the board columns (6.1, 11.1).

Conventions are in [README.md](../README.md); paths start with `/api/v1`. Every company user reads; changing settings, goals
and parking places follows the Scheduler (any company user, **no** `vehicles`, `finance` or `vehfin` permission needed: these
are planning figures, not the accounts). A Convoy Admin reads the company's data only (writes answer `403`, `can_edit: false`).
Amounts are decimal strings (`"3200.0"`).

## Contents

1. [Goals and Costs: `GET / PATCH /fleet_plan/settings`](#1-goals-and-costs)
2. [Goals of one bus: `GET / PATCH /fleet_plan/vehicles/:id/goals`](#2-goals-of-one-bus)
3. [Where a bus parks](#3-where-a-bus-parks)
4. [The cost rules](#4-the-cost-rules)
5. [Front-end only](#5-front-end-only)
6. [The Live board: `GET /fleet_plan/board`](#6-the-live-board)
7. [Best Bus for This Trip: `GET /fleet_plan/board/fit`](#7-best-bus-for-this-trip)
8. [Drafts](#8-drafts)
9. [Apply Draft](#9-apply-draft)
10. [Approvals](#10-approvals)
11. [Version History](#11-version-history) · 12. [Bus order](#12-bus-order-patch-fleet_planorder--vehicle_ids-3-1-2-) · 13. [Notices button](#13-notices-button)
14. [Live presence and held cards](#14-live-presence-and-held-cards-v4-c3)
15. [Unconfirmed Trips: `/fleet_plan/unconfirmed_trips`](#15-unconfirmed-trips-v5-c2)

---

## 1. Goals and Costs

`GET /fleet_plan/settings` — one set per company, made with the defaults on the first read (no setup call). **Records first**
(V6-E1, 19/12/2026): each bus's own records come first; these figures are the **standard**, the backup for a line where a bus has too
few records or where Use Records is off. Three **size bands**: `s` up to 15 seats, `m` 16–35, `b` 36 and up (above 55 counts as 36–55).

```json
{ "data": {
    "target_small": "7500.0", "target_mid": null, "target_big": "10000.0", "stretch_pct": "20.0",
    "targets": { "s": "7500.0", "m": "10000.0", "b": "10000.0" },
    "size_bands": [ { "key": "s", "label": "Up to 15 seats", "long_label": "up to 15 seats", "min_seats": 0, "max_seats": 15 },
                    { "key": "m", "label": "16–35 seats", "long_label": "16–35 seats", "min_seats": 16, "max_seats": 35 },
                    { "key": "b", "label": "36–55 seats", "long_label": "36 seats and up", "min_seats": 36, "max_seats": null } ],
    "fixed": [ { "line": "instalment", "label": "Instalment", "per": "month", "s": "3200.0", "m": "0.0", "b": "0.0",
                 "use_records": true, "records_available": true, "records_window": 3 },
               { "line": "insurance", "label": "Insurance", "per": "year", "s": "2000.0", "m": "0.0", "b": "0.0",
                 "use_records": true, "records_available": true, "records_window": 12 },
               { "line": "inspection", "label": "LTA inspection", "per": "year", "s": "0.0", "m": "0.0", "b": "0.0",
                 "use_records": false, "records_available": false, "records_window": null },
               "... road_tax, parking, gps, washing" ],
    "standard_total_month": { "s": "3416.67", "m": "0.0", "b": "0.0" },
    "rates": [ { "energy": "diesel", "label": "Diesel", "s": { "energy": "0.35", "maintenance": "0.08" },
                 "m": { "energy": "0.48", "maintenance": "0.1" }, "b": { "energy": "0.6", "maintenance": "0.12" } },
               { "energy": "hybrid", "label": "Hybrid", "s": { "energy": "0.26", "maintenance": "0.08" },
                 "m": { "energy": "0.36", "maintenance": "0.1" }, "b": { "energy": "0.45", "maintenance": "0.12" } },
               { "energy": "electric", "label": "Electric", "s": { "energy": "0.12", "maintenance": "0.05" },
                 "m": { "energy": "0.18", "maintenance": "0.065" }, "b": { "energy": "0.25", "maintenance": "0.08" } } ],
    "use_records_energy": true, "use_records_maintenance": true,
    "records_rules": { "energy": { "days": 90, "min_entries": 3, "min_km": 500 },
                       "maintenance": { "days": 182, "min_visits": 1, "min_km": 1000 } },
    "shared": [], "shared_total": "0.0",
    "depot": { "address": "12 Tuas Avenue 8", "lat": "1.2994", "lng": "103.6358", "pinned": true },
    "can_edit": true } }
```

| Field | Description |
| --- | --- |
| `target_small`, `target_mid`, `target_big` | Revenue target a month for the bands **Up to 15**, **16–35**, **36–55** (prototype `tgtSmall` / `tgtMid` / `tgtBig`). `target_mid: null` = the 16–35 band follows `target_big` (older settings): show the 36–55 figure in the box |
| `targets` | What counts per band (`m` filled in from `target_big` when `target_mid` is null) |
| `size_bands` | The three bands in order: `label` for the column heads and filters, `long_label` for the break-even wording ("Standard for 36 seats and up") |
| `stretch_pct` | **% Above the Target** (prototype `strPct`): the stretch goal of a bus is its target plus this %. Default 20 |
| `fixed[]` | The **Fixed Costs** table, 7 lines in this order: `instalment`, `insurance`, `road_tax`, `parking`, `inspection`, `gps`, `washing`. `s` / `m` / `b` = the standard amount per band, a **month** (`per: "month"`) or a **year** (`per: "year"`: insurance, road tax, LTA inspection; the rules divide it by 12) |
| `fixed[].use_records` | The line's **Use Records** switch (on by default): on = each bus's own records come first (section 4.3), the standard is the backup; off = always the standard. `records_available: false` (inspection, gps) = no switch, "Standard only" (never on) |
| `fixed[].records_window` | Months of records averaged, for the note under the switch: 3 = "last 3 months" (instalment, parking, washing), 12 = "last 12 months" (insurance, road tax), `null` = standard only |
| `standard_total_month` | The line under the fixed costs: "Standard fixed costs a month: S$3,416.67 up to 15 seats, S$… for 16–35, S$… for 36–55" (yearly lines / 12, records left aside). Re-add on the FE while the user types |
| `rates[]` | The **Energy per km** and **Maintenance per km** standards: energy (fuel, or charging for electric) and maintenance and tyres a km, for `diesel`, `hybrid` and `electric`, per band. Petrol buses use the diesel row |
| `use_records_energy`, `use_records_maintenance` | The Use Records switches of the two per-km cards (on by default) |
| `records_rules` | What counts as enough records, for the cards' notes: energy = the bus's fuel or charging log, 3+ entries and 500+ km in the last 90 days; maintenance = maintenance done in the last 6 months (182 days) over the km driven in them, 1+ done record with a cost and 1,000+ km |
| `depot` | The **Company Depot** (address search + map pin). A bus with no parking place of its own starts and ends its day here. It is the same data as Company Profile (`depot_address`, `depot_lat`, `depot_lng`, [settings.md](settings.md)); `pinned: false` = typed without a pin, so no distance is counted |

Defaults (shown, not greyed): small bus instalment 3,200, insurance 2,000 a year, road tax 600 a year, every other fixed line 0; the
16–35 and 36+ bands 0 ("empty until set"); targets 7,500 / 10,000 (16–35 follows 10,000); stretch 20 %; per km as above; every line
that can come from records has Use Records on. Settings saved before V6-E1 had one "16 seats and up" band: its figures were copied into
both 16–35 and 36–55.

### Save: `PATCH /fleet_plan/settings`

Send only what changed (JSON). Everything saves together or nothing does.

```json
{ "target_small": 8000, "target_mid": 8800, "stretch_pct": 25, "use_records_maintenance": false,
  "fixed": { "instalment": { "m": 4000, "b": 4500 }, "parking": { "s": 150, "use_records": false } },
  "rates": { "diesel": { "m": { "energy": 0.5 }, "b": { "energy": 0.7 } }, "electric": { "s": { "maintenance": 0.06 } } },
  "shared": [ { "name": "Office rent", "amount": 6000 }, { "name": "Software", "amount": 800 } ],
  "depot": { "address": "12 Tuas Avenue 8", "lat": 1.2994, "lng": 103.6358 } }
```

- `fixed.<line>` takes any of `s`, `m`, `b`, `use_records`; `rates.<energy>.<s|m|b>` any of `energy`, `maintenance`.
- `target_mid`: `null` or `""` = follows `target_big` again.
- `shared` (V5-C1, **Shared Fixed Costs**): the whole list in order, sent only when it changed (it replaces the saved list). A row with no
  name and no amount is dropped; a blank name is saved as "Shared cost"; `amount` is a month, 0 or more (a row with a name and no amount is
  kept but counts for nothing). `GET` returns `shared [{ id, name, amount }]` and `shared_total`; the **Shared a month** line = `shared_total`.
- `depot`: an empty `address` clears the depot **and** its pin. A new address with no `lat` / `lng` has no pin (`pinned: false`; the
  FE shows "Pick a result from the list for a map pin, or distances are not counted"). A pin needs both `lat` and `lng`.
- Response: the whole settings object as `GET`.
- `422`: a negative number (`"Stretch pct must be greater than or equal to 0"`), an unknown line (`"bonus is not a fixed cost line"`),
  an unknown energy (`"steam is not an energy type (diesel, hybrid, electric)"`), and `use_records: true` on a line no record keeps
  (`"Use records is not available for GPS / dashcam: it is not kept in records"`).
- The old prototype keys (`fuelSmall`, `fuelBig`, `mntSmall`, `mntBig`, `strV`, `strPV`, `fix`, `fixV`, `fixSrc`, `en`, `tgtV`, `tgtMid`,
  `depot`) are not sent: they are these fields and the per-bus goals (`fixSrc.<line>` 'std' = `use_records: false`, `fixSrc.fuel` /
  `fixSrc.mnt` = the two per-km switches). Typed stretch **amounts** (`strV`) are not supported.

---

## 2. Goals of one bus

`GET /fleet_plan/vehicles/:id/goals` — the **Goals for [plate]** window. `:id` is any kept vehicle of the company.

```json
{ "data": { "vehicle_id": 12, "plate": "PD3318K", "seats": 13, "size": "s", "size_label": "Up to 15 seats",
            "own": { "target": null, "stretch_pct": null, "fixed_monthly": null, "position": null },
            "target": "7500.0", "stretch": "9000.0", "stretch_pct": "20.0",
            "fixed": { "total": "3416.67", "own": false, "band": "s",
                       "parts": [ { "key": "instalment", "label": "Instalment", "amount": "3200.0", "source": "standard", "reason": "not_enough_records",
                                    "band": "s", "window_months": 3, "note": "Standard for up to 15 seats | not enough records yet" },
                                  { "key": "insurance", "label": "Insurance", "amount": "150.0", "source": "records", "reason": null,
                                    "band": "s", "window_months": 12, "note": "From this bus's records, last 12 months a month" },
                                  { "key": "road_tax", "label": "Road tax", "amount": "50.0", "source": "standard", "reason": "records_off", "...": "..." } ] },
            "per_km": {
              "energy": { "energy_type": "diesel", "rate": "0.3012", "source": "records", "reason": null, "band": "s", "km_window": 7889,
                          "fills": 24, "window_days": 90, "note": "from this bus's fuel log, 7,889 km in 90 days" },
              "maintenance": { "rate": "0.08", "source": "standard", "reason": "not_enough_records", "band": "s", "km_window": null,
                               "visits": null, "window_days": 182, "note": "diesel standard for up to 15 seats | not enough records yet" } },
            "records_summary": { "from_records": 2, "lines": 5 },
            "can_edit": true } }
```

| Field | Description |
| --- | --- |
| `own` | What is set on this bus (null = empty = the company default). The three inputs of the window: **Target a Month**, **Stretch Goal, % Above the Target**, **Fixed Costs a Month for This Bus** |
| `size`, `size_label` | The bus's band by seats (`s` / `m` / `b`) and its name |
| `target`, `stretch`, `stretch_pct` | What counts: the bus's own, else the band's default. `stretch` is worked out, not typed: "Stretch Goal a Month S$10,000 · Target S$8,000 + 25%" (rounded to whole dollars) |
| `fixed` | The bus's fixed costs a month, each part as a break-even line (section 4.5): `key` = the line, `source` `records`, `rental` (a rented bus's price a month, label "Rental"), `standard`, or `own` (the bus's own figure, one part `{ key: "bus", label: "Fixed costs (this bus's own figure)" }`). Zero lines are left out |
| `per_km` | Energy and maintenance per km of this bus and where each came from (no km here: no plan day). `km_window` = km in the records window (records only) |
| `records_summary` | How many of the tagged lines (fixed parts + the two per-km lines) come from the bus's own records |
| `own.position` | The bus's place in the manual bus order of the board (see below) |

`PATCH /fleet_plan/vehicles/:id/goals { target, stretch_pct, fixed_monthly, position }` — send only what changed; `null` or `""`
clears a value (back to the default). A bus with nothing left set has no row. Response: as `GET`. `422` for a negative number or a
`position` that is not a whole number. Stretch % must be 0 or more (0 = no stretch).

`position` is the manual bus order (prototype `plan.set.ord`, saved for everyone): the board (V4-F2) sorts by it. The FE saves a
drag of a bus column by sending each moved bus its new `position`.

---

## 3. Where a bus parks

A bus starts its day where it is parked and drives back there after the last drop-off. On a date the place is, in this order:

1. the **default driver's parking** in use that day (Fleet > Drivers > View Details > **Parks the Bus At**), `source: "driver"`;
2. the **bus's own depot** (Fleet > Vehicles > the vehicle's record > **Depot**), `source: "vehicle"`;
3. the **company depot** (Goals and Costs), `source: "company"`;
4. nothing: no legs are drawn and the column says "parking not set".

Only our own buses. An operator's bus has no parking and no depot (the operator decides): the calls below answer `404` for it.
A driver who has a parking place wins even when it has no map pin (then no distance is counted).

Both lists work the same way: a history by start date, an entry on the same date replaces the old one (the earlier value stays in
the audit), nothing is deleted. The parking place is kept apart from the driver's own home address, which is the driver's own.

### 3.1 Driver: `GET / POST /drivers/:driver_id/parkings`

`GET` — oldest first. `meta.current_id` = the entry in use today (`null` = none).

```json
{ "data": [ { "id": 3, "address": "Blk 412 Bedok North Ave 2 car park", "lat": "1.3268", "lng": "103.9345", "pinned": true,
              "starts_on": "2026-01-01", "ends_on": "2026-08-31", "status": "past",
              "created_by": { "id": 5, "name": "Ops" }, "created_at": "..." },
            { "id": 4, "address": "Tampines St 81 car park", "starts_on": "2026-09-01", "ends_on": null, "status": "current", "...": "..." } ],
  "meta": { "current_id": 4 } }
```

`status`: `current` (in use today), `upcoming` (starts after today), `past` (a later entry has started). `ends_on` = the day before the
next entry starts (`null` for the last). The card shows the current one ("Since 1 Sep 2026", "no map pin, distances not counted"
when `pinned` is false), the upcoming ones ("Tampines St 81 car park from 4 Jan 2027") and the history (more than one entry).

`POST { address, lat, lng, starts_on }` — the **Change** dialog: Address or Car Park (a picked search result gives `lat` and `lng`;
typed text sends neither) and From (`starts_on`, default today, at most one year back). `201` `{ data: the entry, meta: { replaced: false } }`;
`200` with `replaced: true` when the date already had an entry (it was replaced). `422`: blank address, missing / invalid date, a pin with
only one coordinate or out of range, a date more than a year back. Any company user; a Convoy Admin gets `403`.

### 3.2 Bus: `GET / POST /vehicles/:vehicle_id/depots`

Same shape and rules as 3.1 (`{ address, lat, lng, starts_on }`), for an own bus (`404` for an operator's bus). `GET ?date=2026-12-15`
(default today) adds `meta.home`, where the bus parks on that date and why, which feeds the card text:

```json
{ "data": [ "... the depot entries" ],
  "meta": { "current_id": 8,
            "home": { "source": "driver", "who": "Eric Pang", "label": "Eric Pang's parking", "address": "Bedok car park",
                      "lat": "1.33", "lng": "103.93", "starts_on": "2026-01-01", "driver_id": 4, "pinned": true } } }
```

- `home.source` `driver`: show "Today this bus parks where **{who}** parks: {address}. The depot is used on days with no default driver."
- `home` `null`: nothing set anywhere ("Plan cannot count the drive to the first pick-up").
- `label` is what the strip on the board says: "Eric Pang's parking" (the name in brackets when the driver's name has one, so
  "Tan Wei Jie (Alex)" gives "Alex's parking"), "Depot", "Company depot".
- `POST` answers the same `meta.home` for today.

---

## 4. The cost rules

Worked out on the server (services `FleetPlan::Rules`, `FuelPerKm`, `MaintenancePerKm`, `FixedFromRecords`, a port of the prototype's
`logic/plan.js` and `mixins/plan.js` with their tests). The FE does not repeat them except the goals bar (4.1), which the board needs
while a card is dragged. Size band by seats: `s` up to 15, `m` 16–35, `b` 36 and up (no upper limit).

### 4.1 Target, stretch and the goals bar

- Target = the bus's own, else the band's (`target_small` / `target_mid`, which follows `target_big` when null / `target_big`).
  Stretch = target × (1 + the bus's own % or `stretch_pct` / 100), whole dollars. Stretch only shows when it is above the target.
- The bar has three marks: **break-even** (the costs counted), **target** and **stretch**. Bar colour: red below break-even, orange past
  break-even but short of target, green when the target is met, gold when the stretch goal is met. Break-even 0 = no mark.
- The line under it: "S$615 short of break-even", "Over break-even by S$3,043 · S$800 to target", "Target met · S$1,200 to stretch", "Stretch goal met".
  The prototype's `Convoy.plan.goals(rev, be, tgt, str)` returns the band and the positions; the board response (V4-F2) will carry them.

### 4.2 Break-even a month of an own bus = fixed + driver + per km

- **Fixed costs** (planning figures; the instalment counts even on a paid-up bus), in this order: the bus's own **Fixed Costs a Month
  for This Bus** wins over everything; else per line: a **rented bus**'s instalment is its rental price a month while the rental runs
  (whatever the switch, tagged Records, "Rental agreement"); else the bus's **own records** (4.3) when the line has Use Records on and the
  amount is above 0; else the band's **standard** (a yearly line / 12). Lines at 0 are left out.
- **Driver**: the default driver's pay scheme plus employer CPF (as Vehicle Financials). No tag.
- **Energy** = plan km × energy per km: the bus's **own log** when Use Records is on for energy and it has 3 or more fills (charges for
  an electric bus) with an odometer reading in the last 90 days over **500 km** or more and a cost (cost of the entries after the first ÷
  km between the first and last odometer), else the **standard** for its energy type and band.
- **Maintenance and tyres** = plan km × maintenance per km: the bus's **own maintenance records** when Use Records is on for maintenance
  and it has, in the last 6 months (182 days), 1+ completed maintenance visit with a cost (line items incl. GST) and 1,000+ km between the
  lowest and highest odometer reading (from those visits and every fuel or charging entry in the window): cost ÷ km; else the standard.
- **Energy type** = the vehicle's `fuel_type` (`diesel`, `hybrid`, `electric`; `petrol` and not set cost as diesel). Not set and a log
  with charging and no fuel = electric. The prototype's `prop` `elec` = `fuel_type` `electric`.
- **Shared fixed costs** (V5-C1, board only): each cost in Goals and Costs ÷ the number of own buses with at least one fixed (not
  one-off) card on the board day (`split_over`); the bus's share (each line rounded to cents) is added to its break-even. An idle bus (only
  one-off cards, or none) is outside the divisor and takes none. Costs with an amount of 0 count for nothing. No tag.
- Operator buses: break-even is 0 (their pay is agreed per run); they get a target but no fixed / driver / per-km costs or shared share.

### 4.3 Fixed costs from records

For a line with Use Records on: **instalment, parking, washing** = the last 3 full months / 3; **insurance, road tax** = the last 12 months
/ 12, from the bus's Vehicle Financials (cash basis): Loan Instalments, Parking and ERP, Cleaning, Insurance Premium, Road Tax. Any amount
above 0 is enough, divided by the full window (one month of road tax in 12 = a twelfth). A bus with nothing recorded for a line uses the
standard. LTA inspection and GPS / dashcam are not kept in records, so they are standard only.

### 4.4 First and last legs

From the parking place to the first pick-up and from the last drop-off back, by road (Roads service: OSRM, else a straight line at
30 km/h flagged `straight_line`) plus 5 minutes to get going. The legs' km add to the bus's empty km, so to its energy cost. A place with
no pin gives no leg. These come with the board (V4-F2).

### 4.5 Where each cost line came from (V6-E1)

Every fixed part, the energy line and the maintenance line of a bus (the board's `money.fixed.parts`, `money.energy`,
`money.maintenance`, `money.breakdown`, and the Goals for [plate] window) carries:

| Field | Description |
| --- | --- |
| `source` | `records` (the bus's own records: tag **Records**, teal), `rental` (a rented bus's instalment: tag **Records**, note "Rental agreement"), `standard` (tag **Standard**, orange), `own` (the bus's own monthly figure: no tag) |
| `reason` | Only on `standard`: `not_enough_records` ("not enough records yet"), `records_off` ("Use records is off"), `standard_only` ("standard only": inspection, GPS) |
| `band` | The size band whose standard applies (`s` / `m` / `b`), for "Standard for 16–35 seats" |
| `window_months` / `window_days` | The records window: 3 or 12 months for fixed lines, 90 days for energy, 182 for maintenance |
| `km_window` | Energy and maintenance from records: km driven in the window ("7,889 km in 90 days") |
| `note` | The prototype's line text, ready to show: "Standard for 16–35 seats \| not enough records yet", "From this bus's records, last 3 months a month", "Rental agreement", "Set in Goals for PD3318K", "2,254 km × S$0.44/km · from this bus's fuel log, 9,299 km in 90 days", "2,254 km × S$0.12/km · diesel standard for 16–35 seats · Use records is off" |

Driver pay (`source: "pay_scheme"`) and shared costs have no tag. `records_summary { from_records, lines }` = "**n of m** cost lines come
from this bus's own records" (the tagged lines only; `from_records` counts `records` and `rental`).

---

## 5. Front-end only

- The window layouts, the tooltips, the colours, the card text and the "pick a search result for a map pin" hint.
- Address search (its results give `lat` / `lng`); the Company Depot field in Goals and Costs and the one in Company Profile are the same data.
- The goals bar drawing (section 4.1); the Order menu choice (stays in the browser; the drag is saved by section 12).
- **Costs to count** and the other View ticks stay per browser (`localStorage`); the server returns each cost part on its own (section 6.3).
- Card lanes (cards that overlap in time share the column width, prototype `pnLanes`), zoom, the time axis, the colours, search over the
  card fields (`q`, section 6.4), the sort menu and sticky Unassigned column, and the fit hints while dragging (section 7.2).
- Not ported: the prototype's `pkSeed` / `pnSeed` sample data (our seed is different) and typed stretch amounts (`strV`).

---

## 6. The Live board

`GET /fleet_plan/board?date=2027-01-11&one_off=1&show_sb_operator=1` — the board of one day, worked out on the server (Q1). Every
company user (a Convoy Admin too) reads it. **Live** = what the Scheduler and School Bus run from that date as a pattern: recurring
trips with their **From This Date On** assignments, and School Bus routes with their vehicle changes. **Not** in Live: a move for
one date, a replacement, a cancellation (see `today_only`).

| Param | Description |
| --- | --- |
| `date` | `YYYY-MM-DD`, default today (the prototype opens on next Monday: send it). From a year back to two years ahead; `422` otherwise or for a bad date. Past the 120-day Scheduler horizon the board still works (`beyond_horizon: true`): Live comes from the trip and route rules, not from stored runs |
| `one_off` | `1` = **Show one-off trips on this day**: the day's one-off trips (any kind, Dry Runs too) as faded cards (`one_off: true`) on the bus they are on that day. They have no month money and are left out of gaps, clashes, km and totals except `totals.one_off` |
| `show_sb_operator` | `1` = **Show operator buses that only run School Bus routes (n)**; `n` = `hidden_sb_operator_count` (counted either way) |
| `draft_id` | Not yet: drafts are V4-F3. Today every card has `moved: false` |

Response (trimmed, SimpleDrive seed, Monday 11/01/2027):

```json
{ "data": {
    "date": "2027-01-11", "month": "2027-01-01", "beyond_horizon": false, "one_off": true, "show_sb_operator": false,
    "hidden_sb_operator_count": 0,
    "columns": [
      { "id": null, "unassigned": true, "card_keys": [] },
      { "id": 8, "unassigned": false, "plate": "PC8841T", "seats": 23, "size": "m", "size_label": "16–35 seats", "ownership_type": "own",
        "team": { "id": 2, "name": "Airport", "color": "#2A9D8F" }, "below_break_even": false, "make": "Toyota", "model": "Coaster",
        "ownership": "own", "rental": false, "archived": false, "operator": null, "driver": { "id": 7, "name": "Siti Nurhaliza" }, "position": null,
        "card_keys": [ "route:1", "trip:8:run:1:slot:1", "trip:8:run:2:slot:1", "trip:8:run:3:slot:1", "trip:8:run:4:slot:1", "trip:8:run:5:slot:1" ],
        "idle": false,
        "home": { "source": "company", "label": "Company depot", "address": "12 Tuas Avenue 8, Singapore 639226 (office at the wash bay)",
                  "lat": "1.2994", "lng": "103.6358", "pinned": true },
        "legs": { "out": { "km": 41.78, "minutes": 48, "leave": 342, "leave_hm": "05:42", "straight_line": false },
                  "back": { "km": 25.28, "minutes": 31, "home": 1141, "home_hm": "19:01", "straight_line": false },
                  "km": 67.06, "unknown": 0, "straight_line_legs": 0 },
        "gaps": [ { "after_key": "route:1", "before_key": "trip:8:run:1:slot:1", "gap": 25, "km": 18.97, "drive_minutes": 25,
                    "spare": 0, "straight_line": false, "verdict": "tight" }, "..." ],
        "clashes": [],
        "km": { "trips_month": 441.4, "empty_day": 23.6, "legs_day": 67.1, "working_days": 20, "plan_month": 2254.6, "straight_line_legs": 0, "unknown_legs": 0 },
        "money": {
          "revenue": "11600.0", "target": "10000.0", "stretch": "12000.0",
          "driver": { "amount": "2574.0", "pay": "2200.0", "cpf": "374.0", "cpf_rate": 17, "name": "Siti Nurhaliza" },
          "energy": { "key": "energy", "label": "Fuel", "amount": "986.84", "rate": "0.4377", "km": 2254.6, "energy_type": "diesel", "source": "records",
                      "reason": null, "band": "m", "km_window": 9299, "fills": 24, "window_days": 90,
                      "note": "2,255 km × S$0.44/km | from this bus's fuel log, 9,299 km in 90 days" },
          "maintenance": { "key": "maintenance", "label": "Maintenance and tyres", "amount": "225.46", "rate": "0.1", "km": 2254.6, "source": "standard",
                           "reason": "not_enough_records", "band": "m", "km_window": null, "visits": null, "window_days": 182,
                           "note": "2,255 km × S$0.10/km | diesel standard for 16–35 seats | not enough records yet" },
          "fixed": { "total": "5078.33", "own": false, "band": "m",
                     "parts": [ { "line": "instalment", "label": "Instalment", "amount": "4200.0", "source": "standard", "reason": "not_enough_records",
                                  "band": "m", "window_months": 3 }, "..." ] },
          "operator_pay": null, "operator_pay_unset": 0,
          "running": "3831.39", "break_even": "9909.72", "gross_profit": "1690.28",
          "goals": { "band": "tgt", "fill": 89.5, "break_even_pos": 76.5, "target_pos": 77.2, "stretch_pos": 92.6,
                     "to_break_even": "-1690.28", "to_target": "-1600.0", "to_stretch": "400.0", "over_break_even": "1690.28" } } },
      { "id": 11, "plate": "PC7475L", "ownership": "operator", "operator": { "id": 1, "name": "Hup Seng Coaches" }, "driver": null,
        "home": null, "legs": null,
        "money": { "revenue": "8000.0", "operator_pay": "4500.0", "operator_pay_unset": 0, "break_even": "0.0", "gross_profit": "3500.0",
                   "driver": null, "energy": null, "maintenance": null, "fixed": null, "...": "..." }, "...": "..." } ],
    "cards": [
      { "key": "trip:83:run:99:slot:1", "source": "trip", "one_off": false, "kind": "corporate_shuttle", "kind_name": "Corporate Shuttle",
        "trip_id": 83, "trip_run_id": 99, "run_key": "d1r0", "slot_no": 1, "school_route_id": null,
        "title": "HFX", "trip_label": "TID155068-1", "start": 1050, "end": 1070, "start_hm": "17:30", "end_hm": "17:50", "vehicle_id": 12,
        "today_only": false, "today_vehicle": null,
        "revenue_month": "2600.0", "runs_month": 20, "run_days_month": 20, "operator_pay_month": null, "price": null,
        "pax": 0, "seats_needed": 0, "seats_over": false, "route_label": "HFX", "route_color": "#1E8E3E", "route_text_color": "#FFFFFF",
        "client": "Google Asia Pacific", "main_contractor": null, "from": "Mapletree Business City", "to": "HarbourFront MRT Exit B",
        "attendant": null, "remarks": null, "trip_km": 4.2, "trip_km_straight_line_legs": 0, "clash": false, "moved": false },
      { "key": "route:1", "source": "route", "one_off": false, "kind": "school_bus", "kind_name": "School Bus", "school_route_id": 1,
        "title": "SSS AM 1", "trip_label": "SSS AM 1", "start": 390, "end": 440, "start_hm": "06:30", "end_hm": "07:20", "vehicle_id": 8,
        "revenue_month": "3600.0", "runs_month": 20, "run_days_month": 20, "pax": 23, "seats_needed": 23, "seats_over": false,
        "client": "St. Stephen's School", "from": "Blk 101 Bedok North", "to": "St. Stephen's School", "attendant": { "name": "Mdm Rosnah" },
        "trip_km": 4.6, "...": "..." } ],
    "totals": { "buses": 15, "trips": 91, "unassigned": 0, "one_off": 0, "revenue": "129275.0", "target": "132500.0", "running": "32073.69",
                "fixed": "60731.67", "operator_pay": "10200.0", "break_even": "92805.36", "gross_profit": "26269.64",
                "clashes": 5, "tight_gaps": 58, "straight_line_legs": 0, "unknown_legs": 0 } } }
```

Money is a decimal string, km a number, times minutes of the day (`start` / `end` past 1440 after midnight) with `_hm`.

### 6.1 Columns

- Order: **Unassigned** first (`id: null`, only `card_keys`), then **every own bus** (kept; by the manual bus order `position`, then plate),
  then **operator buses** that carry a fixed trip that is not a School Bus route (plate order). An operator bus that carries only School Bus
  routes is hidden unless `show_sb_operator=1`. A bus that was archived but still carries a trip shows with `archived: true`.
- `size`: the bus's band by seats, `s` (up to 15), `m` (16–35) or `b` (36 and up) (V6-E1; was `small` / `big`); `size_label` its filter name ("Up to 15 seats", "16–35 seats", "36–55 seats").
- Filter fields (V6-E2; the filters and the header totals follow them on the FE, per viewer, nothing is saved): `ownership_type` `own` \| `managed` \| `external` (`ownership` stays `own` \| `operator`), `team` `{ id, name, color }` \| `null` (show the Team filter only when some column has a team), `below_break_even` = an own bus whose revenue is under its break-even (`money.goals.band` is `below`); `false` for an idle or operator bus. The Unassigned column has none of these.
- `card_keys`: the cards on the bus in time order, one-offs included. `idle: true` = no fixed card that day: show the driver and target only (money parts are `null`).
- `driver` = the default driver that day (own bus); an operator bus shows `operator.name` instead ("Shah Fauzi (sub-con)").
- `home` / `legs`: where the bus parks that day (section 3) and the drive from there to the first pick-up (`leave`) and from the last drop-off
  back (`home`), road km and minutes + 5 to get going. `home: null` = parking not set; `pinned: false` or a first / last stop with no pin =
  `legs: null` or a leg with `km: null` (`unknown`). Operator buses have no home.
- `gaps`: between each pair of fixed cards in time order: `gap` free minutes, `km` and `drive_minutes` (road time + 5) from the first card's
  last drop-off to the next card's first pick-up, `spare` = gap − drive. `verdict`: `good`, `tight` (under 10 min spare), `cant`
  ("27 min short"), `clash` (they overlap: `gap` negative), `unk` (a place not on the map: judged on the gap alone, `tight` under 15 min).
  `straight_line: true` = the road service had no answer: show "~" and "straight line".
- `clashes`: pairs of card keys that overlap on this bus (each card also has `clash: true`).

### 6.2 Cards

`key` identifies a fixed item across dates and drafts: `trip:<trip_id>:run:<trip_run_id or 0>:slot:<vehicle slot>` (a shuttle run on one of
its buses; other trips `run:0`) or `route:<school_route_id>`. Prototype keys `a|…` / `r|…` / `o|…` are not used.

| Field | Description |
| --- | --- |
| `kind`, `kind_name` | The trip kind, or `school_bus` / "School Bus" (purple card). Teal for a Scheduler trip, red when `clash`, faded for `one_off` |
| `title`, `trip_label` | Trip title (a route: "SSS AM 1"); the day's Trip ID |
| `vehicle_id` | The Live bus (`null` = Unassigned) |
| `today_only`, `today_vehicle` | The run of that date is on another bus (a one-day move or a replacement in the Scheduler): "Today only: on PD4472H". `today_vehicle` = `{ id, plate }`, `null` = unassigned that day (or `today_only: false`). Only within the 120-day horizon |
| `revenue_month` | Revenue in the month of `date`: the month's runs at their price; a trip priced **per month** counts its monthly price once ("S$1,400.00/mo", not the rounded run shares; a School Run with paid months keeps the run sum); a School Bus route what an operator would be paid for it that month (as Vehicle Financials). `null` on one-offs (they have `price`, the run's price) |
| `runs_month`, `run_days_month` | Runs of this card in the month (working days for the km) |
| `operator_pay_month` | The operator's pay for this card in the month: agreed pay per run / per day (each run day) / per month (once), else the per-run Operator Budget; `null` = not set. A School Bus route on an operator bus = its route pay |
| `seats_needed`, `seats_over` | Passengers of the vehicle slot (a route: its riders); `seats_over` = more than the bus seats (red seat badge) |
| `route_label`, `route_color`, `route_text_color` | The shuttle's Route Label pill (null for other kinds) |
| `client` | The customer served: a sub-contracted trip's "Service for", else the client's customer, else the client; a route: the school |
| `main_contractor` | The client when the trip is sub-contracted |
| `from`, `to` | First pick-up and last drop-off names (a route ends at the school in the morning, starts there in the afternoon) |
| `from_point`, `to_point` | `{ lat, lng }` of the first and last stop that has a map pin, `null` when none has one. For the drag hint's straight line between two cards (§ 7.2); the Best Bus answer (§ 7) stays the exact one |
| `attendant` | School Bus routes only: `{ name }` when the route needs a Bus Attendant (`name: null` = not picked). Trips have no attendant field (not drawn per trip in our trip form) |
| `remarks` | The first line of the trip's Notes |
| `trip_km`, `trip_km_straight_line_legs` | Road km of the trip from its stops in order |
| `clash` | Overlaps another fixed card on the same bus |
| `moved`, `live_vehicle` | In a draft (`draft_id`): the draft puts the card on another bus than Live has (orange outline); `live_vehicle { id, plate }` = Live's bus ("Back to Live's Bus"). `false` / `null` on Live |
| `waiting` | A Plan change about this card waits for approval (§ 10): `{ request_id, kind: sb \| mgr, to_vehicle_id, draft_id }` ("Waiting for approval"); `null` otherwise. One-offs never |

An **unconfirmed trip** card (V5-C2, [§ 15](#15-unconfirmed-trips-v5-c2)) has the same fields with `source: "unconfirmed"`, `kind: "unconfirmed"`,
key `p|<id>`, plus `unconfirmed_trip_id`, `trip_kind` / `trip_kind_name` (the type typed in), `days`, `lock_version`. `from` / `to` are the
typed text; `from_point` / `to_point` / `trip_km` / trip ids are `null`; `moved` is always `false`, `waiting` `null`.

### 6.3 Money a month (own buses: break-even; operator buses: operator pay)

Each part is separate so the **Costs to count** ticks work in the browser:

- **Running costs** = `driver.amount` + `energy.amount` + `maintenance.amount` (`running` = the three). **Fixed costs** = `fixed.total`.
- `break_even` (server) counts both ticks on. With only one ticked, the FE adds up the ticked parts and redraws the goals bar
  (`Convoy.plan.goals(revenue, break_even, target, stretch)`; `goals` here is the both-ticked result). Nothing ticked = break-even 0.
- `gross_profit` = `revenue` − `break_even` on an own bus; `revenue` − `operator_pay` on an operator bus (`null` when the pay is not set:
  show Costs "not set", Margin "unknown"). `null` on an idle bus.
- `driver`: the default driver's scheme pay for a month plus employer CPF (as Vehicle Financials); `null` with no driver.
- `energy` / `maintenance`: `km.plan_month` × the rate, each the full break-even line of section 4.5 (`source` `records` = the bus's own
  log / maintenance records, `standard` = Goals and Costs; `reason`, `band`, `km_window`, `note`); `energy_type` diesel / hybrid / electric
  ("Charging" for electric).
- `fixed`: section 4.2; `parts[]` with `line`, `source` (records / rental / standard / own), `reason`, `band`, `window_months` (4.5; the
  `note` is on the `breakdown` lines).
- `shared` (own bus): `{ lines: [{ id, name, total, split_over, amount }], amount }`, e.g. "S$6,000 a month ÷ 2 buses" = `total` ÷ `split_over`;
  `amount` = the lines added, **already inside `break_even`**. An idle own bus: `{ lines: [], amount: "0.0" }`; an operator bus: `null`.
  The share is returned whatever the ticks are: with **Fixed** unticked the FE leaves it out (it belongs to the fixed side).
- `breakdown` (own bus with cards, else `null`): the **How Break-even Adds Up** dialog in three groups, each `{ lines [{ key, label, amount, ... }], total }`:
  `direct` = the fixed parts (`key` = the line, `source` / `reason` / `band` / `window_months` / `note`, section 4.5; a bus's own figure is one
  line "Fixed costs (this bus's own figure)", `source: "own"`) + `driver` ("Driver pay and CPF", `source: "pay_scheme"`, with the driver `name`);
  `shared` = one line per cost (`key` `shared:<id>`, `total`, `split_over`); `variable` = `energy` ("Fuel" or "Charging") + `maintenance`
  ("Maintenance and tyres"), as `money.energy` / `money.maintenance`. The three totals add up to `break_even` (both ticks on); `km` = plan
  km a month; `records_summary { from_records, lines }` = the line on top: "**2 of 9** cost lines come from this bus's own records. Lines
  marked Standard use the figures in Goals and Costs until there are enough records." (hidden when `lines` is 0). An empty group: show
  "None" (shared: "None set. Add them in Goals and Costs"). Each tagged line: the **Records** (teal) or **Standard** (orange) tag and its `note`.
- **Plan km a month** (`km`): `trips_month` (each card's trip km × its runs that month) + (`empty_day` between trips + `legs_day` to and from
  parking) × `working_days` (the most run days of the bus's cards).
- Operator buses: `operator_pay` (sum of the cards' `operator_pay_month`; `null` when none is set), `operator_pay_unset` = cards with no pay;
  no fixed, driver or per-km costs, `break_even` 0. They still have a target.
- Totals: `buses` (with fixed cards), `trips` (fixed cards shown), `unassigned`, `one_off`, sums of the bus columns (`revenue`, `target`,
  `running`, `fixed`, `shared`, `operator_pay`, `break_even`, `gross_profit`), `clashes`, `tight_gaps` (tight + can't make it), `straight_line_legs`
  and `unknown_legs` (for the "Road km: 3 straight line" chip).

### 6.4 Search

There is no search endpoint: the FE matches `q` over the card fields (`title`, `client`, `route_label`, `from`, `to`, `main_contractor`,
`attendant.name`, `remarks`) and dims the rest.

---

## 7. Best Bus for This Trip

### 7.1 `GET /fleet_plan/board/fit?date=2027-01-11&key=trip:8:run:2:slot:1&show_sb_operator=1`

Every bus column of the board (same `show_sb_operator`) ranked for one fixed card. `404` when the key is not a fixed card on that date.

```json
{ "data": { "key": "trip:8:run:2:slot:1", "date": "2027-01-11", "title": "MBC Campus Shuttle", "start": 495, "end": 510, "start_hm": "08:15",
            "end_hm": "08:30", "vehicle_id": 8, "seats_needed": 0,
            "buses": [
              { "vehicle_id": 10, "plate": "PD1125G", "seats": 13, "ownership": "own", "verdict": "good", "label": "Good fit", "current": false,
                "best": true, "clash": null, "before": null, "after": null, "extra_km": null, "spare": null },
              { "vehicle_id": 17, "plate": "PD7784X", "seats": 23, "ownership": "own", "verdict": "good", "label": "Good fit", "current": false,
                "best": false, "clash": null, "before": null,
                "after": { "key": "trip:78:run:68:slot:1", "title": "Evening Express to Punggol", "start_hm": "18:00", "end_hm": "18:35",
                           "gap": 570, "km": 19.89, "drive_minutes": 28, "spare": 542, "straight_line": false, "verdict": "good" },
                "extra_km": 19.89, "spare": 542 },
              { "vehicle_id": 8, "plate": "PC8841T", "verdict": "tight", "label": "Tight", "current": true, "best": false, "...": "..." },
              { "vehicle_id": 5, "plate": "PD3318K", "verdict": "clash", "label": "Busy",
                "clash": { "key": "trip:7:run:0:slot:1", "title": "Jurong East Staff Pick-up", "start_hm": "07:45", "end_hm": "08:30" }, "...": "..." } ] } }
```

- `verdict` / `label`: `good` Good fit · `unk` Fits by time · `tight` Tight · `cant` Can't make it · `small` Bus too small · `clash` Busy (with
  the card it clashes with). Ranked in that order; within one, most minutes to spare first, then least extra km.
- `current` = the bus it is on now ("On this bus now"); `best` = the first other bus that is good, fits by time or tight ("Best · Good fit").
- `before` / `after`: the gap from the card before on that bus and to the card after, with that card's key, title and times.
- `extra_km`: empty km the bus would add (to this card and on to the next, less the drive it had between them); `null` on an empty bus.
- `spare`: the least spare minutes of the two gaps; `null` when there is no gap to measure.
- **Put on This Bus** (in a draft): `PATCH /fleet_plan/drafts/:id/items/:key { vehicle_id }` (§ 8.3). Send `draft_id` with the fit call
  so the buses are ranked as the draft has them.

### 7.2 The same rule in the browser while dragging

While a card is dragged the FE ranks the buses itself with its port of `Convoy.plan.fit` (logic/plan.js), from the board it already has
(cards' `start` / `end` / `seats_needed`, each column's `seats`). For the road legs it has no OSRM: use the gaps the board returned where the
pair is the same, else the straight line at 30 km/h between one card's `to_point` and the next card's `from_point` (§ 6.2), flagged as an
estimate (the dialog in 7.1 has the road answer). A card with no point: "Fits by time".
**Keep the port in step with the server**: [`plan-fit-cases.json`](plan-fit-cases.json) holds shared test cases (gap, day, fit, with a fake
road service). The API runs them in `spec/services/fleet_plan/rules_spec.rb`; run the same file in the FE tests. Field names there are the
API's (`start`, `end`, `from`, `to`, `key`; prototype `s`, `e`, `ll0`, `ll1`, `k`).

---

## 8. Drafts

A draft is a named set of changes over Live that **takes effect on a date** (`effective_from`, today up to two years ahead). It starts
from Live on that date (its **base**: one row per fixed card). It keeps only what you change: **moves** (a card on another bus, or on
Unassigned) and **default drivers** of own buses. A card you did not move follows Live. Who can: every company user reads; starting,
changing and applying follow the Scheduler (any company user). A Convoy Admin reads only (`403` on writes).

**Versions**: every change to a draft takes `lock_version` (from the draft, or from the board's `draft.lock_version`) and counts it up by one (always send the value the last answer gave);
a stale one answers `409` ("Someone else changed this just now"). Reload the board, then try again. An applied draft can't change
(`422`, code `applied`).

**The board of a draft**: `GET /fleet_plan/board?draft_id=` (§ 6), always on the draft's date (`date` is ignored). It adds:

| Field | Description |
| --- | --- |
| `draft` | `{ id, name, effective_from, note, status, lock_version, changes_count, driver_changes_count, live_changed_count }`. `changes_count` = moves different from Live now (the "n changes from Live" line); `live_changed_count` > 0 → the **Live changed since this draft (n)** banner (§ 8.5) |
| card `moved`, `live_vehicle` | § 6.2 |
| column `driver`, `driver_changed` | The draft's default driver; `driver_changed: true` when the draft changes it, also when the bus loses its driver because the draft gives him to another bus |

Money, gaps, clashes and legs are worked out on the draft's placement and drivers. `GET /fleet_plan/board/fit?draft_id=&key=` ranks the
buses as the draft has them.

### 8.1 List, start, edit, delete

| Call | Notes |
| --- | --- |
| `GET /fleet_plan/drafts?status=draft\|applied` | Paged. Open drafts first, then the newest. Row: `id, name, effective_from, note, status, lock_version, created_by { id, name }, created_at, updated_at, applied_by, applied_at, moves_count, drivers_count, pending_requests_count` (`moves_count` = stored moves; the board's `changes_count` is against Live now) |
| `GET /fleet_plan/drafts/:id` | One row |
| `POST /fleet_plan/drafts { name, effective_from, note, copy_from_id }` | **New Draft**. `201`. `copy_from_id` = "Starts from the open draft's changes" (its moves and driver changes). `422` "Give the draft a name" (code `name_required`; also for a missing `name`), "Pick the date it takes effect, from today on" |
| `PATCH /fleet_plan/drafts/:id { name, note, effective_from, lock_version }` | **Edit**. A new date takes a new base from Live on that date: moves of cards still in Live are kept, driver changes are kept |
| `DELETE /fleet_plan/drafts/:id` | `204`. Nothing in Live changes. An applied draft is kept (`422 applied`) |

### 8.2 Undo

There is no undo endpoint. Undo / Ctrl+Z = send the opposite call with the value from before: a move back to the bus the card had in the
draft (or to Live's bus: that drops the move), a driver change back to the driver before. Keep the steps in the browser, as the
prototype does (`pnUndo`, last 30). Each call answers the new board with the new `lock_version`.

### 8.3 Move a card: `PATCH /fleet_plan/drafts/:id/items/:key { vehicle_id, lock_version }`

`409 { code: "held", details: { by } }` when a colleague is dragging that card in this draft ([§ 14](#14-live-presence-and-held-cards-v4-c3)); a stale `lock_version` `409` carries `details { by, at }` (who changed the draft last).

Drag and drop, Best Bus > **Put on This Bus**, **Move to Unassigned** (`vehicle_id: null`), **Back to Live's Bus** (Live's `vehicle_id`).
A move onto the bus Live has is **not a change** (the move is dropped). Any bus in use (own or operator); a bus too small or busy is
allowed (the board shows it). `422 not_in_live` for a key that is not a fixed card on the draft's date. Answer: the draft's board
(`?one_off=1&show_sb_operator=1` on the call keep the View toggles).

### 8.4 Change a driver: `PATCH /fleet_plan/drafts/:id/drivers/:vehicle_id { driver_id, lock_version }`

**Change** on a column header: the bus's default driver from the draft's date (`driver_id: null` = no default driver). Own buses only
(`422`); an active driver (`422`). Setting the driver the bus already has drops the change. A driver taken from another bus leaves that
bus with **no** default driver (the board and Compare show it; Apply writes it). Answer: the draft's board.

### 8.5 Live changed since this draft: `GET /fleet_plan/drafts/:id/live_changes`

What changed in Live on the draft's date since the draft's base was taken (someone moved a trip From This Date On in the Scheduler, a
School Bus route got another regular bus, a draft was applied, a trip was added or removed). `meta.count`, `meta.counts { moved, added, removed }` (all three keys, `0` when none).

| Field | Description |
| --- | --- |
| `key`, `title`, `kind`, `kind_name`, `trip_id`, `school_route_id`, `start_hm`, `end_hm` | The card |
| `change` | `moved` (Live has it on another bus than the base), `added` (a new fixed trip in Live), `removed` (no longer in Live on that date) |
| `base_vehicle`, `live_vehicle` | `{ id, plate }` or `null` (Unassigned) |
| `draft_vehicle`, `draft_moved` | Where the draft has it ("Your draft has it on PD5126A") when the draft moved it |
| `origin` | Where the change came from: `{ from: "scheduler", by { id, name }, at }` (a From This Date On move / Assign page, else the last edit of the trip), `{ from: "school_bus", by, at }` (a regular bus change of the route), `{ from: "plan", draft { id, name }, by, at }` (written by applying or approving another draft). `null` on `removed` |

**Review**: `POST /fleet_plan/drafts/:id/live_changes/:key { decision, lock_version }` → the draft's board.

| `decision` | For | Effect |
| --- | --- | --- |
| `keep` | moved | **Keep My Plan**: the draft keeps the bus it had (its move, or the old base bus as a move) |
| `take` | moved | **Take Live**: the draft's move is dropped, the card follows Live |
| `add` | added | **Add to Draft** |
| `noted` | removed | **Noted** |

Each decision takes Live now as the card's base, so it leaves the list. A decision that does not fit the row (or a row already gone) =
`422 not_listed`.

### 8.6 Compare with Live: `GET /fleet_plan/drafts/:id/compare`

Also the data of the **Apply Draft** dialog.

| Field | Description |
| --- | --- |
| `send_later_default`, `send_hours` | The Apply dialog's Send Later picker: up to the earliest change you approve with `window: "ask"`; `null` / `[]` when none |
| `moves[]` | `key, source, title, kind, kind_name, trip_id, school_route_id, start_hm, end_hm, from, to` (`{ id, plate, ownership, operator }`, `null` = Unassigned), `revenue_month`, `approval` (`sb` School Bus route / `mgr` any other fixed trip), `you_approve` (written at Apply; else "Waits for a School Bus admin / a manager"), `notice` (§ 9.2: `{ window, hours, first_run_at, audience, audience_text }` if written now; `{ window: "none" }` when nobody is told), `operator_pay` (a trip moved to an operator bus: `{ agreed { amount, basis } \| null, budget { amount, basis } \| null }` to pre-fill **Pay [plate]'s operator per run (S$)**; `null` otherwise) |
| `drivers[]` | `vehicle { id, plate }, from, to` (`{ id, name }` or `null`), `implied` (the bus loses its driver to another bus in the draft) |
| `buses[]` | `vehicle`, `revenue_change` (revenue a month gained `+` or lost `-`) |
| `warnings` | `clashes[] { vehicle, keys, titles }`, `unassigned[] { key, title }`, `confirm` (Apply will ask) |
| `counts` | `changes`, `written_now`, `waiting`, `drivers`, `notices { soon, ask, opt }` (only changes you approve) |

## 9. Apply Draft

### 9.1 `POST /fleet_plan/drafts/:id/apply { notice, send_at, notice_soon, notify_now, pay, force, lock_version }`

| Param | Description |
| --- | --- |
| `notice` | `send_later` (default) \| `send_now` \| `keep_pending` \| `dont_send`: for changes 1 hour – 7 days ahead |
| `send_at` | With `send_later`: the full hour. Each trip it is too late for takes its own next hour, else waits as Keep Pending. `422` when off the hour or past |
| `notice_soon` | `send_now` (default) \| `dont_send`: for changes under 1 hour ahead (`dont_send` when `notice` is `dont_send`) |
| `notify_now` | Changes more than 7 days ahead are told only when this is `true` |
| `pay` | `{ "<key>": "85.00" }` per run, for trips moved to an operator bus (§ 8.6 `operator_pay`). Empty = the pay already agreed with that operator on the trip, else none (set it later in the Scheduler) |
| `force` | `true` after the user confirmed the warnings |

Errors: `422 no_changes` (no move and no driver change), `422 confirm` (clashes or cards on Unassigned; `details { clashes, unassigned }`:
show them and send again with `force: true`), `422 date_passed` (Takes Effect On is in the past: edit the draft), `422 applied`, `409`.

What it writes, in one go from `effective_from` (all or nothing):
- **Scheduler trips** (every trip kind): a From This Date On assignment per trip, bus and pay (it shows on the Assign page; earlier dates
  keep the old bus). A move to an operator bus carries the operator pay.
- **School Bus routes** (any school): the route's regular bus from the date (there is no "To do in School Bus" step: every school is in
  the same database).
- **Default drivers**: the bus's driver schedule from the date; a driver moved from another bus leaves that bus without a default driver.
  The driver gets the "Vehicle assigned" notice in the Driver app as usual.
- **Changes you may not approve** (§ 10) are not written: each becomes a pending request; the card stays on its bus.
- **Notices** (§ 9.2), a **version** of the plan (Version History, V4-F4), and the draft becomes `applied` (read only, kept).

Answer: `data` = the draft (status `applied`), `meta { written, waiting, request_ids, drivers, notices { sent, pending, not_sent }, version_id }` (`pending` = Send Later and Keep Pending).
Flash, as the prototype: "Draft X applied from Mon 4 Jan. 1 waiting for approval. 2 notices to send (in your notifications)".

### 9.2 Telling drivers, riders and parents

The Bus Change Notice rule (V4-E1, [bus-change-notices.md](bus-change-notices.md)), counted from the moment the change is written to the
first changed run: under 1 hour by `notice_soon`, 1 hour – 7 days by the `notice` choice, more than 7 days only with `notify_now`. One notice per
trip and bus (`source: "plan"`, `fleet_plan_draft_id`, message ending "Changed in Plan"); School Bus routes tell the driver and parents. They
show on the Bus Change Notices page (`?source=plan` = the Plan **Notices** button) and in the bell like Scheduler notices.

## 10. Approvals

Every fixed-trip change in a draft needs an approver: a **School Bus route** a School Bus admin (`sb`: Super Admin, Admin or the
**Schools & Riders** permission), **any other fixed trip** a manager (`mgr`: Super Admin, Admin, or **Fleet & People** +
**Finance Dashboard**, the Operations Manager rights). When the person applying is that approver the change is written at Apply; otherwise
it waits here. Driver changes need no approval.

| Call | Notes |
| --- | --- |
| `GET /fleet_plan/requests?status=pending\|approved\|declined&mine=1` | Paged, pending first. `mine=1` = pending ones you may decide. Row: `id, item_key, trip_id, school_route_id, title, kind, kind_label` ("School Bus admin" / "Manager"), `draft { id, name }, from_vehicle, to_vehicle, effective_from, pay_amount, pay_basis, status, created_by, created_at, decided_by, decided_at, note, can_decide`. `meta { counts { pending, approved, declined }, waiting_for_you, approver_kinds }` |
| `POST /fleet_plan/requests/:id/approve { note, notice, send_at, notify_now }` | Writes the change from its date (from **today** when that date has passed: `note` "Written from …"). `notice` defaults to `keep_pending` (a change within 7 days waits in the approver's bell; under 1 hour it is sent at once unless `dont_send`). The card no longer in Live, or already on that bus: approved, nothing written, `note` says why. `meta { written, notices }` |
| `POST /fleet_plan/requests/:id/decline { note }` | The card stays where it is |

`403` when you are not an approver of its kind; `422 decided` when it was already decided. A later draft applied with a change to the same
card closes an older pending request (`declined`, note "Replaced by draft …").

**Plan (n)** in the Trips menu: `GET /trip_notifications` `meta.plan_requests_waiting` (or `meta.waiting_for_you` above).

---

## 11. Version History

A version is a **snapshot of Live on a date**: every fixed item on its bus (title, kind, times, revenue a month, passengers) and each own
bus's default driver. One is saved by every **Apply Draft** (`auto: true`, `draft` set, named "Applied: <draft>") and one by **Save Version**
(`auto: false`). Versions are never changed or deleted. Every company user reads; Save Version follows the Scheduler (a Convoy Admin gets `403`).

| Call | Notes |
| --- | --- |
| `POST /fleet_plan/versions { name, date }` | **Save Version** of Live on `date` (default today; a year back to two years ahead). `name` required (`422 name_required`). `201` with the row below |
| `GET /fleet_plan/versions?auto=0\|1&page=` | Paged, newest first. Row: `id, name, date, auto, created_at, created_by { id, name }, draft { id, name } \| null, items_count, drivers_count` |
| `GET /fleet_plan/versions/:id` | **View**: a read-only board (below) |
| `GET /fleet_plan/versions/:id/compare` | **Compare with Live** (below) |

### 11.1 View: `GET /fleet_plan/versions/:id`

`data { version, read_only: true, columns, cards, totals }`. `columns`: Unassigned first (`{ id: null, unassigned: true, card_keys, revenue }`), then
the buses that carried an item or had a default driver in the snapshot (own buses by the manual order, then operator buses by plate):
`{ id, plate, seats, size, size_label, ownership_type, team { id, name, color } \| null, below_break_even (always `null`: no costs in a snapshot), make, model, ownership, archived, operator { id, name }, driver { id, name } \| null, card_keys, revenue }`. `cards`:
`{ key, title, kind, trip_id, school_route_id, start, end (minutes), start_hm, end_hm, vehicle_id, revenue_month, pax }`. `totals { cards, revenue, unassigned }`.
The snapshot keeps revenue, not costs, gaps or legs: show the board without the money parts and use Compare for what changed.

### 11.2 Compare with Live: `GET /fleet_plan/versions/:id/compare`

The version against **Live now on the version's date** (same rules as the board). `data`:

| Field | Meaning |
| --- | --- |
| `moved[]` | Items on another bus now: `key, title, kind, start_hm, end_hm, from { id, plate, ownership, operator }, to {…} \| null, revenue_month` |
| `added[]` | In Live now, not in the version: `key, title, kind, start_hm, end_hm, to, revenue_month` |
| `removed[]` | In the version, gone from Live (ended or cancelled): `…, from, revenue_month` |
| `drivers[]` | Default driver differs: `{ vehicle { id, plate }, from { id, name } \| null, to \| null }` (from = the version, to = Live now) |
| `buses[]` | Revenue a month per bus where it differs: `{ vehicle, version_revenue, live_revenue, revenue_change }` (Live − version) |
| `counts` | `moved, added, removed, drivers, same` |

## 12. Bus order: `PATCH /fleet_plan/order { vehicle_ids: [3, 1, 2] }`

Dragging a bus column onto another sends the whole new order of the buses on the board (own buses, in screen order, Unassigned left out).
The listed buses get `position` 0, 1, 2…; own buses that had a position but are not listed follow them. Saved for everyone (the same
`position` as section 2); the board's columns and `GET /fleet_plan/vehicles/:id/goals` `own.position` follow it. Answers
`data [{ id, plate, position }]`. `422` for an empty list, a bus twice, a non-numeric id; `404`-style `422 not_found` for an unknown or archived bus;
`403` for a Convoy Admin. The Order menu (Manual / Plate / Size / Revenue / Gross profit) is sorted in the browser and stays in `localStorage`.

## 13. Notices button

The **Notices** button at the top of Plan opens the same list as Bus Change Notices filtered to Plan: `GET /bus_change_notices?source=plan`
(see [trips.md](trips.md) Bus Change Notices). Nothing new on the server.

---

## 14. Live presence and held cards (V4-C3)

Subscribe to `WorkspaceChannel` with `page: "plan"` ([websocket.md § 7](../websocket.md#7-convoy-os-presence-held-trips-instant-refresh)).

- **Avatars / people list**: `presence` with `plan { draft_id, date }` (`draft_id` null = Live) says which draft and date a colleague looks at; **click an avatar** = open that draft and date. "Same plan" = same `draft_id`.
- **Held cards**: send `hold { key, draft_id }` when a card drag starts (every ~3 s), `release { key, draft_id }` on drop. Holds are per draft. A card moved in a draft that someone holds answers `409 held` (§ 8.3).
- **Instant refresh**: `saved { page: "plan", draft_id, keys, by }` after any draft change (create, edit, delete, move, driver, review, Apply): refetch the draft's board. Apply also sends `saved` on the Scheduler page.
- **Not built**: the card a colleague drags shown on the bus they are over, and live mouse pointers.

---

## 15. Unconfirmed Trips (V5-C2)

A trip being discussed with a client but not confirmed (a quote), typed in with what is known and put on a bus (or Unassigned) to see how it
would fit. **Company-wide**: the same unconfirmed trips show on Live **and every draft**, never on a saved version (§ 11) and never in Live
changed since / Compare / Apply (§ 8–9). They never reach the Scheduler, drivers, riders or clients.

| Field | Description |
| --- | --- |
| `title`, `client_name`, `client_id` | Title **or** client required ("Give it a name or a client"). The client is free text; `client_id` optionally links a Managed Client (its name is copied into `client_name` when that is blank). `title_shown` = title, else client, else "Unconfirmed trip" |
| `kind` | `corporate_shuttle` (default; blank = default) \| `school_run` \| `ad_hoc` \| `airport_transfer` \| `disposal`; `kind_name` |
| `start_time`, `end_time` | `"HH:MM"` in; out as `start_time_hm` / `end_time_hm` (+ minutes `start_time` / `end_time`). Both required, end after start, no past midnight |
| `days` | Weekdays `0`–`6` (0 = Sunday). `[]` = **every day** (`every_day: true`), counted as 5 a week for the runs |
| `from_text`, `to_text` | Text only (≤ 160), no map pins: no km, gaps next to it are unknown |
| `seats`, `monthly_price` | Blank = 0. `runs_month` = days a week × 4.33, rounded |
| `vehicle_id` | Any bus in use (own or operator), `null` = Unassigned; `vehicle { id, plate, seats, archived }` |
| `note` | ≤ 500 |
| `lock_version`, `created_by`, `key` | `key` = the card key on the board (`p|<id>`) |

- **List** (the **Unconfirmed (n)** button): `GET /fleet_plan/unconfirmed_trips` → `data [...]` in the order they were added, `meta {}` (no paging).
- **Add**: `POST /fleet_plan/unconfirmed_trips { title, client_name, client_id, kind, start_time, end_time, days, from_text, to_text, seats, monthly_price, vehicle_id, note }` → `201`.
  `422` for the rules above, `"That bus is no longer in use"`, `"That client is not one of yours"`.
- **Edit**: `PATCH /fleet_plan/unconfirmed_trips/:id { …, lock_version }` → `200` (stale `lock_version` → `409`). **Delete**: `DELETE …/:id` → `204` (ask first, as the prototype).
- **Drag on the board** (Live or any draft, an applied draft too): `PATCH /fleet_plan/unconfirmed_trips/:id { vehicle_id }` (`null` = Unassigned). It changes the
  unconfirmed trip at once for everyone; it is **not** a draft move and starts no draft. `PATCH /fleet_plan/drafts/:id/items/p|…` answers `422 unconfirmed_trip`.
  The answer is the record: refetch the board. Best Bus works for it: `GET /fleet_plan/board/fit?key=p|<id>` (URL-encode the `|`).
- **Undo / Redo** (FE history): replay the opposite call (the old `vehicle_id` / fields, a `POST` with the old fields after a delete — a new `id`).
- **On the board**: a gold striped card (§ 6.2). It counts in the bus's `revenue` (`monthly_price` as typed), clashes, the bus being not idle and the
  **shared-cost divisor** (§ 6.3); no km, no operator pay (an operator bus counts it in `operator_pay_unset`). `totals.trips` / `unassigned` leave it out;
  `totals.unconfirmed` / `totals.unconfirmed_revenue` count it.
- **Convert to Trip**: `GET /fleet_plan/unconfirmed_trips/:id/trip_form?date=<the Plan date>` → `data { fleet_plan_unconfirmed_trip_id, client_name, recurring, trip }`,
  `trip` in the `POST /trips` shape: `kind`, `title`, `client_id` (the linked client, else a client with exactly that name, else `null`: let the user pick or add
  `client_name`), `starts_on` = date, `start_time`, `end_time`, `days` (none typed → Mon–Fri; `[]` when not recurring), `pax` = seats, `notes`, `vehicles_count: 1`,
  `stops_attributes` [from (pu), to (do)], `vehicle_slots_attributes` [the bus], `vehicle_requirements_attributes` (the bus's type by seats, else by `seats`, when one fits),
  `price` + `price_basis: "month"` when a monthly price is set. `recurring` = Shuttle / School Run / more than one day. Open the trip form with it ("Fill in the rest,
  then save. The unconfirmed trip is removed when the trip is saved"), then `POST /trips { trip, fleet_plan_unconfirmed_trip_id }`: the unconfirmed trip is deleted in
  the same transaction (a refused trip keeps it; already gone is fine).
- **Realtime**: every write (and a Convert) sends `saved { page: "plan", draft_id: null, keys: ["p|<id>"] }`: a `p|` key means refetch whatever board is shown (Live or a draft).
- **Convoy Admin**: reads (list, board); writes and `trip_form` `403`.

