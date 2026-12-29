# Convoy OS — changes the front-end must make

Changes to existing Convoy OS endpoints made while building other apps (Convoy Driver) that the OS front-end has to act
on (renamed, removed or changed fields and endpoints). New optional fields are not listed here; they are in the menu
documents. Newest first. Each item: what changed, before → after, and what the front-end has to do.

## 29/12/2026 — API-ISSUES #63: `time_format` on the public pages

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /public/booking_forms/:slug` `company.time_format`, `GET /public/bookings/:code` / `view/:view_code` `company.time_format`, `GET /public/tracking/:token` `time_format` (new) | — → the company's `"12"` / `"24"` | Format the pages' `HH:MM` fields with it. Portal: [client-portal fe-updates](../client-portal/fe-updates.md) |

## 29/12/2026 — Map zones for all of Singapore (V9-F1): `GET /map_zones` (new)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /map_zones` (new) | the FE drew its own URA Zones layer from its own data (only 32 subzones, east / north-east) → the server now has all of Singapore (5 regions, 55 planning areas, 332 subzones) and serves the light outlines | Draw Layers > URA Zones from this call instead of a bundled file; cache it (long TTL + ETag) and show the `credit` text while zones are on screen |
| 2 | Stop Library / Stop Assignment: a stop's Stop ID (`subzone_code`, `subzone`) | "No URA subzone found" for any point outside the old 32 subzones (east / north-east only) → every point in Singapore resolves to a subzone | None; a west-side stop that used to fail now gets a Stop ID |

Details: [school-bus-stops.md § 6](school-bus-stops.md#6-map-zones-the-ura-zones-layer).

## 29/12/2026 — School Bus: the CCA fee on top of an agreed fare

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `fare_check.suggested` (new), `fare.new` of a change of service that only adds or drops the CCA bus | Bus Fares → the fare agreed with the parent stays, the CCA fee is added or taken off | Start the fare field with `suggested`, not `amount` |
| 2 | `quote.cca_amount`, `fare_offers[].cca_amount` (new) | — → the CCA bus in the amount: `0` = not part of it, `null` = not recorded (older offers) | Optional |
| 3 | Family Bills of a child with an agreed fare who starts the CCA bus later | the agreed fare only, with a note in `skipped` → agreed fare + "CCA bus" line. `skipped` speaks up only when the offer did not record it, or when the child stopped the CCA bus and the agreed fare still has it in | None |

## 29/12/2026 — School Bus: split plans, CCA fee, the school pays (follow-ups of V9-E2 / E3)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | A confirmed request that splits a route plan | from the date the route lost its cover buses, covers of one run, Route Charges and what was changed by hand on its runs; the runs got new ids → they go on; a run keeps its `id` (its `route_id` is the new version's) | None. A cover bus across the date is two rows, one per version |
| 2 | Suggested fare (`quote_default`, `fare_check`), `fare` on a request | without the CCA bus → with it when Bus Fares charge it per billing period. `fare_check` has `fare` and `cca` (new); `amount` is the sum | Show "S$150.00 + CCA bus S$60.00" when `cca` is set |
| 3 | Family Bills, a bill to a school per student, Dashboard, Plan Estimate | no CCA bus → a line "<child> \| CCA bus" on the next drafts for riders with CCA days. Bills issued do not change and get no Billing Difference for it. A fare agreed as one amount before the child took the CCA bus: not added, said in `skipped` | None |
| 4 | Rider record, `cca_days` | empty for a child who asked for the CCA bus in the app → the school's CCA bus days | None |
| 5 | `confirm_change` when the school pays | a higher fare waited for the parent → Active at once | "Send to the Parent" → "Confirm Change" when Bus Fares `payer` is `school` / `bus` and the date is the one asked for |

## 29/12/2026 — Bus Service Requests confirmed on the map (V9-E2, V9-E3)

Details: [school-bus-parents § 4 Confirm from Review on Map](school-bus-parents.md#pick-tell).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /bus_requests/:id/accept`, `/confirm_change`: `pick` per session, `tell`, `stop`, `reason` (new, optional); `/confirm_stop`: `tell` | Convoy used its own best bus; nobody was told → the bus and place picked; drivers and other parents told at the time picked. Without them: the best bus, drivers the last working day before at 9:00 AM, parents now | Send what the panel shows |
| 2 | the same calls when **no bus** can take the child on a session with a plan | saved, the child was not on a bus → `422` on `pick.AM` / `pick.PM`, code `no_bus`. Accept many still accepts them and lists them in `no_bus` | Confirm off when `best` is `null`; say who has no bus after accepting many |
| 3 | `confirm_change`: another amount than Bus Fares | no reason needed → `reason` (or `note`) required, `422` on `reason` | Change Fare asks for the reason |
| 4 | A **new student** and the route plans | as before after paying; new: the bus **picked**, and `tell` counts from the payment. When the **school pays**: no first invoice, `Active` at once (`first_bill`, `offer_by` `null`) | No "hours to pay" when `status` is `Active` after Accept |
| 5 | Rows and detail: `fare`, `on_plan`, `tell`, `can.tell_now` (new); `places` now also on rows, for every kind, with `operation`, `place` and `kind: "off"` | — | Fare difference, See on Route Plans, who has been told |
| 6 | `check.code` `on_routes` "On the Route Plans" (new) | an active new child stayed `seat_held`; confirmed changes had `check: null` → `on_routes` once written into the plans | Treat it as neutral text |
| 7 | `places[].stop` of a new stop | "New stop at the child's block, after …" → the stop's name | None |
| 8 | `POST /bus_requests/:id/tell_now` (new) | — | Tell Now |
| 9 | `GET /bus_requests/:id/move_check`: `tell_driver_at` (new) | — | The first choice of When to Tell Them |
| 10 | `quote.unit`, history texts of a confirmed change | always "a month" → the school's own unit ("a semester") | Show `fare.unit` / `quote.unit`, not "a month" |
| 11 | `quote.base` | the estimate when Bus Fares had no fare → `null` | None |
| 12 | Family Bills, Dashboard, Plan Estimate | always Bus Fares → an amount agreed with the parent that differs from Bus Fares is billed until the next offer | None; explain it next to Change Fare if useful |
| 13 | First invoice of a start between two terms | the year's first bill → the next one; its month is no longer billed twice | None |
| 14 | `code: "changed"` on accept / confirm / agree | the second save won → refused when someone else answered the request | Load the request again |

## 29/12/2026 — Route changes the driver has not seen (V9-D2)

Nothing was renamed or removed. From 5:00 PM the day before a route change starts until the trip starts, while the driver has not tapped Got It.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /trip_notifications` | — → kind `route_change_not_seen` for the user who made the change, counted in `unseen_count` | Show it in the bell's Trips list; click opens Route Changes ([trips](trips.md#trips-section-start-trip-early-v3-g3)) |
| 2 | `GET /live_views/:id/board` `attention` | today's runs only → also items with the reason `route_change_not_seen` (first in the list, counted in the KPI) | **Open Route Changes, not the trip drawer,** for that code: the run may be tomorrow's ([live-ops § 2](live-ops.md#2-board)) |
| 3 | `GET /schools/:id/live` | + `route_changes` | The line at the top of School Live Ops ([live § 1](school-bus-live.md#1-live-ops-the-session)) |
| 4 | `GET /route_changes/:id`, `POST /route_changes/:id/told { trip_id }` (new) | — | The Route Changes dialog, Call, Mark as Told ([scheduler § 7.2](scheduler.md#route-changes-dialog)) |

## 29/12/2026 — Every Run From, Import Route List: told as Edit Trip; One Day and the start / end of the series

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /occurrences/:id/time` `scope: "from_here"` on a recurring trip | the driver heard "Trip changed" at once, for today and tomorrow only → a route change: told on the last working day before at 9:00 AM (now when that has passed), any date | It shows in the trip's `changes`, with Tell Now / Change Time ([scheduler § 5.2](scheduler.md#52-drawer-actions)) |
| 2 | `POST /trips/:trip_id/route_list` (Apply From on a saved School Run) | the same | the same |
| 3 | `PATCH /trips/:id` with `one_day: true` and another `starts_on` / `end_mode` / `ends_on` / `occurrence_count` | the new start or end was left out without a word → `422` on `one_day`; `changes_preview` gives `one_day_allowed: false` and the `error` | Offer From Date only when the start or end was changed. `starts_on` is the start of the series, never the date picked |

## 29/12/2026 — Bus Service Requests: Review on Map (V9-E1)

Nothing was renamed or removed. Confirm / Accept with a picked bus, and When to Tell: see V9-E2 / E3 above (built 29/12).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /bus_requests/:id/move_check?session=AM\|PM&date=&at[route_id]=` (new) | — → every bus of the session on that date: stops with old and new times, seats left, why it cannot, cost, the best one | The panel beside the map in Route Plans, one call per session, again when the date or the place of the new stop changes ([school-bus-parents § 4](school-bus-parents.md#move-check)) |
| 2 | Requests with nothing to review | `422` code `covered` (a renewal that stays on its bus) or `not_open` (decided already) | Do not show Review on Map for them |

## 29/12/2026 — Edit Trip: From Date / One Day (V9-C1)

Details: [scheduler § 7.2 Which Days](scheduler.md#which-days).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /trips/:id` body: `from`, `one_day` (new, optional, next to `trip`) | always from today → from the date picked, or that date only | Send them for a repeating trip. Without them the save still starts today |
| 2 | `PATCH /trips/:id` `meta`: `from`, `until`, `one_day`, `every_date` (new) | — | Toast "Saved from Wed 10 Feb"; say `until` when a later change follows; `every_date: true` = no date in the text |
| 3 | `data` of that save | the trip as it is today → with `from`, the trip as it runs from that date | Take the form's ids from it when the form stays open |

## 29/12/2026 — Edit Trip: Changes box, When to Tell Them (V9-C2, V9-R3)

Details: [scheduler § 7.2 Changes box](scheduler.md#changes-box), [When to Tell Them](scheduler.md#when-to-tell).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /trips/:id/changes_preview` (new) | — → the change list, the date and tell choices with their defaults, what is wrong with the date | The Changes box asks it; do not port `trip-changes.js` |
| 2 | `PATCH /trips/:id` body: `tell` (new, optional) | the driver heard "Trip changed" at once, for today and tomorrow only → at the time picked, any date. **Without `tell` the defaults apply** (last working day before at 9:00 AM) | Send When to Tell Them |
| 3 | `PATCH /trips/:id` `meta.route_change`, trip `changes` (new; also in the drawer's `trip`) | — | The Changes section of the trip details: who has been told |
| 4 | `PATCH /route_changes/:id/tell` (new) | — | Tell Now, Change Time |

## 28/12/2026 — Trips have versions (V9-R2)

Nothing was renamed or removed. Edit Trip "From Date" / "One Day" itself (`PATCH /trips/:id { from, one_day }`) comes with V9-C1; this is what
is under it. Details: [scheduler § 7.1 Versions](scheduler.md#versions).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /trips/:id?date=` (new, optional) | — → the trip as it runs on that date; without `date` as it is today | Open the trip form from a run with the run's date |
| 2 | `version` `{ from, until, one_day, changes_on }` in the full trip (new) | — | Say when the trip changes again; `one_day: true` = this date only |
| 3 | `PATCH /trips/:id` on a repeating trip | changed what earlier runs show (Trip History, reports) → from today on; earlier runs keep their stops, notes and price | None. After a save take the trip from the answer: students, photos and vehicle slots can have new ids (stops and timings keep theirs) |
| 4 | Every Run From | same call and answers; `GET /trips/:id` shows the new time once its date has come, before that with `?date=` | None |
| 5 | `POST /trips/:trip_id/route_list` | an `apply_from` before today was accepted → `422`; the answer is the trip on `apply_from` | Offer today or later |
| 6 | Driver of a run on the road, and the live screens | an edit of the route during the run moved the ticks to other stops → each tick stays with its stop | None |
| 7 | A one-off trip moved to a later date | **Fix:** its old run stayed on the old date → it goes with the trip | None |
| 8 | Shuttle Report grid, `rows[].timing.key` | place in the timetable (`1-0`) → the same, but two timings that had one place on different dates get `1-0` and `1-0-<run id>`; a stop a run did not have is `{ status: null }` | Use `key` only to tell rows apart; show nothing for a `null` status |

## 28/12/2026 — Bus Service Requests: one answer for the bus (V9-R4, V9-R7)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 **B** | `check.code` / `label` in `GET /schools/:id/bus_requests` and `GET /bus_requests/:id` | `covered`, `change`, `new`, `none` with Fits, New Stop, Bus Full, New Area, "(part)" → `bus_found`, `same_bus`, `other_bus`, `no_bus`, `seat_freed`, `not_on_route`, `no_plan`, `no_location`, `no_change`, `checking`, `covered`, `seat_held` | Show `label`, `tone`, `summary` as they are; change code that compares `code` ([school-bus-parents § 4](school-bus-parents.md#4-new-service-review-accept-first-invoice)) |
| 2 **B** | `check.kind` | removed | Use `check.code`; for "at a stop that is there already" use `check.covered` |
| 3 **B** | Filter `check=` | `change`, `new` → gone; `covered` and `none` work as before; any answer code of row 1 | Offer Bus Found, No Bus, … in the filter |
| 4 | `check` of Change of Service and Stop Service (also while waiting for the parent) | `null` → the bus answer, as for a change of address | Show the bus column on all four tabs |
| 5 | `check.covered`, `reason` (`full` / `long`), `answers[]` per session, `checked_at`, `checking` (new) | — | `checking: true`: the last answer is shown while a job works it out; load the list again after a few seconds. Default waitlist reason: `full` → "Route full", `long` → "New area" |
| 6 | `route_fit[session]` | keys kept; `kind` also `off` (the child comes off); new `operation`, `answer`, `cost` | Handle `off`; "Nothing changes for the other children" is now "No one else changes" |
| 7 | Best bus | fewest extra minutes, own bus only as one of them → lowest cost (extra minutes + student-minutes / 10), own bus kept within 3 minutes; no plan in use on the date → No Plan Yet (was checked on the latest plan) | None: another bus than before can be suggested |
| 8 | `planned.lines` | "joins AM 1, a new stop at the child's block" → "joins AM 1, Blk 216 Bedok North"; a change of address or a stop only names the sessions it changes | Show as they are |

## 28/12/2026 — School fares: one calculator, different stops, offers as a log (V9-R5, V9-E4, V9-R8)

Nothing was renamed or removed.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `different_stops` in `GET` / `PUT /academic_years/:id/fares`, `…/fares/preview`, `…/fares/copy` (new) | — → `higher` (default) \| `half_each` \| `two_one_way`; not sent in a `PUT` = kept | Bus Fares step 2 "Different Morning and Afternoon Stops", Fare Rules and the year summary, when `trip` is `both` ([school-bus-money](school-bus-money.md)) |
| 2 | Set Up School Bus answer `different_stops`, `options.different_stops` (new) | — → the same values | Fares step of the setup |
| 3 | `GET /bus_requests/:id` `fare_check` (new) | — → the fare of Bus Fares now, each place's distance, tier and prices, and `rule_text` | Fare part of a request ([school-bus-parents § 4](school-bus-parents.md#fare-check)) |
| 4 | `GET /bus_requests/:id` `fare_offers[]` (new); more fields in `quote` | `{ amount, base, unit, note, by, at }` → + `id`, `source`, `reason`, `from_on`, `answer_by`, `accepted_amount`, `accepted_at`, `declined_at`, `different_stops` | Show the history of the fare; the old fields are unchanged |
| 5 | `POST /bus_requests/:id/confirm_change` `reason`, `from` (new, optional) | — | `reason` = why the fare differs (the parent sees it); `from` = another start date |
| 6 | When the parent is asked again | any fare above `current_fare` → above `current_fare` **and** above the last fare they accepted, or a change of address on another date | Show "Waiting for Parent" from `status_label`, do not work it out from the amounts |
| 7 | `quote_default` | distance fares only, the distance rounded to the nearest 0.1 km → zone fares too, and the distance as Family Bills count it (+0.05 km, rounded up), so a home just under a tier's limit can be one tier higher | Show as it is; `text` can start with "The address is not on the map" / "The address is outside the fare zones" / "The school pays by bus" |
| 8 | Change of address of one session: `quote.base` | the 1-way fare of the new home → the fare of both places | Nothing |
| 9 | `quote.at` after Re-offer | the first offer's time → the new offer's time | Nothing |

## 28/12/2026 — Rate Plans and Rate Cards: the order of the periods is the priority (V9-B1)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 **B** | `GET/POST/PATCH /pay/rate_plans` | `periods[].takes_priority`, `priority_period_id`, `422` `one_priority` → removed (a `takes_priority` sent is ignored). The higher period in `periods` pays | Remove the Takes Priority switch; send `periods` in the order of the priority list |
| 2 **B** | `GET/POST/PATCH /rate_cards`, `/new`, `/check` | `periods[].override` → removed (ignored when sent), same rule. Weekend and PH is now the first period of the sample card and plan | Remove Override; do not rely on Off Peak being first |
| 3 **B** | Rate cards `warnings { overlaps, gaps }` (texts); `POST /rate_cards/check` `overlaps`, `gaps` | → `priority { order, coverage, gaps, overlaps, unchecked_overlaps }`, on cards and plans alike | Draw Priority and Coverage from it ([hr § 1.2](hr.md#12-priority-and-coverage)); remove the two notes at the top of Edit Rate Card |
| 4 | `periods[].id` in a save | ignored, every save made new periods → a period sent with its `id` stays | Send `id`, or its checked overlaps are asked again and its colour may change |
| 5 | `periods[].col`, `position` (new) | — → colour number (kept when moved), place | Colour by `col`, not by index; send `col` back |
| 6 | `checked_overlaps [{ used_position, other_position }]` in saves and checks (new) | — | Use / Keep while editing: add the pair |
| 7 | `POST /pay/rate_plans/check`, `POST /pay/rate_plans/:id/overlaps/check`, `POST /rate_cards/:id/overlaps/check` (new) | — | Priority and Coverage while editing a plan; Use / Keep on a saved plan or card |
| 8 | `meta.message` on saves (new) | — → "Saved Standard" / "Standard Rates saved", + ". Check the overlaps shown" | Show it as the message after a save |
| 9 | Pay lines `time` (Earnings, Simulator), rate card "no period covers …" | "17:00 to 19:00" → "5:00 PM to 7:00 PM"; "no period covers 9:00 AM" (company format) | Show as they are |

Existing plans and cards were moved once (Takes Priority / Override first, those overlaps checked); pay and prices did not change.

## 28/12/2026 — Times with AM / PM by default (V9-A1)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | company `time_format` (`GET /session`, Company Settings) | default `"24"` → `"12"`; every company on `"24"` was moved to `"12"` once | Show every time in it ("5:35 PM"); 24-hour is still a choice in Company Profile |
| 2 | Times inside texts from the server: warnings, errors, bell details, Ops Control alerts, Live Views `message`, Assign `run_label`, booking `changes[].items`, cancellation labels, fee and invoice lines, bus change messages | "07:30" → "7:30 AM" (company format; ranges "8:30–9:30 AM") | Show as they are; do not match or cut times out of them ([README](../README.md#base-url-and-format)) |

Fields that are only a time stay `HH:MM`; CSV / Excel files keep `17:35`. The rate card "no period covers 7:30 AM"
messages and the pay lines came with V9-B1 (above).

## 26/12/2026 — Delete School, run `started_at`, Shuttle report seats (API-ISSUES #51, #53, #54)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `DELETE /schools/:id` (new, `schools` permission) | `404` → `204`; removes the school with its whole setup. `422` `in_use` with `details.uses` while it has riders, plans, bills, families, bus requests, stops… | Delete School on a school's setup (e.g. a test school from Set Up School Bus), with a confirm; show `message` on `in_use` ([school-bus-setup § 1.3](school-bus-setup.md#13-school-record-and-route-labels)). Staging school 5 "ZZ Wizard Test School" can now be deleted this way |
| 2 | Every run row (grid, list, drawer) `started_at` (new) | — → when the driver pressed Start (`null` until then) | Trip started / completed / completed by = `started_at`, `ended_at`, `ended_by` (or `office_done.by`); no separate trip fields ([scheduler § 5.1](scheduler.md)) |
| 3 | `GET /reports/shuttle` `kpis.seats` | always `null` with no runs; now documented | Keep "No runs in the period" when `seats` is `null` ([reports](reports.md)) |

## 26/12/2026 — Shorter server text (V8-G1)

The school bus start text (`start_text` in Bus Requests, and the Convoy App request status) now reads "From 16/11/2026 at the earliest (moving house)" instead of "..., not earlier (...)". The error for a start before a fixed date reads "The family needs the bus from 16/11/2026 at the earliest". Nothing else changes.

## 26/12/2026 — Road time from the server: `POST /roads/estimate` (V8-C3)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /roads/estimate` `{ points: [{ lat, lng } \| null], depart_at }` | — → `{ polyline, minutes, minutes_road, extra_minutes, missing, legs, source, traffic }` | Use it for the route line and the time next to Start in New Trip / New Booking, instead of the local 45-minute guess; send JSON (a `null` stop is kept only in a JSON body) |
| 2 | `extra_minutes` / `missing` | — → 15 min per stop with no pin, indexes listed | Show "+ 15 min for stop N, not on the map yet" for each index in `missing` |
| 3 | `traffic` | — → `false` (OSRM, clear roads) | Show the "usual traffic" wording only when `traffic: true` (later); until then "clear roads" / no traffic text. `source: "straight_line"` = rough time, say so |

Details: [trips.md § Road time](trips.md#road-time-and-road-line-from-the-server-v8-c3).

## 26/12/2026 — Bus attendant in the Driver app: bell, Trip History, client end (V8-D4)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /trip_notifications` | — → kind `attendant_not_boarded` "Left without the bus attendant \| <trip>" (`detail`, `driver_name`, `plate`, `attendant_name`, `occurrence_id`, `date`), counted in `unseen_count`; goes when the driver changes the answer to On Board | Show it in the bell's Trips list (open the run) |
| 2 | `GET /trip_history/:id` | — → `bus_attendant { pickup, dropoff, last_point_left_at }` + log lines | Bus Attendant card ([trips § 5](trips.md#5-trip-history)) |
| 3 | Client Portal / Convoy App run state | ended when the run ends → also ended when the bus leaves the last point (Q17) | Nothing (the state comes from the server) |

## 26/12/2026 — School Run bus attendant pick-up / drop-off and standby (V8-D3)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /trips`, `PATCH /trips/:id` (School Run) | — → `attendant_pickup_attributes`, `attendant_dropoff_attributes` (`attendant_id`, `at` stop \| else, place fields, notes, photos, `time`, `from_usual`), `before_order` | Before the First Stop / After the Last Stop panels ([scheduler § 7.11](scheduler.md#711-school-run-pick-up--drop-off-bus-attendant-v8-d3)) |
| 2 | Trip `full` view / drawer `trip` | — → `attendant_pickup`, `attendant_dropoff` (with `time_estimated`), `before_order` | "about 06:57" from `time_estimated` |
| 3 | School Run `standby_attributes` | ignored for the runs (no standby on School Runs) → used like other trips; drawer `standby` row now shows on School Run runs | Show Standby Area on School Runs |

## 26/12/2026 — Bus Attendants and Managed Bus Attendants (V8-D1)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /attendants`, `PATCH /attendants/:id` | `{ name, phone, notes, photo }` → also `kind` (`own` \| `managed`), `email`, `licence_valid_until`, `employer_operator_id` / `employer_name` + `employer_phone`, `usual_pickup_attributes` / `usual_dropoff_attributes` (place fields + split notes + photos). **`phone` is now required** and unique per company (422 `attendant_mobile_taken`); a managed one needs who they work for | Build the V8 form (Bus Attendants + Managed Bus Attendants); send `notes_split` with each usual point |
| 2 | `GET /attendants` | name, phone, notes, photo → also `kind`, `email`, `licence_valid_until`, `licence_status`, `licence_days_left`, `employer`, `usual_pickup`, `usual_dropoff`, `files {nric, licence, other}`; `?kind=own \| managed` | Two list pages (`?kind=own`, `?kind=managed`); pickers keep using the list with no `kind` (both) |
| 3 | `GET /attendants/:id` (new); writes answer with the same record | — → row + `documents {nric, licence, other}`, `nric_files_enabled`, `can_open_nric` | Edit form reads it |
| 4 | `POST /attendants/:id/files`, `DELETE …/files/:file_id`, `POST …/files/:file_id/link` (new) | — | NRIC / Licence / Other Files boxes; open an NRIC file only through `…/link` (5 minutes). 403 `nric_files_off` when the switch is off |
| 5 | `GET /companies/:id` | — → `attendant_nric_files_enabled` (Convoy Admin writes it) | Hide the NRIC box when `false` |
| 6 | `DELETE /attendants/:id` | discarded, files kept → discarded, files and usual points deleted at once | Confirm text: "Their details and files are deleted. Trips already saved keep the name and number." |

Details: [fleet.md § 6](fleet.md#6-bus-attendants).

## 25/12/2026 — Route Plans Undo / Redo on the server (V8-F1)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /plans/:id/undo { step }`, `POST /plans/:id/redo { step }` (new) | — → the plan as it is now (`deleted` when the undo / redo deleted it) + `meta { step, message }`; **409 `stale`** with `details.reason` `newer` / `not_yours` / `changed` / `gone` | Undo / Redo buttons and Ctrl+Z / Ctrl+Y call these with the step the FE holds; on 409 show the message, drop the plan's steps and reload it |
| 2 | Every Route Plans change (route stops / New Route / PATCH route / delete / reset / optimise / Optimise All / Reset All, `PATCH /plans/:id`, `DELETE /plans/:id`, Draw Routes, route bus / cover bus / prices / pay set-up / run charges) | — → `meta.step { id, plan_id, label, undone }` (`null` when nothing changed); optional `step_label` param | Push `meta.step` onto the Undo list (clear Redo); the tip names `label` |
| 3 | `GET /routing_runs/:id` | — → `step` (Run Routing / Route Again, once `done`) | Push it when the run is done |
| 4 | `DELETE /plans/:id` | `204` → `200 { data: { id, deleted: true }, meta: { step } }`; the plan is kept 7 days so Undo can bring it back | Read the body (step) |
| 5 | `DELETE /route_replacements/:id`, `DELETE /route_charges/:id` | `204` → `200 { data: null, meta: { step } }` | Read the body (step) |
| 6 | Plan detail / list | — → `deleted` (always `false` outside undo / redo answers) | Drop a plan answered with `deleted: true` |
| 7 | Optimise / Optimise All / Reset All `meta` | `{ message }` → `{ message, step }` | Nothing beyond 2 |

Adopt, Cancel Schedule and bus-request changes clear the steps; comments are never steps. Details:
[school-bus-routes.md § Undo and Redo](school-bus-routes.md#undo-and-redo).

## 25/12/2026 — Fill with Convoy AI; Stop and progress for every Convoy AI read (V8-E1, V8-E2)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /document_reads` `kind` | — → **`trip_fill`** with `input_text` and / or `file`, `prefer` (`trip_request` \| `route_list`), `context` (`trip` \| `booking`); `result.kind` = `trip_request` (`result.trip_request` = Fill from Message result) or `route_list` (`result.route_list`) | One Fill with Convoy AI card in New Trip / New Booking / Update From a New Route List; send `prefer: "route_list"` when the type is School Run, `context: "booking"` in New Booking. Drop the separate Import Route List box from new trips ([scheduler § 7.8](scheduler.md#78-fill-with-convoy-ai)) |
| 2 | `GET /document_reads/:id` | — → `progress { stage, found }`, `prefer`, `context`, `source_name`, `started_at`, `cancelled_at`; `status` may be `cancelled` | Thinking panel lines from `progress.found` (trip count, route from → to, client; for files what was found) in place of timed guesses ([README](../README.md#reading-documents-with-claude-background-reads)) |
| 3 | `POST /document_reads/:id/cancel` (new) | — | Stop calls it (every Convoy AI panel: trip, route list, log card, insurance, rental agreement), so the server stops the Claude call |
| 4 | Reads over 150 s | ran until the job ended → `failed` "It took too long. Try again, or fill in the details yourself" | Keep the FE limit at 150 s (was 90 s) |
| 5 | `POST /document_reads` with .xls / .docx / other file | read failed later, or a CarrierWave message → **422** at once, `fields[0]` `file` code `old_excel` / `file_type` with what to do | Show the message under the card |
| 6 | `POST /document_reads` `kind: "route_list"` without Route List Import | read the list → **403** `route_list_import_off` "Route List Import is not turned on for your company. Ask Convoy to turn it on" | Hide the route list wording when `company.addons.import_route_list` is false |
| 7 | `POST /route_lists/review`, `POST /trips/:id/route_list` | `route_list` reads only → also a `trip_fill` read that found a route list (pasted text too); `trip_attributes.route_list_name` (new; also accepted by `POST /trips`); the trip and Earlier Lists keep "Pasted list 23/12/2026" for pasted text | Put `route_list_name` into the trip form with the rest of `trip_attributes` |

## 25/12/2026 — MOE School Calendar built in (V8-C4, V8-R5)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /calendars` | own calendars by name → **MOE School Calendar first** (same row for every company), then own by name; every row also `built_in`, `key`, `can_edit`, `years_known`, `terms` | Show it after Public Holidays with the School Terms card (`terms`) and Make a Copy to Change It; hide Rename / Delete / Observed Holidays / Regular Sessions / Add a Day when `can_edit` is `false`. "MOE has not announced <year> yet" when the year is not in `years_known` |
| 2 | `PATCH` / `DELETE /calendars/:id`, `POST` / `PATCH` / `DELETE /calendars/:id/days` on the MOE School Calendar | — → `403`, `code: "calendar_built_in"` | Do not offer these on it |
| 3 | Calendar pickers (recurring trip, School Run schools, client school calendar) | own calendars only → the MOE School Calendar too (its `id`) | Offer it in every calendar list, no setup needed |
| 4 | `POST /calendars { start_from: "moe" }` | copied the MOE file → copies the MOE School Calendar's days as they are now (not its terms); `start_from: <its id>` does the same | Make a Copy to Change It = Add Calendar with `start_from: "moe"`. Calendars copied before keep their days |
| 5 | `GET /calendars/:id` on the MOE School Calendar | — | `days` holds the holidays; the terms are in `terms` |
| 6 | Convoy Admin `GET` / `POST` / `PATCH` / `DELETE /admin/calendars/moe/days` (new) | — | Convoy Admin page to add a new MOE year (four terms + holidays) |

Set Up School Bus (`moe_calendars`, the wizard's terms) reads the same calendar, so a year Convoy Admin adds appears there too.
Details: [settings.md § 4.1](settings.md#41-tabs-get-calendars), [convoy-admin.md § 11](convoy-admin.md#11-moe-school-calendar).

## 26/12/2026 — Stop place, pin and notes; trip end time (V8-R3, V8-C1, V8-C2)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /trips` `stops_attributes[]`, `standby_attributes`, trip JSON `stops[]`, `standby` | — → `place { name, lat, lng, address }` (the place picked, for Reset Pin; `null` = none) and `address_by_hand` | Send the place picked with the stop; `lat` / `lng` stay the exact spot. Reset Pin = send `lat` / `lng` = `place.lat` / `place.lng`. Emptying the name: send `place: null`. Send `address_by_hand: true` when the address was typed |
| 2 | Stops `notes_split` (new) | two notes always → one note for driver and riders unless split | One note: send `notes_split: false` + the text as `driver_note` (the server copies it to `rider_note`). Different notes: `notes_split: true` + both. Old trips with only a driver note come back split. Show the note once when `notes_split` is false |
| 3 | Booking `points[]`, `back_points[]`, `standby`, `return_standby` (OS form) | — → `place`, `address_by_hand`; standby areas also `address` | Same as 1. Portal / App / public form unchanged (names only); the server keeps the office's spot when the name stays |
| 4 | Trip `stop_times_set`, `end_source` (new, Ad Hoc / Charter; also `return_trip.*`) | — | Send `stop_times_set` with Set times at each stop, and `end_source: road` \| `guess` with the worked-out `end_time` (the server writes `set` when the drop-off has a time). Show "Ends at 08:49, the drop-off time you set" when `set` |
| 5 | Stop times, stop 1 | stop 1 with no time → `422` "Enter the time at the pick-up point, or clear the stop times" → **stop 1 = Start** (filled from `start_time`; changing either changes the other) | Drop the separate pick-up time; nothing to send |
| 6 | Stop time order `422` | `stops` "The time at MBC (08:10) is before the time at Alexandra (08:30)…"; the same time allowed → field **`stops_attributes[n].scheduled_time`**, code `stop_time_order`, "Stop 2 is at 07:50, not after stop 1 at 08:00. Change one of the times"; **the same time is refused** | Show it under that stop's time |
| 7 | Drop-off time set + `end_time` | the drop-off time was the end (unchanged), but `end_source: set` without a drop-off time → `422` `end_source` / `drop_off_time_needed` | Do not send `set` |

Details: [scheduler.md § 7.3 / 7.4](scheduler.md#73-trip-fields-trip), [trips.md](trips.md) (booking points).

## 26/12/2026 — School Run direction replaces session (V8-D2) — BREAKING

A School Run says which way it goes. `session` (`am` / `pm`) is **gone** (no alias); send and read `direction`. Old trips: am → `to_school`, pm → `home`. School Bus route plans keep AM / PM (`plan.session`). The server never guesses the direction from the time of day.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /trips`, trip JSON (School Run) `session` | `am` \| `pm` → **`direction`**: `to_school` \| `home` (required for a School Run; `session` is ignored) | Replace the "Morning, To School / Afternoon, From School" choice by the two cards Heading to School / Heading Home; send `direction`. Changing the direction turns the stops around and clears / restores the times in the form only |
| 2 | Import Route List review `trip_attributes.session` | `am` \| `pm` → `direction` (`to_school` \| `home`); `meta.session` (what the reader saw) stays `am` \| `pm` | Send `trip_attributes.direction` on apply |
| 3 | Parent tracking link page `session`, `next.session` | `am` \| `pm` → `direction`, `next.direction` | "on its way to school" / "on its way home" |
| 4 | Driver app run card / detail `direction` line | `To School` / `To Home` → `Heading to School` / `Heading Home` (School Bus and School Run) | Show as sent |
| 5 | Early Dismissal / Late Arrival | the shift followed `session` → follows `direction`: Early Dismissal moves `home` trips, Late Arrival moves `to_school` trips | Nothing |

"Make the trip home next" is front-end only: after saving, reopen the form with the stops and students turned around and save a second trip (its own Trip ID, time, vehicle and price).

Details: [scheduler.md](scheduler.md) (Trip form, Import Route List, parent link), [../driver/runs.md](../driver/runs.md).

## 26/12/2026 — Client billing as the prototype (V8-B6)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET` / `PATCH /finance/billing/:client_id` `default_po` | a PO on the client → **removed** (a PATCH with it ignores it). The PO stays on each booking and invoice; old client POs are not copied to new invoices | Remove **PO Number** from Billing Details |
| 2 | `payment.set`, `payment_timing: ""` | "Default" choice (empty = the kind's default) → **gone**. `payment.timing` is always `month` \| `booking` \| `before`; a client starts monthly (company) or before the trip (individual); `""` / null → `422` with `fields[].field = "payment_timing"` | Remove "Default (…)" from the When They Pay select; stop reading `set` |
| 3 | `pay_day` (new, `PATCH /finance/billing/:client_id`), `payment.pay_day`, `payment.pay_day_text` | — → optional Usual Pay Day, 1 to 31 (31 = last day), kept only while `payment_timing = month` (any other choice clears it; `""` clears it) | Select under When They Pay, shown only for monthly: "1st" … "30th", "Last day of the month"; show `pay_day_text` ("Usually pays on the 15th of the following month") on the Payment card |
| 4 | `GET /finance/invoices/clients` rows `pay_day_text` (new) | — → the sentence or `null` | Show it under the client's name in Client Balances |
| 5 | New client / site billed as its own company: `GET /finance/billing/:client_id` `billing_contacts`, site `billing_contacts` | empty → starts with the client's contact (`name`, `email`, To, Attention) when the client has an email and nobody is saved. A later contact change never replaces saved people | Nothing: show the rows (the form is no longer empty) |
| 6 | Convoy App `GET /app/bookings/form` payers `default_po` | `null` / the client PO → **removed** | PO field starts empty |

Details: [finance.md § 2.3](finance.md#23-billing-details), [clients.md](clients.md#payment-card).

## 26/12/2026 — Booking prices from the rate card everywhere (V8-B5)

No breaking change. `POST /bookings/estimate` answers + **`distance_note`** (`"plus distance"` when the rate card charges by
distance and the trip has no `distance_km`; show it after the price). The Portal, the Convoy App and the public Booking
Form now give the same price as Convoy OS for the same trip (Standard Rates, 23-seater: S$80 off peak, S$90 peak, S$100
night, S$95 weekend and public holiday). A trip approved in Convoy OS keeps its price when the rate card changes later.
Details: [trips.md](trips.md#estimate-while-editing--post-bookingsestimate), [public-booking-form.md](public-booking-form.md#post-estimate).

## 25/12/2026 — Booking emails (V8-B4): what the office should know

No API change for Convoy OS. Public Booking Form requesters now get E9 at each step (received, confirmed, changed,
declined, cancelled) and Bus Details (E17) 24 hours before each trip, with the booking link; E16 is no longer sent.
Bookings made in Convoy OS for a caller get **no** booking email: the office copies the booking's link (`booking_url`,
Copy Link) and sends it. A bus / driver change on a booking run after its Bus Details emails the booker (E11) by itself,
so the Replace dialog's Notify › Email does not email that booker again. Help text only, if the FE wants it.

## 25/12/2026 — Planned stop times follow the run's shift

Planned stop times outside the Scheduler card (Trip History planned / delay, Live Map, Live Ops, Ops Control, tracking
link) now move with the run on its date (Every Run From, calendar Changed Times / Early / Late, This Date Only), as the
Scheduler card's `route_stops` already did. Nothing to change.

## 25/12/2026 — Cancelled runs can be moved / re-timed; Restore; usual start (V8-A3, V8-R6)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| Time change on a cancelled run (`PATCH /occurrences/:id/time`, all scopes) | `422` "This run is cancelled. Restore it first, then change the time" → **allowed**; the run stays cancelled | Enable the time controls on a cancelled run; drop the old message |
| Move / drag a cancelled run | allowed before, but the driver got lines and a Bus Change Notice could be written → **silent** (no driver line, no notice, no E9 / E11) | Nothing; do not show the notice choice for a cancelled run (none is written) |
| Restore | the run came back; driver line `run_changed` "Trip back on" → keeps its current bus / time, driver line `trip.restored`; E9 Confirmed to the booker when we had cancelled it | Nothing |
| Drawer + action responses | + `booking_trip_cancelled` (bool) | Before Restore, when true: ask "The client cancelled this booking trip. Restore the run anyway? The booking stays cancelled and the client is not told." |
| Every run (grid, list, drawer) | + `usual_start_time` ("HH:MM") | Optional: show the usual time crossed out when it differs from `start_time` |
| `time_change.from` | usual start before the This Date Only shift → the run's usual start (before calendar shifts too); same on runs with no calendar shift | Nothing |

## 24/12/2026 — Booking ID and the public booking link (V8-B1, V8-B2)

Every booking has a **Booking ID** (`code`, 8 characters, e.g. `K7MP3XQT`) and a view-only ID. Details:
[public-booking-link.md](../public-booking-link.md), [trips § 4](trips.md), [public-booking-form](public-booking-form.md).

| What changed | Before → after | Front-end |
| --- | --- | --- |
| Booking (list row + detail) | + `code`, `booking_url` (Edit link), `view_url` (View Only link) | Booking detail: the link with Copy Link and Open (for clients who book by phone), Edit / View Only links. `number` stays the Booking No. |
| Bookings search `q` | + a Booking ID / view-only ID or a pasted link matches exactly | Nothing |
| Cancellation `source` | + `link` (`source_label` "booking link"; request text "… on the booking link") | Show it like portal / app |
| Public Booking Form `POST …/requests` reply | + `code`, `booking_url`, `view_url` (preview: `code: null`) | After sending: Booking ID + **View My Booking** |
| New public endpoints (Booking Status page) | `GET /public/bookings/:code`, `GET /public/view/:view_code`, `POST /public/bookings/:code/cancel` / `accept` | Build the page at `convoy.sg/booking/<code>` and `convoy.sg/view/<view_code>`; add its origin to `CORS_ORIGINS` |

## 24/12/2026 — Trip status follows the driver, not the clock (V8-A2)

A run is Completed only when the driver ends it in the app or the office marks it (Completed switch, Force End Trip); it is
On the Road only once the driver pressed Start. The clock no longer completes runs. Details: [scheduler § 5.1](scheduler.md),
[trips](trips.md), [live-ops § 2.4](live-ops.md), [hr](hr.md).

| What changed | Before → after | Front-end |
| --- | --- | --- |
| New run status **Not Started** | Scheduler `grid_status` / Trips `status_group` `not_started` (has a bus, start time passed, the driver has not pressed Start; Missed 2 hours after the start). It was `live` | Orange "Not Started" card / chip; Trips tab **Not Started** (`status_group=not_started`, `meta.counts.not_started`); drawer text "Not started: it was due at HH:MM… Call <driver> on <phone>" with the Completed switch |
| A run with a bus nobody started, past its planned end | `done` / `completed` at its end (School Bus routes) or `live` until Missed → `not_started`, then `missed` | Draw from `grid_status` |
| A started run past its planned end | `done` at its end → stays `live` (On the Road) until the driver ends it or the office uses Force End / the Completed switch | Show Force End on `live` runs also past their end |
| A past run with **no bus** | `done` at its end → stays `unassigned` (No Vehicle); Trip History outcome **`not_run`** ("Not Run (No Vehicle)", `not_run: { kind: "no_vehicle", at }`) | Add the outcome to Trip History (filter + badge) |
| School Bus route runs with a bus | completed at their end → Not Started, then **Missed** at start + 120 min | Same as Scheduler trips |
| Missed rows on Trips | already `missed` in the API (the prototype said Assigned) | Show "Missed" |
| `completed_via` | `auto` no longer written (old runs keep it) | Nothing |
| Completed switch (`office_done`) | also on Not Started runs (`can_office_done`); 422 text "Only a Missed, Not Started or Assigned After Start run can be marked Completed" | Show the switch when `can_office_done` |
| Force End Trip on a Not Started run | was allowed after the start → `422` "The driver has not pressed Start on this run. Mark it Completed if it did run" | Hide Force End unless `grid_status` is `live` |
| Live Ops run `status` | new `not_started` (open, Not Started tab); `running` only once the driver started (was also "start passed"); a School Bus route nobody started is `missed` (was `ended`); Needs Attention reason **`not_started`** "Not started. Due at 09:00"; run detail `when.due_minutes_ago` | Orange Not Started badge; KPIs as before |
| HR Earnings row status | new `not_started` (not paid until completed; `counts.not_started`); `running` only once started | "Not Started" label |
| Booking (Bookings list / detail) | dates passed → `completed` → now `completed` only when every confirmed trip's runs were completed; else `tab: "approved"`, `status_label: "Trip Not Completed"` | Show the label (warning); it stays under the Approved tab |
| Money | unchanged: client invoices, operator payments and commission still count every past run by date (Missed and never-ended runs included); driver pay counts completed runs only | Nothing |

## 24/12/2026 — One table for uploaded files (V8-R7)

Every file / photo that belongs to a record (trip and booking files, time off and time change files, school payout files,
report, stop, standby and bus bay photos, insurance documents, log cards, handover and dry run photos) is now kept in one
server table. The JSON is the same (`url`, `thumb_url`, `name`, `size`, `content_type`, plus `id` / `position` /
`caption` where they were).

| What changed | Before → after | Front-end |
| --- | --- | --- |
| `id` of trip / booking files, time off / time change files, school payout files, stop / standby / bus bay / report photos | Renumbered once at the release (insurance document, log card, handover and dry run photo ids are kept) | Reload a screen before you delete a file; do not keep these ids across the release |
| Download links made before the release | Stop working (they expire after 1 hour anyway) | Nothing: reload the record for new links |
| Trip save: error key of a wrong stop / standby photo | `stops[0].photos[0].photo` → `stops[0].photos[0].file` (the request still sends `photos_attributes[][photo]`) | Match the field on `…photos[n].file` |

## 24/12/2026 — Run status worked out in one place (V8-R2)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| Run status rules (Scheduler `grid_status`, Trips `status_group`, drawer, HR Earnings row status, Live Ops, Trip History) | Moved into one server class; **same values** as before. The status rules themselves change next (V8-A2: Not Started) | Nothing |
| Drawer `cancelled_by`, `ended_by`, `office_done.by`, `missed_at` | Same keys and values; now read from a status change log on the server | Nothing |
| Live Ops run `status` of a run never started | `ended` from one second *after* its planned end → *at* its planned end (as the Client Portal) | Nothing |

## 24/12/2026 — Clear errors: finance, HR, Settings (V8-B7, pass 6)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| `message` / `details` texts of Finance Settings, Client Invoices, Operator Payments, Invoice Log, Vehicle Financials, HR (rate plans, pay schemes, bonuses, points, earnings), Users, Companies, Staff Access, Convoy Admin (Version / Term "already on the list") | Rewritten: what is wrong (real names / amounts), where, what to do | Do not match on texts; use `code` and `fields` |
| `fields` on these 422s | e.g. `gst_rate`, `prefix_inv` + `prefix_cn` (both, when a prefix is used twice), `approvers`, `account_number`, `refs`, `pay_date`, `amount`, `paid_on`, `transfer_type`, `bill_to_name`, `reason`, `reference`, `periods.1.name`, `periods.0.days`, `route_bands.2.monthly_amount`, `rates.0.base_price`, `points`, `sign_up_to`, `admin.name` | Mark the field |
| New named codes | `locked`, `not_draft`, `not_issued`, `has_payments`, `nothing_to_invoice`, `batch_closed`, `pay_date_taken` (`details.batch_id`), `nothing_to_pay`, `no_payment_details`, `not_approver`, `not_ready`, `no_bank_file`, `no_loan`, `in_use`, `last_scheme`, `is_default`, `points_used`, `owner_only`, `own_permission`, `self_action`, `last_owner`, `not_company_client`, `not_main_contractor` | Optional: react to them |
| Wrong month / date params | `Month must look like 2026-11` → `2026-13 is not a month. Enter it like 2026-11`, field `month` | Send `YYYY-MM` |


## 24/12/2026 — Clear errors: fleet and School Bus (V8-B7, passes 4–5)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| `message` / `details` texts (vehicles, drivers, time off, parking, operators, external vehicles, maintenance, fuel, Plan, all of School Bus) | Rewritten: what is wrong, where, what to do | Do not match on texts; use `code` and `fields` |
| `fields` on fleet 422s | `teams[i].name`, `companies[i].name`, `shared[i].amount`, `fixed.<line>.<s\|m\|b>`, `rates.<energy>.<s\|m\|b>.<energy\|maintenance>`, `company.<field>` | Mark the field |
| Rules that were on `details.base` | Now on a field: time off `driver_id`, `starts_on`, `start_time`, `end_time`; workshop visit `lines_attributes`; unconfirmed trip `title`, `start_time`, `end_time`; parking / depot pin `lat` | Read `fields`, not `details.base` |
| Vehicle "not one of your operators" | `operator` → `operator_id` | Same |
| Vehicle type request already listed | field code `listed` (top-level `code` unchanged) | Nothing |
| `GET /driver_time_offs` and keep / unkeep, badly formed `from` / `to` / `date` | 500 → 422 `invalid`, field `from` / `to` / `date` | Send `YYYY-MM-DD` |
| `fields` on School Bus 422s | Now filled, e.g. `terms[1].starts_on`, `holidays[0].starts_on`, `sessions[0].variants[0].days`, `levels[0].name`, `points[0].sizes`, `areas[0].latlngs`, `tiers[1].max_km`, `bus_rates[0].rate`, `reminders[0]`, `bank.fee`, `answers.terms[0].ends_on`, `stops[0].riders` | Mark the field |
| Fare preview `problem` | gains `field` | Mark that row |

## 24/12/2026 — Clear errors: trips, Scheduler, bookings, clients (V8-B7, passes 2–3)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| `POST` / `PATCH /clients`, same name | 422 `invalid` "… has already been taken" → **`client_exists`**, field `name`, `details.client { id, code, name }` | Offer **Use This Client** (New Client in the trip / booking form), keep the form (`convoy-os/clients.md` § 1.2) |
| `POST` / `PATCH /clients/:id/end_customers`, same name | "Name is already on the list" → **`end_customer_exists`**, `details.end_customer { id, name }` + `details.client { id, name }`. `details.name` is gone | Pick the End Customer that is there |
| `message` texts (trips, Scheduler drawer and drag, replacements, assignments, bookings, cancellations, clients, sites, client users) | Rewritten: what is wrong, where, what to do | Do not match on texts; use `code` and `fields` |
| Trip form `fields` | Whole-form rules had no field → now name one: `stops_attributes`, `vehicle_requirements_attributes`, `runs_attributes`, `vehicle_slots_attributes`, `return_trip.*`; an empty stop = `stops_attributes[i].name` | Mark the field. Return-trip messages start with "Way Back: " |
| Trip stop times | Order errors were on no field → `stops_attributes` | Same |
| Booking form `fields` | None → `client_id`, `coordinator_name`, `days[0].date`, `days[0].trips[1].points[0].name`, `days[0].trips[1].vehicles`… | Mark the field on the right day / trip |
| Approve a booking trip | "Enter the trip value" for both → `trip_value` or `return_trip_value` | Mark the one named |
| Cancellation policy | Tier errors name the tier: `tiers[1].hours`, `tiers[0].value`, `tiers[0].fee` | Mark that row |
| `details` with a full sentence | "Name Enter the …" (field name put in front) → the sentence as it is | Nothing |

## 24/12/2026 — Errors name the field (V8-B7, pass 1)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| Every error body | `{ code, message, details }` → adds **`fields: [{ field, code, message }]`** (always there, `[]` when no field is to blame). `details` stays | Mark each `fields[].field` red and move to the first; keep the rest of the form. `field` = the param you sent (`plate`, `client_id`, `stops_attributes[1].scheduled_time`, `return_trip.start_time`). Codes: `.api-documents/README.md` § Errors |
| 422 `message` from a model | All problems in one sentence ("Name can't be blank and Plate has already been taken") → **the first problem only**, as a whole sentence ("Enter the name", "PD3318K is already used for another vehicle. Enter a different plate"); the others are in `fields` | Show `message` as is (one message at a time). Do not match on old Rails texts |
| More areas | The areas (trips, clients, fleet, School Bus, finance, HR) get their own field codes and wording in the next passes, e.g. `client_exists`, `end_customer_exists`, `stop_time_order` | Rows follow here as each pass lands |

## 24/12/2026 — No emails for late trips (E12 off, V8-A1)

| What changed | Before → after | Front-end |
| --- | --- | --- |
| E12 "Unacknowledged alert" email | Sent to the owner, Admins and Operations Managers 3 min after an Action alert → **not sent** (server setting `TRIP_ALERT_EMAILS`, off). Alerts, Acknowledge, the sound, `escalated` and the Alert Log are unchanged | Ops Overview › How It Works: say the alerts show on this page only (note `os-no-emails-for-late-trips`) |

## 24/12/2026 — Download links and Public Booking Form old short names

| What changed | Before → after | Front-end |
| --- | --- | --- |
| `/api/v1/downloads/:token` (every file `url`) | Every file opened in the tab (`inline`) → only PDF and images open; other types (xlsx, csv, docx, txt, svg) download as `attachment`. Header `X-Content-Type-Options: nosniff` added | Nothing for `<img src>` / PDF preview. A "view" button on a spreadsheet / Word file now downloads it instead of showing it |
| `PUT /public_booking_form` `old_slugs` | Every replaced short name kept → only the last 10 (oldest dropped and free for any company) | Show at most 10 old names; a dropped one stops redirecting |

## 24/12/2026 — School Run with several schools (V7-G2)

A School Run can serve several schools (own calendar each) and bill several parties (Who Do You Bill?). Details:
[trips.md § School Run with several schools](trips.md#school-run-with-several-schools-v7-g2),
[finance.md § 2.1](finance.md#21-which-runs-are-billed).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Trip form (School Run) / full trip JSON | + `schools [{ client_id, calendar_id, charge_no_school_days }]`, `payers [{ client_id, share_value }]`, `payer_split_by` (`amount` \| `percent`); JSON + `schools`, `payers` (with `name`) | Add School under Trip Information (School Calendar + Charge for No School Days per school with 2+ schools); Who Do You Bill? card (tick boxes, S$ / %, Split Equally, summary line) sends `payers` |
| 2 | School Run under us | `client_id` = the first school of `schools` (sent `client_id` is overwritten) | Send the list; the first school is the client |
| 3 | School Run under a main contractor | the school was the `end_customer` party row → now a `school` row; `client_end_customer_id` = the first school | Schools from `GET /clients/:id/end_customers`; a billed school must be a Managed Client (Add as Client) |
| 4 | 2+ schools | trip `calendar_id` saved `null` (each school has its own); bus times no longer move for one school's Early Dismissal / Late Arrival | Hide the trip's calendar picker; show the hint "Bus times do not shift … move the time for that date in the Scheduler" |
| 5 | `stops[]`, `stops[].students[]` (in + out) | + `school_client_id` | School picker per stop and per student (student `null` = the first school) |
| 6 | `parties[]` | + `position`, `share_value`, `calendar_id`, `charge_no_school_days` | None |
| 7 | Trip save errors | + [`schools`] "Pick every school, or remove the empty one" / "The same school is on the list twice" / "<name> is not one of this main contractor's schools" / not managed; [`payers`] "Enter the Client Price before sharing it between 2 bills" / "The amounts under Who Do You Bill? must add up to S$2,000.00, with an amount for each" / "can only be the main contractor or a school of this trip" | Show under the Who Do You Bill? card |
| 8 | Client Invoices (Ready to Invoice, Ad Hoc Trips, Invoice Now) | a split School Run was blocked "Split billing is not set up yet" → each payer gets its share on its own invoice; a closed school's day is left out | None |
| 9 | `GET /trips/:trip_id/school_run_bill` | + per month `payers [{ client_id, name, amount }]` when 2+ payers | Show each payer's amount in Next 12 Months |
| 10 | `GET /calendars` `trips_count`, `GET /calendars/:id/trips` | + School Runs whose schools follow the calendar | None |

## 24/12/2026 — Bill To + Commission (V7-G1)

A trip with an End Customer can bill the End Customer instead of the transport company, and pay the transport company a
commission. Details: [trips.md § Bill To and commission](trips.md#bill-to-and-commission-v7-g1),
[finance.md § 4.1](finance.md#41-requests), [clients.md § 1.2](clients.md#12-add--edit-details).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Trip form / full trip JSON | + `bill_to` (`client` \| `end_customer`), `commission_kind` (`null` \| `amount` \| `percent`), `commission_value` | Bill To (shown with an End Customer) and Commission None / S$ / % (shown when the End Customer is billed). Hint: "GST is already included" |
| 2 | Trip save, client is a Transport Company and we are the main contractor (`subcontracted: false`) | End Customer was cleared → **kept** | Show Add End Customer for a Transport Company client (prototype); still cleared for any other client |
| 3 | Trip save errors | + `bill_to` "needs an End Customer: pick one first" / "can't be the End Customer on a School Run"; `client_end_customer` "<name> is not in Managed Clients, so it cannot be invoiced. Add it as a client first"; `commission_value` "Enter the commission" / "Commission cannot be over 100%" | On the not-managed error offer Add as Client (`POST /clients/:client_id/end_customers/:id/add_as_client`) |
| 4 | `bill_to: "client"` or no End Customer | commission cleared by the server | Clear the commission fields when switching back |
| 5 | `GET /finance/operator_pay/requests` | + item `source: "commission"` (ref `commission:<id>:<date>`, GST included, not editable); + group `client_id` (non-null only for a transport company with no Managed Operator linked: `operator.id` null, items wait) | Label the source "Commission"; never add GST to it; for a group with `client_id` show "Link <client> to its Managed Operator" (Managed Clients > Edit) |
| 6 | Clients (`PATCH /clients/:id`, list, record) | + `operator_id` (transport company only); record + `operator { id, name }` | Managed Operator picker on Edit Details of a Transport Company client |
| 7 | Client Invoices | the End Customer is billed for the trip's runs when Bill To = End Customer (runs already invoiced stay with the old payer) | None |

## 24/12/2026 — Trip parties (V7-R1)

Each trip now keeps its parties (client, End Customer, school) and who is billed in one list. Nothing to send differently:
`client_id` and `client_end_customer_id` work as before. Details: [trips.md § Trip parties](trips.md#trip-parties-v7-r1),
[finance.md § 2.1](finance.md#21-which-runs-are-billed).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Full trip JSON | + `parties[] { id, client_id, name, role client \| end_customer \| school, billed }` | None yet (Bill To V7-G1, done: `bill_to`; Who Do You Bill V7-G2 will use it) |
| 2 | `GET /finance/invoices/ad_hoc` | one row per trip → one row per billed party; `client` = the party billed (was always the trip's client) | Show `client.name` as the bill-to |
| 3 | `POST /finance/invoices { trip_id }` (Invoice Now) | + optional `client_id` (a billed party) | Send the Ad Hoc Trips row's `client.id` |
| 4 | Live Ops (`/live_views`, client picker `trips_today`) | sub-contracted trips matched by Service For name → by End Customer party | A Managed Client sees another contractor's runs only when it is that trip's End Customer |

## 24/12/2026 — Public Booking Form page API (V7-E2)

The public page `convoy.sg/<slug>/booking` (Booking Form) now has its API, no sign-in. Details: [public-booking-form.md § Public page](public-booking-form.md#public-page-booking-form-v7-e2).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | New `GET /public/booking_forms/:slug` | — | Build the page from it: company name / logo / initials, `vehicle_types` (offered only), `show_estimate`, `limits`, `luggage_sizes`. `closed` → "Online booking is closed"; `redirect_to` (old short name) → go to `/<redirect_to>/booking`; 404 → "This booking page does not exist" |
| 2 | New `POST /public/booking_forms/:slug/estimate` | — | Price the trips (debounced): per trip `amount` / `priced`, `total`, `note`. 422 `estimate_hidden` when the form hides it |
| 3 | New `POST /public/booking_forms/:slug/requests` (multipart `booking` JSON + `files[]`) | — | Send Request from the review page. 201 → "Request sent", `sent_text`, "Reference <reference>". Show 422 `error.message` at the trip it names |
| 4 | Preview | — | Open in New Tab / the settings frame: add `?preview=1` and the staff Bearer token to all three; a preview request is checked but never saved (`{ preview: true, saved: false }`) |
| 5 | 429 on the public page (production only) | — | Show "Too many tries. Try again in N seconds" from `details.retry_after` |
| 6 | Bookings | Public requests come from the page priced on the form's card, with files, PO / cost centre / notes and a bell line "New booking request from … on the public form" | None (R8c already handles `client: null`) |
| 7 | `GET /public_booking_form` `requests_count` | — | Now counts real requests |

## 24/12/2026 — End Customers are client records (V7-R2)

An End Customer (whom a Transport Company client serves) is now a client record with a main contractor. Paths and field names are kept; only the ids are new (data was moved: re-fetch, don't reuse cached End Customer ids). Details: [clients.md § 2.2](clients.md#22-their-customers-main-contractor).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /clients/:id/end_customers`, `GET /clients/:id` `end_customers[]` | `{ id, client_id, name, created_at }` → adds `managed` | Show "Managed Client" on managed rows; offer **Add as Client** on the others |
| 2 | New `POST /clients/:id/end_customers/:ec_id/add_as_client` | — | Bill To End Customer (V7-G1) needs `managed`. Use the returned `id` (a merge returns the existing Managed Client's id) |
| 3 | `POST /clients/:id/end_customers` | any client → Transport Company clients only | `422 main_contractor` on other kinds |
| 4 | `DELETE /clients/:id/end_customers/:ec_id` | refused when used → deleted when unused, hidden (kept) when trips / bookings use it; `422 managed` for a Managed Client | Remove the row on 204 |
| 5 | `POST` / `PATCH /trips`, `/bookings` `client_id` | any client → Managed Clients only | `422 client` "… is not in Managed Clients" |
| 6 | Name check | Managed Client names were case-sensitive → any case ("google" = "Google") | None |

## 24/12/2026 — Lists paged by the server (V7-D1)

Every list below is paged in the database with `page` and `limit` (50 a page; riders of a school 100; `limit` up to 500). `meta` = `{ page, limit, count, pages }` plus the list's own parts; `count` = rows matching the filters. Tab `counts` are of the whole list. There is no `meta.total` and no `shown` any more: tell "nothing yet" from "nothing matches" with your own filter state and the tab counts (Q15). The caps (150, 200, 300) are gone.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /schools/:id/documents` (Fare Documents) | latest 300, `meta.count` + `shown` → paged; `shown` gone; `counts` (per type + `all`) of the whole list | Show page numbers; stop reading `shown` |
| 2 | `GET /finance/documents` | latest 300, `meta.count` + `shown` → paged; `shown` gone; `counts` per type of the whole list | Same |
| 3 | `GET /finance/school_collections` | latest 200 → paged; `shown` gone; `kpis`, `by_school`, `counts` still of every bill | Same |
| 4 | `GET /schools/:id/bill_runs` (bill drafts) | `rows` up to 150 + `data.more` → `rows` is one page, `data.more` gone, paging in `meta` (`page`, `limit`, `count`, `pages`; `data.counts` is of the whole period) | Page numbers; send `page` / `limit` / `q`. Draft Now / Issue answers still return page 1 |
| 5 | `GET /schools/:id/families` | paged → also `meta.counts { families, riders }` (whole school, not changed by `q`) | Optional |
| 6 | `GET /schools/:id/riders` | `limit` 50 → 100 by default | Nothing, or send `limit` |
| 7 | `POST /schools/:id/bills/pay` | `bill_ids` only → or `all_matching: true` + `academic_year_id`, `period_index`, `status`, `q` (Tick All across pages: every matching bill that still owes money is paid) | Send `all_matching` when Tick All is on and the person did not untick; `bill_ids` otherwise |

Trips (`GET /occurrences/list`) already paged with whole-list chip counts including `missed`: no change. Details: [school-bus-finance.md](school-bus-finance.md), [finance.md](finance.md), [school-bus-parents.md](school-bus-parents.md), [school-bus-setup.md](school-bus-setup.md).

## 24/12/2026 — Booking route path (V7-F1)

New optional field, no break: every booking point (`points[]`, `back_points[]`) takes and returns `vias: [{ lat, lng }]`, the waypoints of the dragged route path to the next point (Reset Path = `[]`). Details: [trips.md](trips.md) (Bookings). Approving a trip copies the pins to the Scheduler trip (`stops[].vias`) and so to the Driver route.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /bookings` (and `estimate`), `days[].trips[].points[]` / `back_points[]` | no waypoints → `vias` per point | Send every point with its `vias` on each save (omitted = Reset). A moved / added / removed / reordered point drops the `vias` of its own leg and the point before it unless you send new ones |
| 2 | `GET /bookings/:id` `points[]` / `back_points[]` | no `vias` → `vias` (`[]` when none; a way back that is the way there reversed has none) | Draw them on the map |

## 23/12/2026 — Dashboard: all schools (V7-C3)

Details: [dashboard.md § 3](dashboard.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /dashboard` (+ `/dashboard/widgets`, layouts) | new card `schs` (Riders by School, section `sch`, default 4 x 2): `riders`, `by_school [{ school, riders, routes, without_bus, not_on_route, requests, owed }]` for all schools the person may open, one call | Add the card; each row opens that school's Dashboard (page `dashboard`) |
| 2 | `schreq`, `coll` | — → `by_school` when the person may open 2 or more schools | By School block in the card details |
| 3 | Starting layouts | `schs` was dropped before; now in the School Bus page of Super Admin / Admin and in Planner and Operations Executive | Nothing, comes with the layout |

## 23/12/2026 — School calendar AI reader (V7-K2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /document_reads` | — → `kind: "school_calendar"` (file or `input_text`); `result` `{ label, year, terms, holidays }` | Wire Upload a Calendar (Convoy AI) on step 2: show `result` for review, then save it as the step's `terms` / `holidays` / `label` with `calendar: "ai"`. Details: [school-bus-setup.md § 11](school-bus-setup.md#11-set-up-school-bus) |

## 23/12/2026 — Set Up School Bus (V7-K1)

Details: [school-bus-setup.md § 11](school-bus-setup.md#11-set-up-school-bus).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | New | `GET /schools/setup_defaults`, `POST /schools/wizard`, `GET` / `PATCH /schools/:id/wizard`, `PUT /schools/:id/wizard/steps/:n` | Build the welcome, New School and the six steps on these; each Next is one call |
| 2 | `GET /schools`, `GET /schools/:id`, `GET /schools/:id/dashboard` | — → `setup_wizard { step, done, total, finished, hidden }` (dashboard also `can_continue_setup`) | Continue Setup strip on Schools and the School Bus Dashboard |
| 3 | `GET` / `PATCH /schools/:id/bus_attendants` | — → `handover_adult`, `handover_levels`, `levels` | Hand Over to an Adult card on Attendant Rules |
| 4 | `PUT /academic_years/:id/sessions` (To Home / CCA) | the arrival window had to start at or after departure ("arrival home cannot start before departure") → it is when buses arrive at the school, at or before departure ("buses must arrive before departure"), the prototype's rule | Send the window before `depart` |
| 5 | `GET /routing/settings` | — → `?school_id=` adds `school_params` and `route_rule` | Fill the Parameters panel of a school from `school_params` |

## 23/12/2026 — Dashboard by role (V7-C2)

Details: [dashboard.md](dashboard.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Card permissions | most cards open to everyone with `dash` → each card needs one of its permissions (prototype `NEED`); `rev` now needs `vehfin` only (was finance / finview / vehfin) | Build the tray and pages from the response only |
| 2 | `GET /dashboard/layout` | default = one Overview page with every card → the role's start (`role { id, name }`, `follows_role`, `role_saved`); `period` = the user's pick, else the role's (`today`, `d7` or `month`) | Show "company \| role.name \| period" under the title |
| 3 | `PATCH /dashboard/layout` | stored the default pages with the period (`saved: true`) → stores only period / page (`saved` stays `false`, `follows_role: true`) | Use `saved` / `follows_role`, not "a row exists" |
| 4 | Layout items, `GET /dashboard/widgets` | — → each item / card has `locked`; cards have `can_open` | Hide Open when `can_open` is false |
| 5 | `GET /dashboard` | every allowed widget → the cards of the role's view; a card the viewer may not see is `{ locked: true }` (View As only); a company with no school has no School Bus cards (incl. `coll`) | Draw a locked card without figures |
| 6 | New | 10 cards `bkreq`, `schreq`, `schplan`, `libreq`, `maint`, `fuel`, `away`, `pay`, `payset`, `cinv`; sections `sch`, `hr` | Add the cards (fields in dashboard.md § 3) |
| 7 | New | View As / Customise: `GET /dashboard/roles`, `GET` / `PUT` / `DELETE /dashboard/roles/:role`, `as_role=` on `GET /dashboard` and `/dashboard/widgets` (`users` permission) | Show View As for people with `users`; Customise there saves the role |

## 23/12/2026 — Route path pins sit on the stop (V7-R6)

Details: [scheduler.md § 7.4](scheduler.md#74-nested-lists-send-the-whole-list-existing-rows-with-id-_destroy-true-to-remove).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /trips/:id`, `POST` / `PATCH /trips` response | `route_vias [{ id, direction, from_position, position, lat, lng }]` → removed; each stop has `vias [{ lat, lng }]` (pins to the next stop, numbers) | Draw the path from `stops[].vias` |
| 2 | `POST` / `PATCH /trips` (and `return_trip`) | `route_vias_attributes` → removed (ignored); send `vias: [{ lat, lng }]` inside each `stops_attributes` item, `[]` = Reset Path | Send the pins with the stop they follow |
| 3 | Moving a stop's pin, adding, removing or reordering stops | pins kept as sent → the server clears the pins of each changed leg (the stop's own and the stop before it) unless that save sends different `vias` for the stop | Re-read `vias` from the response after a save |

## 23/12/2026 — External vehicle without a company (V7-H1)

Details: [fleet.md § 4](fleet.md#4-external-vehicles-and-the-share-form).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /vehicles/external` `company.name` | required (`422` "Enter the company the bus is hired from") → optional | Company Name optional; add Make and Model (also on the Share Form page) |
| 2 | Operator (vehicle rows, `GET /operators`) | — → `name_unknown` | Show "Company not known"; leave these out of company pickers |
| 3 | Edit External Vehicle | company always sent → a blank name now means "not known" | Send the name already on the bus, or leave `company.name` out to keep it |
| 4 | Operator Payments (requests, Ad Hoc, school pay) | — → items of an unnamed company are not ready, `why` "Add the company name in External Vehicles" | Show `why` / `pays_by.to` as for other blockers |

## 23/12/2026 — Public requests have no client until the office picks one (V7-R8c)

Details: [trips.md § Bookings](trips.md#4-bookings).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Booking `client` (`GET /bookings`, `GET /bookings/:id`, every booking action) | always an object → `null` on a public request with no client | Handle `null`; show the new `client_name` |
| 2 | Booking `source` | `console` / `portal` / `app` → also `public` | Treat unknown-client rows as "(public form)"; Edit Booking starts with no client picked |
| 3 | Booking `payment.timing`, `timing_label`, `timing_text`, `terms_days` | always set → `null` while there is no client | Hide the When They Pay line |
| 4 | `POST /booking_trips/:id/approve`, cancellation preview / create | — → `422` `client_required` without a client | Show the message; offer Decline, not Cancel |
| 5 | `PATCH /bookings/:id` with another `client_id` | allowed any time → `422` `client_locked` once a trip was approved | Disable the Client select when a trip is approved |

## 23/12/2026 — Long lists paged by the server (V7-R8b)

Response shapes are unchanged. Details: [hr § 8](hr.md#8-audit-log).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /pay/audit_log` | the latest 500 changes → every change, paged; `meta.count` is no longer capped | Show page numbers from `meta.pages` |
| 2 | `GET /pay/audit_log?q=` | matched the sentence in `details` → matches stored values: user, record name, the entry's note and saved values. "Assigned a scheme" and "Created" no longer match | Nothing; point people to the Action and Item filters |
| 3 | `GET /pay/audit_log?item=<unknown>` | `500` → empty list | Nothing |
| 4 | `GET /finance/invoices`, `GET /schools/:school_id/bills` | same filters, rows, counts and totals; now paged in the database | Nothing |

## 23/12/2026 — Phone numbers (V7-G4)

Send the country code with every number ("+65 9188 2045"; spaces fine). Contact fields are stored as E.164 and answered formatted: trip `requestor_phone` / `guest_phone` / `contractor_contact_phone`, booking `coordinator_phone` / `contact_phone`, external vehicle and Share Form `driver_phone` / `company_phone`, replacement `driver_phone`, attendant / student / guardian `phone`, `parent_contact`, `parent_phone`, client / operator / workshop `phone`, company `ops_phone` / `ops_whatsapp`, typed driver phones on runs. A number that can't be read stays as typed. Drivers' `phone` + `phone_display` and users' `mobile` are unchanged.

## 23/12/2026 — Operator Budget way, Scheduler trip search, wording (V7-G3, I1, M1)

Details: [trips.md](trips.md), [scheduler.md](scheduler.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /trips`, `GET /trips/:id` | + `operator_cost_way` (`one` / `both`; default shuttle `both`, others `one`); a recurring non-shuttle trip may send `operator_cost_basis` `trip` / `day` / `month` (one-off `trip`, per-hour Disposal `hour`) | Budget Is For + Covers selects. Send the typed amount as `operator_cost` (not a halved one); the server spreads it over runs. Work out Per Trip / Day / Month figures on screen |
| 2 | Assign page `budget`, move preview `cost` | — | They are this trip's share (half on a two-way pair covering both ways) |
| 3 | `GET /scheduler/trip_search?q=&date=` (`to=` in Week view) (new) | — | Needs `vehicles` (Convoy Admin may read). Returns `day` (max 8), `other` (max 6), `occurrence_ids`, `unassigned_ids`, `vehicle_ids`, `meta.day_total` / `other_total`. While searching, do not send `q` to `GET /scheduler`; filter the grid with these ids. Empty `vehicle_ids` with `day_total` > 0 = keep every bus |
| 4 | Server text | "Rejected" → "Declined" (values stay `rejected`); " · " → " \| "; negative money `-S$`; full dates follow the company Date Format | Do not split or match on "·" or on the old words |
| 5 | Labels | "Attendant Rules", "Fleet & People", "Open Ops Overview Alerts", "Decline Penalty", "When declined"; country errors say "Region" | Use the same names on screen |

## 23/12/2026 — V7-E1: Public Booking Form settings

New endpoints. Doc: [public-booking-form.md](public-booking-form.md). The public page API is not built yet (V7-E2).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET` / `PATCH /public_booking_form` (new) | — | Settings of the form: `enabled`, `slug` (unique across companies; old names kept in `old_slugs`), `rate_card_id` (null = default), `show_estimate`, `vehicle_type_ids`. `GET` also returns `rate_cards[].priced_vehicle_type_ids`, `vehicle_types[].offered` / `priced`, `requests_count`, `set_by` / `set_at`, `can_edit`. 422 codes: `slug_required`, `slug_taken`, `vehicle_type_required`, `invalid` |

## 23/12/2026 — V7-J1: Change a Day and Assign Shuttle Runs

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /public_holidays?next=3` (new param) | by `year` or all → the next holidays from today, across years | Change a Day: add "Public Holidays (every trip)" first in the Calendar list (picked when there is no other calendar), show these three, and add a day with `POST /public_holidays { public_holiday: { date, name } }` |
| 2 | `GET /scheduler/assign_summary?date=YYYY-MM-DD` (new param) | always as of today → as of `date` (optional; without it, today). `422` on an invalid date | Send the day on screen and reload when it changes |
| 3 | Same call, `meta.open` | no change in meaning | Toolbar "Assign" moved to More > **Assign Shuttle Runs** with "N to assign" from `meta.open` (hide at 0); the shuttle drawer button is **Assign Runs** |

Details: [scheduler.md § 2](scheduler.md#2-toolbar), [§ 10](scheduler.md#10-change-a-day-calendars).

## 23/12/2026 — Company Dashboard permission (V7-C1)

Details: [dashboard.md](dashboard.md), [settings § 1.1](settings.md#11-roles-and-permissions-get-usersroles).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Every `/dashboard*` call | Any company user → needs `dash` (`403` without it) | Show Dashboard in the menu only with `dash` in `session.user.permissions` |
| 2 | Sign-in | — | Land on the Dashboard with `dash`, else the first page the user can open (Ops Overview, School Bus, Driver Pay, Client Invoices, Users); Convoy Admin still starts on Transport Companies. Forget the last page on sign-in, not on refresh |
| 3 | `GET /users/roles` | + permission `dash` (first), in every role; + `default_permissions` | New switch Company Dashboard; Add User starts with `default_permissions` |
| 4 | `POST` / `PATCH /users` | `permissions` is saved as sent | Include `dash`; a list without it removes the Dashboard |

## 23/12/2026 — Bus change notices: Send Later (V7-B1)

Details: [bus-change-notices.md](bus-change-notices.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `notice` on `POST /occurrences/:id/move`, Plan apply, request approve | `send` \| `pending` \| `skip` → `send_now` \| `send_later` \| `keep_pending` \| `dont_send`, + `send_at` (full hour) | Four choices, Send Later first with a day + hour picker. The move default is now Send Later, not Send Now |
| 2 | `move_preview` `notice`, Plan compare `notice` | `rule` (`auto`) → `window` (`soon`); compare `counts.notices` keys likewise; preview + `send_later_default`, `send_hours` | Rename; under 1 h ask "Send now?" (Send Now / Don't Send) instead of sending without asking |
| 3 | Move under 1 h | `status: "auto"` → `"sent"`, or `"not_sent"` with `dont_send`; `keep_pending` / `send_later` → `422` | — |
| 4 | `POST /fleet_plan/drafts/:id/apply` | + `notice_soon` (`send_now` default \| `dont_send`) for the changes under 1 h; `meta.notices.auto` removed | Ask the under-1-hour question separately, as the prototype does |
| 5 | `GET /bus_change_notices` | `status=pending\|sent\|auto\|not_sent\|all` → `tab=to_send\|sent\|not_sent\|all` + `sent_by=admin\|automatic`; `meta.status` → `meta.tab`, `counts { to_send, sent, not_sent, all }` | New tabs and Sent filter |
| 6 | Rows | + `send_at`, `can_send`, `send_later_default`; `closed_reason` + `moved_back` | Goes Out picker per row; label `moved_back` "Moved back, nothing to send" |
| 7 | New `POST /bus_change_notices/delay` `{ ids, send_at }` | — | Delay To for ticked rows, Goes Out / Keep Pending per row |
| 8 | `POST /bus_change_notices/send` | pending only → also Not Sent until the trip starts | Send Now button and tick box on `can_send` |
| 9 | Driver app / Convoy App bus change message | one per notice → one per person per send time ("3 bus changes") | Body may have several lines |

## 23/12/2026 — Completed switch (V7-A3)

Details: [scheduler § 5.1–5.2](scheduler.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run drawer | + `office_done` `{ by, at }`, `can_office_done`; new `PATCH /occurrences/:id/office_done` `{ done, lock_version }` | Completed switch on Missed / Assigned After Start runs |
| 2 | HR Earnings run `status`, `counts` | + `after` (was `running`, then `missed`) | Show "Assigned After Start", not paid |
| 3 | `PATCH /occurrences/:id/end` | Assigned After Start runs were accepted → `422` | Show Force End only on `grid_status: "live"` |

## 23/12/2026 — Assigned After Start (V7-A2)

A Scheduler trip that got its bus after its start time (or was entered after it) shows **Assigned After Start**. Details:
[scheduler § 5.1](scheduler.md). The Completed switch for these runs: V7-A3 above.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run rows (grid, drawer, Trips) | + `assigned_after_start` | — |
| 2 | Run `grid_status` | + `after` (wins over `missed` / `done`; `status` stays `scheduled` / `missed`) | Grey stripes, label "Assigned After Start", legend |
| 3 | `GET /occurrences/list` `status_group`, `meta.counts` | + `after` | Chip / filter "Assigned After Start" |
| 4 | `POST /occurrences/:id/move` on a run whose start has passed | one-off trips and From This Date On answered 200 but left the run as it was → the run changes | Show the new `422` messages: driver already started, pay confirmed, in a payment batch ([scheduler § 3.2](scheduler.md)) |
| 5 | Trip History `outcome` (+ facet), `not_run.kind` | + `after` | Label and tone come from the API |
| 6 | Ops Overview `state` | + `after` | Chip "Assigned After Start" (neutral) |

## 23/12/2026 — Missed runs (V7-A1)

A Scheduler trip with a bus that the driver has not started **2 hours after its start time** is now **Missed**. Before, it became
Completed at its planned end. School Bus routes and runs with no bus are unchanged. Details: [scheduler § 5.1](scheduler.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run `status` | + `missed`, + `missed_at` (null otherwise) | Accept the new value |
| 2 | Run `grid_status` | + `missed` | Red block, label "Missed". An unstarted run past its planned end now stays `live` until the 2 hours are up (was `done`) |
| 3 | `GET /occurrences/list` `status_group`, `meta.counts` | + `missed` | Missed tab / chip (danger) |
| 4 | `GET /pay/earnings/:id` `runs[].status`, `counts` | + `missed` (`amount` null) | Show "Missed". **The driver is not paid for it**, so month totals drop where drivers do not press Start |
| 5 | Trip History `outcome` (+ facet), `not_run.kind` | + `missed` | Label and tone come from the API; no Correct Record |
| 6 | Live Ops run `status` | + `missed` (in the Ended tab) | Badge Missed (danger) |
| 7 | Ops Overview `state` | + `missed` | Chip Missed; `app.status` / `trip_status.step` stay `not_started` |
| 8 | Dashboard `today` | + `missed` | Optional |
| 9 | Force End Trip / Raise an Issue on a missed run | `422` with the reason | Hide both on `grid_status: "missed"` |

Client invoices and operator payments count missed runs as before. The Completed switch in the drawer comes with V7-A3.

## 23/12/2026 — `completed_via` on runs (V7-R4)

New optional drawer field `completed_via`: `driver` | `force_end` | `office` | `auto` | null (not completed). `ended_by` is
unchanged (the office user of a Force End Trip, null when the driver ended it). Trip History's "Run completed" line now says
"(force ended)" for a force end. Front-end: nothing is required; show the value if you want a "how it ended" label.

## 23/12/2026 — One "run is over" rule (V7-R3)

Server-side tidy-up only: driver pay, operator payments, the Scheduler grid status and the Trips status chips now read one
shared rule (completed, ended in the Driver app, or past its planned end). No field, value or endpoint changed. Front-end: nothing.

## 21/12/2026 — API-ISSUES #50: v8 notes are built

`#50` was written against `a921dba`; all six parts are in `5eea223` (V6-A1 … V6-E3, the 21/12 sections below). Not on staging
until the next deploy. Where the API differs from the note:

| # | #50 part | Answer | Front-end |
| --- | --- | --- | --- |
| 1 | Status: Off Shift / Location Off on Live Map rows | Built ([V6-B2](#21122026--live-map-off-shift-and-location-off-v6-b2)): `device_status` `off_shift` / `location_off`, `location_off { reason, since }`, `off_shift_since`. `reason` is `perm` \| `svc` \| `signal` \| `app`; `bg` and `saver` are **not** Location Off, they show only in the vehicle's `device.driver_report` | Why / What to Do from `reason`; troubleshooting lines from `driver_report` |
| 2 | Parent: POST / DELETE "on the trip" | On the **occurrence**: `POST` / `DELETE /occurrences/:id/parent_link` (one link per trip × slot), drawer `parent_link`; public page `link_type: series`, `410` when off, `429` with `retry_after` ([V6-D1](#21122026--school-run-parent-tracking-link-v6-d1)) | Call from the drawer; `422 not_series` for a one-off run |
| 3 | Vehicle: `vt`; types `min`, `vip`, `body` | Named `vehicle_type_id` (+ `vehicle_type`, `vehicle_type_suggested`); types `min_seats`, `vip`, `body_seats`, `seats_text`, `short` ([V6-A3](#21122026--vehicle-type-on-each-bus-v6-a3)) | Use these names. The type is **editable** on the vehicle form, not read only |
| 4 | Reader: attach without filling (`fill: false`) | No flag: attaching **never** fills now and `meta.filled` is gone ([V6-A1](#21122026--log-card-make--model-tidied-nothing-filled-on-upload-v6-a1), [V6-A2](#21122026--insurance-nothing-filled-when-a-file-is-added-v6-a2)). Make / model tidied on the server; insurance `result` already has `chassis_number` and `plate` | Review table, then `PATCH` the ticked values; drop `vhCase` |
| 5 | Plan: three bands, records first, `team` | Built ([V6-E1](#21122026--plan-goals-and-costs-three-bus-sizes-records-first-v6-e1), [V6-E2](#21122026--plan-board-fields-for-the-filters-v6-e2)); old keys `small` / `big` / `source` / `small_max_seats` removed (no aliases); energy `source` `log` → `records`, `rate` → `standard` | Switch to `s` / `m` / `b`, `use_records`, `reason`; Team filter from `columns[].team` |
| 6 | Pay: `by` / `at`, lock past rows and starts over a month back | Named `set_by` / `set_at` (+ `can_edit`); ended rows `422 ended`; start back at most 1 month ([V6-C1](#21122026--pay-scheme-assignments--pay-rate-overrides-who-set-them-ended-rows-locked-v6-c1)) | Use these names; Edit / Delete only while `can_edit` |

The Driver app side of part 1 is driver `fe-updates.md` 21/12 (API-ISSUES #50).

## 21/12/2026 — Empty pages: `meta.total` on Notices and Bus Change Notices (V6-E3)

New field only; nothing removed. Docs: [trips.md § Notices](trips.md#2-notices-page), [bus-change-notices.md § 2](bus-change-notices.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /notices`, `GET /bus_change_notices` `meta` | + `total`: every notice of the company with no filter, search, tab or window | `total` is `0` → "No notices yet" illustration; `total > 0` but no rows → "No notices match" |

(Trips needs nothing: the FE owns the date range.)

## 21/12/2026 — Plan board: fields for the filters (V6-E2)

Trips > Plan filter row (Size, Ownership, Team, Below break-even). Docs: [plan.md § 6.1, 11.1](plan.md#61-columns). New fields only; nothing removed.
Filtering and the header totals ("Buses in use … of n shown") stay on the FE, per viewer, not saved; Unassigned always shows.

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /fleet_plan/board` `columns[]` (Live and drafts) | + `size_label`, `ownership_type` `own` \| `managed` \| `external` (`ownership` stays `own` \| `operator`), `team { id, name, color }` \| `null`, `below_break_even` (boolean; `size` was there since V6-E1) | Size chips by `size` (labels from `size_label`), Ownership by `ownership_type`, Team filter only when some column has a team, the **Below break-even (n)** chip counts `below_break_even` |
| 2 | `GET /fleet_plan/versions/:id` `columns[]` | the same fields, but `below_break_even` is always `null` (a snapshot keeps revenue, not costs) | Hide the Below break-even chip on a saved version |

## 21/12/2026 — Plan Goals and Costs: three bus sizes, records first (V6-E1)

Trips > Plan > Goals and Costs and the break-even breakdown. Docs: [plan.md § 1, 2, 4.2–4.5, 6.3](plan.md#1-goals-and-costs). Nothing
released yet, so the old keys are gone (no aliases).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /fleet_plan/settings` | `small_max_seats` → `size_bands [{ key s\|m\|b, label, long_label, min_seats, max_seats }]`; + `target_mid` (`null` = follows `target_big`) and `targets { s, m, b }` | Three target boxes: Up to 15 seats, 16–35 seats, 36–55 seats; 16–35 shows `targets.m` when `target_mid` is null |
| 2 | `GET /fleet_plan/settings` `fixed[]` | `small` / `big` / `source` → `s` / `m` / `b` / `use_records` (+ `records_window` 3 \| 12 \| null) | A column per band; the Standard / From records dropdown becomes a **Use Records** switch (on by default; no switch, "Standard only" when `records_available` is false) with "last 3 months" / "last 12 months" |
| 3 | `GET /fleet_plan/settings` | + `standard_total_month { s, m, b }` | The line under the fixed costs |
| 4 | `GET /fleet_plan/settings` `rates[]` | `small` / `big` → `s` / `m` / `b` (each `{ energy, maintenance }`) | Energy per km and Maintenance per km cards, a column per band |
| 5 | `GET /fleet_plan/settings` | + `use_records_energy`, `use_records_maintenance`, `records_rules` | A Use Records switch on each per-km card, with what counts as enough records |
| 6 | `PATCH /fleet_plan/settings` | `fixed.<line> { small, big, source }` → `{ s, m, b, use_records }`; `rates.<energy>.<small\|big>` → `<s\|m\|b>`; + `target_mid`, `use_records_energy`, `use_records_maintenance` | Send the new keys; `use_records: true` on inspection / gps → `422` |
| 7 | Board `columns[].size`, goals `size` | `small` / `big` → `s` / `m` / `b` (goals + `size_label`) | Map to the band names |
| 8 | Board `money.energy` | `{ amount, rate, km, source log\|rate, energy_type }` → the full line `{ key, label, amount, rate, km, energy_type, source records\|standard, reason, band, km_window, fills, window_days, note }`; the log needs **500 km** (was 300) | `source` `log` → `records`, `rate` → `standard` |
| 9 | Board `money.maintenance` | `{ amount, rate, km }` (always the table) → the same line shape; from the bus's own maintenance records when it has enough (new) | Show the tag and note |
| 10 | Board `money.fixed.parts[]` | + `reason`, `band`, `window_months`; `source` now defaults to `records` when the bus has them (Use Records on by default) | — |
| 11 | Board `money.breakdown` | lines + `source` / `reason` / `band` / `note` (fixed, energy, maintenance); + `records_summary { from_records, lines }` | "n of m cost lines come from this bus's own records" on top; **Records** (teal) / **Standard** (orange) tag and the `note` on each tagged line; driver and shared lines untagged |
| 12 | `GET /fleet_plan/vehicles/:id/goals` | `fixed.parts[]` `line` → `key` + `reason`, `band`, `window_months`, `note` (own figure label "Fixed costs (this bus's own figure)"); + `per_km { energy, maintenance }`, `records_summary`, `size_label` | Goals for [plate] can show the same tags |

## 21/12/2026 — Trip form: Main Contractor + Customer (V6-D2)

Docs: [trips.md § Main Contractor + Customer](trips.md#main-contractor--customer-on-the-trip-form-v6-d2).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /trips` | `subcontracted: true` with a client that is not a transport company was saved → `422` on `subcontracted` (checked only when `subcontracted` or `client_id` changes) | Main Contractor = us sends `subcontracted: false`; a Transport Company sends `true` |
| 2 | `POST` / `PATCH /trips` | contractor fields kept on any trip → when not sub-contracted: `service_for`, `client_end_customer_id`, `contractor_contact_*` saved `null`, `require_contractor_app` `false`; `client_site_id` also `null` when a saved trip turns back to us | On the switch to us, clear Customer-side fields as the prototype `onMc` does and show the answer |
| 3 | Corporate Shuttle | a transport-company client defaulted `subcontracted: true` → always `false` | Single Client field, no Main Contractor box |
| 4 | Lists | — | Main Contractor `GET /clients?q[kind_eq]=transport_company`; Customer (us) `q[kind_not_eq]=transport_company` |
| 5 | Trip Label | — | No server default: the FE prefills it with the customer's name and keeps Leave Blank |

## 21/12/2026 — School Run Parent Tracking Link (V6-D1)

New for the drawer of a recurring School Run, and a second kind of link on the public Trip Tracking page. Docs:
[scheduler.md § 16.1](scheduler.md#161-school-run-parent-tracking-link-v6-d1).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Drawer `GET /occurrences/:id` | + `parent_link` `{ token, valid_until }` \| `null` | Recurring School Run only (`trip.kind` `school_run` with `days`): "Parent Tracking Link" when `null`, "Copy Parent Link" + "Turn Off Parent Link" when set |
| 2 | `POST /occurrences/:id/parent_link` (new) | → `201` `{ token, valid_until, api_path }`, the same token while on; `422` `not_series` elsewhere | Copy `…?trk=<token>`; toast with `valid_until` |
| 3 | `DELETE /occurrences/:id/parent_link` (new) | → `204`; the page answers `410` at once; sharing again = new token | Confirm "Turn off the parent link? Parents who have it will see that it no longer works." |
| 4 | `GET /public/tracking/:token` | + `link_type` `run` \| `series`; series: `state` `on_the_way` / `running` / `no_gps` (+ `phase`) / `idle` (+ `next`), `vehicle`, `driver`, `position`, `line` (encoded road polyline), no stops | Trip Tracking page: branch on `link_type`; series never draws stops or pins; decode `line`; `no_gps` card; `idle` card with `next`; `410` "This link no longer works" |
| 5 | `GET /public/tracking/:token` (both kinds) | no limit → 30 / min per IP, 120 / min per token (`429` `too_many_requests`, `retry_after`) | Poll every 15–30 s; on `429` wait `retry_after` |
| 6 | Prototype only | clock-based state, `?nogps=1` | Not in the API: the state comes from the run and live GPS |

## 21/12/2026 — Pay Scheme Assignments + Pay Rate Overrides: who set them, ended rows locked (V6-C1)

Docs: [hr.md § 3](hr.md#3-drivers), [§ 3.1](hr.md#31-pay-rate-override).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `pay_schemes[]` on `GET /pay/drivers/:id` and every change | oldest first → **newest start first**; + `set_by`, `set_at`, `can_edit` | Rows read-only: "Set by <name> on <date>"; Edit / Delete only while `can_edit`; group Current & Upcoming / Past by `tag` |
| 2 | `rate_overrides[]` | + `can_edit` (`can_end_now` is now false on an upcoming row too) | Past rows (`can_edit: false`): Duplicate only; End Now only while `can_end_now` |
| 3 | `PATCH` / `DELETE` on a scheme row or an override that has ended | saved → **422** code `ended` ("This one has ended and can't be changed. Use Duplicate to start a new one.") | Duplicate = new row (no start date), then post |
| 4 | `POST …/rate_overrides/:id/end_now` on an upcoming override | worked → **422** code `not_started` | Hide End Now unless `can_end_now` |
| 5 | Driver detail | + `next_scheme_start`; `POST …/schemes` with no `starts_on` uses it | Prefill the start date of Assign Scheme / Duplicate |
| 6 | Audit Log | a start date in the past that cuts the row before it is now recorded on that row ("Ends on changed to …") | Nothing |

## 21/12/2026 — Live Map: Off Shift and Location Off (V6-B2)

Two new `device_status` values; offline for drivers with no vehicle 20 → 10 min. Docs: [live-map.md § 1.2.1](live-map.md#121-off-shift-and-location-off-v6-b2),
[live-ops.md § 2.5](live-ops.md#25-map), [ops-control.md](ops-control.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /live_map` rows, `GET /live_map/vehicles/:id` | `device_status` six values → also `off_shift` and `location_off` (buses driven with the Driver app only; trackers never), + `location_off { reason: perm \| svc \| signal \| app, since }`, `off_shift_since` | Ring colours Location Off purple dotted, Off Shift dark grey (disc greyed); legend with eight statuses; vehicle window Status + Why / What to Do or Shift "Off shift since hh:mm" (table in § 1.2.1) |
| 2 | `GET /live_map/vehicles/:id` `device` | + `driver_report { loc, perm { location, always, battery, notifications }, reported_at, received_at }` or `null` | Optional troubleshooting lines (only while using, battery saver, Approximate) |
| 3 | Bus `online` / `state: "available"` | A Driver app status message now keeps a phone bus online like a position | Nothing |
| 4 | `drivers_without_vehicle[]` | `device_status` offline after 20 → **10** min; + `location_off` (`location_off { reason, since }`) | Same ring as a bus |
| 5 | Live Ops `map.buses[]`, drawer `position` | `device_status` = the Live Map ring with the new values; + `location_off`, `off_shift_since` | Same colours as the Live Map (legend is static) |
| 6 | Ops Control drawer `position` (`GET /ops_control/runs/:id`) | `device_status` with the new values; + `location_off`, `off_shift_since`. Row `device` column unchanged | Locate / drawer: show the reason when `location_off` |

## 21/12/2026 — Vehicle type on each bus (V6-A3)

Mostly not breaking (new fields); rows 3 and 6 change values the FE shows. Docs: [scheduler.md § 14.1](scheduler.md#141-vehicle),
[fleet.md § 5](fleet.md#5-vehicle-types).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Vehicle form (`POST` / `PATCH /vehicles`) | + `vehicle_type_id` (null = suggested from seats) | Vehicle Type select after Seats (replaces the old Bus Type list); first option "Suggested: <short>"; hint when the seats don't match ("This type is for 9–11 seats", "Usually 23 seats; fine for a different layout"). A turned-off type: 422 `details.vehicle_type` |
| 2 | Vehicle rows (`GET /vehicles`, `/vehicles/:id`, Scheduler `vehicles`) | + `vehicle_type_id`, `vehicle_type { id, key, name, short, vip }`, `vehicle_type_suggested` | Vehicle details "Vehicle Type: <short> · VIP (suggested from seats)" |
| 3 | `size`, `size_name`, `vip`, `default_picture`, `size[]` / `vip` filters | By seats / tags / model → also by the picked type's body (`body_seats`) and VIP layout | Nothing (shown as given); drop client-side `vSize` / `vDefPic` |
| 4 | `GET /vehicle_types` | + `min_seats`, `vip`, `body_seats`, `seats_text`, `short`; `label` shows the range ("Minibus \| 9–11 seats"); `own_count` / `operator_count` count buses by their type (picked, else suggested), no longer by exact seats | Seats column = `seats_text`, VIP badge |
| 5 | Convoy Admin Add Type `POST /vehicle_types` | + `min_seats` (Fewest, optional), `vip` (VIP layout). `DELETE` 422 "This type is picked on buses" | Two fields on the Add row |
| 6 | Platform types | Double Decker 89 removed; added MPV VIP 6 (`mpvv`), Minibus 9–11 (`mb11`), Premium Coach 23 (`pc23`, VIP, body 45) | A saved rate card or pay rate plan lists only the types it had: add the new ones in Edit to price them |
| 7 | Driver pay, Pay Rate Override warning, Dry Run, Plan Convert to Trip, tyre positions | Type matched by seats → the bus's type (picked, else suggested) | Nothing |
| 8 | Rate Cards: New Rate Card (`GET /rate_cards/new`) | VIP types priced 40% above their body size (Premium Coach 23 = Coach 45 × 1.4); rate card `vehicle_types[]` + `min_seats`, `vip`, `short` | Nothing |
| 9 | Fill from Message (`trip_message` read) | Type list text shows ranges; VIP types only when the message asks for VIP | Nothing |

## 21/12/2026 — Insurance: nothing filled when a file is added (V6-A2)

Breaking for the Insurance file upload. Docs: [scheduler.md § 14.4](scheduler.md#144-insurance).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /vehicles/:id/insurance_documents` | Empty policy fields and an empty chassis were filled, `meta: { filled, policy_id }` → the policy and the vehicle are not changed, `meta: { policy_id }` | Read each file (`document_reads`), merge the reads (first file with a field wins), show the review table (New / Different / Same); `PATCH` the policy (`meta.policy_id`) and the vehicle (chassis) with the ticked values |
| 2 | `GET /document_reads/:id` (kind `insurance`) | Unchanged | Every field of the review table is in `result` (`insurer`, `policy_number`, `cover_type`, `starts_on`, `ends_on`, `premium`, `gst`, `total`, `debit_note_number`, `excess`, `hire_purchase_company`, `agent`, `chassis_number`, `plate`) |

## 21/12/2026 — Log card: Make / Model tidied, nothing filled on upload (V6-A1)

Breaking for the Log card upload. Docs: [scheduler.md § 14.3](scheduler.md#143-log-card).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /vehicles/:id/log_cards` | Empty vehicle fields were filled and `meta.filled` returned → the vehicle is not changed, no `meta` | Show the review table (New / Different / Same) from the read; `PATCH /vehicles/:id` the ticked values |
| 2 | `GET /document_reads/:id` `result.make` / `result.model` (kind `log_card`) | As printed (`TOYOTA`) → tidied (`Toyota`, `HiAce Commuter`, `ZK6117H`, `MAN`) | Show as given; drop the client-side `vhCase` |

## 20/12/2026 — Every Run From drops later one-date changes; Banner only notices are not pushed

Not breaking (no field changes). Docs: [scheduler.md § 5.2 Save Time](scheduler.md#52-drawer-actions), [§ 12.1](scheduler.md#121-send-to-who-a-notice-can-go-to-v5-b3).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /occurrences/:id/time` `scope: "from_here"` on a later run (trip split) | Only the clicked run's This Date Only change was dropped; later runs kept theirs on top of the new time → every This Date Only change from that date on is dropped with its why and files (as the prototype `schTmMove`) | Reload the grid after the call (as today); a confirm line such as "One-date changes from this date are replaced" is optional |
| 2 | Notices `channels` | Every app audience was pushed, even on a Banner only notice → the phone is pushed only with `push`; the inbox row / Home banner come as before | Channel explainers can stay as the prototype's |

## 20/12/2026 — Live Ops: views per client as tabs (V5-D1)

New page, not breaking. Guide: [live-ops.md](live-ops.md).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Saved Live Views | `cfg.lviews` + a menu item per view → `GET/POST/PATCH/DELETE /live_views` (one Live Ops page, views as tabs); view = one client + name + `share` | Build the page on these; drop `cfg.lviews`, `lwSeed`, `lv_<id>` menu items (old links open that tab) |
| 2 | Tab order / last tab | `localStorage convoy.lvops.v1` → `PUT /live_views/prefs { view_ids, last_view_id }`; `GET /live_views` comes in that order with `meta.last_view_id` | Save on drag / tab pick |
| 3 | Board | `lwTrips` / `lwVals` in the browser → `GET /live_views/:id/board` (filters with options, KPIs, attention, counts, rows of the tab, map lines + buses) | Filters stay in page state and go as query params |
| 4 | Statuses | Clock only → also the driver's Start / End (started early = Running; still going past its end = Running until ended) | Read `status` |
| 5 | Edit / delete | Q10b: anyone who can see the view (`can_edit`); a Convoy Admin reads only. `lock_version` on PATCH / DELETE (409) | Hide Edit / Delete when `can_edit` is false |
| 6 | Map | Buses by timetable → `source: "gps"` when the bus reported in the last 10 min, else `"timetable"` | Show the timetable note only for timetable buses |

## 20/12/2026 — Ops Overview: trip status, device, trip details, Locate, rename (V5-D3)

Not breaking (new fields + one new endpoint; old fields kept). Guide: [ops-control.md § 1.1, § 1.2](ops-control.md#11-trip-status-and-device-v5-d3).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Menu, page title, Dashboard links, explainers | "Ops Control" → **"Ops Overview"** (Today › Right Now). `GET /dashboard` widget `link` label now "Ops Overview"; the `alerts` widget title stays "Open Ops Control Alerts" (as the prototype). E12 email button "Open Ops Overview". **API paths stay `/ops_control`**, page id `opsctl` | Rename labels; no path change |
| 2 | `GET /ops_control` rows | + `trip_status { step, point_no, stop_name, distance_m, eta_at, points_done, points_total, report_by, picking_up, first_pickup_at, app_open, ended_at, on_contractor_app }`, + `device { status, urgent, source, last_seen_at, last_fix_at, moving }`, + `school` | Draw the **Trip Status** and **Device** columns from these (replaces the prototype's `tripSt` / `devSt` simulation). `app` / `gps` are unchanged (still drawn) |
| 3 | At Standby Area | Prototype: school trips within 0.9 km of Point 1 → API: the driver tapped Arrive at Standby Location on a trip with a separate standby (school runs have no standby) | Nothing: read `step` |
| 4 | New `GET /ops_control/runs/:id` | Trip details drawer + Locate: the row + `vehicle`, `progress`, `stops[]` (lat / lng, planned, done, current / next + about, students counts), `students` totals, `position` (+ `gps_lost_minutes`, `google_maps_url`). Today / yesterday's runs only (else 404) | Open on row click and Locate; refetch while open. Counts only: names stay in School Live Ops |

## 20/12/2026 — Live Map: managed operator, device status ring (V5-D2)

**Breaking** (`operator` is an object; offline after 10 minutes). Guide: [live-map.md § 1, § 1.2](live-map.md#12-device-status-ring-device_status).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /live_map` rows | `operator: "Island Coaches"` → `operator: { id, name }` (`null` for own buses) | All / Own / Managed filter from `ownership`; Managed groups by `operator.name` |
| 2 | `GET /live_map` rows | + `device_status` (`moving` `parked` `idle` `weak` `alarm` `offline`), `alarm_type`, `position.accuracy_m`, `device.source` (`tracker` / `phone`) | Draw the status ring from `device_status` (fixed colours, legend bottom left); replaces the prototype's `devOf` guess |
| 3 | `GET /live_map` rows | `position.heading` → only when `device_status` is `moving` (else `null`) | Heading arrow on the ring only when present |
| 4 | `GET /live_map` | `meta.offline_after_minutes` 15 → **10** (state `offline` and ring Offline) | Read it from `meta`; legend "Offline = 10+ min" |
| 5 | `GET /live_map` rows | `on_map` was false only with no report → also false when offline over `meta.map_cut_hours` (72) | Keep the row in the list ("Not on map"), do not draw it |
| 6 | `GET /live_map` `drivers_without_vehicle[]` | + `device_status` (`moving` / `parked` / `weak` / `offline`; Offline after **20** min with no position or status message), `source`, `speed_kmh`, `heading`, `accuracy_m` | Ring on the teal driver marker; legend: Offline = 10+ min for buses, 20+ min for drivers with no vehicle |
| 7 | Filters | Hide offline 48h+, No-vehicle drivers, KPI counts following the filters | FE only (from `state`, `last_reported_at`, `recorded_at`); `meta.counts` stays unfiltered |

## 20/12/2026 — Plan: Unconfirmed Trips and Convert to Trip (V5-C2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | New `GET / POST /fleet_plan/unconfirmed_trips`, `GET / PATCH / DELETE …/:id`, `GET …/:id/trip_form` | Prototype `plan.pen` (in the browser config) → a table, company-wide | Build the **Unconfirmed (n)** list and the New / Edit dialog on these; times as `"HH:MM"`, `days` 0–6 (0 = Sunday, `[]` = every day). Drop `plan.pen`, `by` / `at` (`created_by`, `created_at` from the API) |
| 2 | `GET /fleet_plan/board` cards | New cards `source: "unconfirmed"`, `kind: "unconfirmed"`, key `p|<id>` (+ `unconfirmed_trip_id`, `trip_kind`, `days`, `lock_version`), on Live and drafts; `totals.unconfirmed`, `totals.unconfirmed_revenue` (left out of `totals.trips`) | Draw the gold striped "Unconfirmed · <type>" card from `source`. Their money, clashes and the shared-cost divisor come from the server |
| 3 | Dragging a `p|` card | Was `pnPenMove` in the browser → `PATCH /fleet_plan/unconfirmed_trips/:id { vehicle_id }` (not the draft move; `422 unconfirmed_trip` there) | Route `p|` keys to this call on Live and in any draft (no draft is started); refetch the board. Undo / Redo replay the opposite call |
| 4 | `POST /trips` | New optional `fleet_plan_unconfirmed_trip_id` | Convert to Trip: open the trip form from `trip_form`, send the id with the create; the server deletes the unconfirmed trip in the same transaction (replaces `_penId` / `pnPenDone`) |

Details: [plan.md § 15](plan.md#15-unconfirmed-trips-v5-c2).

## 19/12/2026 — Notices: who it goes to depends on the trip type (V5-B3)

**Breaking** (notice fields renamed). Guide: [scheduler.md § 12 / 12.1](scheduler.md#121-send-to-who-a-notice-can-go-to-v5-b3), [trips.md § Notices page](trips.md#2-notices-page).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST / PATCH /notices` body, notice JSON | `to_riders`, `to_parents` → `audiences: [...]` (riders parents kids contact client school); `banner`, `push`, `sms` → `channels: [...]` (banner push sms). JSON adds `audience_names` (in words) | Send the prototype's `who` as `audiences` and the ticked channels as `channels`; read the same keys back |
| 2 | New `GET /notices/audiences?trip_id= \| school_id=` | Options per trip kind (`group`, `hint`, `options [{ key, label, description, delivery, available }]`, `default`) | Build the Send To card from it instead of `ntTos`; until a trip is picked show `hint`; picking a trip ticks `default`. A Dry Run trip has no options: leave Dry Runs out of the trip picker |
| 3 | Save / Duplicate | New `422` codes: `audience_not_allowed` (`details { audience, allowed }`), `not_available_yet`, `dry_run` | Show `message`. A new notice must not start with `['riders']` for a School Run: use `default` |
| 4 | `sent[]` | `{ channel, recipients, at }` → `{ channel, audience, delivered, recipients, at }`, one row per audience × push / SMS, written when the notice goes out (a scheduled notice has `sent: []` until it starts) | Sent line per row; `delivered: false` = "recorded" (no gateway yet) |
| 5 | Delivery (Q7) | Students (child accounts) and Riders / Passengers get the notice in the Convoy App; School Bus parents as before; Trip Contact, Main Contractor and Name List parents are recorded only; Client Users / School Staff refused (later) | Nothing; the `delivery` field of each option says which |

## 19/12/2026 — Driver Time Off blocks in the Scheduler (V5-B1)

Not breaking (new endpoints, new fields). Guide: [scheduler.md § 19](scheduler.md#19-driver-time-off-v5-b1).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /scheduler` | + `data.time_offs [{ …, blocks [{ date, vehicle_id, start_time, end_time, to_decide }], overlaps [{ occurrence_id, date, vehicle_id, key, title, start_time, end_time, kept }], to_decide }]` | Draw striped amber blocks per `blocks[]` (not in Table view); orange ring when the block's `to_decide` > 0; sub line "N trip(s) to decide" / "trips kept". Click → dialog with `GET /driver_time_offs/:id` |
| 2 | `GET /scheduler` runs | + `occurrences[].time_off { id, driver_name, kind, label, from, to }` (null when none or kept) | Tooltip line "Driver {driver_name}: {label} at this time" |
| 3 | New `/driver_time_offs` | `POST` / `PATCH` (multipart with `files[]`, `remove_file_ids[]`), `GET :id`, `DELETE`, `PUT / DELETE …/:id/keeps/:occurrence_id?date=` | Store the dialog on the server instead of `cfg.drvOff`; files are uploads, not data URLs. Keep saves at once. Errors: `invalid` (prototype messages "Pick the driver", "Pick the date", "Enter a start and end time, end after start"), `file_too_big`, `too_many_files`, `not_overlapping` |
| 4 | Kinds | prototype `med pers lvAm lvPm lvDay` → `medical personal leave_am leave_pm leave_day` | Map the keys. Leave kinds have fixed times (the API ignores sent times); only `leave_day` keeps `ends_on` |
| 5 | Placement | prototype `offBuses` → server | The API places blocks (default schedule incl. a switch during the day, plus replacements naming the driver); the FE no longer computes them |
| 6 | `GET /maintenance_visits/new` | + `end_time` param (default start + 2 h) | Send the dragged range's end |

## 19/12/2026 — Convoy Admin Sign-ups (V5-A4)

Not breaking (new endpoints, new fields).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Convoy Admin > Sign-ups > Drivers | New `GET /driver_accounts` (search, connections, tab counts), `PATCH /driver_accounts/:id`, `POST …/suspend { reason }`, `POST …/lift`, `DELETE …` (204). Details: [convoy-admin § 10.1](convoy-admin.md#101-drivers) | Build the Drivers tab, Edit / Suspend dialogs, Delete confirm |
| 2 | `GET /companies` (Convoy Admin) | New `uen`, `usage` new \| using \| suspended, `activated_at`, `fleet_size`, `drivers_connected`; `admin` gains `mobile`; plain `?q=text` search and `?sort=newest` | Build the Transport Companies tab ([§ 10.2](convoy-admin.md#102-transport-companies)) |
| 3 | Company Settings (`GET / PATCH /companies/:id`) | New `uen` (editable with the Users permission; unique; SG format checked) | Add a UEN field under Company Name ([settings § 3.1](settings.md#31-open-and-save)) |
| 4 | Drivers / Operator Drivers rows, Driver Details | New `account_suspended` (Convoy suspended the driver's app account) | Show **Suspended by Convoy**; keep them out of driver pickers |
| 5 | Default driver, Replacement driver, operator driver on a bus, Plan draft Change driver | A suspended driver is refused: `422` "… is suspended by Convoy and cannot be given trips" | Show the message (pickers should already hide them, #4) |

## 19/12/2026 — Regions: open / Coming soon (V5-A3)

Not breaking (new endpoints). `GET /countries` unchanged (`live` = `open`).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Convoy Admin > Regions | New `GET /regions` (counts, last change) and `PATCH /regions/:code { open }`; `422 last_open` when closing the only open region. Details: [convoy-admin § 9](convoy-admin.md#9-regions) | Build the Regions page (Open switch per region, counts, "Last changed by X on date") |

## 19/12/2026 — Time changed for one date: why, attachments, marker (V5-A2)

Not breaking (new key, new optional param, new endpoints).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run rows (`GET /scheduler`, `GET /occurrences`, list, move answers) | New `time_change { from, to, minutes, note, by, at, files_count } \| null` (only while This Date Only is in force) | Amber **update** icon on every card variant + tooltip "Time changed for <date> only: from to to. Why: …" / ". No reason given yet" / "(N files attached)" |
| 2 | Drawer (`GET /occurrences/:id` and every action) | `time_change` also has `files [{ id, url, name, size, content_type }]` | **Why the Time Changed** block: note + Save ("Reason saved"), files list (view = `url`, remove), Attach a document or photo |
| 3 | `PATCH /occurrences/:id/time` `scope: "today"` | New optional `note` | Optional: send the note typed before the change so the driver's push has "Why" |
| 4 | New `PATCH /occurrences/:id/time_note { note }`, `POST /occurrences/:id/time_files` (multipart `file`, `201`), `DELETE /occurrences/:id/time_files/:file_id` | Answer the drawer. Image / PDF / .doc / .docx, ≤ 5 MB, ≤ 5 files; one file per call. Same `422`s as a time change + "This run is at its usual time" | Send picked files one by one; check 5 MB on the phone too ("{name} is over 5 MB") |
| 5 | Reset / Undo / Every Run From | The note and files are deleted with the shift; Undo of Back to the usual time does not bring them back | — |
| 6 | Driver app | Bell kind `time_changed` replaces `run_changed` for a This Date Only change, any date in the horizon | — |
| 7 | Every Run From on a later run that already had a This Date Only shift | **Fix:** the trip now lands on the time picked (it used to land `2 × shift` off, e.g. 08:20 (+20) → 08:30 gave 07:50) | — |

Details: [scheduler.md § 1, § 5.1, § 5.2, § 5.7](scheduler.md).

## 19/12/2026 — Driver Shift Log (V5-A1)

Not breaking (new endpoint, new key).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | New `GET /drivers/:driver_id/shifts` | `{ now { on, since } \| null, days [{ date, periods [{ from, to, continues, continued, started_by, ended_by, trip }], total_minutes }] }`, last 14 days with periods, inside the membership only | Build the **Shift Log** card on Fleet > Drivers > View Details (after Parks the Bus At); no sample days |
| 2 | `GET /ops_control` `rows[].driver` | New `shift { on, since } \| null` | "On shift since 06:36" (green) / "Off shift" (grey) under the driver's name, in the row and the trip details drawer |
| 3 | `GET /live_map` `drivers_without_vehicle[].on_shift_since` | Same meaning, now from the open shift period; may be `null` (never switched in the app) | Show "On shift" without a time when null |

Details: [fleet.md § 2.4](fleet.md), [ops-control.md § 1](ops-control.md), [live-map.md § 1.1](live-map.md).

## 19/12/2026 — HR > Drivers: Pay Rate Override replaces Vehicle Types (V5-E1)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST/PATCH/DELETE /pay/drivers/:id/vehicle_types…` | **Removed** (`404`). Old rows were copied in as overrides (`mode: as`, `legacy: true`, no reason) | Drop the Vehicle Types card and its calls |
| 2 | New `POST /pay/drivers/:id/rate_overrides`, `PATCH / DELETE …/rate_overrides/:override_id`, `POST …/:override_id/end_now` | `{ rate_override: { vehicle_type_id, mode as \| min, reason shop \| swap \| relief \| grade \| other, note, starts_on, ends_on } }`; each returns the driver. **`reason` is required** (Other needs `note`): the prototype adds the row first and asks the reason after; ask both in the Add Override dialog and post once. `starts_on` left out = `next_override_start`. End Now = `ends_on` max(start, yesterday); `422 already_ended` | Build the **Pay Rate Override** card (intro, three examples, rows, End Now while `can_end_now`) |
| 3 | `GET /pay/drivers/:id` (and every change) | `vehicle_types [...]` → `rate_overrides [{ id, mode, vehicle_type, reason, reason_label, note, legacy, needs_reason, starts_on, ends_on, tag, can_end_now, set_by, set_at, missing_rate, warning }]` (newest first) + `next_override_start` | Red line while `needs_reason` (legacy rows); orange `warning` |
| 4 | `GET /pay/drivers` row | `vehicle_type` = the type of **today's bus** (was the assigned type); new `override_today { id, mode, vehicle_type } \| null`; `warning` is for the type that pays today | Sub line unchanged |
| 5 | `GET /pay/earnings/:driver_id` `runs[]` | New `rate_from { kind as \| min, vehicle_type { id, name } } \| null` (only when the override set the rate; frozen on Confirm) | Add " \| paid as <name>" / " \| at least <name>" to the trip line |
| 6 | Pay engine | Each run is paid by **its own bus** type (was: the driver's assigned type for every run) | — |

Details: [hr.md § 3.1, § 5, § 9](hr.md).

## 19/12/2026 — Plan: Shared Fixed Costs and the break-even breakdown (V5-C1)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET / PATCH /fleet_plan/settings` | New `shared [{ id, name, amount }]` (a month, whole list in order) + `shared_total`. `PATCH { shared: [...] }` replaces the list: rows with no name and no amount are dropped, a blank name becomes "Shared cost", a negative amount is `422` | Build the **Shared Fixed Costs** card in Goals and Costs; send the whole list. Drop the `plan.set.shared` / `id` keys of the prototype |
| 2 | `GET /fleet_plan/board` column `money` | New `shared { lines [{ id, name, total, split_over, amount }], amount }` (own bus: `amount` 0 and no lines when idle; `null` on an operator bus), new `breakdown { direct, shared, variable, km }` (each `{ lines, total }`; `null` on an idle or operator bus). `break_even`, `gross_profit` and `goals` now include the shared share. New `totals.shared` | Show the share in the **How Break-even Adds Up** dialog from `breakdown`. With "Costs to count": Fixed ticked adds `shared.amount` (the share is returned even with Fixed off, add it back only when ticked); the old break-even re-add in the browser must include it |

Details: [plan.md § 1 and § 4.2](plan.md).

## 19/12/2026 — Trip form drafts on the server (V5-F3)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | New endpoints `GET /trip_drafts`, `GET/PUT/DELETE /trip_drafts/:id` | Drafts lived in `localStorage` `convoy.tripDrafts.v1` → on the server, per user + company, never expire. Limits: form ≤ 200 KB, 50 drafts per user. The client makes the uuid | Replace `nfDrafts` / `nfDraftPut` / `nfDraftDel`: `PUT` 0.7 s after a change (new draft only when something is worth keeping), list for the "You have a trip you did not finish" strip (no `form`), `GET :id` on Continue, `DELETE` after the confirm. Drop the localStorage key |
| 2 | `POST /trips` | New optional `trip_draft_id` | Send the form's draft id when creating the trip; the server deletes the draft in the same transaction |

Details: [trips.md § Trip form drafts](trips.md).

## 19/12/2026 — Main contractor's own app on the trip (V5-F2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST/PATCH /trips`, trip JSON | New `contractor_app_name` (≤ 80), `contractor_app_android` (package `a.b.c`), `contractor_app_ios` (App Store id, 6+ digits, a leading `id` is dropped). All optional, blank = `null`. Kept only with `require_contractor_app: true` **and** `subcontracted: true`, else saved `null`. When any is set `partner_app_id` is saved `null` and `partner_app` is `null`. Wrong format = `422` on that field | Send the typed app (Other app) instead of `partner_app_id`; keep parsing pasted store links in the form |

Details: [trips.md § Which App](trips.md).

## 19/12/2026 — Stop notes: a note for the driver and a note for riders (V5-F1)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST/PATCH /trips` `stops_attributes[]`, trip JSON `stops[]` (every kind, also School Run) | One note `driver_note` → also `rider_note` (text, trimmed, empty = `null`, **max 500**; `422` on `stops.rider_note` when longer). No backfill: old stops have `rider_note: null` | Trip form: **Add a note for the driver** → `driver_note` ("Driver:" line), **Add a note for riders** → `rider_note` ("Riders:" line). Drop the Description field in Stop Details. Limit the riders box to 500 characters |
| 2 | Convoy App shuttle route page `stops[].note` (also on the closed-day list), public tracking link `stops[]`, Client Portal Shuttles `stops[]`, Portal Map run `stops[]` | The App's `note` carried the **driver** note → it carries the **rider** note; the tracking link and Portal now send `note` (rider note) too. `driver_note` is never in a rider / parent payload | Nothing in Convoy OS. Existing stops whose old note was meant for riders must be copied into the riders note by the office (no backfill) |
| 3 | Bookings approval, Dry Run | A booking point's note is still copied to `driver_note`; Create Dry Run now copies `rider_note` as well | Nothing |

Details: [trips.md](trips.md), [scheduler.md § 16](scheduler.md#16-public-trip-tracking-page).

## 19/12/2026 — Driver pay: samples, one Takes Priority period, rules (V5-E2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /pay/rate_plans/sample`, `POST /pay/schemes/sample` | New (`hr`, no body, **201**, plan / scheme as in the detail view) | Wire **Use the Sample** / **Use the Sample Rate Plan** to them instead of building the sample in the browser. Names `Standard (Sample N)` / `Basic + Trips (Sample N)` when taken; the scheme sample adds the plan first when there is none and is the default only when none exists. [hr.md § 1.1, § 2](hr.md) |
| 2 | `POST /pay/schemes` | A company with no rate plan got `422` details `rate_plan` "must be picked" → `422` code `no_rate_plan`, message "Add a rate plan first" | Show the orange "make a rate plan first" banner for this code |
| 3 | `POST/PATCH /pay/drivers/:id/schemes` (and `/vehicle_types`) | A start date already used → `422` details `starts_on` "already has an assignment" → `422` code `same_start`, message "Another assignment already starts on 2 Nov 2026. Only one can apply on a day" | Show the message; new assignments should start today or the day after the latest one |
| 4 | `GET/POST/PATCH /pay/rate_plans` | `periods[].takes_priority` could be true on several periods → at most one per plan; new `priority_period_id` on the plan (detail). Two flagged → `422` code `one_priority` | Turning Takes Priority on for a period turns it off for the others (with the short message). Send `takes_priority` per period as before; `priority_period_id` is read-only |

## 19/12/2026 — Dry run: use edited times (V5-B2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /dry_runs/:id/use_times` | No body (driven times only) → optional `stop_times [{ stop_id, time }]` (School Run: every point, plain `HH:MM`, non-decreasing; trip start / end = first / last point) or `end_time` (other kinds, after the start). Without them the call works as before. `422` codes `stop_times` / `end_time` carry the prototype messages | Send the dialog's values on **Use These Times**; show the message on `422` |
| 2 | `GET /dry_runs/:id` | New per stop `current`, `driven`, `prefill` ("HH:MM" or null); new `uses.end_time { start, current, prefill }` (end-time kinds only) | Fill the Check the Stop Times / Check the End Time dialog from them; `uses.times_used_at` shows Used. Details: [dry-runs.md § 3](dry-runs.md#3-use-on-the-original-trip) |

## 19/12/2026 — Ad Hoc: a pick-up time is enough (V5-F4)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST/PATCH /trips` Ad Hoc / Charter with `stops_attributes[].scheduled_time` | A time at the pick-up also needed a time at the drop-off (`422` "Enter the time at the drop-off point…") → only the pick-up time is needed; `start_time` = pick-up time, `end_time` = the drop-off's time when it has one, else the `end_time` you send. Order is still checked on the times given; end must differ from start | Stop sending a drop-off time when the user left it empty; send `end_time` (start + route estimate). Remove the drop-off message from the form |

## 18/12/2026 — OneMap search goes through the API (no more 401)

OneMap's search now needs a token, so the calls the browser made straight to `onemap.gov.sg/api/common/elastic/search`
answer 401. The API keeps the token and refreshes it; use the new endpoints ([geo.md](geo.md)). Tiles are unchanged.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `src/services/postal.ts` | OneMap search from the browser → `GET /geo/postal/:code` | Call the API; 404 `not_found` = unknown code, 503 `geo_unavailable` = keep the `approx` fallback |
| 2 | `src/services/geo.ts` `oneMapSearch` | OneMap, then Photon from the browser → `GET /geo/search?q=` | Use `data[0]`; drop the Photon fallback here (the API does it) |
| 3 | `searchPlaces` (suggestions), `reverseGeo` (dragged pin) | Photon from the browser (403 on production) → `GET /geo/search?q=&limit=10`, `GET /geo/reverse` | Places now have `name` and `postal`; see [geo.md](geo.md) |

## 16/12/2026 — API-ISSUES #48: V4 mismatches found while wiring

All 20 notes answered: **13 fixed in the API** (1, 3–8, 12, 15, 17–20), **5 were doc gaps, now documented** (2, 9, 13, 14, 16),
**1 stays as designed** (10), and **staging now reads with Claude** (11, limit 15 reads per company per day).
**Small breaking changes** (5, 18, 19, 20; see the Front-end column). **On staging (`f665bd4`, deployed 16/12/2026, no re-seed)**: ZZ notices 5–7 are gone from the list, and ZZ Used App (id 5) can now be deleted from Partner Apps.

| # | #48 note | Answer | Front-end |
| --- | --- | --- | --- |
| 1 | `use_note` on a stop with no note = `404` | Fixed: a stop the driver recorded nothing for is now `422` "This stop has no note", same as a stop with an empty note ([dry-runs.md § 3](dry-runs.md#3-use-on-the-original-trip)) | Show the message; drop the `404` case |
| 2 | Bad `notice` on a move = `422` `invalid`, no code in the doc | Right: `invalid` is the code of every rule error without its own code. Doc now names it ([scheduler.md § 3](scheduler.md#3-drag-and-drop)) | – |
| 3 | Notices outlive their deleted trip | Fixed: a deleted trip's notices are left out of the list, `counts`, `pending_total` and the bell; a pending one is never sent ([bus-change-notices.md § 2](bus-change-notices.md)). ZZ ids 5–7 drop off once deployed | Nothing to delete by hand |
| 4 | `GET /finance/vehicles` has no `ownership_type` | Added on the rows and on `GET /finance/vehicles/:id` ([finance.md § 7](finance.md)) | Stop reading `GET /vehicles/:id` for it |
| 5 | `POST` / `PATCH /vehicles` answer without `rental` | Fixed: both now answer the full record, same body as `GET /vehicles/:id` (`rental`, `upcoming_drivers`, `fuel`, `financials`) ([fleet.md § 1.6](fleet.md#16-ownership-owned-or-rental-add-vehicle-and-add-operator-vehicle)) | Use the save answer; no follow-up `GET` |
| 6 | A failed read answers "The agreement is still being read" | Fixed: a `failed` read is now `422` code `read_failed` "The agreement could not be read. Remove the file or try another one" (same for the loan schedule in Vehicle Financials) | Show it on the file row |
| 7 | "Rental rental company can't be blank" | Fixed: "Rental company can't be blank", "Start date …", "End date …", "Monthly price …"; `details` keys stay `rental.<field>` | Drop the "Rental " trim |
| 8 | "Pick the operator this bus belongs to" has no details | Fixed: `details { operator_id: ["Pick the operator this bus belongs to"] }` | Show it under the Operator field |
| 9 | Live Map times carry milliseconds | Kept: every API time is ISO 8601 and may carry milliseconds. Doc says so ([live-map.md § 1.1](live-map.md)) | Parse times; never compare text |
| 10 | `GET /session` company has no `operating_from` / `operating_to` | As designed: the Scheduler reads them from `GET /companies/:id` ([scheduler.md](scheduler.md), Operating Hours). `/session` stays small | Keep reading `GET /companies/:id` |
| 11 | Document reads fail on staging (no API key) | Fixed: staging now has a Claude key, so every read works there (rental agreement, loan schedule, log card, insurance, route list…). **Staging limit: 15 reads per company per day** (production stays 200), failed reads included; the 16th answers `422` "Your company has used today's 15 reads with Claude. Try again tomorrow". The per-user 10 a minute / 100 an hour (`429`) are unchanged ([README § Rate limits](../README.md#rate-limits)) | Test reads with small files; spread tests over the sample companies (each has its own 15); show the `422` message as is |
| 12 | A partner app stays undeletable after its trip is deleted; raw Rails message | Fixed: deleted trips no longer block it; while a live trip uses it: `422` "1 trip still uses this app. Switch it off instead, or change those trips first". ZZ Used App (id 5) can be deleted after the deploy | Show the message |
| 13 | `end_customers` items carry `id`, the doc doesn't list it | Doc fixed: `{ id, client_id, name, created_at }` ([clients.md § 2.2](clients.md)) | – |
| 14 | `ios_url_scheme` accepts `null` | It is optional (was in the shape as "or null"); now said plainly ([convoy-admin.md](convoy-admin.md), Partner Apps) | – |
| 15 | Board cards have no first pick-up / last drop-off lat/lng | Added: `from_point`, `to_point` = `{ lat, lng }` or `null` ([plan.md § 6.2](plan.md), § 7.2) | Straight-line drag hints from `to_point` → next `from_point` |
| 16 | `today_vehicle` is `{ id, plate }`, not an id | Right; the doc now shows the shape ([plan.md § 6.2](plan.md)) | Read `today_vehicle.plate` |
| 17 | Empty `live_changes` answers `counts: {}` | Fixed: always `counts { moved, added, removed }`, `0` when none | – |
| 18 | Editing a draft adds 2 to `lock_version` | Fixed: every draft change adds exactly 1. Keep sending the value from the last answer | – |
| 19 | `POST /fleet_plan/drafts` with no / empty name = `400` | Fixed: `422` code `name_required` "Give the draft a name" (a missing `effective_from` is `422` too) | Show it under Name |
| 20 | `hold` / `release` carry no `tab`; `draft_id` on `saved` / `hold`? | `hold` and `release` now carry `tab` (skip your own echo by it, as for `presence`). `draft_id` is on `hold`, `release`, `hold_denied` and `saved` (Plan) ([websocket.md § 7](../websocket.md#7-convoy-os-presence-held-trips-instant-refresh)) | Match your own hold by `tab` |

## 16/12/2026 — API-ISSUES #47: v6 prototype (handoff 14/12)

Everything in #47 is built (V4 tasks below). **On staging (`e82664b`, data wiped and re-seeded 16/12/2026)**: sample accounts as before. One part is left out: live drag and cursors.

| # | #47 line | Answer | Front-end |
| --- | --- | --- | --- |
| 1 | Plan (12 notes, bus parking, company depot) | Done (V4-F1–F4) | Sections "Plan: …" below, [plan.md](plan.md) |
| 2 | Notices, Bus Change Notices page | Done (V4-E1, V4-F4) | "Bus Change Notices (V4-E1)", "Plan: Version History, bus order, Notices (V4-F4)" below |
| 3 | Dry Run kind, Dry Runs page | Done (V4-D1, V4-D3). Shape: `kind: "dry_run"` + a `dry_run` block (not `dry {…}`) | "Dry Run trips (V4-D1)", "Dry Runs page (V4-D3)" below; driver side: driver fe-updates "Dry runs (V4-D2)" |
| 4 | Presence | Done (V4-C3): WebSocket `WorkspaceChannel`, people list, held trips (`409 held`), `saved` for instant refresh. **Not built: live drag position and live cursors** (later, on the same channel) | "WebSocket for Convoy OS (V4-C3)" below, [websocket.md § 7](../websocket.md#7-convoy-os-presence-held-trips-instant-refresh) |
| 5 | Undo safety (per-trip version) | Done per **run**, not per trip (V4-C4): every action takes the run's `lock_version`, answers the new one, and `409`s (with `details { by, at }`) when someone changed the run in between. Undo = the opposite call with the version your action answered | "Time change for one date …; Undo / Redo (V4-C4)" below, [scheduler.md § 5.7](scheduler.md#57-undo--redo-v4-c4) |
| 6 | Rental, Energy Type | Done (V4-B1, V4-B2) | "Rental vehicles … (V4-B1, V4-B2)" below |
| 7 | Contacts, Partner Apps, Which App, Operator Budget, shuttle budget on Assign | Done (V4-B3, V4-B4) | "Client Contacts … (V4-B3)", "Trip form fixes … (V4-B4)" below |
| 8 | Live Map drivers with no vehicle | Done (V4-A4) | "Live Map: drivers on shift with no vehicle (V4-A4)" below |
| 9 | Onboarding tour, Get Started | Done (V4-A5) | "New company onboarding (V4-A5)" below |
| 10 | `hr` permission | Done (V4-A1) | "HR permission `hr` (V4-A1)" below |
| 11 | Operating Hours | Done (V4-A2) | "Company Operating Hours (V4-A2)" below |
| 12 | Customer Site for a sub-contractor's customer | Done another way (V4-B3 #3): `GET end customers` stays `{ id, name }`; ask `GET /clients/:id/sites?end_customer_id=<id>` for that customer's sites, and send `client_end_customer_id` to add one | "Client Contacts, customer sites, Partner Apps (V4-B3)" row 3 |
| 13 | `route_color` on grid runs | Done (V4-B4 #4): a run's `color` is now its shuttle's `route_color` (`null` on other kinds), and every shuttle has one (the server sets the default when none is sent), so no re-save is needed. The old trip `color` is gone | Draw the stripe from `color` |
| 14 | Road distance + straight-line flag | Done (V4-C1, V4-C2) | "Route Fit on road times (V4-C2)" below, [plan.md](plan.md) legs |
| 15 | School Bus one-date time change | Done (V4-C4 #1): Shift-drag / pencil with This Date Only on route runs; shuttle runs: This Date Only only | "Time change for one date … (V4-C4)" below |

## 16/12/2026 — Disposal per-hour budget × hours; stop times past midnight

**Not breaking.** On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [scheduler.md § Operator Budget](scheduler.md), section 8 (Assign page).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Run `operator_cost` of a Disposal with `hourly_rate` (`operator_cost_basis: hour`) on an operator's bus | the per-hour budget (S$40) → budget × the run's hours (S$160 for 4 h). Operator Payments follows | Nothing |
| 2 | `POST /trips/:trip_id/assignments` `pay_basis`, history `pay_basis` | `run` \| `day` \| `month` → also `hour` (pay per hour × each run's length; a drop From This Date On with `cost_basis: hour` now saves it as `hour`, was `run`) | Pre-filled from `budget.basis: hour`: label "Per Hour" |
| 3 | Planned stop times (`planned_at`, `planned_minute`) of a trip whose stop times pass midnight (23:40 → 00:20) | the 00:20 stop was minute 20 (that morning) → 1460 (next day) in the Driver app, Live Map, Portal Map, Trip History, Reports, Convoy App | Nothing (`planned_time` still "00:20") |

## 15/12/2026 — WebSocket for Convoy OS: presence, held trips, instant refresh (V4-C3)

**Not breaking** (new endpoint and channel; two `409` answers gain `details`). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [websocket.md § 7](../websocket.md#7-convoy-os-presence-held-trips-instant-refresh), [scheduler.md § 18](scheduler.md#18-live-presence-held-trips-instant-refresh-v4-c3), [plan.md § 14](plan.md#14-live-presence-and-held-cards-v4-c3).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /cable_ticket` (new) | One-time 60 s ticket for the signed-in user; the socket belongs to that sign-in (sign out, suspended, removed, password reset, Convoy Admin picks another company → closed, `reconnect: false`) | Open `wss://…/cable?ticket=` when the Scheduler or Plan opens; new ticket on every connect |
| 2 | `WorkspaceChannel` `{ page: "scheduler" \| "plan" }` (new) | Replaces `BroadcastChannel('convoy-presence')` in `logic/mixins/presence.js`: `presence` (name / colour / user from the server), `bye`, `hold` / `release` (no positions), `ready`, `sync`, `hold_denied`, `saved { keys, by }`. Only people of the same company on the same page. Convoy Admin watches, never holds | Port `prsInit / prsSend / prsGot` to the channel; one entry per `tab`; resend `presence` on `sync` |
| 3 | `POST /occurrences/:id/move`, `PATCH /occurrences/:id/time`, `PATCH /fleet_plan/drafts/:id/items/:key` | `409 { code: "held", details: { by } }` while a colleague holds the card | Flash "Name is moving this trip", cancel the drop |
| 4 | Every `409` for an old `lock_version` | `error.details { by, at }` (last audit) and the message "Name just changed this…" when a person made the last change; unchanged otherwise (no `details`) | "Name just moved this trip. Look again before moving it" |
| 5 | `saved { keys, by }` | Sent after any Scheduler / Plan write commits (Apply: both pages) | Refetch the grid / board; replaces `prsReload` / `prsSaved` |

**Not built (Q8 = B)** from the notes `2026-12-13-os-scheduler-presence`, `-presence-list-live-drag`, `-solid-drag-card`, `2026-12-14-os-plan-bus-order-presence-cursors`: a colleague's card **gliding live** while they drag (`dov` / `ddm` / `pdov`, the "card shown on the bus they are over" in Plan) and **live mouse pointers** (`cur`). `hold` / `release` carry no position and there is no pointer message. Everything else in those notes is built: avatars, people list, Go to view, Editing / Viewing, held outline, the stale-trip warning, Plan presence by draft. They can be added later on the same channel.

## 16/12/2026 — Plan: Version History, bus order, Notices (V4-F4)

**Not breaking** (new endpoints). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [plan.md § 11–13](plan.md#11-version-history).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `POST / GET /fleet_plan/versions`, `GET …/:id`, `GET …/:id/compare` (new) | Prototype `plan.versions [{ id, name, date, auto, by, at, base, drv }]` moves to the server as rows. Apply Draft already saves one (`auto: true`, `draft`); **Save Version** sends `{ name, date }`. View = a read-only board (`columns`, `cards`, no cost parts: the snapshot keeps revenue only). Compare with Live = `moved / added / removed / drivers / buses / counts` against Live on the version's date | Version History list, View, Compare with Live, Save Version dialog |
| 2 | `PATCH /fleet_plan/order { vehicle_ids }` (new) | The manual bus order after a header drag, saved for everyone (`fleet_plan_vehicle_goals.position`); the board's columns follow it. The Order menu choice stays in `localStorage` | Send the whole order of the shown buses on drop; sort Plate / Size / Revenue / Gross profit in the browser |
| 3 | Notices button | `GET /bus_change_notices?source=plan` (exists since V4-E1) | Open the notices list on the Plan filter |
| 4 | Presence in Plan | Not here: V4-C3 (`page: plan`) | – |

## 16/12/2026 — Plan: drafts, Live changed since this draft, Compare, Apply Draft, Approvals (V4-F3)

**Not breaking** (new endpoints; the board and fit calls take `draft_id`; new optional fields). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [plan.md § 8–10](plan.md#8-drafts).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET / POST / PATCH / DELETE /fleet_plan/drafts` (new) | Prototype `plan.drafts [{ id, name, eff, note, base, mv, drv, st, by, at, appliedBy, appliedAt }]` moves to the server: `name`, `effective_from`, `note`, `status` (`draft` / `applied`), `created_by`, `applied_by`, `applied_at`, `lock_version`, counts. `base` / `mv` / `drv` are rows on the server (not returned as maps); New Draft's "copy the open draft" = `copy_from_id`. An applied draft can't be deleted or changed (`422 applied`) | Draft picker, New Draft / Edit / Delete dialogs from these calls; drop `pnNewDraft` / `pnSetDraft` / `saveCfg` for Plan |
| 2 | `GET /fleet_plan/board?draft_id=` and `…/board/fit?draft_id=` | The draft over Live on the draft's date (`date` ignored): cards `moved` + `live_vehicle`, columns `driver_changed`, money / gaps / clashes on the draft's placement, top-level `draft { …, lock_version, changes_count, driver_changes_count, live_changed_count }`. Live board: `draft: null`. Every card gets `waiting` (a pending approval) | One board renderer for Live and drafts; the orange outline from `moved`; "n changes from Live" from `changes_count`; the banner from `live_changed_count` |
| 3 | `PATCH /fleet_plan/drafts/:id/items/:key`, `PATCH …/drivers/:vehicle_id` (new) | Replace `pnMove` / the driver dialog's draft write. Each answers the **draft's board** (no second GET). Send `lock_version`; `409` = someone else changed the draft (reload) | Drop, Put on This Bus, Move to Unassigned, Back to Live's Bus, Change driver |
| 4 | Undo / Ctrl+Z | No endpoint: send the opposite move / driver change with the value from before (keep `pnUndo` steps in the browser) | Keep the undo stack; replay through item 3 |
| 5 | `GET /fleet_plan/drafts/:id/live_changes`, `POST …/live_changes/:key { decision }` (new) | Replace `Convoy.plan.since` + `pnSince`. `change` moved / added / removed; `origin { from: scheduler \| school_bus \| plan, by, at, draft }` (was the `who()` text); decisions `keep` / `take` / `add` / `noted` (prototype `rem` = `noted`) | Review dialog rows and buttons from this; "Scheduler, Rachel Tan" / "School Bus" / "Plan: Draft X" from `origin` |
| 6 | `GET /fleet_plan/drafts/:id/compare` (new) | Compare with Live and the Apply dialog in one call: moves with `approval`, `you_approve`, `notice` (rule if written now), `operator_pay` pre-fill, `revenue_month`; driver changes incl. `implied` (a bus left with no driver); revenue per bus; `warnings`; `counts` | Replace the `cmp` / `apply` dialog values; the Pay field shows when `operator_pay` is not null |
| 7 | `POST /fleet_plan/drafts/:id/apply` (new) | Replace `pnApply`. Params `notice` (`send` / `pending` / `skip` = prototype `now` / `pend` / `no`), `notify_now` (`opt`), `pay { key: amount }`, `force`. `422 confirm` with `details { clashes, unassigned }` → confirm and resend with `force: true`; `422 no_changes`; `422 date_passed`. Writes From This Date On assignments (all trip kinds; no trip split / `root`), route regular buses, driver schedules, requests, notices (`source: plan`), a version; `meta { written, waiting, drivers, notices, version_id }` | Build the flash from `meta`. No `pnTripsPatch` / `pnDrvPatch` / `setVehicle` in the browser |
| 8 | **To do in School Bus / Mark Done dropped** | The prototype's `open` requests ("Open School Bus for that school", `st: open`, Mark Done) existed only because other schools' data was outside the prototype. Every school's routes are in our database, so Apply writes them like the open school's (or makes a normal `sb` request). Statuses are `pending` / `approved` / `declined` only | Remove the "To do in School Bus" label, the Mark Done button and the `open` status |
| 9 | `GET /fleet_plan/requests`, `POST …/:id/approve`, `POST …/:id/decline` (new) | Replace `plan.req` + `pnDecide` + `pnRights`: `kind` sb / mgr, `can_decide` per row, `meta.waiting_for_you`, `meta.approver_kinds`. Approve writes from the request's date (today when it has passed); its notice defaults to Keep Pending. `403` when not an approver | Approvals dialog ("n waiting for you") from this; hide Approve / Decline when `can_decide` is false |
| 10 | `GET /trip_notifications` | `meta.plan_requests_waiting` | **Plan (n)** in the Trips flyout |
| 11 | Not ported | `pnSeed` sample draft "January changes" and the sample request; `pnRights` fallback "everyone may decide" when no user is signed in | Remove; staging seed has its own open draft (2 moves + a driver change) and one pending School Bus request |

## 16/12/2026 — Plan: Live board for a day, Best Bus for This Trip (V4-F2)

**Not breaking** (new endpoints). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [plan.md § 6–7](plan.md#6-the-live-board). Drafts, approvals and versions are V4-F3 / F4.

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /fleet_plan/board?date=&one_off=1&show_sb_operator=1` (new) | The prototype works the board out in the browser (`pnLive`, `pnMonth`, `pnBuses`, `pnVals`, `pnRd`, `pnFixRec`, `pnFuelKm`, `vfDrvCost`, `pkHome`); the server now returns it whole: `columns` (Unassigned, own buses by `position` then plate, operator buses with a fixed non-School-Bus trip), `cards`, per-bus `gaps`, `clashes`, `home` + `legs`, `km`, `money` in parts, and `totals`. Live = trip + From This Date On assignments, School Bus routes + vehicle changes; one-day moves / replacements only as `today_only` / `today_vehicle`. Any date a year back to two ahead (`beyond_horizon: true` past the 120-day horizon) | Build the board from this response; call it again after a date change or a View toggle (`one_off`, `show_sb_operator`). No `saveCfg`, no `schTrips` / `engState` reads for Plan |
| 2 | Item keys | Prototype `a\|<root>\|<run key>\|<n>` / `r\|<plan>\|<route>` / `o\|<school>\|<plan>\|<route>` → `trip:<trip_id>:run:<trip_run_id or 0>:slot:<n>` / `route:<school_route_id>` (other schools' routes are ordinary `route:` keys: every school is in the same database) | Use `key` for selection, search hits, drag state and (V4-F3) draft moves |
| 3 | Card fields | `cf { rl, cli, from, to, co, ba, need, rmk }` = `route_label`, `client`, `from`, `to`, `main_contractor`, `attendant { name }` (School Bus routes only), `seats_needed`, `remarks` (first line of Notes); `pm` = `revenue_month` (per-month price once; School Bus route = its operator pay); `ex` = `today_only` + `today_vehicle`; `pax > seats` = `seats_over`. No per-trip bus attendant / seats-needed fields were added (not in our trip form); `seats_needed` = the slot's passengers | Card lines and the trip modal details grid from these fields; lanes for overlapping cards stay on the FE (`pnLanes`) |
| 4 | Money (column `money`) | Each part separate: `driver { amount, pay, cpf }`, `energy { amount, rate, km, source log\|rate, energy_type }`, `maintenance`, `fixed { total, parts }`, `operator_pay` (`null` = not set) + `operator_pay_unset`, `running`, `break_even` (both ticks on), `gross_profit`, `goals` (both ticks on), `target`, `stretch` | **Costs to count** ticks stay in `localStorage`: add up the ticked parts, then redraw the bar with your `Convoy.plan.goals` port. Operator bus with `operator_pay: null`: Costs "not set", Margin "unknown" |
| 5 | Road legs | Gaps, legs to / from parking and trip km come from the server (one road matrix a day, else straight line flagged `straight_line`; totals `straight_line_legs`, `unknown_legs`) | Drop `pnRd` / the browser road cache for Plan; the "Road km: n straight line" chip reads the totals. There is no "loading" count any more |
| 6 | `GET /fleet_plan/board/fit?date=&key=` (new) | Best Bus for This Trip: every bus ranked (`verdict` good / unk / tight / cant / small / clash with `label`), `current`, `best`, `before` / `after` gaps with the neighbour card, `extra_km`, `spare`; `404` for a key not on the date | The trip modal's Best Bus list. **Put on This Bus** waits for drafts (V4-F3) |
| 7 | Fit while dragging | Stays in the browser (port of `Convoy.plan.fit`) for instant hints. Shared test cases: [`plan-fit-cases.json`](plan-fit-cases.json) (the API runs the same file) | Run that file in your tests so the drag hints and the Best Bus dialog agree; legs while dragging: reuse the board's gaps, else straight line |
| 8 | Not ported | `pnSeed` sample trips and the Route Board data (`rbData`, `rbOn`, `rb.subCost`); search endpoint (search stays on the FE) | Remove; the operator's pay comes from the Scheduler's agreed pay or the trip's per-run Operator Budget only |

## 16/12/2026 — Plan: Goals and Costs, goals per bus, parking places, depots (V4-F1)

**Not breaking** (new endpoints; one new optional company field). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [plan.md](plan.md), [fleet.md § 1.7 and § 2.4](fleet.md#17-depot-own-buses-get--post-vehiclesvehicle_iddepots). The board (cards, columns, money) is V4-F2.

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET / PATCH /fleet_plan/settings` | Prototype `plan.set` moves to the server: `tgtSmall` / `tgtBig` = `target_small` / `target_big`, `strPct` = `stretch_pct`, `fix.{s,b}` = `fixed[].small / big`, `fixSrc` (`std` / `rec`) = `fixed[].source` (`standard` / `records`), `en.{diesel,hybrid,elec}.{s,b}.{f,m}` = `rates[]` (`electric`, `small` / `big`, `energy` / `maintenance`), `depot { addr, ll }` = `depot { address, lat, lng, pinned }`. Defaults are real values (the prototype's samples). Any company user reads and saves (no permission); Convoy Admin read only (`can_edit`) | Goals and Costs window reads and saves here instead of `saveCfg`; send only what changed; the Use cell for `inspection` / `gps` is greyed (`records_available: false`). Yearly lines (`per: "year"`) are typed per year |
| 2 | `GET / PATCH /fleet_plan/vehicles/:id/goals` | Per-bus goals: `tgtV[vid]` = `own.target`, `strPV[vid]` = `own.stretch_pct`, `fixV[vid]` = `own.fixed_monthly`, `ord` = `own.position`. The response also gives what counts (`target`, `stretch` worked out, `fixed` with its parts and sources). `null` / `""` clears. Typed stretch **amounts** (`strV`) are not supported: drop them | Goals for [plate] window; the bus order drag sends each moved bus its `position`. Show "Stretch Goal a Month S$10,000 · Target S$8,000 + 25%" from `stretch` and `target` |
| 3 | `GET / POST /drivers/:driver_id/parkings` | Prototype `park.drv[driverId] = [{ addr, ll, from, by, at }]` = `address`, `lat` / `lng`, `starts_on`, `created_by`, `created_at`, plus `ends_on` and `status` (`current` / `upcoming` / `past`) so the card needs no date maths. An entry on the same date replaces (`200`, `meta.replaced`), a new one is `201` | **Parks the Bus At** card in Fleet > Drivers > View Details (own drivers only) and its Change dialog; no map pin = `pinned: false` |
| 4 | `GET / POST /vehicles/:vehicle_id/depots` | Prototype `park.veh[vehicleId]`; same shape. `GET` also gives `meta.home` = where the bus parks on `?date=` (default today) and why (`source` `driver` / `vehicle` / `company`, or `null`) with the ready-made `label` ("Eric Pang's parking", "Depot", "Company depot") | **Depot** card on the vehicle record; show "Today this bus parks where {who} parks" when `home.source` is `driver`. `404` for an operator's bus (hide the card) |
| 5 | Company depot | `companies.depot_address` gets a pin: `depot_lat` / `depot_lng` on `GET / PATCH /companies/:id` (Company Profile) and in `fleet_plan/settings` `depot`. Changing the address without a pin clears the old pin. Prototype `plan.set.depot` is no longer stored on its own | One Company Depot field (address search with a map pin) in both places |
| 6 | Not ported | The prototype's `pkSeed` / `pnSeed` sample data; typed stretch amounts (`strV`); the `rb` home loaded from the Route Board (a driver's home kept on the bus) | Remove the samples; our staging seed (SimpleDrive) has its own parking places, two depots and a company depot with a pin |

## 16/12/2026 — Bus Change Notices (V4-E1)

**Not breaking** (new optional params and fields; the move answer gains `meta`). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [bus-change-notices.md](bus-change-notices.md), [scheduler.md § 3](scheduler.md#3-drag-and-drop).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /occurrences/:id/move_preview` | New `notice { rule: auto \| ask \| opt \| none, hours, first_run_at, audience, audience_text, no_fixed_bus, auto_send_at, messages { one, later } }`; School Bus route runs always `{ rule: "none" }` | Move dialog under the summary: `ask` → Send Now / Keep Pending / Don't Send (default Send Now); `opt` → tick "Notify <audience_text> now" (off); `auto` → "Convoy tells … now" text. Replaces `schNtOf` / `Convoy.plan.notice` (and the old `schRdTxt` wording) |
| 2 | `POST /occurrences/:id/move` (trip runs) | New params `notice: send \| pending \| skip` (ask rule; default `send`; other values `422`) and `notify_now` (opt rule). Answer adds `meta.notice` (the notice written, or `null`) | Send the dialog choice; drop `_cfgX` / `plan.ntf` writes (the server keeps the list). Flash from `meta.notice.status` |
| 3 | Moving runs back (Undo, or another move of the same runs) | Pending notices about those runs are closed (`not_sent`, `closed_reason: changed_again`); a move back to the bus a pending notice started from makes no new notice. A notice already sent is not taken back: moving back makes a new one by the rule | Undo = the same `move` call as before (pass `notice: "skip"` if you never want Undo to tell anyone) |
| 4 | `GET /bus_change_notices` (new) | The page: `status` (default pending) / `source` / `window` / `q` filters, paged, `meta.counts`, `meta.pending_total` (menu badge), `meta.can_act` | Build Plan & Dispatch › Bus Change Notices (n) (§ 3). Read-only users: hide Send / Don't Send / tick boxes when `can_act` is false |
| 5 | `POST /bus_change_notices/send { ids }`, `POST /bus_change_notices/:id/drop` (new) | Send one / many (`meta.skipped` = not pending any more); Don't Send (`422 not_pending` when already decided) | Replace `pnNtfSendMany` / `pnNtfDrop` |
| 6 | `GET /trip_notifications` | New items `bus_change_pending` (Bus Changes to Tell, with Send and time left) and `bus_change_auto` (Sent automatically); `meta.bus_changes_pending`; both counted in `meta.unseen_count` | Bell section "Bus Changes to Tell" (Send button → item 5) and "Sent automatically: …"; click opens the page |
| 7 | Move "Just this date" (`scope: one`) | Now also rings the drivers' bells for runs today / tomorrow and marks the run New in the Driver app (it did not before) | Nothing |

## 16/12/2026 — Dry Runs page (V4-D3)

**Not breaking** (one list gets a new item kind). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [dry-runs.md](dry-runs.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /dry_runs?tab=&q=` (new) | The Dry Runs page list: tabs `all / upcoming / due_soon / done / overdue` with `meta.counts`, search, paged. Row `id` is the dry run's own id (not the trip's) | Build the page (Plan & Dispatch › Records › Dry Runs). Drop the prototype's `drSt` / `drSeed`; status comes from the server (`status`, `status_name`) |
| 2 | `GET /dry_runs/:id` (new) | The record: per stop `planned` / `estimated` / `arrived` / `departed` / `diff_minutes` / `diff_state` / `leg_minutes`, `photo` (url, `used_at`, `can_use`), `note` (`can_use_note`), `miss_reason`; `drive_time`; `uses` | Drop the sample branch of `drRes` (no "Sample" tag: results are always real). "Waiting" text while `done_at` is null |
| 3 | `POST /dry_runs/:id/photos/:photo_id/use`, `POST /dry_runs/:id/stops/:stop_id/use_note`, `POST /dry_runs/:id/use_times` (new) | Use on the original trip through the normal trip save; each answers with the refreshed record. Errors `source_gone`, `already_used`, `shuttle` (§ 3) | Replace `drSrcSave`. Show Used / Copied from `used_at` / `note_used_at` / `uses.times_used_at`. After a use, reload the Scheduler data (the original trip changed; Undo there takes it back) |
| 4 | `GET /dry_runs/:id/export.csv`, `GET /dry_runs/:id/photos.zip` (new) | Downloads (Bearer token: fetch and save as a blob). Zip entries `Stop n - name.jpg`; `422 no_photos` when none | Replace `drCsv` and the per-photo downloads with these |
| 5 | `GET /trip_notifications` | New item `kind: "dry_run_results"` (`dry_run_id`, `photos_taken`, `photos_asked`, `notes_count`, `updated_after_sent`); counted in `meta.unseen_count`; the list is merged and sorted by `occurred_at` | Draw it like the Started Early item (title `message`, line `detail`); click opens Dry Runs on `dry_run_id` |

## 15/12/2026 — Dry Run trips (V4-D1)

**Breaking (small):** `client_id` / `client_name` can now be `null` on trips and runs (dry runs only). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [scheduler.md § 5.8](scheduler.md#58-create-dry-run-v4-d1), [trips.md § Dry runs](trips.md#dry-runs-v4-d1).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Trip `kind` | New value `dry_run` ("Dry Run") on trips, runs (Scheduler, `GET /occurrences/list`, Live Map, Ops Control, Trip History) and the Driver app | Grey hatched card with the explore icon on the Scheduler; "Dry Run" in type labels |
| 2 | Trips and runs: `client_id`, `client_name` (and run `customer`, Trip History `client`, Ops Control `client`) | Always set before → `null` on a dry run without a client. Every other kind still always has a client | Null-safe rendering wherever the client is shown |
| 3 | `POST /trips/:id/dry_run` (new) | Create Dry Run from the drawer: `{ date, start_time, vehicle_id, goal, photo_mode, due_at, note }` → `201` with the new trip + `meta.occurrences [{ id, date, key, lock_version }]` | Build the Create Dry Run dialog (§ 5.8). Not on School Bus route runs or dry runs. Undo = `DELETE /trips/:id` of the dry run (§ 5.7 row) |
| 4 | Scheduler runs, `GET /occurrences/:id`, full trip | New `dry_run` block: `{ goal, goal_name, photo_mode, due_at, note, photo_stops[{ id, position, name }], source { trip_id, trip_no, title, discarded }, briefed_at, done_at, results_updated_at }`; `null` on other kinds | Drawer info strip (copies, purpose, photo stops, deadline, note) |
| 5 | `POST /trips` / `PATCH /trips/:id` with `kind: "dry_run"` | New Trip > Dry Run: client optional, `dry_run_attributes { goal, photo_mode, due_at, note }`; price / pay / operator cost / passengers forced to 0 / off; one stop is enough; no repeat days; a trip's kind can't change to or from `dry_run` (`422`) | Add Dry Run to New Trip types (ⓘ animation); hide Revenue, Main Contractor and Cost cards; Client not required |
| 6 | Trip stops (`trip.stops[]`) | New `photo_asked` (bool, set by the server from `photo_mode`) and `source_stop_id` (dry run stop → the trip stop it was copied from); always `false` / `null` on other trips | Mark the asked stops in the drawer / form |
| 7 | Trips page type filter | `meta.kinds` of `GET /occurrences/list` lists `dry_run` only when one is in the range (already worked this way) | Offer "Dry Run" when present |
| 8 | Money / clients | Dry runs never appear in Client Invoices, Invoice Log, Operator Payments, HR Earnings / bonuses, Vehicle Financials, Dashboard revenue and on-time widgets, Client Portal, Convoy App, Reports. Ops Control: no late / login / start / no-show / early alerts on a dry run (GPS alerts stay); it stays on the board | Nothing |

## 15/12/2026 — Time change for one date on shuttle runs and School Bus routes; Undo / Redo (V4-C4)

**Breaking (small):** Every Run From is refused on shuttle runs. On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Details: [scheduler.md § 5.2](scheduler.md#52-drawer-actions) (drawer actions, refused time changes) and [§ 5.7](scheduler.md#57-undo--redo-v4-c4) (Undo / Redo).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /occurrences/:id/time` `scope: "today"` on a **School Bus route run** | Was `422` "School route times are set in School Bus" → now works: the run and every stop move (`shift_minutes`, `start_time` / `end_time`, `route_stops[].time`, `route.stops[].time`, the Driver app). The route plan's times stay. `from_here` is still `422` on routes | Offer Shift-drag and the pencil with **This Date Only** on route runs on a bus, with the line "The usual times (route plan) stay as they are"; Back to the usual time = `scope: "reset"` |
| 2 | `PATCH /occurrences/:id/time` `scope: "from_here"` on a **shuttle run** | Was allowed (this timing from the date on, or the timetable of a one-off shuttle) → now `422` "A shuttle's timetable is changed in the trip form". Time changes already saved this way stay | Shuttle runs offer **This Date Only** only (with the line "The timetable stays as it is"); Every Run From only for one-off and recurring Scheduler trips |
| 3 | `PATCH /occurrences/:id/time`, all scopes | New `422`s: "This run is cancelled", "This run has started" (also when the driver pressed Start early), "This run is part of a handover. Remove the handover first" (both parts). `scope: "reset"` on a run with `shift_minutes: 0` → `422` "This run is at its usual time" (before: `200`, nothing changed) | Hide / disable the pencil and Shift-drag on cancelled runs, started runs and handover parts (`part: 2`, or a run whose `replacement.kind` is `hand`) |
| 4 | Wording | "Today Only" → **This Date Only**, "Every Run From Today" → **Every Run From [date]** in messages and docs. The value `scope: "today"` is unchanged | Rename the drawer and confirm buttons |
| 5 | `from_here` twice on the same date | A second change on the same date now replaces the first, and changing back to the earlier time removes it (before: one more time-change row each time). Same answers | Nothing |
| 6 | `POST /occurrences/:id/move` on a **School Bus route run** | `lock_version` is now checked (before: ignored) → `409` when the run changed | Send the run's `lock_version`, as for trip runs |
| 7 | `POST /replacements` / `PATCH /replacements/:id` with `occurrence_id` | Accept `lock_version` (of that run; `409` when it changed). The answer gets `meta.occurrence { id, date, lock_version }` (the run's new version) | Keep it for the next action and for Undo |
| 8 | `DELETE /replacements/:id` | Accepts `{ occurrence_id, lock_version }`: `409` when that run changed; with `occurrence_id` the answer is `200` `{ data: null, meta: { occurrence } }` instead of `204` | Use it for Use Regular Driver and for the Undo of Replace |
| 9 | Undo / Redo | **No new endpoint.** Each undo is the opposite call with the version the change answered; Redo is the original call with the version the undo answered; `409` = the Scheduler changed meanwhile (switch Undo / Redo off with a message). Pairs per action in § 5.7 | Build the stack as in § 5.7. Keep versions from your own answers only; do not refresh them from grid reloads |
| 10 | `lock_version` after a later Sync | A Sync that finds nothing new on a run no longer moves its `lock_version` (before: the first Sync after a drawer change did, which would have made an Undo answer `409` with nothing changed) | Nothing |

## 15/12/2026 — Road distances on the server (V4-C1)

Nothing breaks, no new endpoint. The server now works out road km and drive minutes itself (OSRM, cached 30 days). When the road service gives no answer, it uses a straight line at 30 km/h and flags it. Two places show this to the FE: Route Fit (next section) and Plan legs ("Plan: Live board for a day (V4-F2)", row 5).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Plan board legs, gaps, trip km; Route Fit | Road values from the server. A leg it could not get by road has `straight_line: true`; totals that include such legs carry `straight_line_legs` (a count). A point with no pin has no distance (`null`) | Show the prototype's "straight-line" mark from these fields; do not call OSRM from the browser for them |
| 2 | Rate card quote (Trips) | Unchanged: the FE still gets the route distance itself, as before | Nothing |

## 15/12/2026 — Route Fit on road times (V4-C2)

New optional fields only, nothing breaks. Details: [school-bus-parents.md § 4](school-bus-parents.md#4-new-service-review-accept-first-invoice) (Route Fit, Travel times).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Requests: `check`, `check.sessions[*]` and `route_fit[*]` | New `travel_times` (`"road"` \| `"estimate"`) and `straight_line_legs` (integer). The detour (`delta`, `impact`, `tm`) now uses road drive times, not straight line × 1.3, so values differ from before | Show a **Travel times** line in the drawer: "road times" or "straight-line estimate". Show "\| straight-line estimate" under the Service Check result when `check.travel_times` is `"estimate"` (`check.summary` already ends with it) |
| 2 | Loading state | The server waits for the road service in the same request; there is no "road times loading" state | Drop the prototype's "loading" wording and the wait before writing plan changes (`planSync`) |
| 3 | Routing engine (School Bus route planning) | **No change.** It uses the whole road matrix or refuses with `ROAD_TIMES_UNAVAILABLE`, and never mixes in straight-line legs | The prototype's yellow "straight-line legs" strip on the plan never applies to the API: do not build it |

## 15/12/2026 — Trip form fixes: shuttle label, ad hoc stop times, Operator Budget, one route colour (V4-B4)

**Breaking:** a Corporate Shuttle now needs `route_label`, and the trip `color` field is gone. On staging (`e82664b`, data wiped and re-seeded 16/12/2026).
Details: [scheduler.md § 7.3](scheduler.md#73-trip-fields-trip) (Route Label and Colour, Operator Budget, Set times at each stop), § 3.1, § 8.

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /trips`, Corporate Shuttle | `route_label` was optional → **required**: empty → `422` "Enter the Route Label" (also when editing an older shuttle that has none). Trip Name (`title`) empty → the server uses the `route_label` (before: the client). `pax` is ignored: always saved as `0` | Hide Trip Label and Passengers for shuttles; make Route Label required; keep Trip Name optional |
| 2 | `POST` / `PATCH /trips`, Ad Hoc / Charter | `stops_attributes[].scheduled_time` now counts on outbound stops: the pick-up's time becomes `start_time` and the drop-off's time becomes `end_time`. `422`: no time at the pick-up or drop-off ("…, or clear the stop times"), a time before the one above ("The time at MBC (08:10) is before the time at Alexandra (08:30). Stop times must not go back"), more than 24 h. Past midnight: a time 12 h or more back is the next day | "Set times at each stop": send each stop's time; when the tick is off send `scheduled_time: null` on every stop (else the old times stay and still set the trip times). No stop times = no change |
| 3 | Trip (`GET /trips/:id`, save answers) and `POST` / `PATCH /trips` | `color` removed from the trip JSON and no longer accepted (ignored). Old values stay in the database, nothing reads them | Remove the old Route Colour picker; use `route_color` only |
| 4 | Scheduler runs (`GET /scheduler`, `/occurrences`, drawer) | `color` was the old trip colour → now the shuttle's `route_color` (`null` on every other run) | Draw it as a thin stripe along the top of the shuttle's cards; status colours unchanged |
| 5 | `POST` / `PATCH /trips`, Cost card | New `operator_cost_basis`: shuttle `run` (default) / `day` / `month` (else `422`); other kinds set by the server (`hour` for a Disposal with `hourly_rate`, else `trip`). `operator_cost` is now the **Operator Budget** (≥ 0). A per run / hour / trip budget still becomes the run's `operator_cost` on an operator's bus (as before); a per day / per month budget gives runs **no** cost (only a pre-fill) | Cost card: "If Your Own Bus Runs It: Driver Pay" (`trip_value*`) + "If You Subcontract It: Operator Budget" (`operator_cost`), shuttle "Budget Is" select → `operator_cost_basis`; label Per Hour / Per Trip for the other kinds from `operator_cost_basis` |
| 6 | `GET /trips/:trip_id/assignments` | New `data.budget` `{ amount, basis }` or `null` | Picking an operator with no agreed pay on this trip yet (no `history` entry with that operator and a `pay_amount`): Agreed Pay starts at `budget.amount` and Per Run / Day / Month at `budget.basis` |
| 7 | `GET /occurrences/:id/move_preview` | `cost` with `source: "trip"` now carries the trip's `operator_cost_basis` (`run`, `day`, `month`, `hour`, `trip`) instead of `run` / `hour` (a Disposal without `hourly_rate` was `hour`, now `trip`) | Pre-fill the cost and its basis from it; send `cost_basis` back as given (`trip` = one run) |

Leave out (backlog): per-trip seats needed and bus attendant (Plan cards use `pax` and `notes`).

## 15/12/2026 — Client Contacts, customer sites, Partner Apps (V4-B3)

New endpoints and fields only, nothing breaks. Details: [clients.md § 2.1, 2.5](clients.md#25-contacts-v4-b3), [convoy-admin.md § 8](convoy-admin.md#8-partner-apps), [trips.md](trips.md#contacts-and-partner-app-on-the-trip-v4-b3).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET/POST/PATCH/DELETE /clients/:client_id/contacts` | Prototype `clients[].contacts [{id, name, role, phone, email}]` and `clients[].ends[].contacts` = one list: `{ id, client_id, client_end_customer_id, name, role, phone, phone_display, email }`; `client_end_customer_id` null = the client's own person. Filter `?end_customer_id=<id>` / `none`. Phone is E.164 (`+6563456789`); `phone_display` is for showing | Contacts card on the Managed Client record, the three trip-form pickers; flag + dial code from `phone` |
| 2 | `POST /trips`, `PATCH /trips/:id` | New optional `save_contact: { kind: contractor \| requestor \| contact }` (beside `trip`): also saves the typed contact. Prototype `schCt` `save()` / "Save to [client]'s Contacts": `mc` = `contractor` (on the client), `req` = `requestor`, `g` = `contact` (both on the customer when Service For names one, else the client). The answer has `meta.contact`. The trip keeps its text copy as before | Send `save_contact` when the user presses Save to Contacts' tick; do not call `POST /contacts` separately for it |
| 3 | `client_sites` | New `client_end_customer_id` (null = the client's own site) on the site and in `client_site` params; `GET /clients/:id/sites?end_customer_id=<id> \| none` filters | Customer Site list when we are the sub-contractor and Service For is picked; "Add as a Site of [customer]" sends `client_end_customer_id` |
| 4 | `GET/POST/PATCH/DELETE /partner_apps` (top level) | Prototype `convoy.plat.v1` apps `[{id, name, android, ios}]` = `[{ id, name, android_package, ios_app_id, ios_url_scheme, active }]`. Read: every OS user (`?active=true` for the pick list); write: Convoy Admin only. Delete is `422` while a trip uses the app | Convoy Admin > Content > Partner Apps page (`apps`); iOS id may be typed with a leading `id` |
| 5 | `trips.partner_app_id` | Prototype trip `mcApp` = `partner_app_id`. Kept only while `require_contractor_app` is true (saved as null otherwise); a switched-off app is `422`. The full trip has `partner_app { id, name, android_package, ios_app_id, ios_url_scheme, active }` | **Which App** pick from `GET /partner_apps?active=true`; show it only when Require Main Contractor App is on |

## 15/12/2026 — Rental vehicles, own / operator vehicle forms, energy type (V4-B1, V4-B2)

New fields and one new field name to know. Nothing breaks. Details: [fleet.md § 1.6](fleet.md#16-ownership-owned-or-rental-add-vehicle-and-add-operator-vehicle), [finance.md § 7](finance.md#7-vehicle-financials-profit-and-loss).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `vehicles.ownership_type` | New: `owned` (default) or `rental`, on every vehicle row / record and in `vehicle` params. The prototype's `own` `'own' \| 'rent'` = `ownership_type` `owned \| rental`. **Not** the existing `ownership` field (`own` / `managed` / `external`, the operator reading), which is unchanged | Ownership select (Owned / Rental) on Vehicles > Add / Edit only |
| 2 | `POST /vehicles`, `PATCH /vehicles/:id` | New `rental { rental_company, monthly_price, starts_on, ends_on, agreement (file), remove_agreement }` beside `vehicle`, plus `document_read_id` and `use_anyway`. Prototype `rent { co, amt, from, to, file }` = `rental { rental_company, monthly_price, starts_on, ends_on, agreement }`. `PATCH` may leave `vehicle` out. Back to Owned removes the rental | Rental Company, Price a Month, From, To (optional), Rental Agreement (PDF / photo, 5 MB). Send multipart when a file is attached |
| 3 | `GET /vehicles/:id` | New `rental` (`null` unless rental): `{ rental_company, monthly_price, starts_on, ends_on, agreement: { url, name, size, content_type } \| null, document_read_id }` | Fill the rental fields when the form opens |
| 4 | `POST /document_reads` | New `kind: "rental_agreement"` (`vhRentRead`). Poll as for the other kinds; result `{ plate, rental_company, monthly_price, starts_on, ends_on }`. Save the form with `document_read_id`: it fills only the empty fields and keeps the file. Another plate: `422` → `use_anyway: true` | Convoy AI reads the agreement; fill the empty fields from the result in the form |
| 5 | Operator Vehicles > Add | Send `operator_vehicle: true` with `vehicle.operator_id` (`422` "Pick the operator this bus belongs to" without it). A bus with an operator cannot be a rental (`422`) | Operator first in the form, managed operators only, no "Our own bus"; no Ownership / rental fields. Vehicles > Add sends no `operator_id` (own bus, no Owner field) |
| 6 | Vehicle Financials | New cost line **Rental (auto)** from the rental's start to its end (no end: to the end of this month); partial first / last month prorated by days. A rental bus has no Purchase / Down Payment / Loan / Depreciation lines; `PATCH /finance/vehicles/:id` for it is `422` | Show the line like the other auto lines; hide the funding form for a rental bus |
| 7 | V4-B2 energy type | No API change. The prototype's `prop` `diesel \| hybrid \| elec \| petrol` = existing `fuel_type` `diesel \| hybrid \| electric \| petrol` (note `elec` → `electric`; null = not set: Plan treats it as diesel, or electric when the Fuel & Energy log has only charging). Send / read `vehicle.fuel_type` | Energy Type select on Add / Edit Vehicle; map `elec` ↔ `electric` |

## 15/12/2026 — New company onboarding: tour + Get Started checklist (V4-A5)

New endpoints only, nothing breaks. Details: [onboarding.md](onboarding.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /onboarding` | `{ tour_done, tour_auto, checklist: { show, hidden, done_count, total, steps: [{ key, done }] }, all_done }`. Steps (in order): `vehicle`, `pay`, `driver`, `default_driver`, `trip`, `trip_on_bus`, each worked out from the company's data | Replace the prototype's localStorage (`convoy.tour.v1`, `convoy.gs.v1`, `convoy.gsNew.v1`) and its own done flags (`obVals`, `obNew`) with this call. Card: show when `checklist.show`, or when opened from the account menu. Start the tour by itself when `tour_auto` |
| 2 | `POST /onboarding/tour_done` | Saves "tour done" on the company | Call when the tour is finished or skipped |
| 3 | `POST /onboarding/hide`, `POST /onboarding/show` | Hide / bring back the card, per user | Hide button; account menu **Get Started Checklist** (after `show`, display the card yourself even if `checklist.show` is false) |
| 4 | `POST /onboarding/pay_samples` | Needs `hr`. Saves the sample rate plan **Standard** and pay scheme **Basic + Trips** as the company's own; twice adds nothing (`201` then `200`, `samples.created`) | **Use the Samples** button (`obPaySample`); hide the button for users without `hr` |
| 5 | Convoy Admin viewing a company | `checklist.show` and `tour_auto` are `false`; every `POST` above is `403` | No tour or card for a Convoy Admin |
| 6 | Sign-in screen | "Sign In as a New Company" is not built. Use the sample company: `ops@harbourline.sg` / `Harbour123!` | Leave the button out |

## 15/12/2026 — Live Map: drivers on shift with no vehicle (V4-A4)

New field only, nothing breaks. Details: [live-map.md § 1.1](live-map.md#11-on-shift-no-vehicle-drivers_without_vehicle).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /live_map` | New top-level `drivers_without_vehicle` (next to `data` and `meta`): `{ id, kind, name, phone, on_shift_since, device_model, lat, lng, recorded_at, stale }`. `q` filters it; `state` / `team_id` do not | Teal person markers (grey when `stale`) and the **On Shift, No Vehicle (n)** panel section: name, on shift since, phone model, "GPS live" or "n min ago"; click a row to move the map to the driver. Re-poll with the board |
| 2 | Privacy | A driver of two companies appears only at the company they picked in the Driver app; no position in 12 h, off shift, a bus or a run on the road = not listed | Nothing to filter on your side |

## 15/12/2026 — Company Operating Hours (V4-A2)

New fields only, nothing breaks. Details: [settings.md § 3.1](settings.md#31-open-and-save), [scheduler.md § 1](scheduler.md#1-load-the-grid).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET` / `PATCH /companies/:id` | New `operating_from`, `operating_to` (minutes, default 300 / 1320) and `operating_from_hm`, `operating_to_hm` (`HH:MM`). Send `HH:MM` or minutes; 30-minute steps; From = To → `422` | Operating Hours card: From / To dropdowns every 30 minutes. Needs the `users` permission to save |
| 2 | `GET /scheduler` | No change. When To < From the window passes midnight | Ask `to = date + 1` and show the next day's runs up to `operating_to` |

## 15/12/2026 — HR permission `hr` (HR & Driver Pay) (V4-A1)

Breaking for users who had HR through Finance. Details: [hr.md](hr.md), [settings.md § 1.1](settings.md#11-roles-and-permissions-get-usersroles).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /users/roles` | `permissions` has a new item `{ id: "hr", label: "HR & Driver Pay" }`; `roles` has a new `hradmin` ("HR Admin", "Driver pay and HR matters", `["hr"]`). Finance roles do not include `hr` | Show the switch and the role pill. Owner / Admin get `hr` automatically |
| 2 | Every `/pay/*` endpoint (drivers, earnings, schemes, rate plans, bonuses, points, rewards, simulator, audit log, visibility) | Before: `finance` / `finview` to view, `finance` to change. After: `hr` for both. Others get `403`. Unlock / Reopen Month keep the Admin rule | Show the HR section only when the user has `hr` (or is Owner / Admin / Convoy Admin) |
| 3 | Vehicle Financials driver pay lines | No change, still `vehfin` | Nothing |

## 11/12/2026 — Limits on reading with Claude (`/document_reads`)

Not breaking, but new error answers. Spec: [README § Reading documents with Claude](../README.md#reading-documents-with-claude-background-reads).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Every Claude read (Fill from Message, Log Card, Insurance, invoices, route lists, receipts, loan schedules) | `POST /document_reads` can answer **429** (10 a minute / 100 an hour per user) or **422** (200 a day per company; pasted text over 20,000 characters) | Show `error.message`; on 429 you may wait `details.retry_after` seconds |
| 2 | Same | A very long file (over ~30–60 PDF pages) ends `failed` with "This file is too long to read in one go. Send only the pages you need" | Nothing new: you already show `error` of a failed read |

## 09/12/2026 — API-ISSUES #44, #46: booking cancellations, bell follow-up `since`

Not breaking. Docs: [trips § Cancellations, § Notifications](trips.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Booking detail › Cancellations (#44) | `cancellation.request_waiting` is now `null` when nothing waits (was `false`, the doc said `null`) | Nothing if you already treat `false` as none |
| 2 | Same (#44) | The banner text says "in the office" for a request recorded in Convoy OS (was "in the the office"); "in the Client Portal" / "in the Convoy App" unchanged | Nothing: show `text` as sent |
| 3 | Same (#44) | Requests recorded before 17/11 had no trips (`trips_count: 0`, `items: []`, S$0, e.g. SD26000005): they now have the trips they asked to cancel (the trip, the day's trips or the booking's), with the fee quoted then shared between them (data fix, on staging with the next deploy) | Nothing |
| 4 | Bell › follow-up (#46) | Your reading is right: `since` is a boolean (follow-up date before today); build "Since 4 Dec" from `due_on`, else "Today". Doc wording fixed | Nothing |

## 09/12/2026 — Forgot Password and pages for email links

Not breaking (new endpoints, new pages). Spec: [README § Signing in](../README.md#signing-in-bearer-token), [emails.md](../emails.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Sign-in page | `POST /password/forgot` `{ email }` → `204` (always) emails a reset link (E8) | Add **Forgot Password?**: ask for the email, then say "If this email has an account, we sent a link" |
| 2 | New page `/reset-password?token=…` | `POST /password/reset` `{ token, password, password_confirmation }` → `204`; `422` when the link expired or was used | Set a New Password page; on success go to sign-in (all devices are signed out) |
| 3 | Email links | E12 opens `/ops-control`, E15 opens `/bookings/:id` | Serve both paths (open the booking by id) |

## 08/12/2026 — Second parent contact name on a School Run list (V3 I3)

Not breaking (new optional field). Spec: [scheduler.md](scheduler.md) (`students_attributes`, Passenger List).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Trip form › School Run stops › students | `students_attributes[].phone2_name` (the second contact's name, shown as "2nd number" in the Driver app) next to `phone2`; returned in `stops[].students[]` and `GET /occurrences/:id/passengers` | Optional "2nd contact name" input beside the second phone |

## 08/12/2026 — Driver Preferred Name (V3 G5, I4)

Not breaking (new optional field). Spec: [fleet § 2](fleet.md), [scheduler.md](scheduler.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Drivers and Operator Drivers (list, details, every action response) | `preferred_name` (the driver's own name from the Driver app, ≤ 20 characters, `null` when not set) | Show it beside the full name ("Ahmad bin Rahman · Ah Mad"); read only |
| 2 | Scheduler run `driver`, vehicle `driver` / `upcoming_drivers[].driver`, default-driver entries | `preferred_name` on own / operator drivers (`null` on replacement / external) | Show it beside the full name in the drawer, grid hover and vehicle panel |
| 3 | Shown to Your Customers | Unchanged. The Display Name now also reaches every customer screen (Portal, Convoy App, tracking link) | Nothing to do |

## 08/12/2026 — Start Trip Early alert (V3 G3, I1, I2)

Not breaking (new endpoint, new fields, one new alert kind with severity `0`). Spec: [ops-control § 2](ops-control.md#2-rules), [trips § Trips section](trips.md#trips-section-start-trip-early-v3-g3).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Ops Control board rows, Alert Log | New alert `kind: "early"` with **`severity: 0`** (Info): "Started early: 75 min before first pick-up (Start Trip Early). No action needed". No alarm / escalation, not in At Risk / Action Now / banner / Needs Action tab; shown until 10 min after the first pick-up; **Acknowledge** works on it. Rows also carry `started_at`, `early_min`, `late_min`; `meta.rules.early_shown_minutes` | Teal fast-forward line under the row (and in the log); allow severity `0` everywhere severity is mapped; Acknowledge on `can_acknowledge`; rule row (Info) and the "Started early" How It Works tip are static text |
| 2 | Bell | `GET /trip_notifications` (+ `PATCH /trip_notifications/seen`): the **Trips** section above Bookings, `meta.unseen_count` | Replace `convoy.tripEvents.v1` / `teSeen` (localStorage) with the API; add `unseen_count` to the bell number; call `seen` when the bell opens; click → Ops Control; poll with the bell |
| 3 | Trip History record | New `early_min` / `late_min` (whole minutes against Point 1's planned time; the other `null`) | Start line "Started 11:50 · 10 min early" / "8 min late" when set |

## 08/12/2026 — App Releases (V3 G2)

Not breaking (a new Convoy Admin page). Spec: [convoy-admin § 7](convoy-admin.md#7-app-releases).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Convoy Admin › App Releases (rail icon `new_releases`, side menu after Message Terms) | `GET /app_releases?app=driver\|consumer` (newest version first, `meta.in_app_now`, `meta.icons` / `statuses` / `languages`), `POST`, `PATCH /app_releases/:id` (the whole `items` list is replaced), `DELETE` | Replace `convoy.releases.v1` (localStorage): the page reads and saves through the API. Prototype app `app` = API `consumer`; prototype languages `en` / `zh` / `tw` = `_en` / `_zh_hans` / `_zh_hant` columns; the list's "English, 简体, 繁體" / "English only in places" is `languages_label`; Delete still asks first |
## 08/12/2026 — Corporate Shuttle Route Label + Colour (V3 G1)

Not breaking (new optional fields). Spec: [scheduler.md, trip form fields → Route Label and Colour](scheduler.md).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /trips`, `PATCH /trips/:id`, trip `full` view | `route_label` (≤ 32, trimmed), `route_color` (hex of the 10 swatches, default `#007A80`), read-only `route_text_color`; kept on `corporate_shuttle` only (`null` on other kinds); `422` for a long label or a colour outside the list | **Route Label** box + preview chip + 10 swatches above Route Tags (Corporate Shuttle only); send the hex; chip text colour = `route_text_color` |

## 08/12/2026 — Booking payment follow-up (V3 F4)

Not breaking (new endpoints and fields), except that `tab` now also accepts `all` and the bell can return an item whose `id` is a string. Spec:
[trips § Payment follow-up and timeline](trips.md#payment-follow-up-and-timeline-v3-f4), [§ List](trips.md#list--get-bookings), [§ Notifications](trips.md#notifications-the-bell).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Bookings list | `tab=all` (first tab) + `meta.counts.all`; new `payment=not_paid\|overdue\|follow_up_due\|paid`; `meta.payment` + `meta.payment_counts`; tab counts follow the filter | **All** tab first; **Payment** filter row (All, Not Paid, Overdue, Follow-up Due only when > 0, Paid, each with its count); picking a filter sends `tab=all` |
| 2 | Bookings list row | `follow_up { next_on, due, text, due_text }` on every booking | Orange `text` ("Follow up today" / "Follow up since 05/12") under the payment badge when `due` |
| 3 | Booking › Payment | `payment.follow_up`, `payment.timeline [{ at, icon, tone, title, sub, by, open, end, view }]` | Orange `follow_up.due_text` line; the **Payment timeline** (hollow dots for `open`, **Closed: …** for `end`); **View** on items with `view` |
| 4 | Booking › Payment | `POST /bookings/:id/follow_ups { how call\|email\|wa\|meet, note, next_on }` → `201` booking + `meta.follow_up_id`; 422 "Write what happened" / "Pick today or a later date to follow up again" | **Add Follow-up** button + dialog (not for Convoy Admin) |
| 5 | Booking › Payment › View | `GET /bookings/:booking_id/invoices/:id` (read only, same payload as `GET /finance/invoices/:id`) | Users without Finance: printable invoice from this call; finance keeps the invoice dialog |
| 6 | Bell | `GET /booking_notifications` returns `kind: "follow_up"` items first (string `id` `follow_up-<booking_id>`, `message`, `detail`, `due_on`, `since`), `meta.follow_up_count`; `unseen_count` includes them; always unseen | Orange **Follow up: booking \| client** items (`support_agent`); opens Bookings (All tab) on `booking_id`; do not treat `id` as a number |

## 08/12/2026 — How You Invoice + Invoice Log (V3 F3)

Not breaking (new fields, endpoints and an invoice status), but **`status: "todo"`** is a new invoice status the screens must
handle. Spec: [finance § 10](finance.md#10-how-you-invoice-and-the-invoice-log-v3-f3), [finance § 2.2–3](finance.md#22-the-invoice),
[trips § Cancellations / Payment](trips.md#payment-v3-f2).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Finance Settings | new `invoicing_mode`, `invoicing_modes [{ value, label }]`, `invoicing_text`; `PATCH /finance/settings/invoicing { mode }` (saved at once; refused while locked) | **How You Invoice** card: Convoy Invoices / Manual (Your Own Software), the line under it; toast "Manual invoicing on: new invoices go to the Invoice Log" / "Convoy Invoices on" |
| 2 | Finance flyout | `GET /finance/invoice_log/summary` → `{ mode, manual, open_count, done_count, shown }` | **Invoice Log (`open_count`)** item when `shown` (icon `checklist`) |
| 3 | Finance › Invoice Log (new page) | `GET /finance/invoice_log?tab=open\|done&q=`, `POST /finance/invoice_log/:id/done { reference, note }`, `POST …/undo` | Tabs To Do / Done (counts from `meta`), search, rows (kind icon, title, client \| booking \| date, lines, amount), Open Booking, Mark Done dialog (`reference_label`, Note, `hint`), Undo; the mode line at the top (Manual on / items left from Manual) |
| 4 | Client Invoices | invoice `status` **`todo`** (`number: null`, `balance: null`, `display_status: "in_log"` chip **In Invoice Log**); tab **`in_log`** (`meta.counts.in_log`); dialog `issue_label` ("Add to Invoice Log" in Manual), `log_item`, `booking_cancellation_id`, `credit_applied`; payments `credit_note_id` | Show In Invoice Log rows without a number ("Not made yet"); the draft button reads `issue_label`; no Record Payment / Void / Credit Note on `todo`; a `Credit note` payment shows "Paid from credit note CN-…" (not typed in Record Payment) |
| 5 | Credit Note (Client Invoices) | Manual: returns the invoice with the credit note `status: "todo"` (`number: null`) + a Credit Note log item; `credited` counts it once ticked off | Toast "Added to the Invoice Log" when the new credit note has no number |
| 6 | Booking › Payment | new `in_invoice_log`; `sub` "In the Invoice Log for finance to make" (Not Invoiced Yet / Billed After Trip); `balance_due` no longer when the fee is on an issued fee invoice; Mark Received `422 code: "on_invoice"`; Issue Invoice `meta.in_invoice_log` | Show the line; toast "Added to the Invoice Log" when `meta.in_invoice_log` |
| 7 | Accounting Steps | `documents [{ id, kind credit_note \| fee_invoice, number, total, status, in_log, paid, text }]`, `log_items [{ id, kind, kind_label, title, status, reference }]`, `note` by mode | List the documents (link to the invoice dialog by `id`) or "in the Invoice Log", then the steps; toast after cancelling "Credit note and fee invoice made" (Convoy, `documents` with numbers) / "Added to the Invoice Log" (Manual) |
| 8 | Statement / KPIs | `Credit note` payments are left out of the Statement rows and of Collected | Nothing |

## 08/12/2026 — Booking payment status + When They Pay (V3 F2)

Not breaking (new fields, endpoints and a line source). Spec: [trips § Payment](trips.md#payment-v3-f2),
[finance § 2.1–2.3](finance.md#23-billing-details), [clients § Payment card](clients.md#payment-card).

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Billing Details | new `payment { timing, timing_label, set, terms_days, text }`, `payment_timings [{ value, label }]`; save `payment_timing` (`month` \| `booking` \| `before`, `""` = default) | **When They Pay** select next to Payment Terms, hint "Only new bookings take a change" |
| 2 | Managed Clients › client | new `payment { … }` on `GET /clients/:id` | **Payment** card: When They Pay, sentence, Billing Details button |
| 3 | Bookings list | each row `payment { key, label, tone, sub }` | Payment badge under the status (tooltip `sub`) |
| 4 | Booking detail | new `payment { …, invoices[], invoice_text, invoice_id, record_payment_open, draft_invoice_id, can_issue_invoice, issue_label, trips_to_invoice, can_invoice_booking, cancellation_money[] }` | **Payment** section: status + line, When They Pay + Billing Details link, Issue Invoice / Invoice Extra Trips, Invoice Booking, Record Payment / View Invoice, Mark Refunded / Mark Received |
| 5 | Booking actions | new `POST /bookings/:id/issue_invoice`, `POST /bookings/:id/invoice_booking` (returns the draft invoice), `POST /bookings/:id/cancellations/:id/mark_refunded` · `mark_received` `{ reference }` | Wire the buttons; Invoice Booking opens the invoice dialog with the returned invoice |
| 6 | Client Invoices | invoices have `booking_id` (+ `booking_number` in the dialog); line `source` can be **`booking_trip`** (run has `booking_trip_id`, no `occurrence_id`) | Show "Booking SD…"; treat `booking_trip` lines like `trip` lines |
| 7 | Ready to Invoice | runs of pay-before bookings and (month-end) of per-booking bookings are no longer listed; prepaid cancellation fees neither | Nothing |
| 8 | Approve / Decline / Cancel on a pay-before booking | once no trip waits, the invoice is issued by itself | Refresh the booking's Payment section after these actions |

## 08/12/2026 — Cancellations: policy, cancel for the client, confirm / waive / reduce, Client Invoices fees (V3 F1)

Breaking: `cancel_requests` and its endpoints are replaced; `late_cancel_hours` is gone. Spec: [trips § Cancellations](trips.md#cancellations-v3-f1),
[clients § 1.3](clients.md#cancellation-policy), [finance § 2](finance.md). V3 checklist `CANCELLATIONS-CONVOY-OS.md` #1–#12:

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Bookings list | tabs `pending approved rejected completed` → + **`cancelled`** (`meta.counts.cancelled`); `status_label` **"Cancellation Requested"** (warning, Pending tab) | Add the Cancelled tab and the badge; **Cancellation Policy** button before New Booking |
| 2 | Cancellation Policy dialog | new `GET` / `PATCH /cancellation_policy` | Build the dialog (tiers, Add Tier, preview, 422 messages) |
| 3 | Managed Clients › client | new `cancellation_policy { own, text }` on `GET /clients/:id`; `GET` / `PATCH /clients/:id/cancellation_policy` | Cancellation Policy card + dialog with Company Policy / Own Policy |
| 4 | New booking | the booking keeps a copy of the policy (server side) | Nothing |
| 5 | Booking detail | `cancel_requests[]` → **`cancellation`** `{ policy, request_waiting, can_cancel_booking, cancel_day_ids, cancel_trip_ids, log[] }` | Cancellations section, banner, cards, Accounting Steps button |
| 6 | Trip in booking detail | new `days[].trips[].cancellation` (`null` \| `{ status, policy_fee, fee, tier, text }`) | Cancel Trip button (`cancel_trip_ids`), the line |
| 7 | Cancel / Confirm dialog | `POST /bookings/:id/cancel_requests` + `PATCH …/cancel_requests/:id { decision }` → `GET …/cancellations/preview`, `POST …/cancellations`, `POST …/cancellations/:id/confirm`, `POST …/cancellations/:id/decline` | New dialog (Asked By, How, Their Reason; Policy / Reduce / Waive + internal reason). Convoy OS no longer *records* a request: it cancels for the client |
| 8 | Accounting Steps | new `GET /bookings/:id/cancellations/:id/accounting` | Panel after confirming and on each card (`documents` empty until F3) |
| 9 | Client Invoices | Ready row `late_cancels` → **`cancellation_fees`**; `late_cancel` line = one fee ("Cancellation fee, 4 Dec 08:00 trip, 50%, less than 48 hours before (title)"); runs + `booking_cancellation_item_id`, `fee_text`, `waive_reason`, `waived_by`, `waived_at`; Save Draft `waived_run_ids` → **`waivers: [{ run_id, reason }]`** | Waive asks "Why Waive This Fee (internal)"; Bill It; show who / when |
| 10 | Billing Details | `late_cancel_hours` removed (also from the save body) → `cancellation_policy { own, text }` | Replace the cut-off field with the sentence + Change link |
| 11 | Scheduler Cancel Trip | `cancelled_at` already keeps the time; `by_client: true` now charges the client's policy | Nothing (keep sending `by_client`) |
| 12 | Emails E14 / E15 | on hold (templates) | Nothing |

## 02/12/2026 — Fuel Type on Edit Vehicle (Driver API-ISSUES #39)

New optional field; no breaking change.
- **Edit Vehicle** (Scheduler › vehicle panel, Fleet): add a **Fuel Type** select (Diesel, Petrol, Electric, Hybrid, empty =
  not entered) sending `fuel_type` (`diesel` / `petrol` / `electric` / `hybrid`, or "" to clear) on `PATCH /vehicles/:id`;
  `GET /vehicles` and `/vehicles/:id` return it. Other values → 422 with `details.fuel_type`. The Driver app shows it on My
  Vehicle Today ([scheduler.md § 14.1](scheduler.md#141-vehicle)).

## 30/11/2026 — Boarding pass scan and off-point records (tasks B10, D3b)

New optional field; no breaking change.
- **Trip History › Passenger list** (School Bus): each student has `off_point` (null, or `{ board: { at, usual }, alight:
  { at, usual } }`) when the attendant ticked or scanned the child on / off at a point that is not their own. Flag the row,
  e.g. amber "Boarded at Point 1 · Blk 11 Chai Chee (usually Point 3 · Blk 412 Bedok North)". The parent's alert says the
  place too. `board_method` / `alight_method` `qr` now means the server checked the child's live pass. [trips.md](trips.md).
- Bus Not Required entries now also answer a child's **Ask My Parent** (the child gets "said OK"); nothing to do in OS.

## 30/11/2026 — Convoy App Phase 4b reaches Convoy OS (task D1) — no change needed

Information only; no Convoy OS endpoint changed shape.
- **Stop Library › Photo Requests**: parents now really send photos from the Convoy App to open requests for parents
  (`audience` parents / both, or `parent` for that child). They arrive as submissions with `source: "app"`, `role:
  "parent"`, `by` = the adult's name, `n` / `of` (1–3 per send) and `annotations` = the arrow the parent placed
  (`[{x1, y1, x2, y2, color}]`, same as the editor's). A Family can send again only after its photos are accepted or
  rejected. Accept / Reject as today.
- **Bus Not Required** set in the app is what the Scheduler passengers, School Live Ops, the Portal and the Driver app
  already show (`school_rider_absences`); entries are now audited and carry the adult (`reported_by`). App reasons are
  sick / away / other.
- **Report an Issue** reports are saved for the company (`app_issue_reports`, code IS-0001); there is no Convoy OS screen
  or endpoint for them yet (waits for the HTML; backlog).

## 30/11/2026 — Schools to Check and School Bus Bay (WIP C5, C7; V2 29/11)

No breaking change: new page, new tab.

| # | Endpoint / field | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /school_checks?tab=`, `PATCH /school_checks/:id`, `GET /directory_schools?q=` (new, Convoy Admin) | Schools to Check | New page in the rail and Convoy Admin menu (school icon), menu count "Schools to Check ({meta.counts.to_check})". [convoy-admin § 6](convoy-admin.md#6-schools-to-check) |
| 2 | `GET/PUT /schools/:school_id/bus_bay`, `POST/DELETE /schools/:school_id/bus_bay/photos[/:id]` (new) | School Bus Bay | School page: new tab **Bus Bay** between Rider Data and Route Labels, saves on every change; read-only without Stops & Route Plans and for Convoy Admin. [school-bus-setup § 1.4](school-bus-setup.md#14-bus-bay-tab-school-bus-bay) |
| 3 | `POST /schools` | The new school also joins Convoy's school directory (parents find it in the Convoy App) | Nothing to do |

## 30/11/2026 — Convoy App Request Access (WIP A5; V2 28/11)

No breaking change.

| # | Endpoint / field | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /access_requests` (new) | Requests from Convoy App people whose work email domain is on one of your clients | No HTML screen yet; nothing to build now. [clients § 3.1a](clients.md#31a-access-requests-from-the-convoy-app-get-access_requests) |
| 2 | `GET /leads` `asks[]` | new `message`; Request Access asks have `source: "Convoy app, Request Access"` | Convoy Admin › Company Leads: show the message under the ask. [convoy-admin § 4](convoy-admin.md#4-company-leads) |

## 30/11/2026 — Staff Access (WIP C2–C4; V2 28/11)

**Breaking** for the client record: `email_domains` is gone from the Clients API.

| # | Endpoint / field | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `POST/PATCH /clients`, `GET /clients/:id` | `email_domains` removed (ignored when sent, not returned) | Drop any Email Domains field. [clients § 1.2](clients.md#12-add--edit-details) |
| 2 | `GET/POST /clients/:client_id/email_domains`, `POST …/:id/resend`, `DELETE …/:id` (new) | Staff Access card | Managed Clients › client record: **Staff Access** card after On-Time Allowance, only for `company` clients with `company.addons.corporate_shuttle`. [clients § 3.2](clients.md#32-staff-access-convoy-app-staff-shuttle-domains) |
| 3 | `GET /staff_access_requests`, `PATCH …/:id/approve`, `PATCH …/:id/decline` (new, Convoy Admin) | Staff Access Requests card | Convoy Admin › Transport Companies: card under the company list, "Waiting: N" from `meta.waiting`. [convoy-admin § 1.1](convoy-admin.md#11-staff-access-requests) |
| 4 | `GET /clients/:client_id/riders` | `status` may be `ended` (domain no longer Live) | Show as "Ended" if a Staff Riders screen is built. [clients § 3.1](clients.md#31-staff-riders-convoy-app-get-clientsclient_idriders) |
| 5 | Confirmation email + page | Rendered by the API (`/domain_confirmations/:token`) | Nothing to build. Staging returns `dev_confirm_url` on Send / Resend to try it |

## 30/11/2026 — Show Pay to Drivers (WIP B4–B6; V2 24/11)

New card and fields, no breaking change.

| # | Endpoint / field | Change | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /pay/earnings/visibility { pay_visibility }` (new); `meta.pay_visibility` of `GET /pay/earnings`; `pay_visibility` in the company payload | `live` (default) / `confirmed` / `off` | HR › Earnings: the **Show Pay to Drivers in the Driver App** card (3 pills + the line under them) under the month card. [hr § 5.1](hr.md#51-show-pay-to-drivers-in-the-driver-app) |
| 2 | `GET /pay/audit_log` | new item `driver_app` ("Driver App") in `meta.items` | One more Item filter option; nothing else. [hr § 8](hr.md#8-audit-log) |
| 3 | `GET /pay/earnings/:driver_id` `runs[]`, breakdown rows, simulator rows | new `title` on runs; `key` on rows that add to the total | Export Statement can print the trip title under the Trip ID (as the prototype). [hr § 5](hr.md#5-earnings) |

## 30/11/2026 — Connection requests: Expired, requester, Company website / Verified (WIP A12 / A13; V2 24/11)

New fields, no breaking change; the Drivers and Operator Drivers pages and Company Settings / Convoy Admin gain a few things.

| # | Endpoint / field | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Drivers / Operator Drivers rows (`GET /drivers`, `/operator_drivers`, show, invite, resend, reinvite…) | new `expires_at`, `expired`, `expired_at`, `requested_by` | Pending rows: "Expires <expires_at>" (48 hours after the invite). Declined tab: show **Expired** instead of Declined when `expired` is true. [fleet § 2](fleet.md) |
| 2 | Company (`GET/PATCH /companies`, Convoy Admin view) | new `verified` (boolean, settable by Convoy Admin only) and `verified_at` | Convoy Admin › Transport Companies: a Verified switch (`PATCH /companies/:id { company: { verified } }`). [convoy-admin](convoy-admin.md) |
| 3 | Company (settings view) | new `website` (http:// or https://) | Company Settings: a Website field next to the operations contacts; drivers see it on the Company Profile. [settings](settings.md) |

## 30/11/2026 — Residential status values (WIP A6 / R12; V2 24/11)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `kyc.residential_status` in Drivers / Operator Drivers › View Details (`GET /drivers/:id/details`, `/operator_drivers/:id/details`) | `Singapore Citizen`, `Employment Pass`, `S Pass`, `Work Permit` → `Citizen`, `Work Pass` (also `Permanent Resident`, `Other`); stored values were converted | Show the string as it comes; drop any lookup keyed by the old values. [fleet § 6](fleet.md) |

## 30/11/2026 — Started without GPS (WIP B3; V2 24/11, R17)

Ops Control and Trip History show a run the driver started with **Continue Without GPS** in the Driver app. Convoy OS shows no On / Off Shift (Q3).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /ops_control` row `alerts[]`, `GET /ops_control/log` | new `kind: "gps_off"` (severity 2, message "Started without GPS at 07:48"), raised within a minute of the start, open until the run ends, acknowledged like the others | Show it as one more alert line; nothing else changes. [ops-control § 2](ops-control.md#2-rules) |
| 2 | `GET /trip_history/:id` | new `gps_off_at` (null or time) and a Log line "Started without GPS at 07:48" | Show a "Started without GPS" flag by the start time when set. [trips](trips.md) |

## 30/11/2026 — Standby at the first pick-up point (WIP B7, B8)

V2 27/11: Where Does the Bus Wait? (At the First Pick-up Point / Somewhere Else) on the trip form, the Way Back tab and the
bookings form; Trip History judges reporting apart from the pick-up; the Driver app records the separate standby.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST/PATCH /trips` `standby_attributes` (+ `return_trip.standby_attributes`) | `location` required → adds `same` (bool). `same: true` = At the First Pick-up Point: send only `minutes`, the server clears the place, pin, details and photos | Add the choice (default Somewhere Else; saved trips open with what they had); no S pin / S row when `same`. [scheduler § 7.10](scheduler.md#710-standby-area-and-reporting-time-where-does-the-bus-wait) |
| 2 | `GET /trips/:id` `standby` | adds `same`, `at_first_point` (`same`, or the S pin within 20 m of the first pick-up point) | Show the 20 m line ("…the Driver app treats it as reporting at the first pick-up point") when `at_first_point` and not `same` (or work it out live from the pins, same rule) |
| 3 | 422 messages (trip form) | adds `Enter the standby location, or turn off Standby Area`, `Enter the standby area for the return, or turn it off`, `Tick at least one run that needs standby, or turn off Standby Area` | Show as flash |
| 4 | `GET /occurrences/:id` (drawer) | adds `standby` (this run's Standby Area row: `needed`, `same`, `at_first_point`, `report_time` per run, `pickup_time`, place, driver's `arrived_at` / `left_at` / `skipped_at`) | Standby Area row: "At the first pick-up point. Report by 13:45 (15 min before the pick-up)", the place + Report by, or "Not needed for this run" (`needed: false`). [scheduler § 5.1](scheduler.md#51-open-a-run-get-occurrencesid) |
| 5 | Bookings `standby` / `return_standby` (read + `POST/PATCH /bookings`) | adds `same`; way back with `same` no longer asks for a place (R20, the HTML check was a bug) | Same choice under the Standby switch, both ways; Approve copies it. [trips § 4](trips.md#4-bookings) |
| 6 | `GET /trip_history/:id` `standby` | `{ location, minutes, report_time, note }` (report = trip start − minutes) → `{ same, at_first_point, minutes, report_time (this run), pickup_time, note, location, arrived_at, reporting { status, minutes } }` + at the first point `pickup { status, minutes }`; separate: `address`, `left_at`, `skipped_at`, `reporting.status` `skipped` | Rebuild the Standby Area and Reporting Time card: at the first point = Standby Area / Reporting Time / Arrived At / Reporting / Pick-up Time / Pick-up; separate = Standby Area / Reporting Time / Reported At / Status ("Skipped" when skipped). `null` = no standby for this run. New log lines come in `log`. [trips § 5](trips.md#record--get-trip_historyid) |

Client Portal, Convoy App and tracking links: unchanged (never get standby or the reporting status).

## 30/11/2026 — Head Count only on Corporate Shuttle (WIP B12)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /trips`, `PATCH /trips/:id` → `head_count` | saved for every kind → kept on `corporate_shuttle` only; the server saves `false` for every other kind | Show the Head Count switch only on a Corporate Shuttle; elsewhere it has no effect |

Details: [scheduler.md](scheduler.md) (trip form fields).

## 30/11/2026 — Corporate Shuttle add-on (WIP C1)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /session`, `POST /session`, `GET /companies/:id` → `company.addons` | `{ school_run, import_route_list }` → adds `corporate_shuttle: bool` (default `true`) | Hide the Corporate Shuttle trip type in the trip form when false (still show it when editing an existing shuttle), and hide the Staff Access card on Managed Clients |
| 2 | `POST /trips` with `kind: "corporate_shuttle"` (and `PATCH` changing a trip to that kind) | allowed → `422` "Corporate Shuttle is not enabled for this company" when `corporate_shuttle` is off; editing an existing shuttle stays allowed | Hide the kind, so this is not reached |
| 3 | `PATCH /companies/:id` (Convoy Admin) and the company row | → new field `corporate_shuttle_enabled` | Third switch "Corporate Shuttle" in Transport Companies > Add-ons |

Details: [convoy-admin.md § 1](convoy-admin.md), [trips.md](trips.md).

## 23/11/2026 — Main contractor's app in the Convoy Driver app (new value and field, no breaking change)

Listed because existing columns get a new value. The driver of a sub-contracted trip with Require Main Contractor App
now picks, after Start, to stay on Convoy Driver App or continue on the main contractor's app (Driver API-ISSUES #16).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /ops_control` → `rows[].gps.status` | new value `on_contractor_app` | GPS column: "On {`client.name`}'s app". The run raises no alert while it is on that app |
| 2 | `GET /trip_history/:id` → `contractor_app` | new, null or `{ name, choice, chosen_at }` | Trip History record: "Completed on {name}'s app" when `choice` is `contractor` (the stop list has no times), "Stayed on Convoy Driver App" when `stay` |

Details: [ops-control.md § 1](ops-control.md#1-the-board), [trips.md](trips.md) (Trip History record).

## 19/11/2026 — Convoy Driver parity: two new inputs (new optional fields, no breaking change)

Listed because the Driver app needs the office to fill them; nothing else in OS changes.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET` / `PATCH /companies/:id` → `pickup_grace_minutes` | new, integer 0–30, default 2 | Company Settings: one number input "Pick-up wait (minutes after the planned time)" beside the Operations contacts. The Driver app waits this long at a School Bus pick-up for the children expected there. `422` above 30 |
| 2 | `POST` / `PATCH /trips` → `trip.flight_city`; `GET /trips/:id` → `flight_city` | new, text up to 80, optional | Trip form › Airport block: one text input "From" (arrival) / "To" (departure) beside the flight number. Shown in the Driver app as "From Sydney" / "Flight to London" |

Details: [settings.md § 3.1](settings.md#31-open-and-save), [scheduler.md](scheduler.md) (Airport Transfer fields).

## 17/11/2026 — Documentation only: row buttons, Discover actions and HR assignments written up (no API change)

These endpoints already existed; their calls, results and errors are now in the menu documents. Nothing to change in the front-end unless it was built from guesses.

| # | Endpoint | Where |
| --- | --- | --- |
| 1 | `POST /discover/placements/:id/resume` · `/end` · `/duplicate` | [convoy-admin.md § 3](convoy-admin.md#pause-resume-end-now-duplicate) |
| 2 | `POST /pay/drivers/:id/:kind`, `PATCH` / `DELETE /pay/drivers/:id/:kind/:assignment_id`: `201` / `200` / `200` with the driver (delete is not `204`) | [hr.md § 3](hr.md#3-drivers) |
| 3 | `PATCH /drivers/:id/accept` · `/decline` · `/reinvite` · `/remove`, the same on `/operator_drivers`, plus `/operator_drivers/:id/resend`, `/details`, `/display` | [fleet.md § 2.3 – 2.5](fleet.md#23-row-buttons) |

## 17/11/2026 — Convoy App review fixes (bookings, School Bus requests; new field and 422 messages, no breaking change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /bookings/:id` → `cancel_requests[].trip_ids` | new: the trips the request is for (what the client was quoted; recorded in OS: the scope's trips not cancelled, declined or started). Old requests may have `[]` | Show "Cancel requested" only on these trips; Accept cancels only these (a day of the booking that already ran is never cancelled) |
| 2 | `POST /bookings/:id/cancel_requests` | new 422 `"Nothing left to cancel: every trip has gone, was declined or has started"` | Show the message |
| 3 | `PATCH /bookings/:id` on a `payer: "self"` booking | anything could change → a trip can't be removed (reject it: refunded what it paid), no trip / day / vehicle added or switched to another type (422, three messages in [trips.md](trips.md)) | Hide Add Trip / Add Day / Remove and lock the vehicle rows when `payer` is `self` |
| 4 | Approve, Reject, Client Acknowledged, Accept / Decline a cancel request | unchanged calls; now checked under the booking's lock, so one that came in second answers 422 (`"This trip is cancelled already"`, `"This request is accepted already"` …) | Show the message and reload the booking |
| 5 | `POST /bus_requests/:id/accept`, `POST /schools/:id/bus_requests/accept` | new 422 "<child>'s Family was deleted in the Convoy App. This request can't be accepted"; deleting a Family in the app withdraws its open applications (status `Withdrawn`, timeline "Withdrawn: the Family was deleted in the Convoy App") | Show the message; nothing else |

Details: [trips.md § 4](trips.md#4-bookings), [school-bus-parents.md § 4](school-bus-parents.md#4-new-service-review-accept-first-invoice).

## 16/11/2026 — Bookings from the Convoy App (Convoy App Phase 7; new fields and values, no breaking change)

Teachers / bookers and anyone personally book from the Convoy App. OS calls keep their shape; these are new fields and values.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /bookings` (row) and `/bookings/:id` → `title`, `payer` | not there → `title` (string or null), `payer` `client` \| `self` | Show `title` beside the number. `payer: "self"`: chip "Paid in the app" (never invoiced; see 3) |
| 2 | `GET /bookings/:id` → `bill_fund`, `payments`, `change_replies`, `copied_from`, `terms_accepted_at`, `receipt_*`; trips → `adults`; `created_by_kind` | new fields; `created_by_kind` gains `app_account` | Rows "Bill to: <fund>", "Copied from <number>", "Receipt for <name>"; a Payments list for `self`; a **Client replies** box when `change_replies` is not empty (the trip stays Pending Client Acknowledgement: edit it to send another option) |
| 3 | `GET /bookings/:id` → `cancel_requests[]` | `{ booking_trip_id, … }` → also `scope` (`booking` \| `day` \| `trip`), `booking_day_id`, `note`, `fee_quoted`; `requested_by_kind` may be `app_account` | Label the request "Whole booking" / "Day <trip_date>" / "Trip <trip_date>", show the reason + note and "Charge quoted: S$x" (0 = no charge). Accept bills exactly that (runs cancelled as of the request time) |
| 4 | `POST /bookings/:id/cancel_requests` | `booking_trip_id` or nothing → also **`booking_day_id`** | Optional: offer "a day" when recording for a client |
| 5 | `GET /booking_notifications` / preferences | 5 kinds → also **`change_reply`** ("Changes not accepted") and **`client_cancelled`** ("Cancelled by the client") | Icons for the two kinds; the preferences dialog lists them from `kinds` |
| 6 | `GET` / `PATCH /finance/settings` → `booking_card_on`, `booking_card_fee_pct`, `booking_paynow_on` | new | A "Convoy App personal bookings" card (card on + fee %, PayNow on) |
| 7 | Client Invoices (Ready to Invoice, drafts) | runs of `payer: "self"` bookings are no longer billable | Nothing |
| 8 | `GET /companies` (Convoy Admin) / `PATCH /companies/:id` → `accepts_personal_bookings` | new platform field | Optional: a "Personal Bookings" switch on Transport Companies |
| 9 | Clients | an `individual` client's name is no longer unique | Nothing (two "Tan Wei Ming" may exist; show the phone / email to tell them apart) |
| 10 | `GET /clients/:client_id/pickup_points` → `created_by` | always an OS user → `null` for a point a booking admin saved in the Convoy App (Pick a Point › Save This Point) | When `created_by` is null show "Added on <date>" (no name) |

Details: [trips.md § 4](trips.md#4-bookings), [finance.md](finance.md), [../convoy-app/bookings.md](../convoy-app/bookings.md).

## 16/11/2026 — School Bus: payments made in the Convoy App (Convoy App Phase 5; new optional field, no breaking change)

Parents pay bills in the app (simulated: collected at once). Nothing in the OS calls changes shape.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /school_bills/:id` (history, `kind: "payment"`) → `source`, `admin_fee`, `by` | `source` was `console` (or `app` for CCA rides) → also **`app`** for any bill paid in the Convoy App (`by: null`, `reference` `SIM-…`); **`admin_fee`** (new) = the card / PayNow surcharge the parent paid on top, `"0.0"` otherwise | Optional: a chip "Paid in the app" for `source: "app"`, and "+S$x admin fee" beside the amount when `admin_fee` is above 0. The bill's own balance is unaffected (the fee is not part of it) |
| 2 | First invoice / registration fee bill paid by the app | — | Same effect as Record Payment: the request turns Active (first invoice) / its registration fee is marked paid. Refresh the request when it was open |

Details: [../convoy-app/fees.md](../convoy-app/fees.md).

## 16/11/2026 — School Bus: requests from the Convoy App (Convoy App Phase 4a; new fields and a new bill kind, no breaking change)

Parents now send requests from the Convoy App (`source: "app"`). Accepting one links the app Family into the school's
families (every adult a guardian); nothing changes in the OS calls themselves.

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /bus_requests/:id` → `dropoff` | not there → `{ address, postal, lat, lng }` or `null` (same as the pick-up) | Show a **Drop-off Point** row under the address when not null. Route Fit's PM session is already checked at that point. The rider keeps one address: place the PM stop by hand |
| 2 | `GET /bus_requests/:id` → `cca_from`, `app_family`, `registration_bill` | not there → CCA bus start date (or null); `true` when sent by a Convoy App Family; `{ id, number, paid }` of the registration fee bill (or null) | Optional: "CCA bus from <date>", a "Convoy App Family" chip, "Registration fee <number> · paid / unpaid" |
| 3 | `GET /schools/:school_id/bills` and Collections → `kind` | `first`, `cca`, `period` → also **`registration`** (the registration fee of app requests: one bill per submission, a line per child, numbered from the invoice counter, due at once) | Label `registration` as "Registration fee". Recording its payment (Record Payment) also marks the requests' fee as paid |
| 4 | `GET /families/:id` | — → families created from the app are named like the app Family (`source: "app"`) and their guardians are the app adults | Nothing |

Details: [school-bus-parents.md § 3](school-bus-parents.md#3-bus-service-requests-list-and-detail), [../convoy-app/school.md](../convoy-app/school.md).

## 16/11/2026 — Clients: `email_domains` and Staff Riders (Convoy App Phase 3; new optional field, no breaking change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /clients/:id` (record), `POST` / `PATCH /clients` → `email_domains` | not there → `string[]`, `[]` when none. **Optional**: nothing breaks if the field is never shown or sent; a client with no domains is simply not found by the Convoy App. `PATCH` without the key keeps the domains | Optional but recommended: an **Email Domains** field (chips) on Add / Edit Client for `company` clients, hint "Staff with a work email on these domains can join this client's staff shuttle in the Convoy App". `422` per bad domain (details in `clients.md` § 1.2) |
| 2 | `GET /clients/:client_id/riders` (new), `DELETE /clients/:client_id/riders/:id` (new) | not there → the people the app matched to the domains (`status` invited / accepted / declined / removed) and a Remove that ends their link in the app | Optional: a **Staff Riders** list on the client record with Remove (`clients.md` § 3.1). The HTML has no such screen yet |
| 3 | `DELETE /clients/:client_id/users/:id` | removed the Portal person → also ends that person's booking link in the Convoy App if the app offered / linked them by work email | Nothing |

## 12/11/2026 — Drawer `bus_pattern` after "Make <plate> the Regular Bus" (API-ISSUES §29; bug fix, no breaking change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /occurrences/:id` `bus_pattern` (`moved`, `suggest`, `top_*`) | hand moves to the bus the run is already on still counted, so `suggest` stayed `true` → only moves to a different bus count; `suggest` is `false` once the run is on its regular bus | Nothing |

## 12/11/2026 — Replace preview / save on a School Bus route run (API-ISSUES §28; bug fix, no breaking change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /replacements/preview?occurrence_id=` for a School Bus route run | `affected: 0`, `errors: ["Pick the run"]`, `notify` zeros (the preview did not know the route) → `affected: 1`, the run in `runs`, `message`, `notify.parents` (riders on the route), `errors: []` | Yes, a School Bus run can be replaced from its drawer: use the same Replace dialog and `POST /replacements` with `occurrence_id` as for a shuttle run |
| 2 | `POST` / `PATCH /replacements` response | `school_route_id` was documented but missing → returned (`null` for a trip run) | Nothing; optional |

Optimise (`POST /routes/:id/optimise`, `/plans/:id/optimise`): no API change. Checked against the real routing service
(its `/optimise` test passes, the Rails side is specced). It only rewrites a plan, so test it on a plan you can edit;
it answers `503 routing_unavailable` when the routing service cannot be reached.

## 11/11/2026 — Replace preview `notify` (API-ISSUES §27 "Replace"; no breaking change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /replacements/preview` → `data.notify` | Nothing about audiences → `notify: { guests: { names (first 3), count, trips }, parents: { riders, routes } }`; zeros / empty `names` when nothing matches | Use `notify` in the Notify box instead of generic text: "<names> \| N trips", "Parents of N riders on M school trips". Say "in the Parent App" only for the `push` channel |

## 11/11/2026 — Assign page `end_time`, drawer `notice.by`, Trip ID per date (no breaking change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /trips/:id/assignments` → `slots[].end_time` | Only `run_label` ("07:45", "Return 17:30") → new optional `end_time` ("HH:MM", `null` without a run); `run_label` unchanged | Optional: show "07:45–08:15" from `run_label` + `end_time` |
| 2 | `GET /occurrences/:id` → `notice.by` | `{ id, message, ends_at }` → also `by` (name of the sender, `null` for a system notice) | Optional: show "by <name>" in the drawer notice |
| 3 | `trip_id` (trip) vs `trip_label` (run) | No change. `trip_id` is the Trip ID on the trip's first date; a recurring trip has a new number per day and each run's `trip_label` is the ID for its date | No change needed. Use `trip_label` for a date in lists and Assign page rows |

## 11/11/2026 — Run rows: `route_stops` on a shuttle's way back (API-ISSUES §27 "Run rows"; no API shape change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `route_stops` on scheduler run rows / drawer, Driver app and tracking-link stops of a corporate shuttle's way-back run (direction 2) without separate return stops | Way-there `use` and `name` in reverse order → `use` swapped (`pu` ⇄ `do`) and `name` = `return_name` when set, else `name` | No change needed. Drop any workaround that swaps `use` / `return_name` on run rows |

## 11/11/2026 — School Bus first invoices issued before the details fix (API-ISSUES §24 "Bills"; no API change)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /schools/:id/bills` and `GET /school_bills/:id` for a `kind: "first"` invoice issued before 10/11 | Still `lines: []`, `children: []`, `bill_to_code: null` → filled by the repair task `school_bills:backfill_first_details` (one line "<child> \| First month, <period>", the family, `bill_to_code`). Invoices issued after 10/11 were already correct | Nothing to change. Old data only: once the task has run on the server, reload and the invoice shows its line. If an old invoice is still empty after that, tell us its number. Do not build a workaround for empty `lines` on first invoices |

The task is run by the backend team (not an endpoint): `DRY_RUN=1 bin/rails school_bills:backfill_first_details` counts, without `DRY_RUN` it writes; safe to run twice.

**Status 11/11:** the task has run on staging (dry run and real run). Staging had no affected invoices (21 bills, 4 first invoices, none with a null `bill_to_code`), so nothing needed repair and no data changed. Any empty first invoice you still see is new: tell us its number.

## 11/11/2026 — School Bus Routes: routing service down is `503 routing_unavailable`

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /routes/:id/optimise`, `POST /plans/:id/optimise`, route edits, `GET /plans/:id/compare`, `GET /routing/settings` when the routing service is unreachable | `422` `"The routing service is not available (<upstream text>)"` (the upstream text could be "Cannot POST /optimise") → `503` `{ error: { code: "routing_unavailable", message: "Routing service is not available" } }` | Treat `503` / `routing_unavailable` as "try again later"; do not expect `422` or show upstream text |

**Status 11/11:** the routing service on staging was running an old image without `/optimise`, which caused `Cannot POST /optimise`. It was rebuilt and restarted today (13:25 UTC) and now has the route. Optimise, compare and route edits on staging should work again. If you still get `503 routing_unavailable`, tell us the time and the plan / route id.

## 11/11/2026 — School Bus Payouts: no Send to Finance when nothing is payable (item 24c)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /schools/:id/payouts` row `can.send` | `true` for any open run → `false` when `net` is `0` or below | Nothing if the button follows `can.send`; show the deductions-only state (e.g. "Nothing to pay") |
| 2 | `POST /schools/:id/payouts/:operator_id/send` | accepted → `422` "Nothing to pay (deductions only)" when the net is `0` or below | Show the message |

Details: [school-bus-finance.md](school-bus-finance.md).

## 11/11/2026 — Scheduler parity list (API-ISSUES "Front end to do")

API changes (all in [scheduler.md](scheduler.md)):

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run rows `route_stops[]` (grid, drawer, `GET /occurrences`) | `{ name, address }` → `{ name, address, use, time }`; School Bus route runs: `[]` → stops with `riders`, the school last (AM) or first (PM) | Hover card: show time and Pick-up / Drop-off; a `use: "via"` pin is "Waypoint, no stop" |
| 2 | Drawer `route.replacement` (School Bus route run) | `{ id, vehicle_id, starts_on, ends_on, arranged_by, daily_rate, reason }` → also `plate`, `operator { id, name }` | Replacement box and the ghost view "Covered by <plate> (<operator>), <range>" |
| 3 | `grid_status` of a School Bus route run on a replacement bus | `ok` → `replacement` (as for trip runs) | Draw it with the replacement colour; the ghost is still `original_vehicle_id` |
| 4 | `GET /occurrences/:id/move_preview` `scopes` for a recurring trip on the first date of the series | `["one"]` → `["one", "later"]` | Offer From This Date On there too |

Already in the API, front end only (nothing changed):

| Item | What to do |
| --- | --- |
| Handover link line | Part 1 and part 2 are two rows (same `trip_run_id`, `slot_no`, `date`; `part` 1 and 2): orange line from part 1 to part 2. Part 2 has `original_vehicle_id` too, but draw **no ghost** for it |
| "Given to <operator>" on tray cards | Unassigned run with `operator_id` set: name from `GET /operators` |
| Empty-slot menu in View Only | View Only is front end only: keep the menu, disable what writes |
| Quick pick-up time on shuttle runs | `PATCH /occurrences/:id/time` works on shuttle runs (`today`, `from_here` moves that timing only) |
| Put the Ticked Runs on <plate> | `move_preview` then `move` with this run's own `vehicle_id`; the group moves with it |
| Make <plate> the Regular Bus | `move` `{ vehicle_id: bus_pattern.top_vehicle_id, scope: "later", lock_version }` |
| Move dialog "same operator" (shuttle) | Run `operator_id` = target bus `operator.id` → no cost field, send no `cost`, "Their pay stays as agreed" |
| Maintenance blocks purple | `data.maintenance[]` of `GET /scheduler` |
| Edit Vehicle | Open `GET /vehicles/:id` of the vehicle clicked (grid `vehicles[].id`), not the list |
| Maintenance warnings | `POST` / `PATCH /maintenance_visits` answers `meta.warnings` (invoice for another plate, odometer lower than the last): show them after Save. `GET` and cancel have none |
| Live Calendar hint in the trip form | `GET /calendars/:id?year=` has the days (`kind`, `starts_on`, `ends_on`, `time_change`); the list `GET /calendars` has none. Off days are kinds `hol`, `ns`, `off`, `oil` (`off?` rule). Tell us if you want a server preview instead |
| Shuttle form "N of M runs assigned" | `GET /scheduler/assign_summary` row `{ assigned, total }` of the trip, or count `assignee != "none"` over `slots` of `GET /trips/:id/assignments`. The trip payload has no count; a new trip has none. Hiding Default Vehicle / Vehicle for Each Run in edit is front end only |

## 11/11/2026 — School Bus Requests counts and the early window (API-ISSUES §24a, §27c; no API change)

**24a** — `GET /schools/:id/bus_requests` `meta` has no `renewals` and no `accepted` key (its keys are `page`, `limit`, `count`, `pages`, `kind`, `year`, `academic_year_id`, `tiles`, `tabs`, `windows`, `years`, `levels`, `mid`, `service_check`, `auto_accept`, `cover`). Read the numbers from:

- **Renewals count**: `meta.tiles[]`, the tile with `label: "Renewing"` → `count` (its click filter is `{ tag: "Renewing" }`).
- **Accepted count**: `meta.tiles[]`, the tile with `label: "Accepted"` → `count` (filter `{ status: "Accepted" }`). `Active` has its own tile.
- **Early window (renewals)**: `meta.windows.list[0]` → `name` ("Early window (renewals)"), `from`, `to`, `state` (`upcoming` / `open` / `closed`). `meta.windows.registration` is the state of the whole registration.

Notes: `tiles` is sent only when `meta.kind` is `"new"` (it is `null` for Change of Address, Change of Service and Stop Service). `windows` is `null` when the school has no academic year. If a number is still missing, tell us the screen and the field and we will add it.

**27c** — already answered in row 3 of the 11/11 "Trip stop return names" entry below. `return_billing` is `two_way` | `one_way`; the server works it out when every stop has a pin, and the form's value is used only otherwise. The FE's values are correct; no change.

## 11/11/2026 — Company add-ons: School Run and Import Route List (WIP 27d)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /session`, `POST /session`, `GET /companies/:id` → `company.addons` | not there → `{ school_run: bool, import_route_list: bool }` (read-only for the company's own users; Convoy Admin edits `school_run_enabled` / `route_list_import_enabled` on `PATCH /companies/:id`, unchanged) | Replace the always-on `featOn('sr')` / `featOn('rli')` with `company.addons.*`: hide the School Run trip kind when `school_run` is false, hide Import Route List when `import_route_list` is false. Default is on (as the prototype) |
| 2 | `POST` / `PATCH /trips` with `kind: "school_run"` (and editing a saved School Run) | allowed → `403` when `school_run` is off | Hide the kind, so this is not reached |
| 3 | `POST /route_lists/review`, `POST /trips/:id/route_list`, `GET .../route_list_versions`, `GET .../school_run_bill` | allowed → `403` when `import_route_list` is off | Hide Import Route List, so this is not reached |

Details: [scheduler.md § 7.9](scheduler.md#79-school-run-import-route-list), [convoy-admin.md](convoy-admin.md).

## 11/11/2026 — Run `lock_version` after a time change (WIP 27a)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /occurrences/:id/time` `{ scope: "from_here" }` → `data.lock_version` | stayed the same (2 → 2) → goes up (2 → 3) | Keep the `lock_version` from this response and send it with the next drawer action (Cancel, Restore, …). The old value now answers `409` |
| 2 | `PATCH /occurrences/:id/time` `{ scope: "from_here", lock_version }` | the value sent was not checked → `409` when the run changed since the drawer loaded | Send `lock_version` on every time change (`today`, `from_here`, `reset`); reload the drawer on `409` |
| 3 | Other runs of the trip (`GET /scheduler`, `GET /occurrences`) | a run changed through its trip (Save Time on another run, Edit Trip, assignment, replacement, calendar) kept its version → its version goes up | A drawer left open while its trip changed gets `409` on the next action: reload it (`GET /occurrences/:id`) |
| 4 | A run the driver force ends or skips in the Driver app | kept its version → its version goes up | An office drawer open on that run gets `409` on Cancel / Restore: reload it |

Details: [scheduler.md § 5.2](scheduler.md#52-drawer-actions).

## 11/11/2026 — Trip stop return names, blank Street View links (API-ISSUES §22, §27b, §27c; WIP 27b, 22, 27c)

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /trips`, `GET /trips/:id` `stops[].return_name` | saved but always `null` → the name sent (for example "CBP Bus Bay"), `null` when not set | Read `return_name` on every stop (the label on the way back); it is no longer `null` after a save |
| 2 | `POST` / `PATCH /stops` `points[].street_view_url`, and trip stops `street_view_url` | `""` kept → `null` when the link is empty | Treat `null` as "no link" (an empty string is still accepted) |
| 3 | `POST /trips` `return_trip.return_billing` | no change (documented only) | `two_way` \| `one_way`; the server works it out when every stop has a pin (200 m rule), and uses the form's value only when a stop has no lat/lng. Send it as before |

Details: [scheduler.md § 7.2](scheduler.md#72-save), [scheduler.md § 7.4](scheduler.md#74-nested-lists-send-the-whole-list-existing-rows-with-id-_destroy-true-to-remove).

## 10/11/2026 — Bus Requests windows: registration state (API-ISSUES §24, WIP G4)

**B** — `GET /schools/:id/bus_requests` → `meta.windows.registration`. Before: the saved status (`draft` / `scheduled`) or `null` when no registration was saved. Now: the registration's state, the same value as `meta.years[].registration`: `draft` until a registration is scheduled, then `upcoming`, `renewals_open`, `general_upcoming`, `open` or `closed`. `windows` is still `null` when the school has no academic year.

Front-end: read `windows.registration` as a state (show it the way you show `years[].registration`); do not expect `null` or `scheduled`.

## 10/11/2026 — School Bus answers from API-ISSUES (no API change: §23, §24, §27; WIP G3, G5–G8)

- **Payouts `future`** (§24): `true` for the current month too, because `future` means "the month has not ended" (the prototype's rule). Show `month_text` for that month, not "future".
- **Payouts `meta` / Documents `payers`** (§24): `meta.payers` names can repeat when two families share a name. Match on `key`, not `name`.
- **Routing `summary.riders`** (§23): `assigned` + `unassigned`, so a rider with no stop is counted (as the doc already says). Show `assigned` and `unassigned` for the split.
- **Routing `effort`** (§23): `effort[].sec` is the most time each effort level may search (15 s for `low`). A run finishes when its search does and can be much faster (the 0.2 s you saw is correct). The doc now says so (`school-bus-routes.md`).
- **Replacements 422** (§27): `message` is the readable sentence and keeps the field name ("Starts on can't be blank"), as the other 422s do. Use `details` for the field: `{ starts_on: ["can't be blank"] }`.

## 10/11/2026 — School Payouts: payment history order and the voucher status (API-ISSUES §24, WIP G1 / G2)

**B** (behaviour change, shapes unchanged) — `GET /schools/:id/payouts` (each row's `history`), `GET /school_payouts/:id/voucher`, `GET /finance/documents?type=payment_voucher`:
- `history` is **newest first by when each step was recorded**. Before: sorted by the typed `paid_on` date, so two payments on one day, or a payment next to an approval from the same day, could come out in the wrong order. `at` on a `paid` entry is still the date paid.
- Voucher `status` is **`Part Paid` until the net is paid, then `Paid`**. Before: always `Paid`. The voucher is numbered at the first payment, so a part-paid run has one. This departs from the prototype, which always shows "Paid" on a voucher. The voucher page also has `paid` and `balance`.

Front-end: show the history in the order given (do not sort it). Show `Part Paid` on the voucher and document rows when the status says so.

## 10/11/2026 — API-ISSUES fixes: clients search with a text `q`, stop times on Live (§25, §14)

- **`GET /clients?q=Google`** (any list that takes `q`): a `q` that is text, not `q[field]=value`, is now ignored and the list returns unfiltered. Before: `500`. Use `q[name_i_cont]=Google` to search by name, as the doc says. Applies to every list endpoint that uses the `Paginated` concern.
  Front-end: nothing; search on `q[...]` only.
- **Live run `stops[]`** `arrived_at`, `departed_at`, `late_minutes` were already sent once a stop is reached or left; no change. The doc already says so (`school-bus-live.md`, stops). Front-end: read them on a `done` stop too.

## 10/11/2026 — Run Routing with no rider at a stop ends `done` with an empty plan (B)

`POST /schools/:id/routing_runs`, then `GET /routing_runs/:id` — when no rider of the session has a stop (`stops: 0`), the run now ends `status: "done"` with `plan_id` = a new draft plan with no routes and every `no_stop` / `conflicts` rider in the plan's `unassigned` (`reason` `RIDER_NO_STOP` / `RIDER_IN_CONFLICT`, `label` = name). Before: `status: "failed"`, `plan_id: null`, `error: "Road travel times could not be loaded from the routing server. Nothing was planned. Try again in a minute"`. The routing service is not called for such a run (`ms: 0`, `progress.work.evals: null`). Runs with at least one stop are unchanged.

Front-end: for `stops: 0`, do not show the "road times" error or a retry; open the plan like any `done` run and show "N riders need a stop" from `no_stop`. See `school-bus-routes.md` § 2.

## 10/11/2026 — School Bus: one bus type form (`bus_type` code + `bus_type_label`) in Dashboard, Payouts and Live (not breaking)

Dashboard `route_costs.rows[]`, Payouts `routes[]` and Live run detail `bus` now all send the same pair: `bus_type` (code, `LARGE_40`) and `bus_type_label` (`40-seater`). Live `bus` also gets `bus_type`; its old `type` is kept and equals `bus_type_label`. No existing value changed.

Front-end: show `bus_type_label` everywhere a bus size is displayed; use `bus_type` only as a key. Move off Live `bus.type` when convenient.

## 10/11/2026 — School Dashboard Finance: `month` accepts a full date (doc only, no API change)

`GET /schools/:school_id/dashboard/finance?month=` — `month=YYYY-MM`; a full date such as `2026-11-01` is read as its month (it returns `200`, not `422`). An invalid value (e.g. `abc`) → `422` "Month must look like 2026-11".

Front-end: nothing to change. Send `YYYY-MM`; a full date also works.

## 10/11/2026 — Replacements: `driver_phone` is stored as E.164

`POST /replacements`, `PATCH /replacements/:id` (and every response that shows the replacement driver's phone: the replacement `driver_phone`, the occurrence `driver.phone` for a trip-only driver, the replacement `summary`) — `driver_phone` is now normalised like the other driver phones (Singapore +65 by default): `"91112222"` or `"9111 2222"` → `"+6591112222"`. A number that is not valid keeps only its digits and `+` (`"12-34"` → `"1234"`). Before: stored as typed.

Applies to **new and updated rows only**; replacements saved before this change keep the text they were typed with.

Front-end: nothing is required. Show the phone as returned (format it for display if you like) and do not compare it with the typed text.

## 10/11/2026 — Scheduler: `grid_status` after "Replace Driver" stays `ok` (answer, no API change)

`GET /occurrences`, `GET /scheduler` — a run with a driver-only replacement (`kind: "drv"`, same bus) has `grid_status: "ok"`, not `replacement`. This is intended and matches the prototype (`schSt()`: only replacements that change the bus are `repl`). `replacement` is for Vehicle Down, Crew Swap and Handover (`original_vehicle_id` is set).

Front-end: nothing to change in the status colour. To show that the driver was replaced, use `replacement_id` and `driver` (the drawer reason is "Driver for this trip only").

## 10/11/2026 — Year Setup strip: Policy step `detail` for a scheduled version (wording only)

`GET /schools/:id/setup`, `GET /academic_years/:id/setup` — step 5 (`policy`): when no version is in use today but one starts later, `detail` is now `"Version 1 from 04/01/2027 (scheduled)"` (before: `"Not set up yet"`). `done` is unchanged (`false` until a version is in use). No version at all still says `"Not set up yet"`.

Front-end: nothing, unless you match this text; the prototype has no scheduled wording.

## 10/11/2026 — Operator Payments batch: `nothing_to_pay` status and 2-decimal money (API-ISSUES §25 B2, B3)

**B (breaking)** — `GET /finance/operator_pay/batches`, `GET /finance/operator_pay/batches/:id` and every call that returns a batch:
- `status` has a **new enum value `nothing_to_pay`**: a batch whose operators are all `nothing_to_pay` (deductions only, nothing paid). Before: `scheduled` / `overdue`. Now: `nothing_to_pay` (not `overdue` after the pay date). Add the chip ("Nothing to pay") and hide Pay / Mark All Paid / Bank File for it; the API answers 422 `has nothing to pay (deductions only)` if called.
- Batch `total`, `paid` and each operator's `total`, `paid`, `left` are now strings with 2 decimals: `"155.00"`, `"-30.00"`, `"0.00"` (before `"155.0"`, `"-30.0"`, `"0.0"`). Other Finance endpoints (payment notices, documents, `meta`) are unchanged.

## 10/11/2026 — Answers to the rest of API-ISSUES (Convoy OS, phase R2)

This section answers every API-ISSUES item not already answered above. Items marked **Open** are not finished (see the end).

| # | Where | Your claim | Answer | Front-end |
| --- | --- | --- | --- | --- |
| 1 | Live Ops › attention kinds (§14) | Only 3 kinds listed | `gps_lost`, `late`, `no_show` (documented). `delay_expected` is not built (see 22) | Nothing |
| 2 | Live Map › offline bus (§16) | Hidden after 3 days; the doc keeps it | Not an API rule: the API returns the bus with its last position, as the prototype. Hiding after 3 days is a front-end choice | Hide offline buses on the front end if you want to |
| 3 | Riders › `meta.dataset.state` (§22) | `null` on the list | **Fixed:** the list now sends the state of its list for the day (`in_use`, `scheduled` or `replaced`) | Read it |
| 4 | Riders › `lat` / `lng` (§22) | Numbers, README says strings | Numbers, as now (README corrected) | Treat as numbers |
| 5 | Riders › `route_labels` `id` (§22) | Undocumented id | Label sets are keyed by `session`; there is no `id` | Use `session` |
| 6 | Year Setup › hand-added level (§22) | Stored as `custom`; doc silent | Documented: `section` is `pre`, `pri`, `sec`, `jc`, `grd`, `yr`, or `custom` (hand-added) | Send only those values |
| 7 | Year Setup › unlock (§22) | Year 200, school 204 | Both `200`; the school unlock answers the school | Parse the body |
| 8 | Year Setup › `session id`, `period_label`, copy (§22) | Undocumented | The session rows have no `id`: each is keyed by `position` (and `name`). `PUT …/sessions` sends the whole list, so no id is needed. `period_label` and the copy (`GET …/sessions/copy`, a draft in `data`, no `meta`) are documented | Key rows by `position` |
| 9 | Stops › candidate `metres` (§22) | `null` when the home has no location | Kept `null` (documented) | Show no distance |
| 10 | Stops › `street_view_url` message (§22) | Raw field name in the message | **Fixed:** "Street View link must be a Google Maps link" (no field prefix) | Show the message |
| 11 | Stops › Needs Attention (§22) | Omits "No catchment" / "No riders" | Kept as the prototype: Needs Attention is the coverage gaps only. Those two texts are row labels | Show them as labels |
| 12 | Stops › delete a stop or a photo request (§22) | No delete | A stop is archived (`DELETE /stops/:id`, the only delete). A closed photo request is removed by `DELETE /stop_photo_requests/:id` (`204`) | Use Archive / Remove |
| 13 | Routing › unassigned reason labels (§23) | Reason is a code | Codes: `RIDER_NO_STOP`, `ADMIN_REMOVED`, `NOT_ROUTED`, and the others in the doc. The FE maps the labels | Map each code |
| 14 | Routing › `summary.riders` (§23) | Does it count no-stop riders? | Yes: `assigned` + `unassigned`, so a no-stop rider counts | Nothing |
| 15 | Routing › low effort time (§23) | 0.2 s against 15 s in the doc | `sec` is the limit; a run ends when its search finishes, so a small run is under a second | Nothing |
| 16 | Routing › `defaults.preset` vs `types` (§23) | Preset FEWEST_BUSES, types Balanced | `defaults` are the prototype defaults (Fewest Buses); `types` now shows the same list. Change in R1 row 4 | Nothing |
| 17 | Routing › engine params keys (§23) | `maxEffort`, `rr*`, `ants`, `effort[].use` undocumented | Documented in `school-bus-routes.md` | Leave them at defaults |
| 18 | Routing › empty route stops (§23) | `422`; doc said the route goes | `422`, use Delete Route (R1 row 13) | Show the message |
| 19 | Routing › answer shapes (§23) | `vehicle` / `prices` / `charges` / comment / delete answers differ from the doc | As implemented: `POST /routes/:id/vehicle` and `/prices` → `{ vehicles, prices }`; `POST /routes/:id/charges` → the list; comment `POST` → `201` + the plan; comment `DELETE` → `204`; route `DELETE` → `200` + the plan | Read these shapes |
| 20 | Routing › adopt cancels the other scheduled plan (§23) | Doc only "after the date" | Same as the prototype (R1 row 14) | Nothing |
| 21 | Feasibility › postal `999999` accepted (§23) | Accepted | **Open:** we cannot reproduce it. Asked of the FE (see the question at the end) | See the question |
| 22 | Families › guardian `name_order` (§24) | Undocumented on create | Documented: `first` or `last`, the order of the guardian's name | Send it |
| 23 | Families › guardian `422`s without `details` (§24) | No field name for the name check | **Fixed** for the name check: `details.first` and `details.last` (both fields in red, as the prototype). Phone and email already come with `details.phone` / `details.email`. Registration and CCA `422`s stay message-only | Mark `first` / `last` / `phone` / `email` in red |
| 24 | Families › unlink / delete (§24) | `200` / `204` undocumented | Unlink a rider `200` + the family; delete a family `204` (documented) | Nothing |
| 25 | Registration › message fields (§24) | `released_at`, `saved_at`, `saved_by` undocumented | Documented: `released_at` (`null` until released; the screen shows "Released by you"), `saved` / `saved_at` / `saved_by` on the registration | Show "Released by you" |
| 26 | Requests › `tabs.open` for New Service (§24) | `null` | `0` (R1 row 6) | Show `0` |
| 27 | Requests › Overdue tile count 0 (§24) | Sent with count 0 | `0` is the true count when nothing is overdue, as sent | Show 0 |
| 28 | Requests › Route Fit `tm` and fields (§24) | Unit unknown; no route / stop fields | `tm` is minutes from midnight of the stop time. Each route has `id`, `label`, `free` (seats), `start` / `end` (minutes), and `stops[]` with `name`, `ll`, `tm`, `n`, `postals` | Read these |
| 29 | Requests › quote with no Bus Fares (§24) | `"0.0"` | `amount` is `null` when there is no estimate (R1 row 20) | Show an empty amount to type |
| 30 | Requests › bulk accept answer (§24) | Undocumented | `POST /schools/:id/bus_requests/accept { ids }` → `200 { data: { updated: n } }` (documented) | Show the count |
| 31 | Requests › change-row fare unit (§24) | No unit | Per term (R1 row 16) | Show "per term" |
| 32 | Bills › statement lines (§24) | `details`, `charge` / `credit` null | Lines keep `details` (R1 row 17) | Read `details` |
| 33 | Bills › `late_waived` (§24) | Money string, doc said boolean | A money string (R1 row 15) | Parse as money |
| 34 | Bills › `payer_key`, history, voucher, payout kind (§24) | Undocumented | Documented: `payer_key` (`school` or `family:<id>`; `family:` with no id = the child is not in a family yet); bill `history` kinds (`payment`, notes, `waiver`); voucher `{ number, on }`; payout `history` kinds (`returned`, `sent`, `approved`, `paid`) | Read these shapes |
| 35 | Bills › `meta.payers` same name twice (§24) | Duplicate names | Two payers with the same name are two families (two keys). By design | Nothing |
| 36 | Live › `position` on arrived runs (§24) | Sent after arrival | Kept: the last known position (R1 row 9) | Nothing |
| 37 | Live › `ahead[]` / `attention[]` `detail` (§24) | Undocumented | `detail` is the line shown under the title, as the prototype (documented) | Show it |
| 38 | Live › utilisation with 0 seats (§24) | `null` with 65 riders | `null` (no seats, no %) | Show "—" |
| 39 | Live › "Delay expected" (§24) | Label missing | **Not built** for now (skipped) | Hide it |
| 40 | Finance › pending stop requests (§24) | No field | **Not built** for now (skipped) | Hide it |
| 41 | Parents › `/api/v1/app/*` (§14) | In OpenAPI only | The parent app (Convoy App) is not final yet (its Phase 1 is in progress). Its markdown doc will come when Phase 1 is done. Until then use the OpenAPI file | Use OpenAPI for now |

**Open (not finished)**
- **21** Postal `999999`: the FE question below.
- **Not built:** Delay expected (39) and pending stop requests on Finance (40), skipped for now.

**Question to the FE (21): postal `999999`.** Please send, for the feasibility study that accepted postal `999999`:
1. the exact request body (name, `school_mode`, `prospect_postal`, and anything else sent),
2. the endpoint (`POST` or `PATCH`) and the response status,
3. the time it happened, and the study id if there is one.
We cannot reproduce it: a postal code OneMap does not know gives `422` "Postal code not found on OneMap", and nothing is saved.
(Postal lookup is skipped only when `school_mode` is `existing`, because the postal code is not used then.)

## 10/11/2026 — Decisions on the remaining API-ISSUES items (Convoy OS, phase R1)

Docs: [school-bus-setup.md § 2.2, 3](school-bus-setup.md), [school-bus-stops.md](school-bus-stops.md), [school-bus-routes.md](school-bus-routes.md),
[school-bus-parents.md](school-bus-parents.md), [school-bus-live.md](school-bus-live.md), [school-bus-finance.md](school-bus-finance.md).
**B** = breaking. 

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Riders: `PATCH /schools/:id/riders/:rid`, `DELETE /schools/:id/riders/:rid` (new) | Edit or remove a rider added by hand. Delete is refused (`422`) while a family, stop, absence, CCA booking, request or bill uses the rider. Riders from an uploaded list answer `422` | Enable Edit / Remove for hand-added riders only |
| 2 | `POST /schools/:id/unlock` (school sections) | **B** `204` → `200` with the school, as the year unlock | Parse the body (the record) |
| 3 | `POST /schools/:id/rider_links/remove` | Accepts `{ rid }` or `{ postal }` per link; a postal link removes the code for every rider of that code at the school | Send `postal` for a whole code |
| 4 | `GET /routing/settings` | `types` is the engine's defaults (the same list as `defaults.types`, Fewest Buses), as the prototype shows them | Show `types` as the defaults |
| 5 | `POST /families` | A typed name is required for `name_mode: custom` (`422` "Family name is required"); an automatic name is worked out from the guardians | Show the message |
| 6 | Requests `tabs` | **B** `New Service` `open` is `0` (was `null`) | Show `0` |
| 7 | Levels | `section` values are listed (`pre`, `pri`, `sec`, `jc`, `grd`, `yr`, `custom`); send only these | Send only listed values |
| 8 | Live Ops `attention` | Three kinds (`gps_lost`, `late`, `no_show`); `delay_expected` is not built | Nothing |
| 9 | Live Ops `position` | Kept after a run arrives (the last known position); `null` before it starts | Nothing |
| 10 | Rider `lat` / `lng` | Numbers (not strings), as now | Treat as numbers |
| 11 | Route summary `riders` | `assigned` + `unassigned`, so riders with no stop count | Map `unassigned[].reason` labels on the front end |
| 12 | Stops › Archive | The only delete for a stop (`DELETE /stops/:id`) | Nothing |
| 13 | Routes › `PUT /routes/:id/stops` | Empty list → `422`; use Delete Route | Show the message |
| 14 | Plans › Adopt | Adopting a plan also cancels the plan scheduled for the same session (as the prototype) | Nothing |
| 15 | Money string `late_waived` | A money string, like `late_fee` (the doc said boolean) | Parse as money |
| 16 | Change-row fare `amount` | Per term | Show "per term" |
| 17 | Statement lines | Lines keep `details` (not `text`) | Read `details` |
| 18 | Families `code` | **B** Codes are numbered per school (`FAM-0001` at each school), unique within the school, not the company. The same code can now exist at two schools | Show the code as is; do not treat it as a company-wide key |
| 20 | Requests `quote_default.amount` | **B** With no Bus Fares table and no parent estimate the amount is `null` (was `"0.0"`). Staff type the fare; Accept without a fare is `422` | Show an empty amount to type; do not show 0 |
| 19 | Families `name` (auto) | Shown as the rule: surname in upper case then " Family" (e.g. `TAN Family`); the doc example was `TAN FAMILY` | Nothing |

Not built: "Delay expected" in Live Ops and pending stop requests on Finance (skipped for now; the FE is told).

## 10/11/2026 — Answers to API-ISSUES §14–§24 with no API change (Convoy OS, phase Q9)

These items are answers, not changes: the API is right as it is (same as the prototype), or the feature is not built yet.
**B** = none. Items that were fixed are in the sections below.

| # | Where | Your claim | Answer | Front-end |
| --- | --- | --- | --- | --- |
| 1 | Dashboard › Export (§14) | No call or doc | Export is a CSV built in the browser from `route_costs.rows` (as the prototype's `costVals.export`). No endpoint | Build the CSV on the client |
| 2 | Dashboard › Overdue Families (§14) | Counts bills, not families | As the prototype: the tile counts overdue bills | Nothing; label it "bills" if you want to be exact |
| 3 | Dashboard › `duty` (§15) | On duty / On leave / On MC / Rest day: no source | No duty roster exists in the system; not built (backlog) | Hide the duty figures or show "—" |
| 4 | Live Map › trip km (§16); Live Ops route km (§24) | No field | The routing engine has no distances; the prototype shows sample data. Not built | Hide the km figures |
| 5 | Live Map › student photo (§16) | No field | Not built (backlog: no photo source for students) | Show initials |
| 6 | Reports › utilisation AM / PM (§16) | Seats per run for AM / PM | Utilisation = riders / (seats × runs a day), as the prototype; the prototype has no AM / PM split | Use the field as it is |
| 7 | Vehicle Financials › loan preview (§20) | No server preview of the auto loan | No endpoint: the prototype computes it in the browser (`logic/vehicle-loan.js`); use the same formula | Compute in the browser as the prototype does |
| 8 | Year Setup › Lock / Unlock (§22) | "Lock Again" cannot relock | Unlock is saved on the call, so send it only from Save (the prototype unlocks on Save) | Unlock on Save, not on the toggle |
| 9 | School Finance › Collections (§24) | No academic-year picker | The server picks the default year (running → next → latest); send `academic_year_id` to choose another | Send `academic_year_id` when a year is picked |

## 10/11/2026 — St. Stephen's seed data (API-ISSUES §14 item 17, §22–§24 "Seed data", phase Q8)

Seed data only, no endpoint or field changes. After a reset + reseed, the St. Stephen's Term 4 plans (AM and PM) have the
data the screens were missing:

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `GET /schools/:id/plans/:id` routes[].stops[] | no `stop_point_id`, no lat / lng → every stop links its library stop and main PUDO point, with the point's lat / lng | Nothing; the map can draw the stops and a stop can be edited |
| 2 | stops[].riders / `riders_count` | most stops empty → each stop lists the students living at it (65 AM, 57 PM; counts match) | Nothing |
| 3 | routes[].bus_type, `seats`, `student_seats`, `fill` | `bus_type` null (`bus_mix {"": 3}`) → the size of the regular bus (`LARGE_40` / `LARGE_45`), with seats and fill | Nothing |
| 4 | plan `summary` and `params` | null → filled (riders, assigned, byType, avgFill, …; the company's routing parameters with session and attendant) | Nothing |
| 5 | Stop Assignment (`rider_assignments`) | none → the 65 AM riders have their PUDO point | Nothing |

Seed order only: the Client Portal bookings moved from `46_bookings.rb` to `47_portal_bookings.rb` so a clean seed runs in one pass.

## 10/11/2026 — Vehicle Financials Running Total, Live Ops / Dashboard fields (API-ISSUES §20, §24 Live / Dash, phase Q7 Convoy OS)

Docs: [finance.md § Vehicle Financials](finance.md), [school-bus-live.md § 2, § 4](school-bus-live.md).
Class: **BE bug** (fixed), **Doc gap**. **B** = breaking. 8 rows: 7 BE bugs (1 breaking: 5), 1 doc gap. Client Portal items (13, 14) are not in this entry.

| # | Where | Your claim | Class | Answer / what changed | Front-end |
| --- | --- | --- | --- | --- | --- |
| 1 | Vehicle Financials `GET /finance/vehicles/pl`, `GET /finance/vehicles/:id/pl` (16) | No "Running Total" | BE bug | `chart[].running_total` (profit from the first month on record to the end of that month, as the prototype's `vfBody`) and `running_total` (the Month period's card, "Profit to the end of <month>"; `null` for the other periods). Same on a vehicle's view | Draw Running Total as the second line (Monthly Profit / Running Total) and show the Month card |
| 2 | Live Ops run `stops[].riders[].status` (C5) | Runs "arrived" with every stop done but children still `waiting` | BE bug | A child nobody ticked is `waiting` only until the bus has left the stop (or the run is done). After that: morning `on_board` (`at_school` once the run is done), afternoon `dropped_off`, as the prototype's `stu()`. A tick, Bus Not Required or No Show always wins. The board's `counts`, `kpis.riders` and the Live Map / Client Portal run views follow | Nothing (map the statuses as before) |
| 3 | Live Ops run `bus.type`; Dashboard `route_costs.rows[].bus_type`; Operator Payments route rows `bus_type` (C6) | `null` | BE bug | A route made without a bus size shows the size nearest its seats (or its bus's seats). Display only: prices and rates still use the route's own size, so a route with no size stays "unpriced". The seeded St. Stephen's routes already have one | Nothing |
| 4 | Dashboard Finance `month`, `year[].month` (C6) | `"2026-11-01"`, doc says `YYYY-MM` | BE bug **B** | Both are `"YYYY-MM"` now (the query `?month=YYYY-MM` is unchanged). `reference_day`, `ahead[].date` stay dates | Parse `month` as `YYYY-MM` (not as a date) |
| 5 | Dashboard Finance (C6) | No field for the "not a paid month" banner | BE bug | New `paid_month` (`false` when Operator Pay does not pay the month; the costs are 0). Banner text as the prototype: "<Month Year> is not a paid month for this school. Change it in Operator Pay." | Show the banner when `paid_month` is `false` |
| 6 | Live Ops run `crew[]` (C6) | No Bus Attendant photo (driver photo too) | BE bug | `crew[].photo`: signed thumbnail link for the driver and the bus attendant, `null` when none (a replacement driver has none) | Show the photo, else the initials |
| 7 | Live Ops run `stops[].address` (C6) | No stop address under the stop name | BE bug | `address` = the PUDO point's description (`stop_point.description`); `null` when the stop is not linked or the point has none | Show it under the name when set |
| 8 | Dashboard Finance `reference_day` in a month with no school day (C6) | December 2026-12-15 undocumented | Doc gap | By design: today for this month, else the month's first school day, else the 15th. Documented | Nothing |

## 10/11/2026 — Families / Requests / Bills / CCA Rides / Operator Payments (API-ISSUES §24 Q6, §14 items 9, 10a, 10b, 12, 15, C1–C4, phase Q6)

Docs: [school-bus-parents.md § 1, 2, 4, 6](school-bus-parents.md), [school-bus-finance.md](school-bus-finance.md).
Class: **BE bug** (fixed), **Doc gap**, **FE answer**. **B** = breaking. 14 rows: 11 BE bugs (5 breaking: 6, 8, 10, 11, 12), 1 doc gap, 2 FE answers.

| # | Where | Your claim | Class | Answer / what changed | Front-end |
| --- | --- | --- | --- | --- | --- |
| 1 | Families candidates (C1) | The list has riders of other families, no exact "riders without a family" / "Parent matches" | BE bug | `GET /families/:id/candidates` returns only riders of the school who are in no family (as the prototype's pool), parent matches first (`match: "parent"`), then by name; 200 at most. `match: "last_name"` still flags a shared last name but no longer ranks | Nothing; "N riders without a family" can use the list length (up to 200) |
| 2 | Families CSV import (item 9) | One bad phone fails the whole file; rows match families company-wide by name / phone; the file empties other families; default relationship | BE bug | A wrong phone or email is dropped with a warning (`Line 2: 12 doesn't look like a phone number, left out`) and the row imports. Without `family_id`, rows group **inside the file** by `family_name`, else phone; a family already in the company is never matched by name or phone. Only a family that lost riders to the file and is left empty is deleted; one left with guardians only is kept with the first warning "N families lost all their riders but still have guardians…". New guardian `relationship` defaults to `Guardian`. A family with no name is named after its first guardian, else its code (was "New Family"). Skipped rows now carry a warning | Show `warnings` as before |
| 3 | Families CSV import | An unknown student is warned **and** linked (name `null`, `on_list: false`) | FE answer | As the prototype ("not in this school's rider list, linked anyway") | Nothing |
| 4 | Families CSV import | `families_deleted` undocumented | Doc gap | Documented with the other counts (`school-bus-parents.md` § 1) | Nothing |
| 5 | Operator Payments history (10a) | "Approved for S$0.00" when the net is S$87.50 | BE bug | The text prints the **net** (route pay + additions − deductions), as the prototype's `runNet`; it printed the route pay before | Nothing |
| 6 | Operator Payments / CCA / bills money (10b, C2) | `balance`, `kpis.still_to_pay`, CCA `kpis.collected` / `credit_given` are the number `0` when empty or when the net is ≤ 0, else strings | BE bug **B** | Always decimal strings (`"0.0"`). Same fix for other sums that could leak `0`: CCA `off.credit`, bill `amount` of a draft with no lines, Operator Pay `still_to_pay`, Finance Client Invoice `paid` / `credited` / `balance` | Parse these fields as decimal strings only |
| 7 | CCA Rides rows (C2) | Rows have only `bill_id` | BE bug | Rows have `bill_number` (the CCA bill's number, `null` while not billed) | Show it |
| 8 | CCA Rides `no_school` (C2) | `{ run, label }` with a made-up label | BE bug **B** | `{ run: false, kind, label, sub }` as the prototype's `yearDay`: `kind` `public_holiday` \| `no_service` \| `school_holiday` \| `no_cca`; `label` the holiday name, "No Service", "School Holidays" or "No CCA"; `sub` the reason ("Public holiday", "Mon is not an operating day", "Between terms"…). A public holiday now also stops the CCA bus. The special-day `calendar` has `kind: "special_day"` and `sub` (same text as `detail`, which stays) | Show `label` and `sub` |
| 9 | CCA Rides `PUT` (C2) | The answer is the current week, not the one viewed | BE bug | `PUT /schools/:id/cca_rides?week_of=YYYY-MM-DD` answers that week (default week when left out) | Send the viewed `week_of` |
| 10 | Requests `record_payment` (item 12) | An empty method is accepted (saved as "Bank Transfer"); methods undocumented | BE bug **B** | `422` "Pick how it was paid" when `method` is empty or not one of `meta.methods`; `meta.methods` is on the answer and on `GET /bus_requests/:id` (`PayNow`, `Bank Transfer`, `GIRO`, `Cheque`, `Cash`, `Card`) | Add a method picker; send `method` |
| 11 | Bills `GET bill_runs` (item 15) | Before fares are locked it answers `422` "Lock the Bus Fares for a year first" (doc: `on: false` with `error`) | BE bug **B** | `GET …/bill_runs` answers `200 { data: { on: false, error } }` when no year has locked fares (also when `academic_year_id` is left out). `POST` Draft / Issue still answer `422` | Read `on: false`; no `422` handling needed for GET |
| 12 | Requests (C3) | "Not Checked (part)" when every session is Not Checked; rows have no `can`; alert items no academic year; `windows` `[]` with no year; no start date → year start | BE bug (5 fixes) | The route check says "(part)" only when some, not all, sessions are Not Checked. Every row has `can` (same object as the drawer). Alert items have `academic_year_id`. `meta.windows` is `null` (was `[]`) when the school has no academic year **B**. With no start date asked, `quote_default.start_on` and Add Application use the registration's service start (the first school day by default), not the year start | Read `windows` as `null`; use `row.can` for the row buttons |
| 13 | Requests alerts / digest (C3) | "3 changes of address" for 1 address + 1 service + 1 stop | FE answer | As the prototype (`reqAlerts`: `nAdr` counts address, service and stop changes and prints "changes of address") | Nothing |
| 14 | First invoices (C4) | `lines: []`, `children: []`, `bill_to_code: null` | BE bug | The first invoice has one line ("<child> | First month, <period>", amount before GST, `rid`, `child_name`) so `children` fills in. `bill_to_code` and `family_id` are the family's, also for a renewing child already in a family (before: only a new child, and the code stayed `null`). Not in the prototype (its invoice has no lines); added to match period bills | Nothing |

Also found: the Billing Differences list had no order; it is now by bill id.

## 10/11/2026 — Setup / Registration / Policy / Operator Pay (API-ISSUES §22 items A1–A3, A9, A11, §14 item 8 and 11, phase Q5)

Docs: [school-bus-setup.md § 2, 7, 8](school-bus-setup.md#8-setup-strip-and-summary), [school-bus-money.md § 3, 5](school-bus-money.md),
[school-bus-parents.md § 2](school-bus-parents.md#2-bus-service-registration). Class: **BE bug** (fixed), **Doc gap**, **FE answer**.
**B** = breaking. 8 rows: 7 BE bugs (1 breaking: 6), 1 FE answer.

| # | Where | Your claim | Class | Answer / what changed | Front-end |
| --- | --- | --- | --- | --- | --- |
| 1 | Registration (item 8) | Scheduling needs the policy in use, the strip does not agree | BE bug + FE answer | Registration needing the policy **in use today** is as the prototype (`ayReady` / `polCur`): a version that starts later does not count. The strip was the part that differed (any version counted): `GET …/setup` step 5 `done` now uses the same rule (`SchoolPolicyVersion.current_for`) | Nothing |
| 2 | Strip sub-lines (item 8) | No "6 levels, P1 to P6", "Version N published" | BE bug | Every step has `detail` with the prototype's words (e.g. "Version 2 from 01/01/2027", "Locked 02/11/2026. Parents pay"); step 8 too ("N holidays, M special days") | Show `detail` under each step |
| 3 | Period count (A1) | "must be 3 and 4" | BE bug | "Period count must be 3 or 4" (semester: "must be 2") | Nothing |
| 4 | Bus Attendants (A2) | `selected` with `sizes: []` accepted | BE bug | `422` "Pick at least one bus size", nothing saved or locked. Before, the sizes the law requires were filled in and the empty pick passed | Show the message |
| 5 | Setup without a year (A3) | No setup endpoint without a year | BE bug (new endpoint) | `GET /schools/:id/setup` (optional `?academic_year_id=`): the running, next or latest year; `year: null` and the year steps not done for a school with no year | Use it when no year is picked |
| 6 | Operator Pay calculator (A9) | `rate` is the number `0` for an unpaid month; notes differ from the prototype | BE bug **B** | `rate` / `earned` are always decimal strings (`"0.0"`). Notes as the prototype: "Not a paid month under the Pay Scheme", "Route not started yet" (both `pct: 0`, `amount: "0.0"`), grace-period and "less N days" notes. `400` without `start_date` stays (a required field) | Parse `rate` as a decimal string |
| 7 | Policy `collection` (A11) | `null` when no year covers the current calendar year | BE bug | Falls back: running year, else the next to start, else the latest year. `null` only when the school has no year or that year has no fares | Nothing |
| 8 | Release Now / Unschedule (11) | Release works on a draft, a message sent by date, or twice; Unschedule works on a draft | BE bug | `release` is `422` when the registration is not scheduled, the message is sent automatically by date (`scheduled: true`) or was already released. `unschedule` is `422` "Registration is already a draft" on a draft | Show Release Now only for a manual message with `scheduled: false` and no `released_at`, in a scheduled registration; show Unschedule only when `status` is `scheduled` |

## 10/11/2026 — Feasibility Studies (API-ISSUES §23 Feasibility, items B6–B8, phase Q4)

Doc: [school-bus-routes.md § 7](school-bus-routes.md#7-feasibility-studies). Class: **BE bug** (fixed), **Doc gap**, **FE answer**,
**Not valid**. **B** = breaking. 17 rows: 15 BE bugs (4 breaking: 3, 4, 5, 6), 1 doc gap / FE answer, 1 not reproducible.

| # | Where | Your claim | Class | Answer / what changed | Front-end |
| --- | --- | --- | --- | --- | --- |
| 1 | `place` | `{name, short, lat, lng}`, no address | BE bug | `place.address` added: the school's address, or the address OneMap found for a prospect's postal code (kept in `prospect_address`; filled for old studies) | Show it under the school |
| 2 | `unassigned` | One entry per rider, no rider list | BE bug | Every entry has `riders: [id]` (the prototype's `un[].riders`) next to `n`, `reason`, `label`. The same student has the same id in AM and PM: count different ids per reason (prototype `unS`). Students with no postal code found stay one entry each (`RIDER_NO_STOP`) | Group by `reason`, count ids |
| 3 | Scenario `PATCH` | `sizes: []`, `hard_cap: "abc"` stored as `[]` / 0 | BE bug **B** | `hard_cap`, `target_cap` must be whole numbers above 0 (`422` `details.hard_cap`), `margin_pct` 0–90, unknown bus sizes `422`. `sizes: []` stays allowed (the prototype lets you untick every size and Run says "Pick at least one bus size") | Show `details` under the field; do not send text in number fields |
| 4 | Scenario `params` | (new) | BE bug **B** | Only the prototype's Routing Parameters keys are accepted: `amTarget`, `pmTarget` (`"HH:MM"`), `baseDwell`, `perStudent`, `amTraffic`, `pmTraffic`, `headroom` (fraction 0–0.9), `effort`; numbers sent as text become numbers. Any other key or a bad value is `422`. Empty values = company setting | Send only the card's fields |
| 5 | `POST …/run` | Run with no students → `202`, then `failed` | BE bug **B** | Checked before the `202`: `422` "Set the school location first" / "Add student postal codes first" / "Pick at least one bus size" and no run starts. `failed` remains for what only the run can know (OneMap or the routing service down) | Show the `422` message; keep polling `status` after `202` |
| 6 | Study `POST` / `PATCH` | Empty name + bad postal reports only the postal; OneMap is asked first | BE bug **B** | The whole study is validated first: `422` lists every wrong field (`name`, `prospect_postal` not 6 digits, `walk_m` below 0), then OneMap is asked. Clearing the postal code clears the place | Show every `details` entry |
| 7 | Study `POST` | postal `999999` accepted | Not valid (not reproducible) | In the specs a postal code OneMap does not know (`999999`) gives `422` "Postal code not found on OneMap" and no study is saved. It is only skipped when `school_mode` is `existing` (the postal code is not used then). If it still happens, send the exact request body | Re-test |
| 8 | `stale` | Only new students set it; a scenario `PATCH` clears it | BE bug | As the prototype: students added / removed / cleared, `school_mode`, school, prospect place, `pickup`, `walk_m`, and a scenario's `sizes`, `attendant`, `hard_cap`, `target_cap`, `params` set it. Prices, fare tiers, `margin_pct`, `extra_buses` and `name` do not (they only change the cost). A scenario edit no longer clears it: only a new run does | Show "Run Again" from `stale` |
| 9 | Scenario | No "Run at" time | BE bug | `ran_at` on each scenario (when its result was planned) and on the study (the latest). `null` before a run; a copied study starts with `null` | Show "Run <time>" |
| 10 | Rows | No per-row geocode status / address (no Address column) | BE bug | Each row has `status` (`found` / `not_found` / `pending`), `address`, `lat`, `lng`; the study has `geocode: { postals, pending, not_found }`. Adding students looks the codes up on OneMap in the background (prototype `fzGeo`): poll the study until `pending` is 0 | Address column, red for `not_found` |
| 11 | No Check Again | — | BE bug (new endpoint) | `POST /feasibility_studies/:id/geocode` → `202` + the study: asks OneMap again for the `pending` codes only (not for `found` / `not_found`) | Show **Check Again** while `geocode.pending > 0` after the first poll |
| 12 | Default bus cost (new study) | A new study has no bus prices, so every cost shows "No monthly price" | BE bug | A new study starts with default `bus_prices` for all five sizes (placeholder numbers; type the operator's own with `PATCH`) | Show them as editable defaults |
| 12b | Default bus types | The run read the engine's bus types (fixed cost per type) from `meta.types`, not `meta.defaults.types` as the prototype (`RE.DEFAULTS.types`) | BE bug | When the company has no saved bus types the run uses `defaults.types` of `GET /routing/settings` (same values today; they follow the engine's defaults if those change) | Nothing |
| 13 | Seat Buffer | The scenario's `headroom` had no effect | BE bug | `params.headroom` now replaces the buffer of every bus size in the run (prototype `fzRun`: `hr`), a fraction (send `0.1` for 10%) | Convert % ↔ fraction |
| 14 | AM Arrival / PM Dismissal | The scenario's `amTarget` / `pmTarget` did not move the planning window | BE bug | The window follows the target as in the prototype `fzPar`: AM `target − 5 … + 10 min`, PM `− 15 … target` | Nothing |
| 15 | `road` flag | Not in the result | BE bug | `result.AM.road` / `result.PM.road` (`false` = straight-line times: show "straight-line times") | Show it next to the session line |
| 16 | `summary`, `cost.by_session`, `fares.exact`, open tier, answers of `PATCH` / `rows` / `DELETE rows` / `run` | Undocumented or unexplained; `DELETE rows` is 200 not 204 | Doc gap + FE answer | Documented in § 7 ("Other fields", "Answers"). `DELETE …/rows` is `200` + the study on purpose (the screen redraws from it); only deleting a study or scenario is `204` | Nothing |

New (not in your list): the OneMap search now answers errors (a missing API token) as `200` with `error`. It used to look like
"postal code not found" and was kept for a week; now it is "OneMap cannot be reached" and nothing is kept.

## 10/11/2026 — Route Plans and routing (API-ISSUES §23 Run Routing / Plans / Adopt / Charges, items 4, 5a–c, 6, phase Q3)

Doc: [school-bus-routes.md § 2–6](school-bus-routes.md#2-run-routing). Class: **BE bug** (fixed), **Doc gap**, **FE answer**,
**Not valid**. **B** = breaking. 11 items, all BE bugs (5c and 6b also doc gaps); 5 breaking.

| # | Where | Your claim | Class | Answer / what changed | Front-end |
| --- | --- | --- | --- | --- | --- |
| 4 | Adopt › Cancel adoption | Cancel leaves the PUDO assignments the scheduled AM adoption made | BE bug | As the prototype (`promotePlan` writes them, `schedAdopt` does not): an AM plan writes its riders' PUDO points **when it starts**: at once when adopted from today or earlier, else on its start day (daily job, about 01:30; once per plan). Scheduling writes nothing, so Cancel has nothing to undo. Moving a scheduled plan's start to today (`PATCH /plans/:id`) writes them at once. Points written by a scheduled adoption **before this fix** stay: re-check Stop Assignment for that school | None. Stop Assignment changes on the start day, not when scheduling |
| 5a | Plans › Route Again | Every route gets a new id; old `summary` values | BE bug **B** | Routes are matched by number and **updated in place**: same `id` (bus history, prices, charges, attendant stay; hand edits, via points, Hide cleared); leftover unlocked routes are deleted with everything on them (no more FK error); new numbers are added. Locked routes keep their engine version (Reset Route still works). **New:** `422` "Make a new plan to route again" on an adopted plan; a run whose plan is adopted meanwhile ends `failed` with that message | Keep the selected route by `id` after Route Again; disable Route Again on scheduled / current / replaced plans |
| 5b | Plans › `summary` | After Route Again `summary.fixed / run / total` keep the old values | BE bug | `summary` is rebuilt from the routes with every key of the engine's `summarize` after hand edits, Route Again and Draw Routes: `riders, assigned, unassigned, routes, byType, avgJourney, maxJourney, avgFill, fixed, run, overtime, floor, stability, total, slots`. Nothing is kept from an older summary | Read the "Optimisation score" line and slots from `summary` |
| 5c | Plans › Reset Route | Reset keeps `locked` and reverts the bus size (undocumented) | BE bug + Doc gap | As the prototype (`setBusType` edits the result, `resetRoute` only clears edits): Reset Route and Reset All keep the bus size picked with Bus Type; stops and times go back to the engine's. `locked` is not changed by a reset (documented) | None |
| 6a | Route Charges | `route_charges` with `per_bus: false` still lists runs and takes charges | BE bug **B** | Billed per bus = the year covering the date has **locked** Bus Fares with `payer: "bus"` (prototype `F.locked && payer === 'bus'`). Then `per_bus: true` (even with no rates: `rate: null`). Otherwise `{ per_bus: false, runs: [], unmatched: [], to_check: 0 }`. `POST /routes/:id/charges` and `PATCH /route_charges/:id` → `422` "The school is not billed per bus"; POST only on a route of an AM / PM plan in use (`422` "Route Charges are for runs of an AM or PM plan in use") | Hide the Route Charges card when `per_bus` is false |
| 6b | Route Charges › PATCH | `school_route_id` (route id?) undocumented | Doc gap + BE bug | It is the **route id** (`runs[].route_id`). Now checked: a route of an AM / PM plan in use (`422` "Pick a run of an AM or PM plan in use"), same session as the charge's run (`422` "Pick a run of the AM plan"). `status: "ok"` can go in the same call | Send `runs[].route_id` from the Move to run picker (same session only) |
| B1 | Run Routing | `routing_blocked` when no rider has a stop | BE bug **B** | The prototype runs anyway, so the guard is gone: the run goes, the plan has no routes and every rider is in `unassigned`. `422 routing_blocked` is no longer sent | Drop the `routing_blocked` handling |
| B2 | Run Routing | `routing_blocked` details are counts; engine `unassigned[]` has no label and `riders: [null]` for no-stop riders | BE bug **B** | `no_stop` / `conflicts` on the run (`GET /routing_runs/:id`) and on the plan (`routing_run`) are `[{ rid, name }]` (were rid strings). Rails sent the engine bare rids, so its no-stop / conflict entries had `riders: [null]` and no label: now `riders: [rid]`, `label` = name. `reason` stays a code (`RIDER_NO_STOP` …): label it with the prototype's `REASONS` (listed in the doc) | Read `{ rid, name }`; map `reason` codes to labels |
| B3 | Plans › hand edits | Hand edits send text in `unassigned` ("Removed by hand", one entry for several riders) | BE bug **B** | As the prototype: one entry per rider taken off (edit, route deleted, Reset Route): `{ gid: "rm:<rid>", riders: [rid], n: 1, reason: "ADMIN_REMOVED", label: <name> }` | Label `ADMIN_REMOVED` "Removed by admin" |
| B4 | Plans › New Route | `manual: true` but no "Manual" badge | BE bug | A route drawn by hand leads `badges` with `Manual` instead of `Edited` (prototype `res()`) | Show the chip from `badges` |
| B5 | Plans › Draw Routes | Drawn plan: `summary` / `params` null, `unassigned` does not list undrawn riders | BE bug | As `createManualPlan`: `POST /schools/:id/plans { session, date }` sets `effective_from` = Plan For `date` (default today); `unassigned` = riders by stop (`NOT_ROUTED`, label = stop code) + no-stop / conflict riders (`RIDER_NO_STOP` / `RIDER_IN_CONFLICT`, label = name); `summary` of no routes; `params` = engine defaults + company's + session. `422` "Date must look like 2026-11-02" | Send `date` (Plan For); show the Unassigned list right away |

## 10/11/2026 — Stops and assignments (API-ISSUES §22 Stops, phase Q2)

Doc: [school-bus-stops.md](school-bus-stops.md). **B** = breaking.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Stops › Unlink (`DELETE /schools/:id/stops/:stop_id`) | **B** `204` → `200 { data: { unassigned: n } }`; riders assigned to the stop's points are unassigned in the same transaction | Parse the body; show "n riders unassigned" |
| 2 | Stop Library › Archive (`DELETE /stops/:id`) | **B** `204` → `200 { data: { unassigned: n } }`; assignments left on its points (old unlinks) are removed | Parse the body |
| 3 | Select Links › Remove (`POST /schools/:id/rider_links/remove`) | **B** `204` → `200 { data: { unassigned: n } }`; a rider assigned to a removed point is unassigned (prototype `removeLinks`) | Parse the body; "n riders unassigned" |
| 4 | `GET /schools/:id/stops`, `PUT …/stops/:id` | `stop.subzone { code, name, planning_area }` added (same as `GET /stops`) | Read it from there |
| 5 | Ask for Photos (`POST /stop_photo_requests`) | `rid` accepted for `audience: parent` (`school_rider_id` still works) | Send `rid` from Stop Assignment |
| 6 | CSV exports | `Content-Disposition` is exposed to the browser (CORS) | Read the file name from the header |

## 10/11/2026 — Bus Fares and Extra Charges (API-ISSUES §22 Fares, phase Q1)

Doc: [school-bus-money.md § 1–3](school-bus-money.md#1-bus-fares). **B** = breaking.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Bus Fares › zones, surcharges | **B** `area` (one polygon, kept only as a JSON string) → `areas: [{ latlngs: [[lat, lng], …], exclude }]` on each tier and surcharge, in and out; several outlines and cut-outs (`exclude: true`), like a stop's catchment. Sending `area` → 422 | Send and read `areas`; Draw Area edits the list (add / cut-out) |
| 2 | Bus Fares › Save & Lock | **B** Tiers / zones and surcharges are kept by `id`: send back each row's `id` from `GET` (new rows without one). Before, every save gave new ids, so Extra Charges lost their tiers. Surcharges now carry `id` too. A tier an Extra Charge targets cannot be removed (422 "Tier 2 is used by the Extra Charge "Toll". Keep it, or remove it from that charge first") | Keep `id` in the wizard draft; "Copy AY X Fares" comes without ids (new rows) |
| 3 | Bus Fares › 422 | `error.details: { step, step_name }` on the wizard checks (0 Who Pays, 1 Billing, 2 Fares / Bus Rates, 3 Services, 4 CCA / ASA) | Jump to that step on Save & Lock |
| 4 | Bus Fares | New `POST /academic_years/:id/fares/preview` (draft, nothing saved): `periods` with school days from the calendar now, `fares`, `problem` (first failing check with its step or `null`) | Use it for each step's numbers before Save & Lock (school days per bill, the fare table) |
| 5 | Bus Fares › Bus Rates | New `plan_runs: { "<bus_type>": n }` (runs in the AM and PM route plans in use) and `bus_types[].student_seats`; Operator Pay `rates[].student_seats` too | "3 runs in the route plans" / "Not in the route plans", "45 seats, 44 for students", price per student seat |
| 6 | Bus Fares | Money in `fares` and the table's fares now has 2 decimals ("420.00", was "420.0") | None if parsed as numbers |
| 7 | Extra Charges | **B** `targets` (strings: tier ids, `"bus:<type>"`) → `tier_ids: [int]` and `bus_types: [string]`, in the body and the row. Sending `targets` → 422 | Send / read `tier_ids` (riders pay) or `bus_types` (school pays per bus) |
| 8 | Extra Charges › preview | The preview now uses the first picked tier / bus size (it used the first tier when the id was a number). Adds `meta.example` ("0 to 3 km, 2-way rider"); amounts with 2 decimals | Show `meta.example` above the table |
| 9 | Extra Charges › checks | **B** (wording) Messages follow the form: "Give the charge a name", "Enter an amount above 0", "Percentage must be 100 or less" (a 150% charge was accepted), "Pick the start month" (was "Pick the first month"), "Bills before this month are already raised. Pick this month or later" (was "The first month cannot be in the past"), "No bill is raised in that month" (one-off in a month with no bill: was saved with a warning, now 422), "End month must be on or after the start month". `meta.warning` for a charge over months with no bill reads "No AY 2027 bills fall between February 2027 and May 2027" | Show the message as is |
| 10 | Extra Charges | `value` has 2 decimals ("5.00") | None |

## 10/11/2026 — Answers to API-ISSUES §25 (Route Plans, Dashboard, Finance, Year Setup, Stops)

Every §25 item is answered below: **BE bug** (fixed), **Doc gap** (API right, doc fixed), **FE answer**, **Not valid**.
**B** = breaking (a value or shape the front end may read differently). 7 BE bugs, 6 doc gaps, 3 FE answers, 2 not valid.

| # | Where | Your claim | Class | Answer / what changed | Front-end |
| --- | --- | --- | --- | --- | --- |
| 1 | Route Plans › Optimise | `POST /routes/:id/optimise`, `/plans/:id/optimise` → 422 "no /optimise" | Not valid | The route exists in the routing service (`routing-service/server.js`, added with the 04/11 commit; covered by its tests). Your routing container runs an older image | Deploy the routing service (`bin/routing-image && bin/kamal accessory reboot routing`); nothing to change in the app |
| 2 | Run Routing | `progress` null while running | FE answer | `null` while `running` means the routing service has no entry yet (just started or restarted); documented in school-bus-routes.md. Small runs end in about 0.2 s | Keep polling; show "Estimating…" while `null` |
| 3 | Route Plans › Estimate | `margin_pct` is a string | BE bug **B** | Now a number with 1 decimal (`null` when revenue is 0), as the doc said. Same for School Dashboard › Finance `kpis.margin_pct` | Stop parsing it as a string |
| 4 | Route Plans › Replacement Buses | Own regular bus → 201 with an empty list | Doc gap | By design, as the prototype ("Back on its regular bus"): the dates are cut out of replacements and nothing is added | An empty list is not an error; show "Back on its regular bus" |
| 5 | Dashboard | `PATCH /dashboard/layout` sets `saved: true` | Doc gap | `saved` = a layout is stored for the user; the first PATCH stores the default pages with the period / page. Only `DELETE` resets. `page` is an index | None; documented |
| 6 | Dashboard › Clients at Risk | Reasons lose the sign | BE bug | Reasons read "On time 91.0% (+0.7 pts)" / "(-2.1 pts)" | Show as is |
| 7 | Live Map | `last_run.school` undocumented | Doc gap | `last_run` carries `school` like `next_run` (`null` unless a School Bus route) | Optional "School Route \| <school>" |
| 8 | Finance › Operator Payments | Total -30.0, left 0, status paid | BE bug **B** | Batch operator `status` is `nothing_to_pay` when its total is 0 or less (deductions only) and nothing was paid; `paid` only for a positive total fully paid. `total` / `paid` / `left` are always decimals (were Integer 0 when empty) | Add the chip "Nothing to Pay"; no Pay / Mark Paid for it |
| 9 | Vehicle Financials | `due_this_month` "0.0" vs number 0 | BE bug | A vehicle with no loan details now answers "0.0" like the others | Parse as the other money values |
| 10 | Client Invoices | `cancelled_hours_before` 0 after the start | FE answer | Never below 0, as the prototype (`Math.max(0, …)`) | Show "cancelled 0 h before" |
| 11 | Vehicle Financials | No "create vehicle" from a loan schedule | Doc gap | The pieces exist: read `result` has plate / make / model / chassis / engine / registered_on. Recipe added to finance.md | `POST /vehicles` (Edit Vehicle pre-filled), then `PATCH /finance/vehicles/:id { document_read_id }` |
| 12 | Operator Payments › Requests | Items have no id | BE bug | Items add `item_id` (manual items, `source: item`; else `null`); `ref` stays opaque | `DELETE /finance/operator_pay/items/:item_id`, do not parse `ref` |
| 13 | Year Setup › Bus Attendants | `PATCH {}` saves and locks | BE bug **B** | An empty body is `422` "Send needs, sizes or provided_by"; nothing is saved or locked | Send the form values on Save & Lock |
| 14 | Stop Library | `GET /stops` has no `meta.subzones` | Doc gap | Each row carries `subzone { code, name, planning_area }`; the doc line is fixed | Read `data[].subzone` |
| 15 | Stops › Import | Answer `state` null | Not valid | The answer is `{ data: { added } }`; there is no `state` field and the doc matches | If another field was meant, tell us which call |
| 16 | Year Setup › Bus Attendants | `routes[].bus_type` null on St. Stephen's | BE bug (seed) | The seeded routes now get a type from the regular bus seats (re-run `bin/rails db:seed`); engine routes always have one. A hand-made route may still be `null`: it needs no attendant (documented) | Count `null` as "no BA needed" |
| 17 | Stops › Photo Requests | Is To Review part of Open? | FE answer | Yes, as the prototype: To Review = open requests with a photo waiting, so the Open count includes them | Keep both counts from `meta.counts` |
| 18 | Stops › Photo Requests | Ask for photos on an archived stop's point → 404 | Doc gap | By design: an archived stop is out of the library, so its points are not found | Hide Request Photo for archived stops |

## 10/11/2026 — Scheduler (API-ISSUES §26)

No breaking changes (**B** = none).

| # | Where | API | Front-end |
| --- | --- | --- | --- |
| 1 | Scheduler grid, drawer | `driver.photo` (thumb link or `null`) on `vehicles[].driver` and run `driver` | Show the photo on each row and in the drawer; stop reading `GET /drivers` for it |
| 2 | Scheduler grid | `client_name` on every run (was only in the Trips list) | Card line "TID \| client"; stop looking it up in `GET /clients` |
| 3 | Trip form | `GET /trips/next_number` → `{ data: { trip_id } }`, reserves nothing | New Trip header; informational, use the create answer's `trip_id` |
| 4 | Drawer "Replace Driver" / "Use Regular Driver" | No API change. **Correction (10/11/2026):** the first answer for this row was wrong. Send `POST /replacements` `{ occurrence_id, replacement: { kind: "drv", driver_name, driver_phone } }`; the server sets `scope: "run"` and the run comes from `occurrence_id`, so leave out `scope`, `trip_id`, `run_date` and `slot_no`. The FE's earlier body (scope `run` with `trip_id`, `run_date`, `slot_no`) gave `422` "Starts on can't be blank". Delete it to use the regular driver (`DELETE /replacements/:id`) | Post `occurrence_id` + `replacement` from the drawer. A run replacement has no dates; "Temporary driver dd/mm to dd/mm" is a range replacement on the bus |
| 5 | Scheduler grid | `route_stops: [{ name, address }]` on every run, in travel order (`[]` for School Bus route runs); `route_text` unchanged | Build "A > +N > B" with `routeSum` / `street(name, address)`; the BE has no street field |

## 04/11/2026 — Prototype features added to the API (phase 5)

Features the prototype has that the API did not. One **breaking change**: #4 `DELETE /stop_photo_requests/:id`.

| # | Where | API | Front-end |
| --- | --- | --- | --- |
| 1 | Finance › Operator Payments | `DELETE /finance/operator_pay/batches/:id/operators/:batch_operator_id`; batch operators add `can_remove` | "Take out of batch" (confirm first); `204` = the batch is gone |
| 2 | Finance › Client Invoices | `PATCH /finance/invoices/:id { invoice: { lines: [{ id, ref, description, details, period_text, quantity, amount }] } }`; lines add `amount_overridden`, `runs_amount` | Every line of a draft is editable; `amount: ""` = back to the runs; late cancellation amount stays "From runs" |
| 3 | Vehicle Financials | vehicle P&L `categories[].children` (2 levels); fleet `vehicles[].categories`; new "School Bus (auto)" revenue | Dive into a vehicle; stacked bars |
| 4 | Stop Library › Photo Requests | `POST …/:id/close`, `POST …/:id/reopen`, **`DELETE …/:id` now Removes** (was Close), `POST …/:id/submissions` (Add Received Photos); `?status=review`, `meta.counts` | Use `/close` for Close Request; Remove / Reopen on closed requests; the upload form |
| 5 | Route Plans | `POST /routes/:id/optimise`, `POST /plans/:plan_id/optimise`, `POST /plans/:plan_id/reset` → the plan + `meta.message` | Optimise, Optimise All, Reset All (toast = `meta.message`); no Undo yet |
| 6 | Route Plans › price card | `PATCH /routes/:id/pay_setup`; routes add `pay_setup` | Bus Attendant Required / BA Provided By / BA Price; Paid To for a route with no bus |
| 7 | Route Plans › Replacement Buses | `GET` / `POST /routes/:id/replacements`, `DELETE /route_replacements/:id` | The list, Add Replacement (incl. "Bus not in our list"), remove. The Scheduler drag error for a missing cost per day is now "Enter the cost per day" |
| 8 | Route Plans | `GET /plans/:id/estimate?month=` (finance / finview) | Plan card Est. Revenue / Operator Cost / Gross Profit and the Details dialog |
| 9 | School Bus header | `GET /schools/:id/rider_events?date=` | Plan For calendar dots, This Month list, "N rider changes in the next 30 days" |
| 10 | Run Routing | `GET /routing_runs/:id` adds `progress` | The loader: steps, bar, time left, "Route options checked", phase log |

## 04/11/2026 — API-ISSUES.md fixes, phase 4 (School Bus)

All additive; nothing renamed. Details in each doc.

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Stop Assignment | `POST /schools/:id/rider_assignments/remove { rids }` → `{ removed }` | Unassign |
| 2 | Stop Assignment | rider `cut_point_ids` (points cut off; `POST …/rider_links` brings one back) | Show the hidden points |
| 3 | Route drawer | `DELETE /routes/:route_id/vehicle_changes/:id`, `DELETE /routes/:route_id/prices/:id`; `vehicles[]` / `prices[]` add `id`, `by` | Bus History "Remove this change", remove a price, "Set by …" |
| 4 | Feasibility | `POST /feasibility_studies/:id/copy`, `DELETE /feasibility_studies/:id/rows/:row_id` | Copy Study, remove one line |
| 5 | Rider import | list `checked_count` | "Finding addresses on OneMap: i of t" |
| 6 | Bus Attendants | `routes [{ id, label, session, bus_type }]` | "x of y routes in current plans need a BA" |
| 7 | Families | rider `unpaid { request_id, bill_number, overdue }`, `leave { request_id, button, label, text, ends_on }` | Unpaid line; leave line + End Rider in the family |
| 8 | Requests | rows `lat`, `lng`, `located`; `meta.service_check { none, plan }` | Applicant homes map; "Service check uses …" |
| 9 | School Dashboard › Finance | `collections.billable`; `route_costs { rows, by_operator, … }` | "Expected bills: … Not raised yet"; Route Costs + By Transport Operator |

## 04/11/2026 — API-ISSUES.md fixes, phase 3 (Dashboard, Reports, Ops Control, Live Map)

All additive (new fields, one new call); nothing renamed. Details in each doc.

| # | Where | Change | Front-end |
| --- | --- | --- | --- |
| 1 | Dashboard `alerts` | `period { raised, escalated, avg_ack_seconds }` | "In the Period" block |
| 2 | Dashboard `today` | `running`, `still_to_run`, `average_a_day`, `busiest`, `by_client`, `series` | Right Now / Summary / By Client / sparkline |
| 3 | Dashboard `late` | `series [{ date, count }]` | sparkline |
| 4 | Dashboard `unas` | `title`, `missing: bus \| driver \| both`; also own buses with no driver | "No bus / No driver" |
| 5 | Dashboard `off` | `kind`, `back_on` | Repair / Inspection badge, "Back dd/mm" |
| 6 | Dashboard `clotp` / `clrisk` | `change` per client; `clrisk` also lists clients falling 1 pt or more, `badge` | "+N pts on …", Below Target / Falling |
| 7 | Dashboard `profit` / `topbot` | `change`, `ytd`, `vehicles`; `topbot` top 5 / bottom 5 | Year to date, By Vehicle, Top 5 / Bottom 5 |
| 8 | Dashboard `rev` | `month { revenue, cost, profit }` (with `vehfin`) | Costs / Profit rows |
| 9 | Dashboard `opp` | `waiting_operators`, `approved_unpaid_batches` | "from N operators", "N batch" |
| 10 | Dashboard layout | `period` (default `d7`), `page`; `PATCH /dashboard/layout { period, page }` | Open with the saved period / page; PATCH on change |
| 11 | Reports | `kpis.*_change_ly`, `late`, `left_early`, `runs_a_day`; `trip.days_text`, `trip.plate`; `period.last_year` | "vs same period last year", sub-lines, Days / Bus chips |
| 12 | Ops Control | `gps.speed_kmh`, `gps.moving` | "Moving / Not moving" |
| 13 | Live Map | runs (`run`, `next_run`, `last_run`) add `school`; the drawer lists the children of **School Bus routes** too (`class_name` = level, `address`) | "School Route \| <school>", students on School Bus runs |

## 04/11/2026 — API-ISSUES.md fixes, phase 2 (Finance fields and calls)

| # | Change | Front-end |
| --- | --- | --- |
| 1 | `GET /finance/invoices/clients` rows add `overdue` (count); summary adds `owed_count`, `overdue_count` | "N overdue" on the Clients card; "N unpaid invoices", "N past the due date" |
| 2 | Manual line takes `ref` (Trip ID); late cancellation `runs[]` add `cancelled_hours_before` | Send `ref`; "cancelled 3 h before" |
| 3 | `POST …/batches/:id/mark_paid { paid_on, reference }` — **`paid_on` is now required** (`422` "Pick the date paid"); reference saved as "PN … <reference>" | Send the Date Paid and Bank Reference of the dialog |
| 4 | Batch adds `created_by`, `bank_file_by` (`{ id, name }`); batch payments add `by` | "Created by … / Bank file by …" |
| 5 | `PUT /finance/operator_pay/costs` with an empty `amount` removes the cost set by hand | Send `""` when the box is cleared |
| 6 | Vehicle Financials rows add `next_due { n, due_on, amount, of }`; schedule `rows[]` add `paid_by`; P&L `entries[]` add `by` | Next Due column; "<date> \| <by>" |
| 7 | Fleet P&L `vehicles[]` add `break_even` (as on one vehicle); `runs_needed` never below 0 | Break-even table (Runs Done / Runs Needed) |
| 8 | Instalments without `paid_on`: each paid on its due date (today when not due yet) | Mark Overdue Paid needs no date |
| 9 | `PATCH /finance/vehicles/:id { financial: { remove_schedule_file: true } }` | Remove File |
| 10 | School payouts `routes[]` add `attendant { amount, by }`; a school with Bus Attendants "selected sizes" now gets the BA price on those sizes (was left out: bug) | "Incl. S$x BA (ours / theirs)"; payout amounts of such schools can go up |

## 04/11/2026 — API-ISSUES.md fixes, phase 1 (small API changes)

| # | Change | Front-end |
| --- | --- | --- |
| 1 | Dashboard `coll` now `available: true` with the School Bus Collections totals (`bills, billed, collected, outstanding, not_paid, overdue, overdue_bills`); `noshow` reason "No-shows are not recorded yet" | Fill the Collections widget ([dashboard.md](dashboard.md)) |
| 2 | Finance Documents: `type` takes several types (`invoice,school_invoice`); `q` also matches reason, payment reference, batch number, school | Invoices / Credit Notes chips send both types |
| 3 | Statement rows: every row has `text` ("Invoice INV-…", "Payment for INV-…, <ref>", "Credit note CN-…"), `charge` / `credit` always strings; payments add `method`, credit notes `reason` | Show `text`; payment `text` no longer holds the method |
| 4 | Client invoice list: credit notes carry `invoice_number` | "For INV-…" |
| 5 | Payment notice before the bank file: `number: null`, `pays_by` = operator's details. Bank CSV: only operators with something left, Payment Type `PayNow` | — |
| 6 | Adopt Plan: `from` may be the day the current plan started (that plan goes back to `draft`); error text "<plan> was only adopted on <date>. Pick that day or later" | Allow the same day |
| 7 | Route `fill` is a number (0–1), not a string | `Number()` no longer needed |
| 8 | Year holidays return `public_holiday_id` | Send the list back as is |
| 9 | Feasibility Studies: reading needs `plans` (403 otherwise) | Hide the menu without `plans` |
| 10 | `PATCH /finance/vehicles/:id` with `document_read_id`: only the user's own read, kind `vehicle_loan_schedule`, finished (`404` / `422` "That read was for a …" / "The schedule is still being read") | Send the read only when `status: done`; `financial` may be left out (Upload from the list) |
| 11 | `PATCH /discover/advertisers/:id` returns the real `live_count` | — |

## 04/11/2026 — Answers to API-ISSUES.md (12–17, 20): documentation only, no API change

The docs now describe fields the API already returned. Nothing was renamed or removed. Front-end actions:

| # | Topic | Front-end |
| --- | --- | --- |
| 1 | Convoy Admin rights ([README § Signing in](../README.md#signing-in-bearer-token)) | Company data is view only (`403`); the Convoy Admin pages, Vehicle Types, approving requests and **Company Settings of any company** are writable (`can_edit: true`) |
| 2 | PATCH / PUT ([README § Base URL](../README.md#base-url-and-format)) | Docs now say `PATCH` for updates (fares, levels, bus attendants, payment methods, operator pay, school stops, CCA rides, registration); `PUT` still works there |
| 3 | Families, Requests, Registration, Feasibility, Route, Stop Assignment, School Bus Collections, Finance shapes | Read the new JSON examples; e.g. "Registered in the Convoy App by …", Sample, guardian Joined by invite / Name Shown As are already in `GET /families/:id` |
| 4 | Stop Library search | `q` = name, Stop ID, PUDO ID, old ID (no postal codes, as in the prototype) |
| 5 | "Approve (Early) and Send to Finance" (school Payouts) | = `POST /schools/:id/payouts/:op/send` |
| 6 | No School credit (CCA Rides) | `POST …/cca_rides/not_running { date, reason: "no_school" }` |
| 7 | Not in the prototype: React "Reported Issues", Add Application CCA / fixed-start / form answers, Route Costs page, Discover reach | Remove or hide them |
| 8 | 08:00 digest | Show the fixed "Sent · Today 08:00" text |
| 9 | Coordinates | Live GPS returns numbers, other places strings: read both with `Number()` |

## 04/11/2026 — Discover: empty fields in the placement / advertiser form (multipart)

Sending `""` for an empty field used to fail (`422` "Commission pct is not a number", or `500` for `listing_fee`).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST` / `PATCH /discover/placements` `listing_fee`, `commission_pct` | `""` → error → `""` = not given: from the advertiser on a new placement or a new advertiser, else unchanged | Nothing; send `""` or leave the field out. Send `0` to set 0 |
| 2 | `POST` / `PATCH /discover/advertisers` same fields | `""` → error → 0 on create, unchanged on edit | Nothing |
| 3 | Placement `cta`, `starts_on`, `ends_on` | `""` → `500` → "Book Now" / `422` "Pick the start and end dates" | Show the message |
| 4 | Error message for a bad commission / fee | "Commission pct must be in 0..100" → "Commission must be between 0 and 100%", "Listing fee must be 0 or more" | Nothing if `message` is shown as is |
| 5 | Any endpoint: an empty required column no validation catches | `500` → `422` `{ code: "invalid", details: { <field>: ["can't be empty"] } }` | Nothing |

Details: [convoy-admin.md § 3](convoy-admin.md#3-discover), [README § Files](../README.md#files-uploads-and-downloads).

## 04/11/2026 — Client Portal, phase 5 (approvals): the client's own approval is decided only in the Client Portal

Bookings waiting for the client's approval flow (`awaiting_client`) are decided by the client in the Client Portal. Convoy OS
only shows them, as the Convoy OS design does ("<client> approves it in the Client Portal first", no buttons).

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /booking_trips/:id/client_approve`, `PATCH /booking_trips/:id/client_decline` | removed (`404`) | Remove "Client approval done" / "Declined in the client's approval" if built |
| 2 | Booking trip `can_reject` | `true` for `awaiting_client` → `false` | Nothing if the button follows the flag |
| 3 | Booking `can_edit` (new), `PATCH /bookings/:id` | edit any time → `can_edit: false` and `422` while the client's approval waits | Hide Edit Booking when `can_edit` is `false` |
| 4 | Booking `client_approval` (new) | — → `{ status, name, waiting_text, … }` | Show `waiting_text` under trips waiting for the client's approval |

Details: [trips.md § Bookings](trips.md).

## 03/11/2026 — Convoy Driver app, phase 4 (driving): one attendance for School Run and School Bus

School Run attendance (the Scheduler drawer's Passenger List) and the Driver app's attendance are now the same record,
with the School Bus words. The values changed:

| # | Endpoint / field | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `PATCH /occurrences/:id/passengers/:key` body `mark` | `boarded` \| `alighted` \| `absent` \| `clear` → `boarded` \| `alighted` \| `not_boarded` \| `expected` | Send `not_boarded` for the Absent button and `expected` to clear a mark |
| 2 | `GET /occurrences/:id/passengers` (and the answer of 1) `stops[].students[].status` | `not_marked`, `boarded`, `alighted`, `absent` → `expected`, `boarded`, `alighted`, `not_boarded`, `not_boarding` | Map `expected` to "Not marked" and `not_boarded` / `not_boarding` to "Absent" |
| 3 | `GET /live_map/vehicles/:id` run detail `students[].status` (School Run) | same change as 2 | Same mapping as 2 |
| 4 | `stops[].students[].by` | the user's name → the name of whoever marked (a user, or the driver in the Driver app) | Nothing (still a name) |

Details: [scheduler.md § 5.3](scheduler.md#53-passenger-list-school-run), [live-map.md](live-map.md).
