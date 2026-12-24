# Dashboard — API Guide

The Dashboard (rail icon `dashboard`, the Company Dashboard): cards in six sections — Operations, School Bus, Fleet and
People, Driver Pay, Money, Clients — on up to 6 pages of an 8-column grid. **Since V7-C2 the cards follow the person's role**
(prototype `logic/dash-roles.js`): each role starts with its own pages and period, a company may change what a role starts
with (View As > Customise), and a person's own layout always wins.
Conventions are in [README.md](../README.md); paths start with `/api/v1`. Every call needs the **`dash`** permission (Company Dashboard; `403` without it, Admins and
Super Admins always have it); each card also needs its own permission (table below). A Convoy Admin can read but not save (`PUT` and `PATCH` answer `422` "View only. Convoy Admin cannot change company data"; saving a role answers `403`).

## Contents

1. [Cards, roles and layout](#1-cards-roles-and-layout)
2. [View As and Customise a role](#2-view-as-and-customise-a-role)
3. [Figures](#3-figures)

---

## 1. Cards, roles and layout

| Action | Call |
| --- | --- |
| The cards this user may see (tray, sections, default sizes) | `GET /dashboard/widgets` |
| The user's layout (their own, else their role's) | `GET /dashboard/layout` |
| Save the user's own layout (Customise on My Dashboard) | `PUT /dashboard/layout { pages: [...], period? }` |
| Keep the period picked / the page open (the cards keep following the role) | `PATCH /dashboard/layout { period, page }` |
| Reset: back to the role's cards and period | `DELETE /dashboard/layout` |

Widgets: `{ role { id, name, as }, sections [{ key, title }], widgets [{ key, section, title, icon, page, link, cols, rows, locked, can_open }], cols: 8, max_pages: 6 }`.
`page` = the page id the card's Open button goes to (`opsctl`, `trips`, `scheduler`, `bookings`, `applications`, `plans`, `library`, `maint`, `fuel`, `payearn`, `paydrv`, `cinv`, …: the same
ids as [integration.md](../integration.md)); `link` = its label; **`can_open`** = the user may open that page (show the Open button only then);
`locked` is only ever `true` in View As (§ 2). Sections: `ops`, `sch` (School Bus), `fleet`, `hr` (Driver Pay), `money`, `cl`.

| Key | Title | Who sees it (any one) |
| --- | --- | --- |
| `otp`, `today`, `util`, `clotp` | On-Time Starts, Trips, Fleet Utilisation, On-Time Starts by Client | Everyone with `dash` |
| `late` | Late Starts and Missed Pick-ups | `vehicles`, `plans`, `planview` |
| `unas`, `bkreq`, `off`, `docs`, `maint`, `fuel` | Unassigned Trips, Booking Requests, Vehicles Off the Road, Documents Expiring, Workshop Visits, Fuel and Energy to Check | `vehicles` |
| `alerts`, `compl` | Open Ops Overview Alerts, Complaints and Incidents | `vehicles`, `plans` |
| `schs` | Riders by School | `plans`, `planview`, `schools`, `finance`, `finview` |
| `schreq` | School Bus Requests | `plans`, `schools`, `finance` |
| `schplan` | Route Plans | `plans`, `planview` |
| `libreq` | New Stops to Check | `library` |
| `duty`, `away`, `noshow` | Drivers, Drivers Away, Driver No-Shows | `vehicles`, `hr` |
| `pay`, `payset` | Driver Pay to Confirm, Default Pay Scheme | `hr` |
| `rev`, `profit`, `topbot`, `loans` | Revenue, Fleet Profit, Vehicles by Profit, Loan Instalments | `vehfin` only (Finance alone no longer shows them) |
| `coll`, `cinv`, `opp` | Collections, Client Invoices, Operator Payments | `finance`, `finview` |
| `clrisk` | Clients at Risk | `vehicles`, `plans`, `finance`, `finview` |

A company with **no school** has no School Bus cards (`schs`, `schreq`, `schplan`, `libreq`, `coll`): they are left out of the
tray, the layouts and the figures.

**Roles.** The role is worked out from the permissions, as on Settings > Users: `owner` (Super Admin; also a Convoy Admin),
`admin`, `opsmgr`, `planner`, `opsexec`, `libmgr`, `fleet`, `finmgr`, `finops`, `hradmin`, `viewer`, else `custom` (own mix:
every card the permissions open, the ones that need action first, Past 7 days). Standard starts (server file
`config/presets/dashboard_roles.yml`, copied from the prototype): owner / admin Past 7 days, 5 pages (Overview, Operations,
School Bus, Fleet and People, Money); Operations Manager Today, 3 pages; Planner and Operations Executive Today; Library
Manager, Fleet Manager and Viewer Past 7 days; Finance Manager, Finance Ops and HR Admin This month.

Layout: `{ role { id, name, as: false }, pages: [{ name, items: [{ widget, x, y, cols, rows, locked }] }], period, page, saved, follows_role, role_saved, updated_at }`.

- `saved: true` / `follows_role: false` = the user arranged their own pages (`PUT`); it always wins over the role.
- `follows_role: true` = the pages are the role's start (the company's own version when `role_saved: true`, else the standard one).
- `period` = the user's pick when they made one (`PATCH`), else the role's. `PATCH { period, page }` never stores pages, so
  "period only" keeps following the role (and picks up later changes to the role).
- `DELETE` (Reset) removes both: back to the role's cards and period.
- Cards the user may no longer see (permissions changed) are left out when the layout is read; an empty page is dropped.
- `PUT` sends the whole layout; cards the user may not see are dropped. `422` "Pages can be 1 to 6", "Page 1 needs a name",
  "Page 1 has a widget out of the grid" (x + cols ≤ 8, rows 1–6), unknown `period`.

## 2. View As and Customise a role

For people who may manage users (`users` permission, Admin, Super Admin; Convoy Admin can look but not save). Every other
caller gets `403`. Roles that can be viewed: every ready-made role but Super Admin and Admin (`422` `unknown_role` otherwise).

| Action | Call |
| --- | --- |
| The roles of the View As picker, and whether the company changed each | `GET /dashboard/roles` → `[{ id, name, saved, updated_at, updated_by }]` |
| What the role starts with | `GET /dashboard/roles/:role` → `{ role { id, name, as: true }, period, pages, saved, updated_at, updated_by }` |
| The role's figures | `GET /dashboard?as_role=:role&period=` |
| The role's tray (Customise) | `GET /dashboard/widgets?as_role=:role` |
| Customise: save what everyone in the role starts with | `PUT /dashboard/roles/:role { period, pages }` |
| Back to the standard start of the role | `DELETE /dashboard/roles/:role` |

- The role's cards are those the **role** may see. A card the role sees but the **viewer** may not comes back
  `locked: true` in the pages and the tray, and as `{ "locked": true }` (no figures) in `GET /dashboard`: the server never works
  out figures the viewer may not see (Q16). Show it as a locked card with no numbers.
- The other figures are the viewer's own view of the data (e.g. `schreq` / `schplan` / `coll` cover the schools the viewer may open).
- Saving a role keeps the cards the role may see (locked ones too) and drops the rest. People of that role who arranged
  their own keep theirs; those who only picked a period follow the new start.
- The line under the title: company | `role.name` | period (prototype); with `role.as: true` show "You are looking at the … dashboard".

## 3. Figures

`GET /dashboard?period=today|d7|d30|month|last_month&widgets[]=otp&widgets[]=rev&as_role=` (no `widgets` = every card of the view; cards outside the view are not answered):

```json
{ "role": { "id": "fleet", "name": "Fleet Manager", "as": false },
  "period": { "key": "today", "from": "2026-11-02", "to": "2026-11-02", "compare": "same day last week" },
  "widgets": { "otp": { "available": true, "value": 50.0, "runs": 2, "on_time": 1, "change": null, "allowance": 5, "series": [...] },
               "noshow": { "available": false, "reason": "No-shows are not recorded yet" },
               "pay": { "locked": true } } }
```

`period`: `today`, `d7` (7 days), `d30` (30 days), `month` (month to date), `last_month`; `change` is against `compare`.
Widgets that look at now or ahead have a `note` ("Shows today, so the period does not change it", …): show it under the widget.
`available: false` → show the `reason` in an empty widget (only `noshow`: no-shows are not recorded anywhere yet).

| Widget | Fields |
| --- | --- |
| `otp` | `value` (% runs with no stop later than the company's on-time minutes), `runs`, `on_time`, `change`, `allowance`, `series [{ date, pct }]` |
| `late` | `count` (late runs), `missed_pickups` (stops skipped), `series [{ date, count }]` (late + missed a day), `list [{ occurrence_id, date, trip_label, client, plate, driver, late_minutes }]` |
| `today` | `total`, `completed`, `scheduled`, `missed` (V7-A1), `cancelled`, `change` (runs), `running` (started, not ended), `still_to_run`, `average_a_day`, `busiest { date, count }`, `by_client [{ client_id, name, runs }]`, `series [{ date, count }]` — Today: "Right Now" Done / Running / Still to run; other periods: Summary + Busiest day |
| `unas` | `count`, `list [{ occurrence_id, date, start_time, trip_label, title, client, missing: bus \| driver \| both }]` — next 7 days: runs with no bus, or an own bus with no driver ("No bus" / "No driver" / "No bus or driver") |
| `alerts` | `count` (trips flagged now), `action`, `at_risk`, `note`, `list [{ occurrence_id, plate, title, message, severity: 2 Action \| 1 At Risk }]` — live, from [Ops Control](ops-control.md); `period { raised, escalated, avg_ack_seconds }` = "In the Period" (alerts raised in the period, escalated to the Ops Manager, average time to acknowledge; `null` when none was acknowledged) |
| `compl` | `count`, `change`, `list [{ occurrence_id, date, trip_label, reason }]` — runs in the period with an issue raised (Raise Issue on a run in the Scheduler drawer / Trip History; `reason` = its text), latest 5 |
| `util` | `value` (% hours on runs of hours available: 12 a day per own vehicle), `change`, `vehicles` (**a count**: own vehicles), `hours_a_day` (12), `series [{ date, pct }]` (one per day of the period) |
| `off` | `count`, `list [{ vehicle_id, plate, reason, kind, back_on }]` (maintenance today, vehicle down); `kind` = the maintenance kind (Service, Repair, Tyres, Inspection, Other) or "Replaced" (badge), `back_on` = ISO date the vehicle is expected back (the day after the visit, or the day after the replacement ends) |
| `docs` | `count`, `expired`, `list [{ vehicle_id, plate, document: COE \| Road Tax \| Insurance, expires_on }]` — next 60 days |
| `duty` | `active`, `driving_today`, `without_bus`, `pending_invites` |
| `rev` | `value` (client price of runs not cancelled), `change`, `change_pct`, `series [{ date, amount }]`, `month { revenue, cost, profit }` (this month from Vehicle Financials) |
| `profit` | `revenue`, `cost`, `profit`, `margin`, `change` (on last month), `ytd` (profit of this year's months), `vehicles [{ vehicle_id, plate, profit }]` (By Vehicle, best first), `chart [{ month: "2026-10", revenue, cost, profit }]` (12 months to this month, oldest first) — this month, from Vehicle Financials |
| `topbot` | `top` (best 5), `bottom` (lowest 5, empty with 5 vehicles or fewer) `[{ vehicle_id, plate, profit, change }]` — this month vs last |
| `coll` | `bills`, `billed`, `collected`, `outstanding`, `not_paid` (bills not fully paid), `overdue` (amount), `overdue_bills`, `note` — School Bus bills of the schools the user may open, as of today (the `kpis` of [School Finance › Collections](school-bus-finance.md#6-company-finance-pages)); with 2 or more schools it adds `by_school [{ school_id, name, bills, outstanding, overdue, overdue_bills }]`; "Overdue" tile = `overdue` + "`overdue_bills` bills past due and grace" |
| `opp` | `waiting`, `waiting_items`, `waiting_operators` ("from N operators"), `approved_unpaid`, `approved_unpaid_batches` ("N batch"), `next_pay { date, number, amount }` |
| `loans` | `due`, `count`, `overdue`, `overdue_amount`, `list [{ vehicle_id, plate, lender, due_on, amount, overdue }]` — this month and overdue |
| `bkreq` | `count` (waiting for the office), `to_approve` (Ready for Approval), `cancellations` (Cancellation Requested), `client_to_acknowledge` ("Waiting for the Client": changed bookings to acknowledge), `list [{ booking_id, number, customer, first_day, kind: approve \| cancellation }]` (12, soonest first; badge To Approve / Cancellation) |
| `schs` | `riders` (all schools, today), `schools`, `routes`, `without_bus`, `not_on_route`, `requests`, `by_school [{ school { id, name }, riders, routes, without_bus, not_on_route, requests (to answer), owed { outstanding, overdue, overdue_bills } \| null }]` (most riders first; `owed` only with `finance` / `finview`, else `null`) — one call for every school the user may open (grouped queries; value `riders`, sub "Riders today. Both schools / All N schools"; a row's click opens that school's dashboard, page `dashboard`) |
| `schreq` | `count`, `overdue`, `to_acknowledge`, `answers_due`, `changes`, `to_end`, `text`, `list [{ request_id, academic_year_id, code, child_name, school { id, name }, tab, kind, what, text, tone: over \| soon \| ok }]` (12, most urgent first) — the bell's list (`GET /bus_requests/alerts`) over the schools the user may open; badge Overdue / Soon / To Do. With 2 or more schools it adds `by_school [{ school { id, name }, count, overdue }]` (most first) |
| `schplan` | `routes`, `without_bus`, `not_on_route` (riders the plans left off a route), `schools_without_plan`, `by_school [{ school { id, name }, sessions ["AM", "PM", "CCA"], routes, without_bus, riders, not_on_route, badge: no_plan \| needs_bus \| riders_not_on_route \| ready }]` — plans in use today; value "`without_bus` of `routes`" when some need a bus |
| `libreq` | `count`, `list [{ stop_id, code, name, school, requested_by, requested_at }]` (12, oldest first) — stops waiting in the Stop Library |
| `maint` | `count` (visits in the next 30 days), `to_record` (past visits still open: invoice to record), `list [{ visit_id, vehicle_id, plate, date, kind, workshop, work, in_days }]` (10), `to_record_list` (same rows, latest 8) |
| `fuel` | `count` (entries that look wrong, not checked), `spent_this_month`, `list [{ alert_id, vehicle_id, plate, date, kind, message }]` (10) |
| `away` | `count` (time off / leave in the next 14 days), `today`, `list [{ time_off_id, driver_id, operator_driver_id, name, label, starts_on, ends_on, away_today }]` (12) |
| `pay` | `count` (drivers to confirm for last month), `month` ("2026-10"), `held` (trips held by an issue last month), `held_this_month`, `list [{ driver_id, name, runs, held, status: held \| to_confirm }]` (12, held first) — from the runs, as HR > Earnings |
| `payset` | `count` (active drivers with no pay scheme of their own), `drivers` (active drivers), `default_scheme { id, name }` (`null`: no default, so these drivers get no pay — show red), `list [{ driver_id, name, plate }]` (12) — value "`count` of `drivers`" |
| `cinv` | `overdue` (amount), `overdue_invoices`, `unpaid` (all issued, not paid), `unpaid_invoices`, `drafts`, `in_log` (Invoice Log items to do), `list [{ invoice_id, number, client, due_on, balance }]` (overdue, oldest due first, 10) |
| `clotp` | `target: 95`, `clients [{ client_id, name, runs, on_time, change }]` (`change` = points against the period before, a number such as `1.2` (`null` without data)) — also the source for the `otp` widget's "By Client" list (`on_time` = % of `runs`) |
| `clrisk` | `count`, `list [{ client_id, name, reasons: ["On time 88.5% (-2.1 pts)", "On time 91.0% (+0.7 pts)", "S$1200.00 overdue"], on_time, change, badge: Below Target \| Falling \| Overdue }]` — below 95 %, falling 1 point or more on the period before, or with overdue invoices |

Clicking an item opens its page (`page` of the widget; runs: Trip History / Scheduler by `occurrence_id`).
