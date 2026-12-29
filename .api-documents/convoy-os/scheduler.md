# Scheduler — API Guide

The Scheduler menu (rail icon `calendar_view_week`) and every screen it opens: the grid, the trip drawer, the vehicle panel,
the trip form, the Assign page, replacements, Change a Day, maintenance, notices, Edit Vehicle and the public tracking page.

Conventions (sign-in, errors, paging, files, background reads, runs) are in [README.md](../README.md).
All paths below start with `/api/v1`.

## Contents

1. [Load the grid](#1-load-the-grid)
2. [Toolbar](#2-toolbar)
3. [Drag and drop](#3-drag-and-drop)
4. [Empty slot menu](#4-empty-slot-menu)
5. [Trip drawer](#5-trip-drawer)
6. [Vehicle panel](#6-vehicle-panel)
7. [Trip form](#7-trip-form)
8. [Assign page](#8-assign-page)
9. [Replace dialog and Replacements list](#9-replace-dialog-and-replacements-list)
10. [Change a Day (calendars)](#10-change-a-day-calendars)
11. [Maintenance dialog and Workshops](#11-maintenance-dialog-and-workshops)
12. [Notice form](#12-notice-form)
13. [New External Vehicle](#13-new-external-vehicle)
14. [Edit Vehicle](#14-edit-vehicle)
15. [Lists the forms pick from](#15-lists-the-forms-pick-from)
16. [Public Trip Tracking page](#16-public-trip-tracking-page)
17. [Values reference](#17-values-reference)
18. [Live presence, held trips, instant refresh (V4-C3)](#18-live-presence-held-trips-instant-refresh-v4-c3)
19. [Driver Time Off (V5-B1)](#19-driver-time-off-v5-b1)

---

## 1. Load the grid

### `GET /scheduler`

Everything the grid needs for a day (Day view) or a range (Week view): the vehicles (rows / lanes), the runs on them,
the unassigned runs (bottom or right tray), the workshop visits (purple blocks) and the drivers' time off (striped amber blocks, § 19).

| Param | Required | Description |
| --- | --- | --- |
| `from` | yes | First date, `YYYY-MM-DD` |
| `to` | no | Last date (default `from`). At most 42 days; longer or reversed → `400` "Pick up to 42 days" |
| `ownership[]` | no | Vehicle chips: `own`, `managed`, `external` (any picked matches) |
| `size[]` | no | `sedan` (≤4 seats), `mpv` (5–7), `small` (8–15), `medium` (16–30), `large` (31+); seats of the picked type's body when bigger (Premium Coach 23 = `large`, § 14.1) |
| `tags[]` | no | Tag chips (`Coach`, `Wheelchair`...); all picked must match |
| `vip` | no | `true` for the VIP chip (picked VIP type such as MPV VIP, tag VIP, or VIP / Alphard / Vellfire in make or model) |
| `team_id` | no | Vehicle team id, or `none` for vehicles without a team |
| `q` | no | Search plate, make, model, driver, operator |
| `sort` | no | `type` (Own, Managed, External, then smallest; default), `smallest`, `largest` |

**Operating Hours (window).** The company's `operating_from` / `operating_to` (read with `GET /companies/:id`, [settings.md § 3.1](settings.md#31-open-and-save)) are only the default window for the grid; the Scheduler has no param for them. When `operating_to` < `operating_from` the window runs past midnight (06:00 → 02:00): ask for `to = date + 1` and show the next day's runs that start before `operating_to` at the end of the day (hour labels "00:00 +1"). Full Day and Custom hours are front end only.

```json
{
  "data": {
    "vehicles": [ { "id": 14, "plate": "PC8841T", "seats": 23, "make": "Toyota", "model": "Coaster", "ownership": "own",
                    "size": "medium", "size_name": "Medium Bus", "vip": false, "tags": [], "default_picture": "coaster",
                    "photo": null, "driver": { "id": 10, "kind": "own", "name": "Siti Nurhaliza", "preferred_name": "Siti", "phone": "+6590034455", "photo": "/api/v1/downloads/<token>" },
                    "operator": null, "vehicle_team": { "id": 1, "name": "East", "color": "#0B6E6E" },
                    "insurance": { "insurer": null, "ends_on": null, "status": "none" }, "plate_conflict": false,
                    "vehicle_type_id": null, "vehicle_type": { "id": 7, "key": "mb23", "name": "Medium Bus", "short": "Medium Bus 23 seats", "vip": false },
                    "vehicle_type_suggested": true } ],
    "occurrences": [ { "id": 490, "key": "t8|2026-11-02|1|1|1", "date": "2026-11-02",
                       "trip_id": 8, "trip_run_id": 1, "run_key": "d1r0", "slot_no": 1, "part": 1, "school_route_id": null,
                       "trip_label": "TID103716-1", "kind": "corporate_shuttle", "title": "MBC Campus Shuttle",
                       "route_text": "Labrador Park MRT Exit A to Mapletree Business City",
                       "route_stops": [ { "name": "Labrador Park MRT Exit A", "address": "Labrador Villa Rd, Singapore 119187", "use": "pu", "time": "07:45" }, { "name": "Mapletree Business City", "address": "10 Pasir Panjang Rd, #01-01, Singapore 117438", "use": "do", "time": "08:00" } ], "client_id": 2, "client_name": "Google Asia Pacific", "school_name": null,
                       "start_time": "07:45", "end_time": "08:00", "starts_at": "2026-11-02T07:45:00+08:00",
                       "ends_at": "2026-11-02T08:00:00+08:00", "ends_next_day": false, "shift_minutes": 0,
                       "vehicle_id": 14, "plate": "PC8841T", "original_vehicle_id": null, "original_plate": null,
                       "driver": { "kind": "own", "id": 10, "name": "Siti Nurhaliza", "phone": "+6590034455", "photo": "/api/v1/downloads/<token>" },
                       "operator_id": null, "pax": 0, "price": "76.19", "trip_value": "1.0", "operator_cost": null,
                       "status": "scheduled", "grid_status": "ok", "cancelled_at": null, "missed_at": null, "assigned_after_start": false, "started_at": null, "ended_at": null, "issue_reason": null, "issue_raised_at": null,
                       "recurring": true, "color": "#3267D6", "group_key": "g1", "pair_trip_id": null, "is_return": false,
                       "replacement_id": null, "trip_assignment_id": null, "overridden_fields": [], "lock_version": 0,
                       "time_off": null } ],
    "unassigned": [ "same shape as occurrences, vehicle_id null" ],
    "maintenance": [ { "id": 1, "vehicle_id": 6, "plate": "PD1125G", "date": "2026-10-31", "start_time": "13:00", "end_time": "16:00",
                       "kind": "service", "kind_name": "Service", "status": "scheduled", "workshop_name": "Ah Huat Motor Works" } ],
    "time_offs": [ "same shape as GET /driver_time_offs (§ 19), with blocks / overlaps / to_decide for the dates asked" ]
  },
  "meta": {
    "from": "2026-11-02", "to": "2026-11-02", "horizon": "2027-03-02",
    "facets": { "ownership": { "own": 10, "managed": 2, "external": 1 },
                "size": { "sedan": 0, "mpv": 0, "small": 6, "medium": 2, "large": 5 }, "vip": 1,
                "tags": { "Coach": 5, "External": 1, "Wheelchair": 1 } },
    "unassigned_before": null, "unassigned_after": "2026-11-04"
  }
}
```

How to draw it:

- **Block position**: `vehicle_id` (row / lane), `date`, `start_time` / `end_time` (`ends_next_day` when it crosses midnight).
- **Colour / pattern**: `grid_status` — `ok`, `live` (On the Road: the driver pressed Start), `not_started` (orange, "Not Started": § 5.1), `done`, `missed` (red, "Missed": § 5.1 Missed), `after` (grey stripes, "Assigned After Start": § 5.1), `unassigned`, `cancel`, `cancel_unassigned`,
  `replacement` (moved to another bus by a replacement: Vehicle Down, Crew Swap, Handover; also a School Bus route run on a
  replacement bus). A driver-only replacement (Driver Unavailable) stays `ok`; use `replacement_id` and `driver` to show it.
- **Ghost of a replaced run**: when `original_vehicle_id` is set, also draw a ghost block on that vehicle's row. Exception: the
  second part of a handover (`part: 2`) also has `original_vehicle_id`, but part 1 is already on that bus: draw no ghost for it.
- **Handover line**: part 1 and part 2 of a handover are two rows with the same `trip_run_id`, `slot_no` and `date`
  (`part` 1 and 2). Draw the orange line from part 1 to part 2.
- **Given to an operator, bus not named yet**: an unassigned run (`vehicle_id: null`) with `operator_id` set was given to that
  operator on the Assign page. Tray card: "Given to <operator name>. Bus not named yet" (name from `GET /operators`).
- **Link lines**: teal between runs with the same `group_key` (Runs That Move Together); orange from the ghost
  (`original_vehicle_id`) to the run; purple from a run to the run of `pair_trip_id` (two-way trips, `is_return` on the way back).
- **School Bus routes** come in the same lists: `kind: "school_route"`, `school_route_id`, `trip_id: null`, `school_name`, `pax` = riders.
- **Workshop visits** (`maintenance`) are not draggable; clicking one opens the maintenance dialog (section 11).
- **Filter chips**: `meta.facets` gives the count for every chip (over the whole fleet). Hide size chips with 0.
- **Unassigned tray arrows**: `meta.unassigned_before` / `unassigned_after` are the nearest dates with unassigned runs (or null).
- **Time changed for one date** (V5-A2): `time_change` is set while the run is off its usual time (This Date Only,
  `shift_minutes` ≠ 0), else `null`: `{ from, to, minutes, note, by, at, files_count }` (`from` = usual start = the run's
  `usual_start_time`, `to` = start now,
  `by` / `at` = the latest change; `by` / `at` are `null` on a shift made before 19/12/2026). Draw the amber **update** icon on every card
  variant; tooltip "Time changed for <date> only: `from` to `to`. Why: `note`" (no note: ". No reason given yet"; files:
  " (N file(s) attached)"). The files themselves are only in the drawer (§ 5.2).
- **Usual start** (V8-R6): every run has `usual_start_time` ("HH:MM"): the trip / timetable / route time with its Every Run
  From changes, before a calendar Changed Times / Early Dismissal / Late Arrival and This Date Only. Equal to `start_time`
  on most runs; show "usual `usual_start_time`" (crossed out) when they differ.
- **Driver Time Off** (V5-B1, § 19): draw each `time_offs[].blocks[]` as a striped amber card on `vehicle_id`, `date`,
  `start_time`–`end_time` (`24:00` = to midnight), orange ring when the block's `to_decide` > 0. Not draggable; click opens the
  Driver Time Off dialog. A run with `time_off` set (`{ id, driver_name, kind, label, from, to }`, only while not kept) adds the
  tooltip line "Driver `driver_name`: `label` at this time". Table view leaves the blocks out.
- **Horizon**: there are no runs after `meta.horizon` (today + 120 days). Grey out those days and stop navigation there
  (see README, Runs). A range that goes past it simply returns the runs up to it.

### `GET /occurrences` — runs as a list (Table view, driver's day)

| Param | Description |
| --- | --- |
| `date` | One date |
| `from`, `to` | A range (both) |
| `driver_id` | Own driver |
| `operator_driver_id` | Operator driver |
| `vehicle_id`, `trip_id`, `client_id` | Filters |
| `status` | `scheduled`, `cancelled`, `completed`, `missed` |
| `unassigned` | `true` = runs with no bus |
| `page`, `limit` | Paging |

Returns run rows (same shape as the grid) ordered by start, with `meta` paging. Example: a driver's runs today:
`GET /occurrences?driver_id=10&date=2026-11-02`.

---

## 2. Toolbar

| Control | Call |
| --- | --- |
| Day / Week, ‹ ›, date picker, Today | `GET /scheduler?from=&to=` with the new range |
| Search box | `GET /scheduler/trip_search?q=&date=` (below): the trip list, and the ids the grid filters itself by |
| Chips, Sort | `GET /scheduler` with the filter params of section 1 |
| More > Assign Shuttle Runs ("N to assign" = `meta.open`; hide at 0) | `GET /scheduler/assign_summary?date=<day on screen>` → pick a shuttle → Assign page (section 8) |
| Replacements | `GET /replacements` (section 9) |
| Change a Day | Section 10 |
| Maintenance | `GET /maintenance_visits/new?vehicle_id=` (section 11) |
| External Vehicle | `POST /vehicles/external` (section 13) |
| New Trip | Trip form (section 7) |
| How It Works, Legend, Edit / View Only lock, zoom, link lines on / off | Front end only |

### `GET /scheduler/trip_search?q=google&date=2026-11-02` — find a trip

Needs the **Fleet & People** permission (Convoy Admin may read); without it `403`, and the box then only filters buses.

| Param | Required | Description |
| --- | --- | --- |
| `q` | yes | From 2 characters (spaces and dashes not counted), else every list is empty. Only the first 100 characters and 8 words are read |
| `date` | no | The day on screen (default today) |
| `to` | no | Week view: the last day on screen (`date` = the first). At most 42 days |

A run matches when **every word** is in its text: Trip ID, trip name, label, client, End Customer / Service For, school, School Bus
route, stops and addresses (return points too), flight number and city, trip type, plate, make, model, driver, operator. A Trip ID
also matches with spaces or dashes anywhere (`tid 100-123`). Removed runs and days the calendar skips are left out.

```json
{
  "data": {
    "day": [ { "occurrence_id": 490, "key": "t8|2026-11-02|1|1|1", "date": "2026-11-02", "trip_id": 8, "school_route_id": null,
               "kind": "corporate_shuttle", "title": "MBC Campus Shuttle", "trip_label": "TID103716-1",
               "sub": "TID103716-1 | Google Asia Pacific", "client_name": "Google Asia Pacific", "service_for": null,
               "start_time": "07:45", "end_time": "08:00", "vehicle_id": 14, "plate": "PC8841T", "operator_id": null,
               "operator_name": null, "driver": { "kind": "own", "id": 10, "name": "Siti Nurhaliza", "phone": "+6590034455", "photo": null },
               "grid_status": "ok" } ],
    "other": [ "same shape, on other days" ],
    "occurrence_ids": [ 490 ],
    "unassigned_ids": [],
    "vehicle_ids": [ 14 ]
  },
  "meta": { "q": "google", "from": "2026-11-02", "to": "2026-11-02", "day_total": 1, "other_total": 0, "horizon": "2027-03-02" }
}
```

- `day`: matches on the day(s) on screen, by date and start, at most **8** (`meta.day_total` = all of them; "N more. Type more to narrow it down").
  Heading: the date, or "This week".
- `other` ("Other days"): the next 45 days (nearest first), then the last 14 days (latest first), at most **6** of `meta.other_total`.
  A repeating trip shows once per start time and bus, on its nearest day. Show the date before the time.
- Row: bus = `plate`, else "Given to an operator" (`operator_id` set), else "No vehicle yet". Driver = `driver.name`, or "No driver"
  when there is a bus and `driver` is `null`; empty without a bus. Colour bar and label from `grid_status` (section 1).
- **Grid filter.** Load the grid **without** its `q` and filter on the front end:
  - Keep the bus rows in `vehicle_ids` (buses serving the matches on screen, a replaced run's first bus for its ghost, and buses whose
    plate, make, model, driver or operator match `q`).
  - `vehicle_ids` empty but `day_total` > 0 (only trips with no bus match): keep **every** bus, so one can be picked.
  - Both empty: no bus rows.
  - `occurrence_ids` (every match on screen, not only the 8 listed): teal ring on these cards, fade the others.
  - `unassigned_ids`: the Unassigned tray shows only these.
- Click a row: go to its `date`, open `GET /occurrences/:occurrence_id` and scroll to it; clear the chips if they hide its bus.

### `GET /scheduler/assign_summary?date=2026-11-02`

`date` (optional, `YYYY-MM-DD`; send the day on screen) = count as of that day: shuttles not ended by then, each read with
the assignments in effect on it (on its first day when it starts later). Past days are allowed. Without `date` = today.
`422` "Date must look like 2026-11-02".

```json
{ "data": [ { "trip_id": 8, "title": "MBC Campus Shuttle", "client_name": "Google Asia Pacific", "runs": 5, "vehicles": 2,
              "assigned": 10, "total": 10, "status": "all" } ],
  "meta": { "open": 0 } }
```

`status`: `all` (every run slot has a bus or operator), `some`, `none`. `meta.open` = shuttles not `all` (the "N to assign"
badge under More > Assign Shuttle Runs; the drawer button is **Assign Runs**).
The shuttle form's "N of M runs assigned" is `assigned` of `total` of the trip's row here (or count `assignee != "none"` over `slots` of
`GET /trips/:id/assignments`); a trip that is not saved yet has no count.

---

## 3. Drag and drop

Dropping a block on a vehicle row (or on the Unassigned tray) opens the drop dialog.

### 3.1 Before the dialog: `GET /occurrences/:id/move_preview?vehicle_id=`

`vehicle_id` empty = dropped on Unassigned.

Trip run:

```json
{ "data": { "scopes": ["one", "later"], "members": 2,
            "warnings": ["PD3318K already has Google at 8:30–9:30 AM on 23/11/2026", "SX1 has 4 seats. This trip has 12 passengers",
                         "Hup Seng is set as valid until 20/11/2026", "PD3318K is at Ah Huat Motor 8:30–10:30 AM"],
            "cost": { "amount": "95.0", "basis": "run", "source": "agreed" },
            "notice": { "window": "ask", "hours": 74.5, "audience_text": "Driver, riders and client", "…": "…" } } }
```

- `scopes`: the choices to offer. `one` = Just this date; `later` = From this date on (every recurring trip, on any date,
  also the first). A one-off trip only has `one` ("Move this trip").
- `members`: runs that move together (the run plus its Runs That Move Together group on that date).
- `warnings`: show them in the dialog; the drop is still allowed.
- `cost`: for a bus that is not ours, the cost to prefill: the pay agreed with that operator on this trip (`source: agreed`),
  else the trip's Operator Budget (`source: trip`, `basis` = the trip's `operator_cost_basis`: `run`, `day`, `month`, `hour`
  or `trip`; `amount` as for the Assign page's `budget`, section 8). `null` for own buses or when neither is set. Send it back as `cost` + `cost_basis` (`trip` counts as one run). (V4-B4)
- `notice` (V4-E1, V7-B1): the Bus Change Notice window for this drop: `window: "soon"` (under 1 hour: ask Send Now / Don't Send),
  `ask` (1 hour – 7 days: Send Later / Send Now / Keep Pending / Don't Send), `opt` (over 7 days: the tick "Notify <audience> now",
  off), `none` (one-off trip, same bus, Unassigned; School Bus routes always `none`). Also `hours`, `first_run_at`, `audience`,
  `audience_text`, `no_fixed_bus`, `auto_send_at`, `send_later_default`, `send_hours`, `messages { one, later }`. Full shape:
  [bus-change-notices.md § 1](bus-change-notices.md#1-the-rule).

- **Same operator** (shuttle runs): when the run's `operator_id` equals the target bus's `operator.id`, that operator already runs
  the slot: hide the cost field, send no `cost`, show "<operator> already runs this. <plate> is named for this date. Their pay stays as agreed".
- **Put the Ticked Runs on <plate>** (Runs That Move Together on different buses): `move` with this run's own `vehicle_id` moves
  the whole group to it (`scope: "one"`, or `"later"` for a recurring trip).

School Bus route run:

```json
{ "data": { "scopes": ["one", "range", "perm"], "members": 1, "warnings": [], "regular": "PD6604E",
            "operator": { "id": 5, "name": "Hup Seng" }, "same_operator": false, "ask_who_arranges": true, "notice": { "window": "none" } } }
```

- `scopes`: `one` (Just this trip), `range` (Replacement for a date range), `perm` (Permanent change from this date / Make it the regular bus).
  Dropped on Unassigned: only `perm` ("Remove the bus from this date").
- `ask_who_arranges`: show "Who arranges it: [operator] / Us"; when Us, ask the cost per day.

### 3.2 Confirm: `POST /occurrences/:id/move`

Trip run:

| Param | Description |
| --- | --- |
| `vehicle_id` | Target bus; empty = Unassigned |
| `scope` | `one` or `later` |
| `cost` | Optional, for a bus that is not ours: operator cost |
| `cost_basis` | `run` (default), `day` (shared over the runs moved), `month` (also over the month's run days), `hour` (Disposal: × hours) |
| `lock_version` | Of the run |
| `notice` | `send_now`, `send_later`, `keep_pending`, `dont_send` (V7-B1). Left out: `send_later` (`keep_pending` when no full hour is left), `send_now` under 1 hour. Under 1 hour only `send_now` / `dont_send`. Otherwise `422` |
| `send_at` | With `send_later`: the full hour (ISO 8601), from `send_later_default` to 1 hour before the trip. Left out = the first hour. `422` outside that |
| `notify_now` | `opt` rule only: `true` sends the notice now; otherwise no notice is made |

School route run:

| Param | Description |
| --- | --- |
| `vehicle_id` | Target bus; empty only with `perm` |
| `scope` | `one`, `range`, `perm` |
| `starts_on`, `ends_on` | `range`: the dates; `perm`: `starts_on` = the date the change starts. Default: the run's date |
| `arranged_by` | `operator` (default: their pay is unchanged) or `us` |
| `daily_rate` | Required when `arranged_by=us`: cost per school day |
| `deduct` | `true` (default) = charge that cost to the route's operator |
| `reason` | Optional |
| `lock_version` | Of the run (`409` when it changed meanwhile) |

Response: the runs that moved (`{ "data": [ run, ... ], "meta": { "notice": … } }`). Reload the grid range afterwards (other dates may change too).
`meta.notice` (trip runs): the Bus Change Notice written with the move (a row as in [bus-change-notices.md § 3](bus-change-notices.md#3-the-list):
`status` `sent` / `pending` (+ `send_at`) / `not_sent`), or `null` when the move made none or put the runs back on the bus nobody was yet told they left. Undo of a move does not take a sent notice back.

What happens:

- `one`: only that date (the bus is set on the run; later edits of the trip keep it).
- `later`: becomes an assignment from that date (it shows on the Assign page, section 8).
- One-off trip, or `later` on the first date of a series: the trip's own bus is changed.
- `one` now rings the drivers' bells for runs today / tomorrow (New trip assigned / Trip given to another driver / Trip changed)
  and shows the run as New again in the Driver app, as `later` and time edits already did (V4-E1).
- Route `range` cuts any earlier replacement around the new one; dropping back on the regular bus removes the replacement for that day.
- `409 { code: "held", details: { by } }`: a colleague is dragging this run (or a run that moves with it) right now (§ 18). The same on `PATCH /occurrences/:id/time`.

---

**Correcting a run whose start has passed** (V7-A2): `move` changes that run with every `scope`, one-off trips included, to
another bus or to Unassigned. `422` when:

- "The driver has already started this run, so its bus cannot be changed" (the driver pressed Start in the app);
- "Driver pay for <month> is confirmed. Reopen it in HR, Earnings first" (old or new driver);
- "This run is in an operator payment batch, so its bus cannot be changed".

No Bus Change Notice is written when the run is already over (`meta.notice` null).

## 4. Empty slot menu

Clicking an empty 15-minute slot on a vehicle, or dragging across empty time (snapped to 15 minutes, Editing on), offers:

| Item | Call |
| --- | --- |
| New Trip | Trip form (section 7) with `vehicle_slots_attributes: [{ slot_no: 1, vehicle_id }]`, `starts_on`, `start_time` prefilled |
| Maintenance | `GET /maintenance_visits/new?vehicle_id=&date=&start_time=&end_time=` (section 11; own buses only) |
| Driver Time Off | Dialog of § 19 (every bus row), prefilled on the FE: the bus's driver that day (`vehicles[].driver` for today, else the vehicle's default driver schedule), the date, start = the slot, end = start + 3 h (≤ 23:59), kind `medical`; a dragged range covering 00:00–12:00 → `leave_am`, 12:00–24:00 → `leave_pm`, the whole day → `leave_day` |
| Inspection | Coming soon (no API) |

---

## 5. Trip drawer

### 5.1 Open a run: `GET /occurrences/:id`

Drawer response = the run row plus:

```json
{
  "data": {
    "id": 490, "...": "run fields as in section 1",
    "trip": { "full trip, same as GET /trips/:id (section 7.1); null for a school route run" },
    "route": null,
    "replacement": null,
    "notice": { "id": 3, "message": "Running 10 minutes late", "ends_at": "2026-11-02T08:15:00+08:00", "by": "Rachel Tan" },
    "bus_pattern": { "no_fixed_bus": false, "dates": 5, "moved": 3, "suggest": true, "top_vehicle_id": 15, "top_plate": "PD4472H" },
    "standby": { "needed": true, "same": true, "at_first_point": true, "location": null, "address": null, "note": null, "lat": null, "lng": null,
                 "minutes": 15, "report_time": "13:45", "pickup_time": "14:00", "first_point": "St. Stephen's School",
                 "arrived_at": null, "left_at": null, "skipped_at": null },
    "time_change": { "from": "13:40", "to": "12:55", "minutes": -45, "note": "Early dismissal for Sports Day", "by": "Rachel Tan",
                     "at": "2026-12-19T10:02:00+08:00", "files_count": 1,
                     "files": [ { "id": 3, "url": "/api/v1/downloads/<token>", "name": "sports-day-early-dismissal.pdf", "size": 1012, "content_type": "application/pdf" } ] },
    "cancelled_by": null, "issue_raised_by": null, "ended_by": null, "completed_via": null,
    "parent_link": null,
    "changes": [ { "at": "2026-11-01T09:12:00+08:00", "by": "Rachel Tan", "action": "update",
                   "changes": { "status": ["scheduled", "cancelled"] } } ]
  }
}
```

- `route` (school route runs): `{ school {id, name, short_name}, plan {id, name, session}, label, riders, regular_vehicle_id,
  regular_plate, attendant {id, name, phone}, replacement {...} | null, stops: [{ name, time, riders, lat, lng }] }`.
  `route.replacement` = the route's replacement bus on that date: `{ id, vehicle_id, plate, operator: { id, name } | null,
  starts_on, ends_on, arranged_by, daily_rate, reason }`. Box text: "Covering for `regular_plate`, <starts_on> to <ends_on>.
  Arranged by us at <daily_rate> a day / by the operator". On the ghost view (the run's `original_vehicle_id` row) show
  "Covered by `plate` (`operator.name`), <range>". Back to the regular bus: `move` to `regular_vehicle_id`, `scope: "one"`.
- `replacement`: the replacement on this run (section 9 shape) — the box at the top of the drawer.
- `notice`: the banner notice active on this run now ("Notice on this trip"). `by` = name of the user who sent it (`null` for a system notice).
- `parent_link` (V6-D1): `{ token, valid_until }` of the School Run Parent Tracking Link while it is on, else `null` (section 16.1).
- `bus_pattern` (recurring shuttle runs): `moved` counts only the dates moved by hand to a bus other than this run's own, so after "Make … the Regular Bus" it drops and `suggest` turns `false`. `suggest: true` → show "A different bus on `moved` of its last `dates` dates" with
  "Make `top_plate` the Regular Bus" (= move with `scope: later` to `top_vehicle_id`) and "Set No Fixed Bus" (5.9).
- `standby` (Standby Area row, for this run): `null` = the trip has no standby (or a School Run / School Bus run);
  `{ "needed": false, "same" }` = a shuttle run not ticked → "Not needed for this run". Else `report_time` = this run's
  first planned pick-up (`pickup_time`; a shuttle: this run's first stop, This Date Only shift included) − `minutes`.
  `at_first_point` → "At the first pick-up point. Report by 13:45 (15 min before the pick-up)" (true also when the S pin is
  within 20 m of `first_point`); else "<location>, <address>. <note> | Report by 07:35 (10 min before)".
  `arrived_at` / `left_at` / `skipped_at`: what the driver recorded at a separate standby (Driver app). Never shown to clients.
- `time_change` (V5-A2): as on the grid (section 1) plus `files` (signed links, 1 hour). `null` at the usual time. § 5.2 "Why the Time Changed".
- `changes`: Changes to This Trip / history of this run.
- `started_at` (every run row) is when the driver pressed Start in the app (null until then; an office Completed mark never sets it).
  Trip started / completed / completed by = `started_at`, `ended_at`, `ended_by` (or `office_done.by`).
- `ended_at` (every run row) is when the run ended: the driver pressed End in the app, or someone used Force End Trip.
  `completed_via` (drawer) says how a completed run got there: `driver` (ended in the app), `force_end` (Force End Trip, by the driver or the office), `office` (Completed switch, V7-A3), `auto` (only on runs from before V8-A2: completed by the clock); null while not completed.
  `ended_by` (drawer) is the person who forced it (null when the driver ended it). Show "Ended by <ended_by> at HH:MM".
- **The status follows the driver** (V8-A2): a run is `done` only when the driver ends it in the app or the office marks it
  (Completed switch, Force End Trip); it is `live` (On the Road) only once the driver pressed Start, and stays `live` past its
  planned end until someone ends it. The clock never completes a run: a run with **no bus** stays `unassigned` in the past (Trip
  History: Not Run). Same for School Bus routes.
- **Not Started** (V8-A2): `grid_status: "not_started"` (`status` stays `scheduled`): the run has a bus, its start time has come
  and the driver has not pressed Start. Drawer text (prototype): "Not started: it was due at HH:MM, but the driver has not pressed
  Start in the app. Call <driver> on <phone>. If it did run, mark it as completed." (`start_time`, `driver`). The Completed switch
  is shown (`can_office_done`). 2 hours after the start it becomes Missed.
- **Missed** (V7-A1): `status: "missed"`, `grid_status: "missed"`, `missed_at` (every run row; start + 120 min). The driver had not
  started the run 2 hours after its current start time, so it can no longer be started in the app. Every run with a bus (Scheduler
  trips, Dry Runs and, since V8-A2, School Bus routes). Until the 2 hours are up an unstarted run is `not_started`, also past its
  planned end. `grid_status` turns `missed` at the minute; `status` and `missed_at` follow within 5 minutes (job), so draw from
  `grid_status`. A missed run is billed to the client and paid to the operator
  like any past run; the driver is not paid for it. Force End Trip answers `422` "This run was missed: the driver did not start it";
  Raise an Issue `422` "An issue can be raised on a completed run only". Cancel works. Restore gives `missed` when its 2 hours are
  over, `completed` when the driver had ended it, else `scheduled`.
- **Assigned After Start** (V7-A2): the run got its bus after its start time, or the trip was entered after it. Every run row has
  `assigned_after_start` (true / false; it stays true once the run is started or completed). Until then `grid_status` is `after`,
  which wins over `missed` and `done`; `status` stays `scheduled` (first 2 hours) or `missed`, so draw from `grid_status`. A started
  run shows `live` / `done`. A bus moved to another bus never counts; School Bus routes never do. Not paid to the driver while it
  is not completed; billed like any past run. A run with no bus completed by the clock before V8-A2 goes back from `completed` to
  `scheduled` / `missed` when it gets a bus.
- **Completed switch** (V7-A3, drawer): show it when `can_office_done` is true or `office_done` is set; enabled only while
  `can_office_done` (false = not this user's to change: no `vehicles` permission, or Convoy Admin). On = `office_done`
  `{ "by": "Marcus Lim", "at": "…" }` (null = off). Turned on, the run is `status: "completed"`, `grid_status: "done"`,
  `completed_via: "office"` and counts for reports and driver pay. Shown on Missed, Not Started (V8-A2) and Assigned After Start
  runs. Turned off, it goes back to Missed / Not Started / Assigned After Start.
  `ended_at` then holds when it was marked, not when the run finished.

### 5.2 Drawer actions

| Action | Call | Notes |
| --- | --- | --- |
| Cancel | `PATCH /occurrences/:id/cancel` `{ lock_version, by_client }` | `by_client: true` = cancelled at the client's request (Trip History: Cancelled by Client): `cancelled_at` keeps the date **and time**, and Client Invoices charges the client's cancellation policy measured from it (V3 F1). Default by us: no fee (E9) |
| Restore | `PATCH /occurrences/:id/restore` `{ lock_version }` | V8-A3. The run comes back on the bus and at the time it has **now** (it may have been moved or re-timed while cancelled), also after its start (status then follows the driver: Not Started / Missed…). Its driver gets "Trip back on" (`trip.restored`, today / tomorrow before the start). A run **we** cancelled on a booking sends the booker E9 Confirmed. When `booking_trip_cancelled` is true (the client cancelled the booking trip), ask first: the run comes back but the booking stays cancelled and no email goes out |
| More › Force End Trip | `PATCH /occurrences/:id/end` `{ lock_version }` | Show it on a run on the road (`grid_status: "live"`, also past its planned end). The run ends now: `status: "completed"`, `grid_status: "done"`, `ended_at`, `ended_by`; the planned `ends_at` / `end_time` stay. No undo. `422`: "This run has not started", "This run has already ended", "This run has no bus", "This run is cancelled", "This run was assigned after its start: mark it Completed instead", "The driver has not pressed Start on this run. Mark it Completed if it did run" (Not Started, V8-A2) |
| Completed switch (Missed / Not Started / Assigned After Start) | `PATCH /occurrences/:id/office_done` `{ done: true \| false, lock_version }` | V7-A3, V8-A2. Toast "Trip marked as completed" / "Trip is no longer marked completed". `422`: "Only a Missed, Not Started or Assigned After Start run can be marked Completed", "This run is already marked Completed", "This run is not marked Completed by the office", "Driver pay for <Month YYYY> is confirmed. Reopen it in HR, Earnings first" (on and off); `403` without `vehicles`; `409` stale `lock_version`. Cancel also removes the mark |
| Raise an Issue | `POST /occurrences/:id/issue` `{ reason }` | Only on a run that is done ("An issue can be raised on a completed run only"); holds the driver's pay. `422` "Driver pay for <Month YYYY> is confirmed. Reopen it in HR, Earnings first" once that month is confirmed; `422` "Say what the issue is" with no reason |
| Clear Issue | `DELETE /occurrences/:id/issue` | |
| Change the pick-up time: This Date Only | `PATCH /occurrences/:id/time` `{ scope: "today", start_time: "08:20", note, lock_version }` | Recurring trips, **shuttle runs and School Bus route runs** (a one-off trip shows Save, below). This run moves (`shift_minutes`, "Moved +20 min"); every stop moves by the same amount (`route_stops`, `route.stops`, the Driver app). The shuttle timetable / route plan times stay. The value `"today"` is kept: it means This Date Only. Changes on the same date add up and keep one `time_change` (V5-A2, below); optional `note` (≤ 500) saves the Why with the change, so the driver's notification carries it |
| Change the pick-up time: Save (one-off trip) / Every Run From [date] | `PATCH /occurrences/:id/time` `{ scope: "from_here", start_time: "07:45", lock_version }` | **Scheduler trips only.** See "Save Time" below. Shuttle runs: `422` "A shuttle's timetable is changed in the trip form"; School Bus route runs: `422` "School route times are set in School Bus" |
| Back to the usual time | `PATCH /occurrences/:id/time` `{ scope: "reset", lock_version }` | Back to the planned time (also the Undo of This Date Only). `422` "This run is at its usual time" when `shift_minutes` is 0. Deletes the `time_change` with its note and files |
| Why the Time Changed: save the note | `PATCH /occurrences/:id/time_note` `{ note }` | V5-A2. Blank clears it (`""`); ≤ 500 characters (`422`). No `lock_version` (the run itself does not change) |
| Why the Time Changed: attach | `POST /occurrences/:id/time_files` (multipart `file`) → `201` | Image, PDF, `.doc`, `.docx`; up to 5 MB each (`422`); up to 5 per change (`422` "Up to 5 files per time change"). One file per call: the HTML takes up to 3 at a time, send them one by one |
| Why the Time Changed: remove a file | `DELETE /occurrences/:id/time_files/:file_id` | Saves at once (no Save button) |
| Change Vehicle | Same as a drop: `move_preview` then `move` (section 3) | |
| Back to Regular Bus | `PATCH /occurrences/:id/regular_bus` | Drops a bus set by hand on this run |
| Assign External Vehicle | `POST /vehicles/external` (section 13), then `move` to it | |
| Replace | Section 9 (`occurrence_id`, `lock_version`) | Driver Unavailable, Vehicle Down, Crew Swap, Handover. The answer's `meta.occurrence.lock_version` is the run's new version |
| Send Notice | Section 12, prefilled with `trip_id` (or `school_id`) and the run's timing | |
| Share Tracking Link | `POST /occurrences/:id/tracking_link` → `201` | Section 16 |
| Parent Tracking Link / Copy Parent Link (recurring School Run only) | `POST /occurrences/:id/parent_link` → `201` | Section 16.1. Show only when the trip is a School Run with repeat days; label "Copy Parent Link" while the drawer's `parent_link` is set |
| Turn Off Parent Link | `DELETE /occurrences/:id/parent_link` → `204` | Section 16.1. Show only while `parent_link` is set; confirm first |
| Replace Driver (this run only) | `POST /replacements` `{ occurrence_id, replacement: { kind: "drv", driver_name, driver_phone } }` | Trip-only driver: name and phone for one run. The run must have a bus (`422` "This run has no bus to replace"). A later replacement on the run replaces it |
| Use Regular Driver | `DELETE /replacements/:id` `{ occurrence_id, lock_version }` (the id in `replacement` of the drawer) | The run goes back to the regular bus and driver. With `occurrence_id` it answers `200` `{ data: null, meta: { occurrence: { id, date, lock_version } } }` |
| Edit Trip | `GET /trips/:trip_id` → trip form (section 7) | |
| Delete trip | `DELETE /trips/:trip_id` | Future runs go; past runs stay |
| Create Dry Run | `POST /trips/:trip_id/dry_run` | Section 5.8. Not on School Bus route runs or dry runs |
| Copy Info, Street View, call buttons | Front end only | |

All of them answer with the drawer data of 5.1 (except the tracking and parent links, delete and the replacement calls). Every Run From is
refused on School Bus route runs ("School route times are set in School Bus") and shuttle runs ("A shuttle's timetable is
changed in the trip form").

**Why the Time Changed (V5-A2).** Show the block in the drawer while `time_change` is set (This Date Only; Every Run From /
Save never gets one). The note is optional but asked for: show the block open with "Why the Time Changed" while `note` is
null. Editing (note, attach, remove) only in Scheduler edit mode and only when the time could be changed: the three calls
answer the same `422`s as a time change ("This run is cancelled", "This run has started", "This run is part of a
handover…") and "This run is at its usual time" when there is no shift; read-only drawers show the note and files only.
The time change goes away (note and files deleted) with Back to the usual time, a This Date Only change back to the usual
time, and an Every Run From / Save (it drops the This Date Only changes of every run it moves). The driver gets the bell line + push "Time changed: <day>"
for every This Date Only change (any date in the horizon) with "Why: <note>" when the note was saved by then (send `note`
with the `time` call to have it in the push); a back-to-usual change rings the old "Trip changed" (today / tomorrow only).
All three answer the drawer data (§ 5.1).

**A cancelled run** (V8-A3) can be re-timed (This Date Only, Back to the usual time, Every Run From) and moved to another
bus (drag-and-drop / `move`) while it stays cancelled. Nobody is told while it is cancelled: no driver line, no Bus Change
Notice, no E9 / E11. Restore keeps what it has then. The drawer's `booking_trip_cancelled` (true / false) says the client
cancelled its booking trip.

**When a time change is refused** (`422`, all three scopes): "This run has
started" (its start time has passed, or the driver pressed Start), "This run is part of a handover. Remove the handover
first" (either part of a Handover During the Trip). Also "Pick a different time" and "This run does not run that day (…)".

**`lock_version` and `409`.** A run's `lock_version` goes up every time the run really changes: a drawer action, a drop,
and also a change made through its trip (Save Time `from_here`, Edit Trip, an assignment, a replacement, a calendar
change, and the driver ending (also Force End) or skipping the run in the Driver app). Runs a change leaves as they are keep their version. Every drawer action answers the drawer data with the new
`lock_version`: keep that value and send it with the next action. An action sent with an older value answers `409`
(`code: "conflict"`) and changes nothing; reload the drawer (`GET /occurrences/:id`) and let the person try again.
`from_here` changes the other runs it moves too, so drawers open on those runs get `409` on their next action. A run
completed by the clock (its end time passed) keeps its version. Leaving `lock_version` out skips the check.

**Save Time (`scope: "from_here"`).** A one-off trip (`recurring: false`) shows one **Save** button; a recurring trip shows
**This Date Only** and **Every Run From [date]**. What `from_here` does depends on the run:

| Run | Result |
| --- | --- |
| A one-off trip, or the first run of a recurring trip | The trip itself moves: its start and end and every stop time move by the same amount. The flight time stays. Any This Date Only shift on its runs is dropped, so the run shows the new time with `shift_minutes: 0` (no "Moved" label), and the trip form (`GET /trips/:id`) shows it too |
| A later run of a recurring trip | The trip is split from this date: this run and the later ones move, earlier runs keep the old time (a new version of the trip from this date, [7.1](#versions); `GET /trips/:id` keeps the time in force today, `?date=` gives the new one). This Date Only changes from this date on are dropped with their why (as the prototype), so every run from here shows the new time; earlier runs keep theirs. There is one change per date: a second change on the same date replaces it, and a change back to the time before it removes it (so an Undo leaves nothing behind) |

`422`: "Pick a different time", "This run has started", "Pick a time on the same day".

**Every Run From on a recurring trip keeps a route change** (as Edit Trip, [7.2](#when-to-tell)): it is in the answer's `trip.changes` (`waiting` / `told`). The
driver is told on the last working day before at 9:00 AM (now when that has passed). Tell Now / Change Time:
`PATCH /route_changes/:id/tell`. An Undo before the driver was told takes it away. **Save** on a one-off trip and This Date Only tell the driver at once, as before.

### 5.3 Passenger List (School Run)

`GET /occurrences/:id/passengers`

```json
{ "data": { "list": "AM13 route list Nov.pdf",
            "stops": [ { "name": "Bedok Court Main Gate", "time": "06:35",
                         "students": [ { "key": "2d9ea1b7-...", "name": "Lim Jia Hui", "class_name": "P3", "parent_name": "Mdm Lim",
                                         "phone": "91234567", "phone2": null, "phone2_name": null, "note": null, "status": "expected",
                                         "boarded_at": null, "alighted_at": null, "by": null, "at": null } ] } ] } }
```

- The list is the route list in force on that date (an earlier list for dates before an import's Apply From).
- Mark: `PATCH /occurrences/:id/passengers/:key` `{ "mark": "boarded" | "alighted" | "not_boarded" | "expected" }` → the whole
  list again (`expected` clears the mark).
- `status`: `expected` (not marked), `boarded`, `alighted`, `not_boarded` (not at the stop: show "Absent"), `not_boarding`
  (the driver marked them not riding today, before the trip). The Convoy Driver app writes the same marks; `by` is who
  marked (a user's name, or the driver's).

### 5.4 Stop photos (Stops section of the drawer)

| Action | Call |
| --- | --- |
| Add a photo | `POST /trips/:trip_id/stops/:stop_id/photos` (multipart `photo`) → `{ data: { id, url, thumb_url, ... } }` (max 3 per stop) |
| Remove a photo | `DELETE /trips/:trip_id/stops/:stop_id/photos/:id` |

The same photos show in the trip form.

### 5.5 Runs That Move Together (shuttles)

| Action | Call |
| --- | --- |
| Group runs | `POST /trips/:trip_id/run_groups` `{ "slots": ["d1r0|1", "d1r1|1"] }` → `201` `{ data: { group_key: "g4", slots } }`; under two slots → `422` "Pick two or more runs" |
| Ungroup | `DELETE /trips/:trip_id/run_groups/:id` (`id` = the number in `group_key`, `g4` → `4`) |

A slot key is `<run_key>|<slot_no>`, for example `d1r0|1` = Direction 1, first timing, vehicle 1.

### 5.6 No Fixed Bus

`PATCH /trips/:trip_id` `{ "trip": { "no_fixed_bus": true } }` — riders are not alerted about bus changes on this trip.

### 5.7 Undo / Redo (V4-C4)

There is no undo endpoint. The front end keeps the stack (last first, up to 20, this tab only) and undoes a change by
sending the **opposite call** with the `lock_version` the change answered. Redo sends the original call again with the
`lock_version` the undo answered. A `409` (`code: "conflict"`) means the run changed meanwhile (a colleague, another tab,
the driver): switch Undo / Redo off with "The Scheduler changed in the meantime" and reload; never retry without a version.
Any new change clears the Redo list.

Keep, for every run a change answers, `{ id, lock_version }` from that answer (drawer data, the `data` list of a move,
or `meta.occurrence` of a replacement call). Use the newest one you got from **your own** calls; a grid reload must not
refresh the versions held by the stack, or Undo would overwrite a colleague's change.

| Change | Answer carries | Undo (opposite call) |
| --- | --- | --- |
| Drop, `scope: "one"` (trip run) | `data: [runs]` | The run was on its regular bus before (no `vehicle_id` in `overridden_fields`): `PATCH /occurrences/:id/regular_bus` `{ lock_version }`. Otherwise `POST /occurrences/:id/move` `{ vehicle_id: <old bus or empty>, scope: "one", lock_version }` |
| Drop, `scope: "later"` (trip run) | `data: [runs]` | `POST /occurrences/:id/move` `{ vehicle_id: <old bus>, scope: "later", lock_version }` (same date: the assignment of that date is replaced). On a one-off trip or the first date of a series the trip's own bus changed: the same call puts it back |
| Drop, School Bus route `one` / `range` / `perm` | `data: [run]` | The same call with the old bus and the same dates (`one` / `range` back on the regular bus removes the replacement; `perm` on the same `starts_on` replaces that change) |
| Back to Regular Bus | drawer | `POST /occurrences/:id/move` `{ vehicle_id: <bus it had>, scope: "one", lock_version }` |
| Time: This Date Only | drawer | `PATCH /occurrences/:id/time` `{ scope: "reset", lock_version }` when the run had no shift before, else `{ scope: "today", start_time: <old time>, lock_version }` |
| Time: Every Run From / Save | drawer | `PATCH /occurrences/:id/time` `{ scope: "from_here", start_time: <old time>, lock_version }` |
| Back to the usual time | drawer | `PATCH /occurrences/:id/time` `{ scope: "today", start_time: <old time>, lock_version }` (the note and files were deleted by the reset and don't come back) |
| Cancel | drawer | `PATCH /occurrences/:id/restore` `{ lock_version }` |
| Restore | drawer | `PATCH /occurrences/:id/cancel` `{ lock_version, by_client: <as before> }` |
| Replace (drawer) | `meta.occurrence` | `DELETE /replacements/:id` `{ occurrence_id, lock_version }` |
| Use Regular Driver | `meta.occurrence` | `POST /replacements` `{ occurrence_id, lock_version, replacement: <the old replacement's fields> }` |
| Create Dry Run (§ 5.8) | `data` (the trip) + `meta.occurrences [{ id, date, key, lock_version }]` | `DELETE /trips/:id` of the dry run (`data.id`). Redo = `POST /trips/:source_id/dry_run` again with the same body (a new Trip ID) |

Not undone from the Scheduler (no undo in the HTML or not a Scheduler change): Force End Trip ("No undo"), Raise / Clear
an Issue, trip form saves, Delete trip, Assign page saves, Driver Away / Vehicle Down from the vehicle panel.

### 5.8 Create Dry Run (V4-D1)

A **Dry Run** is a one-off trip of kind `dry_run` where a driver learns a route (photos, where to wait, notes) or records
its times. It is a real bus on the road (Scheduler, Trips page, Live Map, Ops Control board, Trip History, Driver app),
but never money, clients or riders: no client price (`price` 0), no driver pay (`trip_value` 0), no operator cost
(`operator_cost` null), no passengers, and it is left out of client invoices, the Invoice Log, Operator Payments, driver
pay and bonuses, Vehicle P&L, Dashboard revenue / on-time widgets, the Client Portal, the Convoy App and Reports. Ops
Control raises no late / not-logged-in / not-started / no-show / early alerts on it (the driver picks the time before
the deadline); GPS alerts on a started dry run stay.

**Drawer button "Create Dry Run"**: show it on runs of one-off and recurring Scheduler trips (any trip kind except
`dry_run`); never on School Bus route runs (`school_route_id`) or dry runs.

`POST /trips/:id/dry_run` (`:id` = the run's `trip_id`)

```json
{ "date": "2026-11-05", "start_time": "10:30", "vehicle_id": 12, "goal": "learn", "photo_mode": "missing",
  "due_at": "2026-11-06T18:00:00+08:00", "note": "Take a photo of where to wait" }
```

| Field | Default | Notes |
| --- | --- | --- |
| `date` | tomorrow | Today or later (`422` "Pick today or a later date"). Beyond the horizon there is no run yet (made when the day comes) |
| `start_time` | the trip's | "HH:MM". It lasts as long as the trip (a shuttle: its first Direction 1 run) |
| `vehicle_id` | none | Own or managed bus; empty = Unassigned Trips. An external operator's bus is `422` "A dry run goes on our own bus or a managed bus". The driver is that bus's driver on the date, as for every run (show it under the picker from the grid) |
| `goal` | `learn` | Main Purpose: `learn` Learn the Route, `time` Record the Times |
| `photo_mode` | `missing` | Stop Photos: `missing` = stops whose stop on the trip has no photo; `all` = every stop; `none`. Waypoints (`use: via`) are never asked |
| `due_at` | null | Must Be Done By (optional, ISO time, later than now). The card still sits at the start time |
| `note` | null | Note to the Driver, up to 1000 characters |

It copies the trip's Direction 1 stops (name, use, address, pin, driver note, Street View; times moved to the new start;
a shuttle takes its first run's times) and route pins. Not copied: client, site, prices, pay, operator budget, standby,
passengers, students, photos, attachments, notes. The new trip gets its own Trip ID and the title "Dry Run: <trip title>".

`201` → `{ data: <the dry run, as GET /trips/:id>, meta: { occurrences: [{ id, date, key, lock_version }] } }`.
`422` "A dry run can't be made from another dry run"; `404` for a deleted trip. Undo: § 5.7.

**The `dry_run` block** (on every Scheduler run, `GET /occurrences/:id`, and the full trip as `trip.dry_run`; `null` on
other kinds):

```json
"dry_run": {
  "goal": "learn", "goal_name": "Learn the Route", "photo_mode": "missing",
  "due_at": "2026-11-06T18:00:00.000+08:00", "note": "Take a photo of where to wait",
  "photo_stops": [ { "id": 177, "position": 1, "name": "Alexandra Road" } ],
  "source": { "trip_id": 75, "trip_no": "TID133122", "title": "MBC Charter", "discarded": false },
  "briefed_at": null, "done_at": null, "results_updated_at": null
}
```

- Card: grey, hatched, grey edge, the explore icon (`kind == "dry_run"`); `client_id` / `client_name` are `null` unless
  the dry run was made in New Trip with a client for reference. Drawer info strip: "Copies <source.title> (<source.trip_no>)",
  the purpose, the stops where photos are asked (`photo_stops`), the deadline and the note. `source` is `null` for New
  Trip > Dry Run; `discarded: true` when that trip was deleted since.
- `briefed_at`, `done_at`, `results_updated_at`: filled by the Driver app (V4-D2; null until then).
- Each stop of a dry run also has `photo_asked` (bool) and `source_stop_id` (the trip stop it was copied from).

**New Trip > Dry Run** (a route that does not exist yet): the normal `POST /trips` with `kind: "dry_run"` and
`dry_run_attributes: { goal, photo_mode, due_at, note }` (all optional: `learn`, `missing`). The client is optional (for
reference); hide the Revenue, Main Contractor and Cost cards (`price`, `trip_value`, `operator_cost`, `pax`, luggage,
meet and greet are saved as 0 / off whatever is sent). Title defaults to "Dry Run". One stop is enough. Photos are asked
at the stops that have no photo of their own (with `missing`), worked out again on each save until the driver has been
briefed. Refused: repeat days ("A dry run is a one-off trip: it has no repeat days"), students on a stop ("A dry run has
no passengers"), changing the kind of an existing trip to or from `dry_run`. Edit with `PATCH /trips/:id` (send
`dry_run_attributes` to change the purpose, photos, deadline or note).

---

## 6. Vehicle panel

Clicking a vehicle name opens the panel.

| Item | Call |
| --- | --- |
| Vehicle details, driver | From the grid's `vehicles` row, or `GET /vehicles/:id` |
| Replacements on this vehicle | `GET /replacements?vehicle_id=` |
| Driver Away | `POST /replacements` with `kind: "drv", scope: "range"` (section 9) |
| Vehicle Down | `POST /replacements` with `kind: "veh", scope: "range"` (section 9) |
| Edit / remove a listed replacement | `PATCH` / `DELETE /replacements/:id` |
| Edit Vehicle | Section 14 |

---

## 7. Trip form

### 7.1 Open

- New trip: start empty (front end), optionally prefilled from the empty slot or from Fill from Message (7.8).
- List: `GET /trips?kind=&client_id=&vehicle_id=&from=&to=&q=&page=&limit=` → `{ data: [trip rows], meta: { page, limit, count, pages } }`, newest start date first. `kind` as in `GET /occurrences/list`; `vehicle_id` = trips with that bus in a slot; `from` + `to` (both) = trips that may run in the range; `q` searches title, client, label and the Trip ID. A row is `{ id, kind, kind_name, title, label, trip_no, trip_id, starts_on, ends_on, end_mode, days, repeat_text, start_time, end_time, ends_next_day, vehicles_count, pax, price, client_id, client_name, route_text, is_return, pair_id, lock_version }`; the whole trip is below.
- Edit: `GET /trips/:id` → the whole trip:

```json
{ "data": {
  "id": 8, "trip_no": 100035, "trip_id": "TID100035", "kind": "corporate_shuttle", "kind_name": "Corporate Shuttle",
  "title": "MBC Campus Shuttle", "label": null, "client_id": 2, "client_name": "Google Asia Pacific", "client_site_id": null,
  "starts_on": "2026-09-07", "start_time": "07:45", "end_time": "08:00", "ends_next_day": false, "days": [1,2,3,4,5],
  "end_mode": "never", "ends_on": null, "occurrence_count": null, "repeat_text": "Every weekday",
  "skip_public_holidays": true, "calendar_id": 2, "pax": 0, "vehicles_count": 2, "vehicles_required_text": "2 x 23-seater",
  "stops": [ { "id": 14, "direction": 1, "position": 0, "name": "Labrador Park MRT Exit A", "use": "pu", "address": null,
               "lat": "1.2722", "lng": "103.8026", "driver_note": "Park in the Exit A bus bay", "rider_note": "Exit A, across the road from the bus stop", "return_name": null,
               "street_view_url": null, "client_site_id": null, "scheduled_time": null, "vias": [ { "lat": 1.27, "lng": 103.8 } ],
               "photos": [], "students": [] } ],
  "vehicle_requirements": [ { "id": 8, "vehicle_type_id": 5, "count": 2, "label": "2 x 23-seater" } ],
  "vehicle_slots": [ { "id": 1, "slot_no": 1, "vehicle_id": 14, "plate": "PC8841T", "price": null } ],
  "standby": { "id": 2, "same": false, "location": "Labrador Park bus bay", "minutes": 10, "lat": "1.2725", "lng": "103.8021",
               "address": null, "note": null, "street_view_url": null, "report_time": "07:35", "at_first_point": false, "photos": [] },
  "runs": [ { "id": 1, "key": "d1r0", "direction": 1, "position": 0, "start_time": "07:45", "end_time": "08:00",
              "times": ["07:45", "07:52", "08:00"], "trip_value": null, "standby_needed": true,
              "slots": [ { "id": 1, "key": "d1r0|1", "slot_no": 1, "vehicle_id": 14, "plate": "PC8841T", "unassigned": false, "group_key": "g1" } ] } ],
  "price_table": [ { "row": "d1", "col": "all", "amount": "9600.0" } ],
  "attachments": [ { "id": 3, "url": "...", "name": "itinerary.pdf", "size": 52000, "content_type": "application/pdf", "created_at": "..." } ],
  "pair": null, "pair_id": null, "is_return": false, "lock_version": 0,
  "version": { "from": "2026-09-07", "until": "2027-01-10", "one_day": false, "changes_on": "2027-01-11" },
  "...": "every other field of the tables in 7.3"
} }
```

<a id="versions"></a>**Versions (V9-R2).** A repeating trip can have a change that starts on a date, or is for one date only. The times,
days, stops, students, timings, vehicles, notes and prices belong to a version; the client, name, guest, billing and the end of
the series are the same on every date.

- `GET /trips/:id` gives the version in force today (the first one before the trip starts); `GET /trips/:id?date=2027-01-13` the trip as it
  runs on that date. Open the trip form from a run with that run's date, so it shows that run's version. The drawer's `trip` is already the run's own version.
- `version`: `from`, `until` (`null` = as long as the trip runs), `one_day`, `changes_on` = the first later change (`null` = none): the
  form can say "Changes again from Mon 11/1/2027".
- `id` of a stop and of a run (timing) is the **same in every version**. The other rows' ids (students, photos, vehicle slots, vehicle
  requirements, run slots) are the version's own; a save takes the ids of the version the form was opened on.
- `PATCH /trips/:id` with `from` changes the trip from that date on, or on that date only (`one_day`), see [Which Days](#which-days). Without
  `from` it changes the trip **from today on**. Runs before keep what they were. A run on the road gets the new stops, never
  another time or bus. A price, vehicle, attendant or map pin changed alone reaches every date still to run, later versions too.
- `POST /trips/:trip_id/run_groups` takes `date` (optional): the day the timetable is read on (default today).

### 7.2 Save

| Action | Call |
| --- | --- |
| Create | `POST /trips` `{ "trip": { ... }, "return_trip": { ... } }` → `201` `{ data: trip, meta: { return_trip: trip or null } }` |
| Save changes | `PATCH /trips/:id` `{ "from": "2027-02-10", "one_day": false, "trip": { ..., "lock_version": 0 } }` → `200` `{ data: trip, meta: { from, until, one_day, every_date, contact } }`, see [Which Days](#which-days) |
| Delete | `DELETE /trips/:id` → `204` |

<a id="which-days"></a>**Which Days (V9-C1), repeating trips.** `from` and `one_day` sit next to `trip`, not inside it.

| Picked | Send | Result |
| --- | --- | --- |
| From Date | `from` | Every run from that date on. Runs before stay as they were |
| One Day | `from`, `one_day: true` | That date only; the day after is as before |

- The bus of the day and cancelled dates stay on their dates. The Trip ID stays. A monthly price, commission or operator cost is still charged once.
- Only the price, client, vehicles or other office details changed: there is no date; every date still to run changes, whatever `from` says
  (`meta.every_date: true`). In a mixed edit (a new time and a new guest) the office details also change on every date; the price starts with the new time.
- `meta`: `from` = the first run with the change (the date picked may be a Saturday), `until` = the last date it covers: a later change already saved
  stays, so say "until 9 Feb" (= the end of the series when nothing follows, `null` when it never ends), `one_day`, `every_date`.
- `data` is the trip as it runs from that date.
- Start the date picker on the date the trip was opened on when that is after today, else on its next run; the earliest date is today.
- A trip that runs once has no Which Days. `from` on it is ignored.

`422` with `fields`: `from` "Tue 2/2/2027 has passed. Pick today or a later date", "The trip does not run on …. Pick a day it runs" (One Day),
"The trip ends on …. Pick that date or an earlier one"; `one_day` "The days a trip runs on change from a date on, not for one day. Pick From Date",
"The end of the series is not a change for one day. Pick From Date, or leave the end as it was" (One Day with another `end_mode`, `ends_on` or `occurrence_count`; sending the end the trip has is fine),
"The start of the series is not a change for one day. Pick From Date, or leave the start as it was" (One Day with another `starts_on`: send the `starts_on` of the trip, not the date picked, or leave it out),
"This trip runs once, so its changes have no From Date or One Day. Save it without a date" (also `from`, when a repeating trip is made a one-off).

<a id="changes-box"></a>**Changes box (V9-C2).** `POST /trips/:id/changes_preview` takes the body of the save (`from`, `one_day`, `trip`) + `opened_on` (the date
the trip was opened on). Nothing is saved, and the form may be incomplete. Call it when the person stops typing (300 ms); hide the box while `changes` is empty.

```json
{ "data": {
  "changes": [ { "kind": "time", "text": "Start 7:10 AM", "was": "7:15 AM", "note": "5 min earlier" },
               { "kind": "stop_moved", "text": "Blk 415", "was": "Blk 412", "note": "Stop moved" },
               { "kind": "joins", "text": "Ivy Tan P1", "was": null, "note": "New student, Blk 230" } ],
  "which_days": { "from": "2027-02-10", "one_day": false, "min": "2027-02-03", "default_from": "2027-02-04", "one_day_allowed": true,
                  "first_run": "2027-02-10", "until": "2027-03-31", "back_on": null, "error": null },
  "tell": { "before": "2027-02-10T07:10:00.000+08:00", "last_working_day_at": "2027-02-09T09:00:00.000+08:00", "at_once": false,
            "driver": { "count": 1, "names": [ "Ahmad bin Rahman" ] }, "others": { "who": "parents", "families": 2, "messaged": false } },
  "every_date_fields": [ "requestor_name" ]
} }
```

- `changes`: `text`, `was` (struck through, `null` = nothing old), `note`; times are in the company's Time Format, show them as they are. `kind` picks the icon:
  `date` `days` `time` `hours` `run` `run_times` `run_added` `run_removed` `stop_moved` `stop_added` `stop_removed` `return_stops` `order` `joins` `moves` `leaves`
  `standby` `flight` `notes`. Never price, client or vehicles.
- `which_days`: `null` for a trip that runs once. Without `from` in the body it answers for `default_from`. `one_day_allowed: false` = the days it runs on or the start / end of the series changed, From Date only.
  `back_on` = "Back to normal on ..." (One Day). `error` `{ field, message }` = why the date cannot be used: show it in red (the save would answer the same as a `422`).
- `tell`: `last_working_day_at` = the choice "Tue 9 Feb, 9:00 AM" (`null` = it has passed: leave it out, start on Now); a picked time must be after now and before
  `before`. `at_once: true` = a run is on the road and follows the new route: its driver is told now, whatever is picked. `driver.count` 0 = no driver yet, nobody to
  tell. `others`: `null` = nobody else is concerned; `who` `parents` (`families` = one per family) or `riders`; `messaged: false` = School Run parents: counted
  only, Convoy cannot message them yet.
- `every_date_fields`: office fields in the edit; they change on every date, also beside a dated change.

<a id="when-to-tell"></a>**When to Tell Them (V9-R3).** `tell` next to `trip` in the save:
`{ "driver_mode": "now" | "at", "driver_at": ISO time, "others_mode": "now" | "at" | "none", "others_at": ISO time }`. The last working day = `at` with `last_working_day_at`.
Left out: the driver on the last working day before (weekends and public holidays skipped) at 9:00 AM, now when that has passed; the others now. `422`
`tell.driver_at` / `tell.others_at` "Pick a time to tell the driver, after now and before the change"; `tell.driver_mode` / `tell.others_mode` `not_in_list`.

`meta.route_change` of the save, and `changes` (newest first, up to 10) in `GET /trips/:id` and in the drawer's `trip`:

```json
{ "id": 7, "source": "trip_edit", "from": "2027-02-10", "one_day": false, "show_until": "2027-02-17", "created_at": "...", "by": { "id": 2, "name": "Marcus Lim" },
  "changes": [ { "kind": "time", "text": "Start 7:10 AM", "was": "7:15 AM", "note": "5 min earlier" } ],
  "driver": { "state": "waiting", "at": "2027-02-09T09:00:00.000+08:00", "count": 0, "names": [] },
  "others": { "who": "riders", "state": "told", "at": "2027-02-03T12:00:00.000+08:00", "families": null, "count": 14 } }
```

- Trip details show the first of `changes` while the run's date is on or after `from` and today is on or before `show_until`: "Changed from Wed 10 Feb" / "Changed on ..." (`one_day`).
- `driver.state`: `waiting` (`at` = when), `told` (`at`, `count`, `names`), `no_driver`. `others` `null` = nobody else; `others.state`: `waiting`, `told` (`count` = people
  messaged), `not_told` (Do Not Tell), `recorded` (School Run parents: nobody is messaged).
- **Tell Now / Change Time** (while a side is `waiting`): `PATCH /route_changes/:id/tell` `{ "tell": { "driver_mode": "now" } }` or `{ "tell": { "others_at": "..." } }` → the change.
  `422` `not_waiting` when it was told already. Read-only users: `403`.
- **Edits before the driver was told are one change:** a second save from the same date adds to the first (its `changes` = the difference with how the trip was before
  the first), and putting everything back removes it (`route_change: null`). Another date, or after the driver was told, is a new change.
- `route_change: null` = nothing the people on the bus need to hear about.

<a id="route-changes-dialog"></a>**Route Changes dialog, Mark as Told (V9-D2).** `GET /route_changes/:id` (from the bell, Live Ops and School Live Ops; also usable from the trip's `changes`):

```json
{ "id": 7, "title": "St. Stephen's PM", "from": "2027-01-04", "one_day": false, "client": { "id": 4, "name": "St. Stephen's School" }, "by": { "id": 2, "name": "Marcus Lim" },
  "at": "2026-12-28T14:50:00.000+08:00", "tell_driver_at": "2026-12-28T14:50:00.000+08:00", "summary": "2 new students, 1 leaves, new times",
  "changes": [ { "kind": "time", "text": "Start 12:55 PM", "was": "1:00 PM", "note": "5 min earlier" } ],
  "trips": [ { "trip_id": 9121, "date": "2027-01-04", "start_time": "12:55", "trip_label": "TID260921",
               "driver": { "kind": "own", "id": 5, "name": "Ahmad bin Rahman", "phone": "+6591234567" }, "plate": "PC8812K",
               "state": "not_seen", "seen_at": null, "told_at": null, "told_by": null, "late": true, "can_tell": true } ],
  "late": 1 }
```

- `trips`: the first run of each driver with the change (one row; more when two buses run it). `trip_id` = the run id. A driver put on the run later needs their own Got It.
- `state`: `seen` (Got It, `seen_at`), `told` (`told_at`, `told_by { id, name }`), `not_seen`, `waiting` (the driver is told at `tell_driver_at`). `late: true` = being chased now:
  from 5:00 PM the day before (at once when told later than that) until the trip starts. Header "From `from` | `client.name`". Hint: `late` > 0 "Call the driver. If they
  know the changes, mark it as told.", else "Nothing to do."
- One change = one trip or route: a morning and an afternoon trip open two dialogs (the prototype drew them in one).
- **Mark as Told:** `POST /route_changes/:id/told` `{ "trip_id": 9121 }` (left out = every driver who has not seen it) → the dialog again. Show it when a row has `can_tell`. Again = nothing
  changes. `422` `not_sent` while the driver was not sent it yet (use Tell Now). Convoy Admin: `403`. The driver's own card stays until they tap Got It.
- The driver no longer gets "Trip changed" at once for a run whose change waits; a new bus or driver is still told at once.

`return_trip` (Two-Way Trip, new Ad Hoc / Charter only): `{ start_time, end_time, stops_attributes (with their own vias),
vehicle_slots_attributes, standby_attributes, return_billing }`. The rest is copied from the outbound trip; the return is
titled "… (Return)" and the two trips point at each other (`pair_id`).

`return_billing` is `two_way` | `one_way`. The server works it out itself when
every stop has a pin: `two_way` while every stop on the way back is within 200 m of a stop on the way there, else `one_way`.
The form's value is used only when a stop on the way back has no lat/lng (or the outbound trip has no pinned stop yet).
Send it anyway: it is the fallback.

Every stop answers `return_name` (its label on the way back, `null` when not set), on Create, Save and the trip read.

Validation messages follow the trip form: "Pick the client", "Enter the pick-up point", "Enter the drop-off point",
"Enter how many vehicles are needed", "End time must be different from the start time", "Hours must be greater than 0",
"Wait minutes must be entered for an arrival", "The return starts before the outbound trip ends"...

`driver.photo` (grid vehicle rows, run rows and the drawer) is the driver's thumbnail link (`/api/v1/downloads/:token`), `null`
when the driver has no photo or is a replacement / external driver typed by name. `client_name` is on every run row. `route_stops` is the run's stops in travel order, `[{ name, address, use, time }]` (`use` = `pu` / `do` / `both` / `via`; `time` = "HH:MM" or `null`: the run's time at the stop, moved with a This Date Only change (School Bus route runs too); `null` on a handover's second part): build "A > +N > B" from them with the prototype's `street(name, address)` / `routeSum` (`format.js`) and the hover card list. On a corporate shuttle's way-back run (direction 2) without separate return stops, the way-there stops come in reverse with `use` swapped (`pu` ⇄ `do`; `both` / `via` unchanged) and `name` = the stop's `return_name` when set, else its `name`; with separate return stops they are listed as entered. School Bus route runs list their stops as `{ name, address: null, use, time, riders }` with the school last (AM, `use: "do"`) or first (PM, `use: "pu"`, `riders: null`, with the school's `address`). `route_text` stays as it was.

**Next Trip ID preview:** `GET /trips/next_number` → `{ "data": { "trip_id": "TID100731" } }` for the New Trip header. It
reserves nothing (the number is taken when the trip is saved) so another save can take it first; show it as informational
and read the real `trip_id` from the create answer. Same permission as creating a trip.

### 7.3 Trip fields (`trip`)

**All kinds**

| Field | Type | Description |
| --- | --- | --- |
| `kind` | string | `ad_hoc` (Ad Hoc / Charter), `corporate_shuttle`, `airport_transfer`, `disposal`, `school_run`, `dry_run` (Dry Run, [§ 5.8](#58-create-dry-run-v4-d1)) |
| `client_id` | id | Managed Client (required) |
| `client_site_id` | id | Site of the client (when it has sites) |
| `title` | string | Trip Name (optional: empty = a shuttle's `route_label`, else the Service For customer when sub-contracted, else the client) |
| `label` | string | Trip Label (sign on the bus). Not shown for a Corporate Shuttle: its `route_label` is the sign (V4-B4) |
| `starts_on` | date | Trip date (first date of a series) |
| `start_time`, `end_time` | HH:MM | Shuttles and School Runs: worked out by the server from their timetable / stops |
| `days` | int[] | Recurring: weekdays, `0` = Sunday … `6` = Saturday. Empty = one-off |
| `end_mode` | string | Recurring: `never`, `date` (`ends_on`), `count` (`occurrence_count`; the server works out `ends_on`) |
| `skip_public_holidays` | bool | `false` = Run on Public Holidays |
| `calendar_id` | id | Calendar the series follows (section 10) |
| `pax` | int | Passengers. Corporate Shuttle: no Passengers field, the server saves `0` (V4-B4) |
| `luggage_on`, `luggage_cabin`, `luggage_medium`, `luggage_large`, `luggage_extra_large`, `luggage_oversized` | bool / int | Luggage by size |
| `vehicles_count` | int | Vehicles (1–20) |
| `requestor_name`, `requestor_email`, `requestor_phone` | string | Requestor |
| `guest_is_requestor`, `guest_name`, `guest_phone` | bool / string | Guest on the day |
| `notes`, `business_unit`, `project`, `booking_ref` | string | |
| `price` | decimal | Client Price |
| `price_per` | string | `route` (whole route, shared over vehicles) or `vehicle` |
| `price_set` | string | Each Vehicle: `same` or `each` (then `vehicle_slots_attributes[].price`) |
| `price_basis` | string | `trip` (per trip / run), `day`, `month` |
| `hourly_rate` | bool | Disposal: price is per hour |
| `trip_value`, `trip_value_mode`, `trip_value_rounding` | | Cost card "If Your Own Bus Runs It: Driver Pay": driver trip value; mode `trips` / `hours`, rounding `up` / `down` |
| `operator_cost` | decimal | Cost card "If You Subcontract It: **Operator Budget**" (≥ 0, empty = none). See *Operator Budget* below (V4-B4) |
| `operator_cost_basis` | string | What the budget is per. Corporate Shuttle: `run` (default), `day`, `month` (anything else → `422`). A recurring trip of another kind: `trip` (default), `day`, `month`. A one-off is always `trip`; a Disposal with `hourly_rate` always `hour` (the server replaces other values) |
| `operator_cost_way` | string | Two-way trips only: `one` or `both` (the budget is for one way, or both ways together). Default: shuttle `both`, others `one` (V7-G3) |
| `operator_cancel_rule` | string | If the client cancels a run: `done` (pay runs done) / `full` |
| `subcontracted` | bool | We Are the Sub-Contractor (default true for a Transport Company client) |
| `client_end_customer_id`, `service_for` | id / string | End Customer: an id from `GET /clients/:client_id/end_customers` (must be on the trip client's list), or typed text |
| `contractor_contact_name`, `contractor_contact_phone`, `require_contractor_app`, `partner_app_id` | | Main contractor contact; Which App (V4-B3: [trips.md](trips.md#contacts-and-partner-app-on-the-trip-v4-b3)) |
| `lock_version` | int | Send back on update |

**Airport Transfer**: `airport_direction` (`arrival` / `departure`), `flight_number`, `flight_time` (HH:MM),
`flight_city` (optional, 80 characters: where an arrival flies in from / a departure flies to; the Driver app shows "From
Sydney" / "Flight to London"), `terminal`, `wait_minutes` (arrival, > 0), `meet_and_greet`, `signboard_name`, `meet_and_greet_fee`.

**Disposal**: `hours` (end time = start + hours), `hourly_rate`.

**Corporate Shuttle**: `shuttle_return` (Direction 2), `shuttle_separate_return` (Different Stops on Return), `price_by`
(`all`, `direction`, `run`), `trip_value_per` (`run` / `day`), `trip_value_return`, `route_tags` (list or "Campus, Staff"),
`approved_riders_only`, `seat_reservation`, `head_count`, `no_fixed_bus`, `runs_attributes`, `price_table`.
`head_count` is kept on a **Corporate Shuttle** only; the server saves `false` for every other kind (Ad Hoc / Charter, Airport
Transfer, Disposal: the form has no count option; School Run: counted by the Driver app when it has no name list).

**Route Label and Colour** (V3 G1, Corporate Shuttle only; the box above Route Tags): `route_label` (**required** since V4-B4:
empty → `422` "Enter the Route Label"; up to 32 characters, spaces at the ends trimmed on save; it is the shuttle's one label and
its name when Trip Name is empty) and `route_color` (hex, one of the 10 swatches below; omitted → Teal). Other kinds ignore both:
the server saves `null` (no error). A label over 32 characters or a colour outside the list → `422`. Both come back on the trip
with `route_text_color` (the chip's text: `#212121` on Yellow, `#FFFFFF` on the rest; `null` when the trip has no colour).
**One route colour (V4-B4):** the old trip `color` field is gone (not accepted, not returned). The Scheduler run's `color` is the
shuttle's `route_color` (the stripe along the top of its cards), `null` for every other run.

| Swatch | Teal | Blue | Purple | Orange | Green | Red | Pink | Yellow | Slate | Black |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `route_color` | `#007A80` | `#3267D6` | `#7B4BC0` | `#C25E00` | `#1E8E3E` | `#D93025` | `#AD1457` | `#F9AB00` | `#5F6B70` | `#212121` |

Preview chip: text = `route_label` (older shuttles saved before it was required may have none: show the trip title);
background `route_color`; text colour `route_text_color`.

**Operator Budget (V4-B4, V7-G3).** `operator_cost` (the amount as typed) + `operator_cost_basis` + `operator_cost_way` is a
budget, never paid by itself. It is for each vehicle. Return `operator_cost` / basis / way unchanged in the form: the server
does the spreading.
- **Budget Is For**: shuttle Each Run `run` / A Day `day` / A Month `month`; other recurring trips Each Trip `trip` / A Day /
  A Month; one-off Each Trip only; Disposal with `hourly_rate` per hour (no Covers choice).
- **Covers** (`operator_cost_way`): show it for a two-way trip only (a shuttle with `shuttle_return`, not on Each Run; another
  trip with a return, `pair_id`). Ignored otherwise. A new trip's return copies the outbound's amount, basis and way; editing
  one of the two later does not change the other, so send the change to both.
- **Run cost** (a run on an operator's bus with no agreed pay gets it as `operator_cost`; Operator Payments pays that):

  | Trip | Basis | Each run's `operator_cost` |
  | --- | --- | --- |
  | Not a shuttle | `trip`, `day` | the amount; halved when `both` on a two-way trip |
  | Not a shuttle, recurring | `month` | amount ÷ service days, then halved for `both`. Service days = the trip's running days (weekdays, calendar, public holidays) in the first full month from `starts_on`; the same figure for every run, so longer months cost a little more |
  | Disposal with `hourly_rate` | `hour` | amount × the run's hours (S$40/h × 4 h = S$160) |
  | Shuttle | `run` | the amount |
  | Shuttle | `day`, `month` | none: pre-fill only; Operator Payments shows "Set the cost" until pay is agreed (or the operator's own cost per trip, when set) |

- The same budget pre-fills Agreed Pay (`data.budget`, section 8) and the drop dialog's cost (`move_preview.cost`,
  `source: trip`).

**Ad Hoc / Charter: Set times at each stop and the end time (V4-B4, V8-C2).** Ad Hoc / Charter only (Disposal ends by its
hours, a shuttle by its timetable, a School Run by its stops; for those `stop_times_set` is `false` and `end_source` `null`).

| Field | Type | Description |
| --- | --- | --- |
| `stop_times_set` | boolean | Set times at each stop is on. `false` clears every stop time. Not sent (an older form) and a stop has a time → turned on |
| `end_source` | string \| null | Where `end_time` came from: `set` (the drop-off time the user set; written by the server), `road` (road time + 10 min boarding + 5 min per stop in between, worked out by the form), `guess` (rough guess: 45 min + 15 per stop in between, a stop not on the map). `null` = not known (older trips) |

- **Stop 1's time is Start** (one value): a stop 1 with no time takes `start_time`; a changed `start_time` (stop 1 unchanged)
  moves stop 1; otherwise stop 1's time is the start. The old "Enter the time at the pick-up point" error is gone.
- **A drop-off time set is the end** and wins over the `end_time` sent: `end_time` = that time, `end_source: set`. The drawer,
  Live Ops, the Driver app and the Portal / App read the run's end, which follows it. Clearing the drop-off time drops a
  left-over `set` (send `road` / `guess` with the new `end_time`); sending `end_source: set` with no drop-off time is `422`
  `end_source` / `drop_off_time_needed`.
- Stops in between may be left without a time. Past midnight: a time 12 hours or more before the one before is the next day
  (23:30 → 00:15 ends 00:15, `ends_next_day: true`).
- **Order** (B7 shape, one row per stop): each time must be **after** the time before it (the same time is refused too):
  `422` field `stops_attributes[1].scheduled_time`, code `stop_time_order`, "Stop 2 is at 07:50, not after stop 1 at 08:00.
  Change one of the times" (stop numbers count every stop on the route, the earlier one is the last stop with a time).
  "The stop times run over 24 hours from the pick-up. Check the times" (field `stops`).
- The return of a two-way trip has its own `return_trip.stop_times_set` / `end_source`. Runs list each stop's own time
  (`route_stops[].time`). A booking approved into a trip starts with `end_source: guess` (an hour after the start).

**Stop places and notes (V8-R3, V8-C1).** Every stop (and the standby area, 7.10) keeps:

| Field | Type | Description |
| --- | --- | --- |
| `name` | string | What people call the stop. Renaming never moves the pin |
| `lat`, `lng` | decimal | The exact spot where the bus stops (Adjust Pin). Both or neither (`422` on `lat`) |
| `place` | object \| null | The place picked from the search: `{ name, lat, lng, address }`; Reset Pin puts `lat` / `lng` back to `place.lat` / `place.lng`. `null` / `{}` = none (the name was emptied, or a name that is not on the map). Half a place is `422` on `place` |
| `address` | string | The line under the name |
| `address_by_hand` | boolean | The address was typed: moving the pin does not refill it (only Fill Address from Pin does) |
| `driver_note`, `rider_note`, `notes_split` | | One note for the driver and riders (`notes_split: false`: the server saves `driver_note` in both; send the one note as `driver_note`), or two (`notes_split: true`). Going back to one note keeps `driver_note` (`rider_note` when the driver's is empty): ask first, as the form does. Not sent: a new stop whose notes differ (a driver note only) is split, so a driver's note never reaches riders |

The server never looks a stop up again by its name once it has a pin: approving a booking copies the spot, place, address
and `address_by_hand`; Import Route List keeps the spot, place, address and Street View of a stop already on the trip under
the same name; Fill from Message only gives names (the form searches them).

**School Run**: `direction` (`to_school` / `home`; required, never guessed from the time of day; replaces `session`), `paid_months_mode` (`all`, `some`, `part`), `unpaid_months` (int[] 1–12),
`unpaid_month_share` (% for `part`), `charge_no_school_days`. Read only: `school_time_estimated`, `route_list_name`, `route_list_imported_at`.

### 7.4 Nested lists (send the whole list; existing rows with `id`, `_destroy: true` to remove)

| Key | Item fields |
| --- | --- |
| `stops_attributes` | `id, direction (1, or 2 = return stops), position (0..), name, return_name, use (pu / do / both / via), address, lat, lng, place { name, lat, lng, address }, address_by_hand, driver_note, rider_note, notes_split, street_view_url, client_site_id, scheduled_time, vias [{ lat, lng }], _destroy, photos_attributes [{ id, photo, position, _destroy }], students_attributes [{ id, position, name, class_name, parent_name, phone, phone2, phone2_name, note, _destroy }]` |
| `vehicle_requirements_attributes` | `id, vehicle_type_id, count, _destroy` |
| `vehicle_slots_attributes` | `id, slot_no (1..vehicles_count), vehicle_id (empty = unassigned), price (when price_set each), _destroy` |
| `standby_attributes` | `id, same, location, minutes, lat, lng, place { name, lat, lng, address }, address_by_hand, address, note (one note, the driver's), street_view_url, _destroy, photos_attributes [...]` (see 7.10; `same: true` clears the place fields) |
| `attachments_attributes` | `id, file, _destroy` (max 10) |
| `runs_attributes` (shuttles) | `id, direction, position, times[], trip_value, standby_needed, _destroy, slots_attributes [{ id, slot_no, vehicle_id, unassigned, group_key, _destroy }]` |
| `price_table` (shuttles) | `[{ row, col, amount }]`, replaces the whole table |

**Route path (waypoints, V7-R6).** `vias` on a stop = the road pins dragged between this stop and the next one of the same
direction, in travel order (`[]` = the road the router picks; send `[]` for Reset Path; up to 25; omit the key to keep them).
The last stop never has any. A shuttle's way back over the way-there stops (no separate return) has no pins of its own;
a separate return's direction-2 stops carry theirs. When a save changes a leg (a stop's `lat` / `lng` moves, or a stop is
added, removed or reordered), the pins of each changed leg (the stop's own and the stop before it) are cleared, unless the same save
sends different `vias` for that stop (the user dragged a new path after moving the pin). The Driver app route and the
Parent Tracking Link line use the same pins.

- Stops can be reordered in one save (positions swap freely).
- Shuttle `times`: one per stop **in travel order of the run's direction**: Direction 1 = the direction-1 stops;
  Direction 2 = the direction-2 stops when `shuttle_separate_return`, else the direction-1 stops reversed. `""` = the run does not stop there.
  Errors: "Direction 1, run 1: enter the time at the first stop", "… each stop time must be later than the one before".
- `group_key` on run slots: any text ("am", "g1"); slots sharing a key become one group.
- `price_table` rows: `all`, `d1`, `d2`, or a run key `d1r0`; cols: `all` (whole route) or `"1".."N"` (vehicle).
  Changing Price Is For / Price By while keeping the total is done in the front end before saving.
- School Run stops: AM = pick-ups then the school last; PM = the school first, then drop-offs. Give the school's time if known;
  otherwise the end is estimated (send your road-time estimate as `end_time`, else last pick-up + 10 min).

### 7.5 Attachments

| Action | Call |
| --- | --- |
| Add (saved trip) | `POST /trips/:trip_id/attachments` (multipart `file`) |
| Remove | `DELETE /trips/:trip_id/attachments/:id` |
| On a new trip | `trip[attachments_attributes][0][file]` in the create request |

### 7.6 Prices

| Action | Call |
| --- | --- |
| Revenue by Vehicle / what each run earns on a date | `GET /trips/:id/prices?date=` → `{ data: [{ run, slot_no, amount }], meta: { date, total } }` |
| Corporate Shuttle: Price From Rate Card | `POST /rate_cards/quote` `{ client_id, date, start_time, vehicle_type_id, km, extra_stops }` |

Quote response (`km` = road distance from your route, for distance bands; `extra_stops` = stops between first pick-up and last drop-off):

```json
{ "data": { "card": { "id": 2, "name": "Corporate Contract Rates" }, "amount": "87.0", "missing": null,
            "lines": [ { "text": "One Way, Off Peak", "amount": "73.0" }, { "text": "1 extra stop", "amount": "14.0" } ] } }
```

"Use This Price" fills `price` with `amount` and `price_basis: "trip"`. `missing` explains a zero (no period covers the time, type not on the card).

### 7.7 Client picker and Add New Client

| Action | Call |
| --- | --- |
| Client list / search | `GET /clients?q[name_i_cont]=goo` |
| Client with sites, end customers, saved points | `GET /clients/:id` |
| Add New Client | `POST /clients` `{ "client": { kind: "company" | "individual" | "transport_company", name, contact_name, phone, email } }` |
| Add New Customer (Service For) | `POST /clients/:client_id/end_customers` `{ "client_end_customer": { "name": "Nanyang Polytechnic" } }` |
| Client's saved pick-up points (place search, listed first) | In `GET /clients/:id` → `pickup_points` |

### 7.8 Fill with Convoy AI

**V8-E1 (25/12/2026).** One card at the top of New Trip and New Booking (and Update From a New Route List on a saved School Run)
takes a trip request or a school bus route list, as pasted text, a file (PDF, .xlsx, photo, CSV) or both (a screenshot with a line
of explanation). One Claude call works out which it is.

1. `POST /document_reads` (multipart when there is a file) `{ kind: "trip_fill", input_text, file, prefer, context }`:
   - `prefer`: `route_list` when the form's type is School Run (a list is tried first; a trip request read there stays a School
     Run: each Ad Hoc form comes back with `kind: "school_run"` and no `return_trip`), else `trip_request` (default).
   - `context`: `trip` (New Trip, default) or `booking` (New Booking).
   - A file Claude cannot read answers **422** at once (`old_excel` for .xls, `file_type`): show `fields[0].message` under the card.
2. Poll `GET /document_reads/:id` (thinking panel from `progress`, Stop = `POST /document_reads/:id/cancel`:
   [README § Reading documents with Claude](../README.md#reading-documents-with-claude-background-reads)).
3. `result.kind`:
   - `trip_request` → `result.trip_request` is the Fill from Message result below (`forms[]`, `assume`, `miss`...): fill the form.
   - `route_list` → `result.route_list` is the route list read (label, session, school, rows); `source_name` on the read is the file
     name or **"Pasted list 23/12/2026"**. Set the type to School Run and open the route list check: `POST /route_lists/review`
     `{ document_read_id }` (§ 7.9; `trip_attributes.route_list_name` carries the source name into `POST /trips`). Nothing is
     filled until Add to Trip.
4. `failed` errors to show as they come:
   - "This is a school bus route list, and Route List Import is not turned on for your company. Ask Convoy to turn it on"
     (the company has no Route List Import: Claude only says it is a list, no rows are read). Read
     `company.addons.import_route_list` to word the card ("Message" vs "Message or Route List").
   - "This is a school bus route list. Open Scheduler, New Trip, and add it there" (`context: "booking"`).
   - "This does not look like a trip request or a route list" / "This does not look like a trip request" (no add-on or booking).

The old kinds keep working: `trip_message` (text only, result as below) and `route_list` (§ 7.9).

**Fill from Message result** (`trip_message`, and `result.trip_request` of `trip_fill`):

1. `POST /document_reads` `{ "kind": "trip_message", "input_text": "<pasted message>" }` → poll `GET /document_reads/:id`.
2. `result`:

```json
{ "client_id": 3, "client_name": "DBS Bank", "client_raw": "DBS",
  "contact": { "name": "Daniel Ng", "phone": "98765432", "email": null, "org": "DBS" }, "notes": null,
  "assume": ["tmr read as Tue 3 Nov 2026"], "miss": ["Drop-off time"],
  "trips": [ "one cleaned trip per request found" ],
  "forms": [ { "trip": { "kind": "ad_hoc", "client_id": 3, "starts_on": "2026-11-03", "start_time": "09:00",
                         "stops_attributes": [ { "position": 0, "name": "DBS Asia Central", "use": "pu" }, { "position": 1, "name": "Changi Business Park", "use": "do" } ],
                         "vehicle_requirements_attributes": [ { "vehicle_type_id": 3, "count": 1 } ], "vehicles_count": 1, "pax": 10,
                         "requestor_name": "Daniel Ng", "requestor_phone": "98765432" },
               "return_trip": null, "filled": ["trip_type", "client", "date", "time", "route", "passengers", "vehicles", "requestor"],
               "notes": ["S$900.00 for each vehicle"] } ] }
```

- One pill per `forms[]` item; fill the form from `trip` (and `return_trip` for a two-way trip). `filled` = labels to highlight;
  `notes` = how a quoted price was read; `assume` = Read As; `miss` = Not in the Message; `client_raw` with `client_id: null` = client not on the list.
- `end_time` is not in the message: work it out from the route as usual. Undo Fill is front end only.

### 7.9 School Run: Import Route List

**Add-ons.** School Run and Import Route List are paid add-ons. Read `company.addons.school_run` / `import_route_list` from `GET /session`: hide the School Run trip kind and the Import Route List button when false. The server answers `403` for School Run trips and the route list endpoints when the add-on is off. Convoy Admin switches them in [convoy-admin.md](convoy-admin.md).

1. `POST /document_reads` (multipart) `kind=route_list`, `file` (PDF, xlsx, csv, photo) → poll; or a `trip_fill` read that came
   back `kind: "route_list"` (§ 7.8, also for pasted text). `kind=route_list` answers **403** `route_list_import_off` when the
   add-on is off.
2. Review: `POST /route_lists/review` `{ document_read_id, joins: [bool per row] (optional), trip_id (when importing onto a saved trip) }`

```json
{ "data": {
  "meta": { "label": "AM 13", "session": "am", "school": "Red Swastika School", "school_address": "350 Bedok North Ave 3 469719",
            "start_date": "2026-11-09", "arrive_by": "07:20", "leave_by": null, "notes": "Attendant alights at Blk 120" },
  "joins": [false, true, false],
  "stops": [ { "name": "Blk 443A Bedok North", "time": "06:40", "address": "Blk 443A Bedok North 461443", "lat": null, "lng": null,
               "driver_note": "Blk 443A Shelter", "pickup_point_id": null, "postal_codes": ["461443", "462443"],
               "rows": [ { "index": 0, "name": "Lim Jia Hui", "class_name": "P3", "postal": "461443", "time": "06:40",
                           "phone": "91234567", "flags": [] } ] } ],
  "flagged": 2,
  "changes": { "added": ["Goh Mei"], "removed": ["Ali Hassan"], "changed": [ { "name": "Lim Jia Hui", "changed": ["time"], "before": { "time": "06:35" }, "after": { "time": "06:40" } } ] },
  "trip_attributes": { "kind": "school_run", "direction": "to_school", "title": "Red Swastika School AM 13", "starts_on": "2026-11-09",
                       "days": [1,2,3,4,5], "end_mode": "never", "notes": "...", "stops_attributes": [ "stops with students_attributes" ] }
} }
```

- `joins[i] = true` = row i is in the same stop as the row above. Join Stop Above / Separate Stop = flip a value and call review again.
- `flags` per row: "No time", "Earlier than the row above", "No parent phone", "No postal code", "Also on <other School Run>".
  Checking postal codes against OneMap is done in the front end.
- Save Pick-up Point on a review stop: `POST /pickup_points` `{ "pickup_point": { name, postal_codes: [...] or "461443, 462443", lat, lng, note } }`;
  list `GET /pickup_points`; edit `PATCH /pickup_points/:id` (same body, **200** `{ data: { id, name, postal_codes, lat, lng, note } }`; `422` "Name can't be blank", `postal_codes` "must be 6 digits"); delete `DELETE /pickup_points/:id`. Review again to apply it.
3. Add to Trip:
   - New trip: put `trip_attributes` into the form (plus client, vehicles, price) and `POST /trips`.
   - Saved trip with students: `POST /trips/:trip_id/route_list` `{ document_read_id, joins, apply_from: "2026-11-09" }` →
     the list starts on that date (a new version, 7.1) and the current one becomes an Earlier List until the day before; returns the trip as it
     runs on `apply_from`. `422` "… has passed. Pick today or a later date" for a date before today.
     The new list is a route change of the trip (`changes`, [7.2](#when-to-tell)): the driver is told on the last working day before at 9:00 AM, parents are counted only.
   - **Update From a New Route List** (saved School Run, V8-E1): read the new list with `trip_fill` (`prefer: "route_list"`, file
     or pasted text), call review with `trip_id` and show `changes` (added / removed / changed) before Apply From. The trip's
     `route_list_name` becomes the file name or "Pasted list <date>", which is the name the list keeps in Earlier Lists.
   - Review errors: "The list is still being read. Wait a moment and try again", "That list was not read (failed). Add it again",
     "That was not read as a route list. Add the route list".
4. Earlier Lists: `GET /trips/:trip_id/route_list_versions` → `[{ id, name, valid_until, stops, students }]`.
5. Next 12 Months: `GET /trips/:trip_id/school_run_bill?from=` →
   `{ data: [{ month: "2026-11", runs: 13, no_school_days: 1, share: 0.9286, amount: "2228.57" }], meta: { total, empty_months } }`.

---

### 7.10 Standby Area and Reporting Time (Where Does the Bus Wait?)

Same on the trip (`standby_attributes`) and on the Way Back tab (`return_trip.standby_attributes`, its own choice).

| Choice | Send |
| --- | --- |
| At the First Pick-up Point | `{ "same": true, "minutes": 15 }` (default 10). No place: the server clears `location`, pin, address, note, Street View and photos |
| Somewhere Else (default for new trips) | `{ "same": false, "location": "...", "minutes": 10, "lat", "lng", "address", "note", "street_view_url", "photos_attributes" }` |

- Read back: `standby.same`, `standby.report_time` (trip start − minutes; per run in the drawer, 5.1) and `at_first_point`:
  `true` when `same`, **or** the S pin is within **20 m** of the first pick-up point → show "This spot is within 20 m of
  the first pick-up point, so the Driver app treats it as reporting at the first pick-up point". The form can work out
  the line live from the pins (haversine ≤ 20 m); the server uses the same rule for the Driver app and Trip History.
- Shuttles: `runs_attributes[].standby_needed` = Needed For These Runs (both choices). Unticked runs go straight to the first stop.
- No S pin, no S row in the review stop list and no road-time check when `same`.
- 422 (first broken rule): `Enter the standby location, or turn off Standby Area`, `Enter the standby area for the return,
  or turn it off`, `Tick at least one run that needs standby, or turn off Standby Area` (shuttle with every run unticked).
- School Run: standby like other trips (V8-D3), before or after the bus attendant's pick-up (§ 7.11). Client Portal /
  Convoy App / tracking links never get standby or reporting.

### 7.11 School Run: Pick Up / Drop Off Bus Attendant (V8-D3)

Before the First Stop and After the Last Stop on a School Run: `attendant_pickup_attributes`,
`attendant_dropoff_attributes` (one object each; `{ "_destroy": true }` turns it off) and `before_order`.

```json
"attendant_pickup_attributes": { "attendant_id": 3, "at": "else", "from_usual": true, "time": "06:05" },
"attendant_dropoff_attributes": { "attendant_id": 3, "at": "else", "name": "Tampines MRT Exit B", "address": "…", "lat": 1.3543, "lng": 103.9452,
                                  "place": { … }, "address_by_hand": false, "street_view_url": "", "notes_split": false, "note": "…",
                                  "attendant_note": "…", "photos_attributes": [ { "photo": "<file>" } ], "time": "" },
"before_order": "attendant_first"
```

- `attendant_id` (Bus Attendants or Managed Bus Attendants, `GET /attendants`): needed. The name and mobile are copied on
  the trip (`attendant_name`, `attendant_phone`): a later change or delete of the attendant does not change saved trips.
- `at`: `stop` = At the First Stop / At the Last Stop: no place, time, notes or photos (the server clears them, also
  when the stop changes later). `else` = Somewhere Else: `name` (the place) needed; the same place fields as a stop
  (§ 7.3: `place`, pin, `address_by_hand`, Street View `""` / `"none"` / Google Maps link, photos ≤ 3 JPG / PNG) and notes
  like a stop (`notes_split: false` = one note for the driver and the attendant; `true` = `note` driver, `attendant_note`
  attendant). Always send `notes_split`.
- `from_usual: true` = fill this place from the attendant's usual pick-up / drop-off point (no usual drop-off → the
  usual pick-up), with its photos, Street View and notes (picking the attendant, and Use Usual Point). The trip gets a
  copy: changing it here never changes the profile. Compare with `GET /attendants/:id` `usual_pickup` /
  `usual_dropoff` for "Filled in from the profile" / "Changed for this trip only".
- `time` (HH:MM) optional. The drop-off with no time gets `time_estimated` = the trip's end + the drive from the last
  stop (road time, else straight line) → "about 06:57". It is never used to judge the driver late. A too-early time is
  the form's orange hint only (no server check).
- `before_order`: `attendant_first` (default) | `standby_first`; ask only when both the pick-up and the standby are
  Somewhere Else (away from the first stop). Read back on the trip.
- None of this changes the trip's start / end time or price. Parents, riders and the client never see these places.
- Read back (trip `full` view, drawer `trip`): `attendant_pickup` / `attendant_dropoff` = `{ id, attendant_id,
  attendant_name, attendant_phone, at, position, time, time_estimated, name, address, lat, lng, place, address_by_hand,
  street_view_url, note, attendant_note, notes_split, photos }` or `null`; `before_order`.
- 422 (`fields`):

| Field | Code | Message |
| --- | --- | --- |
| `attendant_dropoff_attributes` | `required` | Pick Up Bus Attendant is on, so the drop-off is needed too. Turn on Drop Off Bus Attendant |
| `attendant_pickup_attributes.attendant_id` | `required` | Pick Up Bus Attendant is on, but nobody is picked. Pick the bus attendant, or turn it off |
| `attendant_dropoff_attributes.attendant_id` | `required` | Drop Off Bus Attendant is on, but nobody is picked. Pick the bus attendant (", or turn it off" when there is no pick-up) |
| `attendant_pickup_attributes.name` | `required` | Enter where the bus picks up Mdm Siti, or pick At the First Stop |
| `attendant_dropoff_attributes.name` | `required` | Enter where the bus drops off Mdm Siti, or pick At the Last Stop |
| `attendant_pickup_attributes` | `school_run_only` | Only a School Run picks up or drops off a bus attendant. Turn it off |
| `before_order` | `inclusion` | Pick Attendant, Then Standby or Standby, Then Attendant |

A drop-off alone is fine (the attendant came by herself). The trip home: the FE turns the trip round and sends the
drop-off as the new pick-up and the other way round.

## 8. Assign page

Opened from Assign Trips (section 2), Save and Assign in the trip form, or Assign in the drawer.

### `GET /trips/:trip_id/assignments?from=`

```json
{ "data": {
  "as_of": "2026-10-30", "operator_cancel_rule": "done", "budget": { "amount": "3800.0", "basis": "month" },
  "slots": [ { "key": "d1r0|2", "trip_run_id": 1, "run_key": "d1r0", "run_label": "07:45", "end_time": "08:15", "slot_no": 2,
               "assignee": "operator", "vehicle_id": 17, "plate": "PC7475L", "operator_id": 5, "operator_name": "Hup Seng Coaches",
               "pay_amount": "4500.0", "pay_basis": "month", "assignment_id": 1, "from": "2026-09-07" } ],
  "history": [ { "id": 1, "effective_from": "2026-09-07", "assignee": "operator", "operator_id": 5, "operator_name": "Hup Seng Coaches",
                 "vehicle_id": 17, "plate": "PC7475L", "pay_amount": "4500.0", "pay_basis": "month",
                 "slots": ["d1r0|2", "d1r1|2"], "by": "SimpleDrive Ops", "at": "..." } ]
} }
```

- `slots`: every run × vehicle slot with who runs it on `as_of` (`run_label`: "7:45 AM" or "Return 5:30 PM"; `end_time`: "HH:MM" end of the run, `null` for a non-shuttle `trip|n` slot, so the page can show "7:45–8:15 AM"). Non-shuttle trips have one key per vehicle: `trip|1`.
- `assignee`: `own`, `operator` (bus may be empty: operator named, bus not known yet), `none`.
- `budget` (V4-B4, V7-G3): the trip's Operator Budget as agreed pay is entered (`{ amount, basis }`, `null` when none): half the
  amount on a two-way trip whose budget covers `both` (not a shuttle, not `hour`); double on a shuttle with a return whose day /
  month budget covers `one`; else the amount. When an operator is picked who has no
  agreed pay on this trip yet (no `history` entry with that `operator_id` and a `pay_amount`), Agreed Pay starts at `amount` and
  its Per Run / Day / Month at `basis` (`trip` means per run). The user may change it.
- **Trip ID per date:** `trip_id` on a trip is the Trip ID on its first date. A recurring trip gets a new number per day, so each run's
  `trip_label` is the ID for that run's date. Lists and the Assign page rows must show `trip_label` for the date, not the trip's `trip_id`.

| Action | Call |
| --- | --- |
| Give ticked runs | `POST /trips/:trip_id/assignments` `{ effective_from, slots: ["d1r0|1", ...], assignee: "own" | "operator" | "none", operator_id, vehicle_id, pay_amount, pay_basis: "run" | "day" | "month" | "hour" }` (`hour`: a Disposal's pay per hour, × each run's length) → `201` `{ data: entry }` (the history entry shape above) |
| Remove a history entry | `DELETE /trips/:trip_id/assignments/:id` → `204` (those runs go back to what was before) |
| If the Client Cancels a Run | `PATCH /trips/:trip_id` `{ "trip": { "operator_cancel_rule": "done" | "full" } }` |

Pay per day is shared over the slots of the entry; per month also over the month's run days (`operator_cost` on each run).
`effective_from` may be past the horizon: the entry is kept and the runs take it when those dates are added.

---

## 9. Replace dialog and Replacements list

### 9.1 Preview (while the dialog is filled in)

`GET /replacements/preview?occurrence_id=490&replacement[kind]=crew&replacement[vehicle_id]=15&replacement[arranged_by]=us`
`occurrence_id` may be a School Bus route run as well as a trip run.
(for Driver Away / Vehicle Down send `replacement[scope]=range&replacement[original_vehicle_id]=&replacement[starts_on]=&replacement[ends_on]=` instead of `occurrence_id`).

```json
{ "data": { "affected": 1, "runs": [ { "id": 490, "trip_label": "TID103716-1", "date": "2026-11-02", "start_time": "07:45" } ],
            "message": "Convoy update: MBC Campus Shuttle on 02/11/2026. Your bus is now PD4472H, driven by Siti. Sorry for the change.",
            "pay_text": "Trip value goes to the new crew, Siti", "operator": { "id": 5, "name": "Hup Seng" },
            "deduction_default": "120.0",
            "notify": { "guests": { "names": ["Mr Tan", "Alice Lim", "Bob Ong"], "count": 6, "trips": 1 },
                        "parents": { "riders": 46, "routes": 2 } },
            "errors": [] } }
```

- `affected` / `runs`: only runs up to the horizon; a date range past it still applies to later runs when they are added.
- `message`: the text guests / parents will get (Notify box).
- `notify`: who the message would reach, for the Notify box (always present; zeros / empty `names` when nothing matches or no
  original vehicle is chosen yet). `guests.names` = the first 3 distinct guest names (the trips' guest name and the names
  on the runs' passenger lists), `guests.count` = all distinct guests, `guests.trips` = affected trips. `parents.riders` =
  riders on the affected School Bus runs (each run counts its route's riders), `parents.routes` = those runs. Show
  "<names> | N trips" (and "+ N more" from `count`) and "Parents of N riders on M school trips". "in the Parent App" is
  true only for the `push` channel; with `email` do not say it.
- `operator` + `deduction_default`: when the run is an operator's, ask "Who found the replacement: [operator] / Us"; when Us,
  prefill Deduction with `deduction_default` (their pay for the runs covered) and allow a Premium.

### 9.2 Save

`POST /replacements` (new) or `PATCH /replacements/:id`

```json
{ "occurrence_id": 490, "lock_version": 3,
  "replacement": { "kind": "hand", "vehicle_id": 15, "handover_stop": "Clementi", "handover_time": "08:20",
                   "pay_split": "split", "original_share": 60, "eta": "08:30", "reason": "Breakdown" },
  "notify": { "audiences": ["guests"], "channels": ["email"] } }
```

| Field | Description |
| --- | --- |
| `occurrence_id` | Replace from the drawer (one run; the server sets `scope: "run"`). Leave out for Driver Away / Vehicle Down |
| `lock_version` | With `occurrence_id`: the run's version; `409` when the run changed meanwhile. Optional |
| `kind` | `drv` Driver Unavailable, `veh` Vehicle Down, `crew` Crew Swap, `hand` Handover During the Trip. A run with `drv` and no `vehicle_id` is the trip-only driver ("Replace Driver", section 5.2) |
| `scope` | `range` for Driver Away / Vehicle Down (`drv`, `veh` only) with `original_vehicle_id`, `starts_on`, `ends_on` |
| `vehicle_id` | New bus (`veh`, `crew`, `hand`) |
| `driver_id` / `operator_driver_id` / `driver_name` + `driver_phone` | New driver (`drv` required; `crew` / `hand` optional, else the new bus's driver) |
| `handover_stop`, `handover_time` | `hand`: where and when (must be during the run) |
| `pay_split`, `original_share` | `hand`: `original`, `new`, `both`, `split` (+ % for the original crew) |
| `eta`, `reason` | Text |
| `arranged_by` | `operator` (default) or `us` |
| `deduction`, `premium` | `us`: amount taken from the original operator, extra on top |
| `notify.audiences` | `guests`, `parents` (optional; recorded, sending comes later) |
| `notify.channels` | `email`, `push` (push = Convoy App, parents only). WhatsApp / Client Portal not available |

Response: the replacement, and with `occurrence_id` the run's new version (`meta.occurrence`; `meta` is `{}` without it):

```json
{ "meta": { "occurrence": { "id": 490, "date": "2026-11-04", "lock_version": 4 } },
  "data": { "id": 4, "kind": "drv", "kind_name": "Driver Unavailable", "scope": "run", "trip_id": 8, "school_route_id": null,
            "run_date": "2026-11-04", "trip_run_id": 1, "slot_no": 1, "original_vehicle_id": 14, "original_plate": "PD3318K",
            "starts_on": "2026-11-04", "ends_on": "2026-11-04", "vehicle_id": null, "plate": null, "new_driver": "Ah Kow",
            "driver_name": "Ah Kow", "driver_phone": "+6591112222", "handover_stop": null, "handover_time": null,
            "pay_split": null, "original_share": null, "arranged_by": "operator", "deduction": null, "premium": null,
            "eta": null, "reason": null, "status_label": "Coming Up",
            "summary": "Ah Kow (+6591112222) drives PD3318K. This trip on 04/11/2026.",
            "pay_text": "Trip value goes to Ah Kow, the replacement driver",
            "notifications": [ { "audiences": ["guests"], "channels": ["email"], "message": "...", "at": "...", "by": "..." } ],
            "created_by": "SimpleDrive Ops", "created_at": "..." } }
```

A new replacement on a run replaces the run's earlier one. Messages: "Pick the replacement driver", "Vehicle must be picked",
"Vehicle must be another bus", "The handover time must be during the trip, 8:00 AM to 9:00 AM".

### 9.3 Replacements list (toolbar) and remove

- `GET /replacements?from=&vehicle_id=&scope=run|range` — from 30 days ago by default; `status_label` Active / Coming Up / Ended;
  `meta.active` = count still running or coming. Clicking one opens its date (`starts_on`) and run.
- `GET /replacements/:id` — one replacement, the same row as the list (`404` when it is gone).
- `DELETE /replacements/:id` — its runs go back to the regular bus and driver. `204`. From the drawer (Use Regular Driver,
  or the Undo of Replace) send `{ occurrence_id, lock_version }`: `409` when that run changed meanwhile, else `200`
  `{ data: null, meta: { occurrence: { id, date, lock_version } } }`.

In the grid, runs under a replacement have `replacement_id`; Vehicle Down / Crew Swap / Handover set `original_vehicle_id` (ghost).
A handover adds a second run (`part: 2`) on the new bus from the handover time.

---

## 10. Change a Day (calendars)

| Action | Call |
| --- | --- |
| Calendar list | `GET /calendars`, with **Public Holidays (every trip)** added first by the front end (built in, not a calendar record; picked when there is no other calendar). The list itself starts with the built-in **MOE School Calendar** (`built_in: true`, `can_edit: false`, V8-C4): pick it like any calendar; Change a Day on it is refused (`403 calendar_built_in`), see [settings.md § 4.1](settings.md#41-tabs-get-calendars) |
| Public Holidays picked: next three | `GET /public_holidays?next=3` → rows from today on, soonest first, across years ("Next: Christmas Day, Fri 25 Dec \| …") |
| Add a Day Off for Every Trip | `POST /public_holidays` `{ public_holiday: { date, name } }` (a Sunday also adds the Monday after; `422` "Date is already a public holiday"). Also counts for rates and driver pay |
| One calendar with its days | `GET /calendars/:id?year=` (the days touching that year; every day without `year`) |
| Add a day (Change a Day / Add a Day) | `POST /calendars/:calendar_id/days` `{ "calendar_day": { kind, starts_on, ends_on, label, usual_time, new_time, shift_minutes, in_place_of, notify_drivers } }` |
| Edit / remove a day | `PATCH` / `DELETE /calendars/:calendar_id/days/:id` |
| New calendar | `POST /calendars` `{ "calendar": { name, kind: "school" | "general", observed_holidays, morning_time, afternoon_time }, "start_from": "moe" | "blank" | "<calendar id>" }` |
| Edit / delete calendar | `PATCH` / `DELETE /calendars/:id` → `204`; `422` "This calendar is used by trips, so it can't be deleted" |
| Public holidays | `GET /public_holidays?year=2027`, `POST /public_holidays` `{ public_holiday: { date, name, observed } }`, `PATCH`, `DELETE`, Add MOM [year] Dates: `POST /public_holidays/import` `{ year }` |

Day `kind`: school calendars `hol` School Holiday, `ns` No School, `early` Early Dismissal, `late` Late Arrival
(`usual_time` + `new_time`); general calendars `off` Day Off, `shift` Changed Times (`shift_minutes` ±), `oil` Off in Lieu
(`in_place_of`), `work` Working Holiday. Runs re-sync in the background after a change: reload the grid after a few seconds.
Changing calendars needs the `vehicles` or `finance` permission. The full Calendars page (year view, trips using a calendar,
observed Monday for a Sunday holiday) is in [settings.md § 4](settings.md#4-calendars).

---

## 11. Maintenance dialog and Workshops

| Action | Call |
| --- | --- |
| New visit (toolbar or empty slot) | `GET /maintenance_visits/new?vehicle_id=&date=&start_time=&end_time=` → defaults (the bus's driver that day, `end_time` = the dragged range's end, else start + 2 hours, GST 9 %, `tyre_positions`) |
| Open a visit (purple block) | `GET /maintenance_visits/:id` |
| Plan the Visit (save) | `POST /maintenance_visits` (or `PATCH /maintenance_visits/:id`) |
| Record the Work | `PATCH /maintenance_visits/:id` with `status: "completed"` + odometer and lines |
| Read the invoice | `POST /document_reads` `kind=maintenance_invoice`, then save with `document_read_id` |
| Cancel visit | `PATCH /maintenance_visits/:id/cancel` (scheduled visits) |
| Delete ("Delete this maintenance record?") | `DELETE /maintenance_visits/:id` → `204`. Any saved visit (scheduled, completed or cancelled); its line items and invoice files go with it. A completed visit's cost leaves Vehicle Financials, the spend tiles and the Dashboard |
| Fleet > Maintenance tabs | `GET /maintenance_visits?tab=upcoming\|to_record\|completed\|cancelled&q=&vehicle_id=` (with `meta.counts` per tab). Or `GET /maintenance_visits?from=&to=&vehicle_id=` for every visit in the dates, soonest first (no `tab`) |
| Workshops window | `GET /workshops`, `POST /workshops` `{ workshop: { name, address, phone } }`, `PATCH`, `DELETE` (not when used) |

Save body:

```json
{ "maintenance_visit": { "vehicle_id": 6, "driver_id": 4, "date": "2026-11-05", "start_time": "13:00", "end_time": "16:00",
                         "workshop_id": 1, "address": "21 Kaki Bukit Ave 1", "kind": "service", "work_to_do": "40,000 km service",
                         "status": "completed", "odometer": 84210, "gst_on": true, "gst_rate": 9,
                         "lines_attributes": [ { "line_type": "tyre", "description": "Tyre 295/80R22.5", "brand": "Bridgestone",
                                                 "model": "R249", "tyre_position": "Front Left", "quantity": 1, "unit_price": 520 } ] },
  "workshop_name": "New Workshop Pte Ltd", "workshop_address": "...",
  "document_read_id": 12 }
```

- `workshop_name` = New Workshop typed in the form (matched by name or created); otherwise `workshop_id`.
- `invoice` (multipart file) or `document_read_id` attaches the invoice.
- Response `{ data: visit (full), meta: { filled: ["workshop", "odometer", "lines"], warnings: ["The invoice is for PD3318X, not PD3318K"] } }`.
- Visit fields: `kind` (`service`, `repair`, `tyres`, `inspection`, `other`), `status` (`scheduled`, `completed`, `cancelled`),
  `tab`, `subtotal`, `gst`, `total`, `last_odometer`, `driver_notified_at`, `lines` (`line_type` `part` / `tyre` / `labour` / `other`, `amount`),
  `invoices`, `tyre_positions` (valid tyre positions for that bus).
- Recording needs: odometer, at least one line, a description on every non-tyre line, a valid tyre position on every tyre.

---

## 12. Notice form

Send Notice in the drawer opens it prefilled with the trip (or the school) and the run's timing.

| Action | Call |
| --- | --- |
| Templates | `GET /notice_templates` → `[{ id, name, message }]` (`{min}`, `{time}` to fill in) |
| Send To options | `GET /notices/audiences?trip_id=` or `?school_id=` (§ 12.1) |
| Send | `POST /notices` (body below) |
| Lists (Active, Scheduled, Ended) | `GET /notices?state=active|scheduled|ended&trip_id=` (page and search: [trips.md § Notices](trips.md#2-notices-page)) |
| Edit (scheduled only) | `PATCH /notices/:id` |
| End Now (active only) | `PATCH /notices/:id/end_now` |
| Duplicate | `POST /notices/:id/duplicate` (starts now, same length) |
| Delete (not active) | `DELETE /notices/:id` |

```json
{ "notice": { "audience": "trip", "trip_id": 8, "audiences": ["riders"], "channels": ["banner", "push"],
              "notice_template_id": 1, "message": "The bus is running about 10 minutes late because of heavy traffic." },
  "start": "now", "period_minutes": 15, "run_keys": ["d1r0"] }
```

- Start: `start: "now"` (Immediate) or `start: "at"` with `notice[starts_at]`. End: `period_minutes` (5, 15, 20, 25, 30 or any) or `notice[ends_at]`.
- Trip notices: `run_keys`: `["all"]` or the timings (`d1r0`...). School route notices: `audience: "school"`, `school_id`, `route_ids: ["all"]` or route ids.
- **School route picker**: `GET /schools/:id/routes?date=<the notice's start day>` (default today) → the routes of the plans in
  use that day, AM then PM then CCA, by route number:
  `{ "data": [ { "id": 51, "label": "AM 1", "session": "am", "plan_id": 21, "riders_count": 18, "start_time": "06:35", "end_time": "07:20", "vehicle_plate": "PD6604E" } ] }`.
  Chips = `label`; "All Routes" = `route_ids: ["all"]`; the audience line "N riders on M routes" adds up `riders_count`.
  An empty list = "No routes in use for this school". Schools for the picker: `GET /schools`.
- `route_ids` must be routes of plans in use while the notice runs: else `422` "Pick routes in use at this school".
- `audiences` (Send To, at least one): keys from § 12.1 for this trip / school. `channels` (at least one): `banner`, `push`, `sms`.
- Refused: WhatsApp (`notice[whatsapp]`) "WhatsApp is not available yet"; `{min}` / `{time}` left in the message; no audience
  ("Pick who the notice is for"); no channel ("Pick at least one delivery channel"); end before start; editing an active or ended
  notice; and (§ 12.1) `422 audience_not_allowed`, `not_available_yet`, `dry_run`.
- When it goes out (at once for Start Now, else when it starts) each push / SMS is recorded in `sent[]` per audience:
  `{ channel, audience, delivered, recipients, at }`. `delivered: true` = the Convoy App sent it (push); `false` = recorded only
  (SMS / WhatsApp gateways come later). `recipients`: app audiences = people it reached; recorded ones = phone numbers.

### 12.1 Send To: who a notice can go to (V5-B3)

`GET /notices/audiences?trip_id=8` (or `?school_id=3` for School Routes; neither = no trip picked yet)

```json
{ "data": { "group": "trip", "hint": "Who it can go to depends on the trip type (Ad Hoc / Charter)", "default": ["contact"],
            "options": [
              { "key": "contact", "label": "Trip Contact", "description": "The contact person on the trip, by SMS or WhatsApp", "delivery": "recorded", "available": true },
              { "key": "riders", "label": "Passengers", "description": "Passengers who booked in the Convoy App", "delivery": "app", "available": true },
              { "key": "client", "label": "Client Users", "description": "The client's users in the Client Portal, coming later", "delivery": "later", "available": false } ] } }
```

| `group` | What it is for | Options (`key` label · `delivery`) |
| --- | --- | --- |
| `school_routes` | School Bus routes (`audience: "school"`) | `parents` Parents · app; `kids` Students (child accounts) · app; `school` School Staff · later |
| `shuttle` | Corporate Shuttle (a trip with a timetable) | `riders` Riders · app; `client` Client Users · later |
| `school_run` | School Run | `parents` Parents on the Name List · recorded; `client` Main Contractor · recorded |
| `trip` | Ad Hoc / Charter, Airport Transfer, Disposal | `contact` Trip Contact · recorded; `riders` Passengers · app; `client` Client Users · later |
| `dry_run` | Dry Run trip | none (`hint` "A Dry Run trip can't have a notice") |
| `null` | no trip yet | none (`hint` "Pick a trip first. Who a notice can go to depends on the trip type.") |

- Draw the options as chips; `available: false` greyed and not pickable. Picking a trip ticks `default` (the first available).
- `delivery`: `app` = the Convoy App delivers it (inbox, students on the child's bell; the phone is pushed only when the
  `push` channel is ticked, so a Banner only notice is not pushed); `recorded` = stored and counted only.
- The API checks the list on `POST` / `PATCH` / Duplicate: a key not offered → `422 audience_not_allowed`
  ("Parents can't get a notice for a Corporate Shuttle", `details { audience, allowed }`); `available: false` → `422 not_available_yet`
  ("Client Users is not available yet"); a Dry Run trip → `422 dry_run`.

---

## 13. New External Vehicle

`POST /vehicles/external`

```json
{ "plate": "PA1234X", "seats": 45, "make": "Toyota", "model": "Coaster", "driver_name": "Muthu", "driver_phone": "91234567",
  "company": { "name": "Kallang Bus Charter", "phone": "+65 9123 4567", "paynow_uen": "201912345K" },
  "vehicle_id": null }
```

- `company` is optional: with no name the bus gets its own "Company Not Known (PA1234X)" record (`operator.name_unknown`).
  A name is matched (any case) or created. Full rules: [fleet.md § 4.2](fleet.md#42-add--edit--remove). `make` and `model` are
  optional.
- `vehicle_id` edits an existing external vehicle.
- A new one is refused at the company's cap: "All 10 external vehicle slots are used. Remove one in External Vehicles, or ask Convoy to raise the limit".
- Returns the vehicle (same shape as `GET /vehicles/:id`). To put a run on it, call `move` (section 3).

---

## 14. Edit Vehicle

Edit Vehicle (vehicle panel) opens the vehicle form.

### 14.1 Vehicle

| Action | Call |
| --- | --- |
| Open | `GET /vehicles/:id` |
| Save | `PATCH /vehicles/:id` `{ "vehicle": { plate, seats, vehicle_type_id, make, model, year_made, registered_on, chassis_number, engine_number, coe_expires_on, road_tax_expires_on, fuel_type, ownership_type, tags (list or "Coach, VIP"), notes, photo (file), remove_photo, operator_id, vehicle_team_id, driver_name, driver_phone } }` |
| Add | `POST /vehicles` (same body) |
| Remove | `DELETE /vehicles/:id` → `204`; `422` "<plate> still has 2 runs and 1 workshop visit from now on. Move or cancel them first, then delete the vehicle" (refused while it has runs or scheduled visits from now on) |
| Vehicles page list | `GET /vehicles` with the filters of section 1 and `meta.facets` |

Log card details on the form (all optional, send `""` or `null` to clear):

| Field | Form label | Format |
| --- | --- | --- |
| `registered_on` | Registration Date | `YYYY-MM-DD` |
| `chassis_number` | Chassis Number | text, saved trimmed and upper case |
| `engine_number` | Engine Number | text, saved trimmed and upper case |
| `coe_expires_on` | COE Expiry | `YYYY-MM-DD` |
| `road_tax_expires_on` | Road Tax Expiry | `YYYY-MM-DD` |
| `ownership_type` | Ownership | `owned` or `rental` (own buses only; rental details and agreement: [fleet.md § 1.6](fleet.md#16-ownership-owned-or-rental-add-vehicle-and-add-operator-vehicle)) |
| `fuel_type` | Fuel Type / Energy Type | `diesel` Diesel, `petrol` Petrol, `electric` Electric, `hybrid` Hybrid, or null / "" (not entered); shown in the Driver app's My Vehicle Today |

The same fields come back on `GET /vehicles/:id`. A date that can't be read → 422 `{ details: { coe_expires_on: ["is not a valid date"] } }`.

While `plate_conflict` is true (the log card shows another plate), saving is refused until the plate is picked (14.3).

**Vehicle Type** (V6-A3, after Seats; it replaces the old "Bus Type" list of 9-seater, 13-seater ...). Each bus can have
a picked type; until one is picked, the type suggested from its seats is used everywhere (driver pay, tyre layout, Vehicle
Types counts, Dry Run, Plan's Convert to Trip). The vehicle (list rows, `GET /vehicles/:id`, Scheduler `vehicles`) carries:

```json
"vehicle_type_id": null,
"vehicle_type": { "id": 5, "key": "van", "name": "Minibus", "short": "Minibus 13 seats", "vip": false },
"vehicle_type_suggested": true
```

- `vehicle_type_id` = the picked type (null = none picked); `vehicle_type` = the picked type, else the suggestion
  (`vehicle_type_suggested: true`); `vehicle_type: null` when nothing fits (no seats).
- Select: the `enabled` types of `GET /vehicle_types` (label `label`, "Minibus | 9–11 seats"), first option "Suggested: <short>"
  sends `vehicle_type_id: null`. A type the company turned off stays on a bus that has it (show it in the select); picking
  one is refused: 422 `details.vehicle_type: ["Vehicle type is turned off for your company. Turn it on in Vehicle Types first"]`.
- Suggestion rule (worked out by the API; the FE can show it live as the seats change): among turned-on, non-VIP types,
  the same seats, else a range holding them, else the smallest bigger, else the biggest. VIP types are never suggested.
- Hint under the field (FE only, seats are never refused): picked range not holding the seats → "This type is for
  9–11 seats"; picked exact type with other seats → "Usually 23 seats; fine for a different layout".
- Vehicle details: "Vehicle Type: <short>" + " · VIP" when `vip`, + " (suggested from seats)" when `vehicle_type_suggested`.
- `size` / `size_name`, `vip` and `default_picture` follow the picked type: its `body_seats` when bigger than the seats
  (Premium Coach 23 → `large`, coach picture) and its VIP layout (MPV VIP → `vip: true`, `mpv-vip-6`). A suggested type
  changes nothing there. Seats stay the capacity (fit checks, passengers); the drag fit checks seats only.

### 14.2 Default driver (own buses)

| Action | Call |
| --- | --- |
| History with periods | `GET /vehicles/:vehicle_id/driver_schedules` → `[{ id, starts_on, start_time, ends_on, ends_at, driver { id, name, phone } }]` |
| Change Default Driver from a date (may be ahead) | `POST /vehicles/:vehicle_id/driver_schedules` `{ "vehicle_driver_schedule": { driver_id, starts_on, start_time } }` (same date and time replaces) |
| Remove an upcoming change | `DELETE /vehicles/:vehicle_id/driver_schedules/:id` (only ones not started) |
| Driver list | `GET /drivers?status=active` |

`start_time` (optional, "HH:MM", default "00:00" = the whole day): a driver who switches buses during the day (from 06:30 on
PC1234X): runs on the bus starting from that time take the new driver, earlier runs keep the old one (enter the same time
on the other bus with its new driver, or none). A period that ends during a day has `ends_on` = that day and `ends_at` =
the time; otherwise `ends_at` is null. The driver does the handover inspection in the Convoy Driver app (Switch Vehicle).

Managed (operator) buses: the driver is the operator driver on the bus: `PATCH /operator_drivers/:id/assign_vehicle` `{ vehicle_id }`
(swaps with the driver already on it). Runs take the new driver in the background.

### 14.3 Log card

| Action | Call |
| --- | --- |
| Current and past cards | `GET /vehicles/:vehicle_id/log_cards` |
| Upload | `POST /vehicles/:vehicle_id/log_cards` (multipart `file`) or `{ document_read_id }` after a `log_card` read |
| Pick the plate when they differ | `PATCH /vehicles/:vehicle_id/log_cards/:id/resolve_plate` `{ "use": "card" | "vehicle" }` |
| Delete a past card | `DELETE /vehicles/:vehicle_id/log_cards/:id` |

Upload response: `{ data: card { current, plate_on_card, plate_conflict, file, uploaded_by } }` (no `meta`). **The vehicle is not changed**:
the FE shows the review table from the read (`GET /document_reads/:id` `result`: Field / On the Log Card / In the Form Now,
New / Different / Same) and saves only the ticked values with `PATCH /vehicles/:id`. Make and model in `result` come
already tidied (`HIACE COMMUTER` → `HiAce Commuter`, `ZK6117H` stays; known words + mixed-case words typed on the company's
other vehicles win).

### 14.4 Insurance

| Action | Call |
| --- | --- |
| Current and Past Policies | `GET /vehicles/:vehicle_id/insurance_policies` |
| Start a policy by hand | `POST /vehicles/:vehicle_id/insurance_policies` `{ vehicle_insurance_policy: {...} }` |
| Save the current policy | `PATCH /vehicles/:vehicle_id/insurance_policies/:id` |
| Add a file (up to 5) | `POST /vehicles/:vehicle_id/insurance_documents` (multipart `file`, `kind`) or `{ document_read_id }` after an `insurance` read |
| Change a file's kind / remove it | `PATCH /vehicles/:vehicle_id/insurance_documents/:id` `{ vehicle_insurance_document: { kind } }` / `DELETE` |
| Renew Policy | `POST /vehicles/:vehicle_id/insurance_policies/renew` |
| Delete a past policy | `DELETE /vehicles/:vehicle_id/insurance_policies/:id` |

Policy fields: `insurer, policy_number, cover_type, starts_on, ends_on, excess, excess_third_party, hire_purchase_company, agent,
holder, premium (before GST), gst, total, debit_note_number, debit_note_date, paid_on`; read only `current, renewed_at,
expiry_status (expired / due_soon / valid / none), cover_months, documents [{ kind, kind_name, plate_on_document, plate_differs, file }]`.
Adding a file returns `meta: { policy_id }` and **changes nothing else**: the policy and the vehicle are not filled. Read each
file (`document_reads`, kind `insurance`) and merge the results on the FE (the first file that has a field wins) into the review
table: Insurer, Policy Number, Cover (`cover_type`), Cover Starts / Ends, Premium, GST, Total Payable, Invoice Number
(`debit_note_number`), Excess, Hire Purchase Company, Agent, Chassis (`chassis_number`, a vehicle field) and Licence Plate
(`plate`, left out of the table when it differs: keep the plate warning). Save the ticked values with
`PATCH /vehicles/:vehicle_id/insurance_policies/:id` (use `meta.policy_id`) and `PATCH /vehicles/:id` for the chassis.
`plate_differs: true` = show a warning (not blocking).
Renew moves the policy to Past Policies and starts a new one with insurer, agent, HP company and cover kept, starting the day after.

---

## 15. Lists the forms pick from

| List | Call | Notes |
| --- | --- | --- |
| Vehicle types | `GET /vehicle_types` | `[{ id, key, name, seats, min_seats, vip, body_seats, seats_text, label, short, enabled }]` — offer only `enabled`; `label` "Minibus \| 9–11 seats", `short` "MPV VIP 6 seats" ([fleet.md § 5](fleet.md#5-vehicle-types)) |
| Vehicle teams | `GET /vehicle_teams` | Manage Teams: `PUT /vehicle_teams/bulk` ([fleet.md § 1.2](fleet.md#12-manage-teams-put-vehicle_teamsbulk)), or `POST`, `PATCH`, `DELETE /vehicle_teams/:id` |
| Operators | `GET /operators?q[kind_eq]=managed` | `kind` managed / external, payment details, `valid_until` |
| Own drivers | `GET /drivers?status=active` | `meta.counts` per status; the Drivers page is in [fleet.md § 2](fleet.md#2-drivers-and-operator-drivers) |
| Operator drivers | `GET /operator_drivers?status=active` | |
| Attendants | `GET /attendants` | |
| Clients | `GET /clients` | Section 7.7 |
| Client sites | `GET /clients/:client_id/sites` | |
| Calendars | `GET /calendars` | |
| Saved Pick-up Points (company) | `GET /pickup_points` | School Run import |

---

## 16. Public Trip Tracking page

1. Share Tracking Link in the drawer: `POST /occurrences/:id/tracking_link` →
   `{ data: { token: "u8X...", expires_at: "2026-11-04T09:00:00+08:00", api_path: "/api/v1/public/tracking/u8X..." } }`.
   Build the page link (for example `Trip Tracking.dc.html?trk=<token>`) and copy it. Sharing again makes a new token (the old link stops).
2. The public page (no sign-in): `GET /public/tracking/:token`

```json
{ "data": { "company": "SimpleDrive", "trip_label": "TID103716-1", "title": "MBC Campus Shuttle", "kind": "Corporate Shuttle",
            "date": "2026-11-02", "start_time": "07:45", "end_time": "08:00", "starts_at": "...", "ends_at": "...",
            "stops": [ { "name": "Labrador Park MRT Exit A", "time": "07:45", "use": "pu", "lat": 1.2722, "lng": 103.8026, "note": "Wait at Exit A" } ],
            "bus": { "plate": "PC8841T", "seats": 23, "picture": "coaster" }, "driver": "Siti",
            "state": "upcoming", "closes_at": "2026-11-03T08:00:00+08:00", "powered_by": "CONVOY", "time_format": "12" } }
```

`link_type` is `"run"` for these links. `time_format` (`"12"` / `"24"`, both link types) = the company's: format `start_time`, `end_time`, `stops[].time` with it. `stops[].note` is the stop's rider note (V5-F1; the driver note is never on the page). `state`: `upcoming`, `live`, `done`. The link closes 24 hours after the run ends (`410 "This tracking link has closed"`).
`picture` is the default illustration key (`assets/fleet/iso/sq/<picture>.png`).

Rate limit (both link types): 30 requests a minute per IP and 120 a minute per token → `429` `too_many_requests` with
`retry_after` (poll every 15–30 s). A link removed by the daily clean-up (7 days after it closed) answers `404`.

### 16.1 School Run Parent Tracking Link (V6-D1)

One link for **every run** of a recurring School Run (`kind: "school_run"` with repeat days; not one-off School Runs,
not School Bus routes), per trip × bus slot: two buses on one School Run = two links. Parents keep the same link all year.

1. Drawer: `parent_link` = `{ token, valid_until }` while the link is on, else `null` (always `null` on other runs).
2. Parent Tracking Link / Copy Parent Link: `POST /occurrences/:id/parent_link` →
   `{ data: { token: "Qm3...", valid_until: "2027-11-02", api_path: "/api/v1/public/tracking/Qm3..." } }`.
   While the link is on, every call answers the **same** token (Copy Parent Link). Build the page link (`?trk=<token>`)
   and copy it; toast "Parent link copied. It stays the same for every run until <valid_until>. Parents see the bus from
   On the Way to End Trip, never the stops". `422` code `not_series` on any other run.
3. Turn Off Parent Link: `DELETE /occurrences/:id/parent_link` → `204` (nothing to turn off = `204` too). The page answers
   `410` at once; sharing again makes a **new** token.
4. `valid_until` = the trip's last date, or a year after the link was shared when the trip never ends. Worked out each
   time, so a changed end date counts at once. After it (or after Turn Off, or when the trip is deleted): `410`
   `"This link no longer works"`.

Public page, same endpoint `GET /public/tracking/:token`, `link_type: "series"`. It never has stop names, pins, times or
riders; the map shows only `line` (a road polyline) and the bus.

```json
{ "data": { "link_type": "series", "company": "SimpleDrive", "title": "Red Swastika AM 13", "kind": "School Run", "direction": "to_school",
            "valid_until": "2027-11-02", "updated_at": "2026-11-02T06:41:05+08:00", "powered_by": "CONVOY",
            "state": "running", "phase": "running", "date": "2026-11-02", "start_time": "06:35", "end_time": "07:15",
            "ends_at": "2026-11-02T07:15:00+08:00", "vehicle": { "plate": "PD4472H", "seats": 13, "picture": "hiace-commuter-hr" },
            "driver": "Kumar", "position": { "lat": 1.3290, "lng": 103.9370, "heading": 90, "recorded_at": "2026-11-02T06:40:58+08:00" },
            "line": "o~|Fg`fyRk@sB..." } }
```

| `state` | When | Fields | Page |
| --- | --- | --- | --- |
| `on_the_way` | Today's run is started in the Driver app (On the Way) and no stop is departed yet | `phase`, `date`, `start_time`, `end_time`, `ends_at`, `vehicle`, `driver`, `position`, `line` | "The bus is on the way", "The run starts around <start_time>" |
| `running` | Started, a stop departed, not ended | same | "The bus is on its way to school" (`direction` to_school) / "on its way home" (home), "It should finish around <end_time>" |
| `no_gps` | `on_the_way` / `running` (in `phase`) but no usable position: none from this run in the last 10 minutes, approximate or mock location, or the driver's phone Off Shift / Offline / Location Off | same, `position: null` | The no-location card over the map ("No bus location right now. The bus is <on the way / on its run>, but its location is not coming through…"). Never show an old or guessed position |
| `idle` | No run on the road: before On the Way, after End Trip or Force End, no run today | `next`: `{ date, start_time, direction }` or `null` | "No trip right now. Next: <date> at <start_time>, the <heading to school / heading home> run. The bus shows here once the driver sets off."; `next: null` = "There are no more runs on this link." |

- `vehicle` and `driver` are the run's of the day (a replacement bus or driver shows by itself); `driver` is the company's
  Display Name for the driver, else the first name. `vehicle` is `null` on a run with no bus.
- `next` skips cancelled, removed and ended runs; it is the next run not started yet (today's run until the driver sets off),
  within the Scheduler horizon (120 days).
- `line`: Google encoded polyline, precision 5 (Leaflet: `polyline-encoded`; Google Maps: `geometry.encoding.decodePath`).
  The road through the stops as OSRM draws it, never the stop points. `null` when the road service is down (no straight
  lines are drawn); try again on the next poll. Only on active states.

---

## 17. Values reference

| Value | Meaning |
| --- | --- |
| Trip `kind` | `ad_hoc` Ad Hoc / Charter, `corporate_shuttle`, `airport_transfer`, `disposal`, `school_run`, `dry_run` Dry Run; runs also `school_route` |
| Dry run `goal` | `learn` Learn the Route, `time` Record the Times |
| Dry run `photo_mode` | `missing` Stops with no photo, `all` Every stop, `none` No photos |
| Stop `use` | `pu` pick-up, `do` drop-off, `both`, `via` Waypoint Only |
| Run `status` | `scheduled`, `cancelled`, `completed` (ended by the driver or the office; never by the clock since V8-A2), `missed` (has a bus, not started within 2 hours of its start), `removed` (no longer made by its trip but kept because of an issue or edits; not listed), `skipped` (the calendar skips the date; only in Trip History, never on the grid) |
| Run `grid_status` | `ok`, `live`, `not_started`, `done`, `missed`, `after`, `unassigned`, `cancel`, `cancel_unassigned`, `replacement` |
| Run `overridden_fields` | What a person changed on this run: `vehicle_id`, `operator_cost`, `shift_minutes`, `status` |
| Run `run_key` | `d<direction>r<timing index>`: `d1r0` = Direction 1, first timing; `d2r1` = Return, second timing |
| Slot key | `<run_key>|<slot_no>` (`d1r0|2`), `trip|<slot_no>` for trips that are not shuttles |
| Driver `kind` (in runs) | `own`, `operator`, `external` (typed on the bus), `replacement` (typed in a replacement) |
| Vehicle `ownership` | `own`, `managed`, `external` |
| Vehicle `default_picture` | `sedan-4`, `mpv-6`, `mpv-vip-6`, `hiace-commuter-hr`, `coaster`, `coach-40`, `yutong-zk6117h` |
| Insurance `status` | `expired`, `due_soon` (30 days), `valid`, `none` |
| Replacement `kind` | `drv`, `veh`, `crew`, `hand` |
| Assignment `assignee` | `own`, `operator`, `none` |
| Pay / cost basis | `run`, `day`, `month` (`hour` for Disposal drops) |
| School plan session | `AM`, `PM`, `CCA` (`plan.session` in the route drawer) |

### Driver names (V3 G4, G5)

Convoy OS shows the driver's full `name` and, beside it, `preferred_name` (the driver's own name from the Driver app, `null` when empty) on the run `driver`, the vehicle `driver` and `upcoming_drivers[].driver`. **Share Tracking Link** `snapshot.driver` is not the full name: it is the company's Display Name for the driver (Drivers › Shown to Your Customers), else the first name, taken when the link is shared (share again to refresh).

---

## 18. Live presence, held trips, instant refresh (V4-C3)

Convoy OS opens one WebSocket for the Scheduler (page `scheduler`) — full guide: [websocket.md § 7](../websocket.md#7-convoy-os-presence-held-trips-instant-refresh).

- **Avatars and the people list**: `presence` messages from colleagues in the same company on the same page (name, colour, Viewing / Editing, the date they look at; **Go to view** from `date`, `view`, `layout`, `scroll`). Convoy Admin shows too (`role: "convoy_admin"`) but cannot hold.
- **Held trips**: when a drag starts send `hold { key }` (the run's `key`), again every ~3 s, and `release { key }` on drop / cancel. Others see the card held (`hold` message). `hold_denied` tells you someone already holds it. The REST calls refuse as well: `POST /occurrences/:id/move` and `PATCH /occurrences/:id/time` answer `409 { error: { code: "held", details: { by: "Sam Ong" } } }`.
- **Instant refresh**: after any Scheduler write by a colleague (move, time, cancel, restore, end, issue, replacement, assignment, trip save / delete, Plan Apply) you get `saved { keys, by }` → refetch `GET /scheduler`. If `keys` has the run you are dragging: "Name just moved this trip. Look again before moving it".
- **Stale `lock_version`** (`409 code: "conflict"`) now carries `details { by, at }` (who changed the run last, from the audit) when a person did: "Sam Ong just moved this trip".
- **Not built**: a colleague's card gliding across the grid while they drag, and live mouse pointers (the `hold` carries no position).

---

## 19. Driver Time Off (V5-B1)

A period a driver is away. It follows the **driver**, not a bus: it shows on every bus the driver drives that day. Runs are
never moved or blocked by it; runs on that bus at that time are **to decide** until the office marks **Keep** (the driver can
still make it) or moves them (Open Trip). Any company user (Convoy Admin views only); the Editing switch is not needed.

| Action | Call |
| --- | --- |
| Blocks on the grid | `GET /scheduler` → `time_offs` (§ 1) |
| Open a block / a record | `GET /driver_time_offs/:id` (files + blocks / overlaps over its whole date range) |
| Save (new) | `POST /driver_time_offs` → `201` |
| Save (edit) | `PATCH /driver_time_offs/:id` → `200` |
| Delete ("Delete this time off?") | `DELETE /driver_time_offs/:id` → `204` (hard delete; files and keeps go) |
| Keep / Kept (saved at once) | `PUT /driver_time_offs/:id/keeps/:occurrence_id?date=YYYY-MM-DD` / `DELETE` the same → `200` with the record |
| List (not drawn yet) | `GET /driver_time_offs?driver_id=&from=&to=` (paged, newest start first; with `from` + `to` ≤ 42 days each row has its blocks) |

Save body (JSON, or **multipart** when files are added; files are saved with Save, like the prototype):

```
driver_time_off[driver_id]=12  driver_time_off[kind]=medical  driver_time_off[starts_on]=2026-12-21
driver_time_off[ends_on]=      driver_time_off[start_time]=09:00  driver_time_off[end_time]=12:00
driver_time_off[note]=Dental appointment   files[]=<file>  files[]=<file>   remove_file_ids[]=7
```

| Field | Rule |
| --- | --- |
| `driver_id` | Own driver, `active` ("Pick the driver" / "Pick an active driver"). Drivers offered: own, active (`GET /drivers?status=active`) |
| `kind` | `medical` (Time Off · Medical Appointment, default), `personal` (Time Off · Personal Matters), `leave_am` (Leave · AM 00:00–12:00), `leave_pm` (Leave · PM 12:00–24:00), `leave_day` (Leave · Whole Day) |
| `starts_on` | Required ("Pick the date"); label "Date", "From" for `leave_day` |
| `ends_on` | Only `leave_day` (To, optional): empty or earlier → `starts_on`, no error. Other kinds: always `starts_on`. At most 366 days |
| `start_time` / `end_time` | Only `medical` / `personal`: `HH:MM`, same day, end after start ("Enter a start and end time, end after start"). Leave kinds: ignored (fixed times) |
| `note` | Optional, ≤ 500, trimmed (blank → `null`) |
| `files[]` / `remove_file_ids[]` | Image or PDF, up to 5 per record, 5 MB each. `422 file_too_big` "{name} is over 5 MB", `422 too_many_files` "Up to 5 files per time off" |

Response (`GET /driver_time_offs/:id`, save, keep):

```json
{ "data": { "id": 3, "kind": "medical", "group": "Time Off", "label": "Time Off | Medical Appointment",
            "starts_on": "2026-12-21", "ends_on": "2026-12-21", "start_time": "07:30", "end_time": "09:30", "all_day": false,
            "note": "Dental appointment at Bedok Polyclinic", "files_count": 1,
            "driver": { "kind": "own", "id": 12, "name": "Eric Pang" }, "by": "Jenny Lim", "at": "2026-12-19T10:02:11+08:00",
            "blocks": [ { "date": "2026-12-21", "vehicle_id": 1, "start_time": "07:30", "end_time": "09:30", "to_decide": 1 } ],
            "overlaps": [ { "occurrence_id": 5120, "date": "2026-12-21", "vehicle_id": 1, "key": "t8|2026-12-21|1|1|1",
                            "title": "MBC Campus Shuttle", "start_time": "07:45", "end_time": "08:30", "kept": false } ],
            "to_decide": 1,
            "files": [ { "id": 4, "name": "clinic-appointment-letter.pdf", "size": 8123, "content_type": "application/pdf", "url": "/api/v1/downloads/<token>" } ] } }
```

- **Where blocks go** (`blocks`, one per date × bus): the bus(es) of the driver's default driver schedule that day (a driver
  switching buses during the day has the block on both) **plus** every replacement naming the driver as the new driver:
  Driver Unavailable / Driver Away → the original bus; Vehicle Down, Crew Swap, Handover → the new bus. A driver with no bus
  that day has no block (`blocks: []`) but the record is still in `time_offs`. `GET /scheduler` gives only the dates asked for.
- **Overlaps**: every run on that bus, date and time, whoever drives it (School Bus route runs too), except cancelled runs.
  `kept` = Keep was marked for that run. `to_decide` = overlaps not kept (per block and in total): ring + "N trip(s) to decide",
  or "trips kept" when every overlap is kept.
- **Dialog trips list** (a block was clicked): `overlaps` filtered by the block's `date` + `vehicle_id`. Keep / Kept toggles at
  once (`PUT` / `DELETE …/keeps/:occurrence_id?date=`); a run that is not in the time off → `422 not_overlapping`. Open Trip =
  select the run (`key`) on that date.
- Keeps stay when the record is edited; a kept run that no longer overlaps is just not listed.
