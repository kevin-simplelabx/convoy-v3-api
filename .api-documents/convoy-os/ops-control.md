# Ops Overview — API Guide

Ops Overview (renamed from **Ops Control** on 17/12/2026; menu Today › Right Now; rail icon `desktop_windows`, page id `opsctl`;
**the API paths stay `/ops_control`**) is a control-station view of every trip whose first pick-up is in the next
2 hours. Each run is checked against fixed rules so the duty team can call the driver in time. You need the `vehicles` or
`plans` permission to see it. A Convoy Admin can see it but cannot acknowledge. Conventions are in
[README.md](../README.md); paths start with `/api/v1`.

The prototype ran on a demo clock with sample trips. The API uses **real data at server time**:

- runs that have a bus
- the driver's Convoy Driver app sign-in, and when they tapped Start / End
- the bus's last GPS report (the same data as [Live Map](live-map.md))
- what was recorded at the first pick-up

Alerts are stored. They are raised, cleared and escalated every time the board loads, and by a background job every
minute. **Poll `GET /ops_control` every 10–15 s.** Play the alarm sound on the FE when a new `severity: 2` alert `id`
appears.

> Until the driver app sends sign-ins, Start and GPS, staging uses sample data. `bin/rails live_map:simulate` covers these
> cases: logged in or not, started or not, on the way, running late, and no GPS. The rules only fire while runs are around
> the current time, so run it during the day.

## Contents

1. [The board](#1-the-board)
   - [1.1 Trip Status and Device](#11-trip-status-and-device-v5-d3)
   - [1.2 Trip details drawer and Locate](#12-trip-details-drawer-and-locate-v5-d3)
2. [Rules](#2-rules)
3. [Acknowledge](#3-acknowledge)
4. [Alert Log](#4-alert-log)
5. [Front-end only](#5-front-end-only)

---

## 1. The board

`GET /ops_control?tab=needs_action&client_id=&q=&sort=asc`

| Param | Values |
| --- | --- |
| `tab` | `needs_action` (default: trips with an alert of severity 1 At Risk or 2 Action Now, i.e. the row's `severity > 0`), `all`, `not_started`, `running`, `ended` |
| `client_id` | a client from `data.clients` |
| `q` | plate, driver, trip title, TID or client |
| `sort` | `asc` (earliest first pick-up first, default) or `desc` |

```json
{ "data": {
    "kpis": { "next_2_hours": 3, "window_until": "2026-11-02T10:00:00+08:00", "running": 3, "action_now": 3, "unacknowledged": 3,
              "at_risk": 1, "on_time_today": 50, "on_time_count": 1, "started_today": 2, "late_today": 1 },
    "banner": { "count": 3, "more": 0,
                "trips": [ { "occurrence_id": 40, "first_pickup_at": "2026-11-02T07:30:00+08:00", "plate": "SBA0004D",
                             "message": "No GPS for 7 min", "title": "WEN Shuttle", "trip_label": "TID000004", "client": "Google",
                             "route": "Boon Lay MRT to Mapletree Business City", "raised_at": "2026-11-02T08:00:00+08:00",
                             "escalated": false, "driver": { "name": "Tan Wei Ming", "phone": "+6591234471" } } ] },
    "tab": "needs_action",
    "counts": { "needs_action": 4, "all": 5, "not_started": 2, "running": 3, "ended": 0 },
    "clients": [ { "id": 3, "name": "Google" } ],
    "rows": [ {
      "id": 37, "key": "t12|2026-11-02|0|1|1", "date": "2026-11-02", "trip_label": "TID000001", "title": "WEN Shuttle",
      "client": { "id": 3, "name": "Google" }, "route": "Boon Lay MRT to Mapletree Business City", "school": false,
      "vehicle_id": 48, "plate": "SBA0001A",
      "driver": { "name": "Tan Wei Ming", "phone": "+6591234471", "shift": { "on": true, "since": "2026-11-02T06:36:00+08:00" } },
      "first_pickup_at": "2026-11-02T08:10:00+08:00", "ends_at": "2026-11-02T10:00:00+08:00", "timeline_from": "2026-11-02T07:55:00+08:00",
      "state": "action_now", "severity": 2, "arrived_at": null, "started_at": null, "early_min": null, "late_min": null,
      "trip_status": { "step": "not_started", "point_no": null, "stop_name": null, "distance_m": null, "eta_at": null, "points_done": 0,
                       "points_total": 3, "report_by": null, "picking_up": null, "first_pickup_at": "2026-11-02T08:10:00+08:00",
                       "app_open": false, "ended_at": null, "on_contractor_app": false },
      "device": { "status": "app_not_open", "urgent": false, "source": "tracker", "last_seen_at": "2026-11-01T18:30:00+08:00",
                  "last_fix_at": "2026-11-02T07:59:50+08:00", "moving": null },
      "app": { "status": "not_logged_in", "started_at": null, "ended_at": null, "signed_in_at": null, "last_seen_at": "2026-11-01T18:30:00+08:00" },
      "gps": { "status": "to_first_pickup", "last_ping_at": "2026-11-02T07:59:50+08:00", "distance_m": 300, "stops_reached": 0, "stops": 2,
              "speed_kmh": 24.0, "moving": true },
      "eta": { "at": null, "late_minutes": null },
      "alerts": [ { "id": 21, "kind": "login", "severity": 2, "message": "Driver not logged in to the Convoy Driver app",
                    "raised_at": "2026-11-02T08:00:00+08:00", "acknowledged_at": null, "acknowledged_by": null, "escalated": false },
                  { "id": 22, "kind": "start", "severity": 1,
                    "message": "Trip not started. First pick-up in 10 min. Driver is 300 m away but has not started", "…": "…" } ],
      "can_acknowledge": true, "acknowledged": null } ] },
  "meta": { "now": "2026-11-02T08:00:00+08:00", "duty": "Nur Aisyah",
            "rules": { "login_minutes": [20, 10], "start_minutes": [15, 5], "eta_late_minutes": [2, 5], "miss_after_minutes": 2,
                       "late_after_minutes": 2, "gps_minutes": [3, 6], "early_shown_minutes": 10, "escalate_after_minutes": 3,
                       "window_ahead_minutes": 120, "window_behind_minutes": 15 } } }
```

**Which runs are listed:** runs with a bus, not cancelled, whose first pick-up is up to 2 hours from now and that ended
less than 15 minutes ago; plus a run started with Start Trip Early, from its start until 10 minutes after its first pick-up. A run without a bus belongs to the Scheduler's Unassigned list.

**KPIs** (cover all runs, not filtered):

| Tile | Field |
| --- | --- |
| Trips in Next 2 Hours | `next_2_hours` ("First pick-up before `window_until`") |
| Running Now | `running` |
| Action Now | `action_now`, with "`unacknowledged` alerts not acknowledged" or "All acknowledged" |
| At Risk | `at_risk` |
| On-Time Starts Today | `on_time_today` % (`null` → N/A); "`on_time_count` of `started_today` at first pick-up on time" |
| Late Starts Today | `late_today`: more than 2 min late, or not at the first pick-up at all |

**Banner:** "`count` trips need action now". It lists `trips` (up to 3) with Call (`tel:` the driver's phone) and
Acknowledge. Add "+`more` more in the table below" when `more` > 0. `escalated: true` means it went to the Ops Manager.

**Tabs:** use `counts`. They follow the client and search filters, as in the prototype.

**Row fields:**

- `state` drives the status chip and row colour:

  | `state` | Chip | Tone |
  | --- | --- | --- |
  | `action_now` | Action Now | danger |
  | `at_risk` | At Risk | warning |
  | `on_route` | On Route | success |
  | `on_the_way` | On the Way | success |
  | `ready` | Ready (logged in, not started) | info |
  | `scheduled` | Scheduled | info |
  | `completed` | Completed (row faded) | neutral |
  | `missed` | Missed (row faded): not started within 2 hours of the first pick-up; no alerts, `trip_status.step` and `app.status` stay `not_started`; in the `ended` tab | danger |
  | `after` | Assigned After Start: got its bus after the first pick-up time and the driver has not started it; no alerts. In `not_started` (first 2 hours), then in `ended` | neutral |

- `started_at`, `early_min`, `late_min`: when the driver pressed Start and how many whole minutes before (`early_min`) or after
  (`late_min`) the first pick-up's planned time (the other is `null`). Show "Started 06:50 · 75 min early" / "Started 08:40 · 35 min late" in the
  Driver App column sub-line when set (late is orange). An `early` alert (severity 0) is the teal info line under the row: no
  alarm, the row stays out of Needs Action; show **Acknowledge** on it when `can_acknowledge`.
- Time and countdown:
  - Show `first_pickup_at`.
  - Countdown before the pick-up: "in N min". After it: "N min overdue".
  - Once arrived (`arrived_at` set): "Arrived on time", or "Arrived N min late" when more than 2 min late.
- `trip_status` and `device` (V5-D3): the **Trip Status** and **Device** columns, see [§ 1.1](#11-trip-status-and-device-v5-d3).
  `school`: a School Run or School Bus run (Pick-up Order and students in the drawer).
- `app.status` (Driver App column; the V5 page still draws it — kept, see § 1.1):

  | `app.status` | Label and sub-line |
  | --- | --- |
  | `not_logged_in` | Not Logged In, "Last seen" `last_seen_at`. Red within 20 min of the pick-up. |
  | `not_started` | Not Started |
  | `started` | Started at `started_at` (the driver pressed Start; not at the first pick-up yet) |
  | `running` | Running, "Started" `started_at` (reached the first pick-up: the trip is under way) |
  | `ended` | Trip Ended |
  | `no_account` | No App: the driver was typed in, with no app account |

- `gps.status` (GPS column):

  | `gps.status` | Label and sub-line |
  | --- | --- |
  | `to_first_pickup` | `distance_m` to the first pick-up (show km above 1000), plus how long ago `last_ping_at` was |
  | `on_route` | Stop `stops_reached` of `stops` |
  | `no_signal` | No signal, "Last ping N min ago" |
  | `at_drop_off` | At drop-off |
  | `on_contractor_app` | On {`client.name`}'s app: the driver chose Continue on the main contractor's app in the Convoy Driver app (a sub-contracted trip with Require Main Contractor App), so no GPS or stop reaches us; the run raises no alert until it ends |

  `gps.speed_kmh` (last report) and `gps.moving` (over 3 km/h; `null` with no speed reported) → "Moving" / "Not moving" on the
  `to_first_pickup` sub-line.

- `eta` (ETA column):
  - `eta.at` is set once the driver has started.
  - It is a straight line at 30 km/h from the last position.
  - Show `+late_minutes min` when more than 2, otherwise "On time".
  - Not started shows N/A; arrived shows "At first pick-up".
- Timeline bar:
  - The bar runs from `timeline_from` (15 min before the first pick-up) to `ends_at`.
  - The marker is at `first_pickup_at`.
  - Draw the scale from now − 15 min to now + 2 h; the "now" line uses `meta.now`.
- Issue column:
  - Show `alerts[0].message`, and "(+N more)" when there are more alerts.
  - `alerts` is ordered most severe first. Their messages are live: the minutes update on every load.
- Acknowledge:
  - Show the button when `can_acknowledge` is true.
  - Once every open alert is acknowledged, `acknowledged` = `{ at, by }`. Show "Acknowledged HH:MM by Name".
- Call: `tel:` + `driver.phone`.
- `driver.shift` (V5-A1; row and trip details drawer): the driver's Convoy Driver app shift, `{ on, since }`. Under the name: `on` →
  "On shift since 06:36" (green; just "On shift" when `since` is null = never switched in the app), else "Off shift" (grey). `null` when the
  driver has no app account (typed-in, replacement or external driver). Full log: [fleet.md § 2.4](fleet.md) Shift Log.

### 1.1 Trip Status and Device (V5-D3)

The trip's progress (`trip_status`, in the Driver app's words) is kept apart from what the device sends (`device`), so a late
trip is not mixed up with a phone that stopped sending. Action Now / At Risk badges and the alert line stay above and under
the status (`state`, `alerts`).

**`trip_status.step`** → label (dot colour) and detail line:

| `step` | Label | Detail line |
| --- | --- | --- |
| `not_started` | Not Started (grey) | `app_open` → "Driver has the app open · first pick-up HH:MM", else "First pick-up HH:MM" (`first_pickup_at`) |
| `at_standby` | At Standby Area (teal) | "Waiting near Point 1 · report by HH:MM" (`report_by`) |
| `to_point` | `point_no` 1 → "On The Way to Point 1"; else "Going to Point `point_no`" (teal / green) | Point 1: "`distance_m` away · ETA HH:MM" (m below 1000, else km with 1 decimal; leave out ETA when `eta_at` is null). Later: "`points_done` of `points_total` points done · next `stop_name`" |
| `at_point` | Arrived at Point `point_no` (green) | "`stop_name`" + " · picking up `picking_up`" when set (school trips) |
| `ended` | Trip Ended (grey) | "Ended HH:MM · `points_done` of `points_total` points" (`ended_at`) |

- **At Standby Area** = the driver tapped **Arrive at Standby Location** and has not tapped Go to Point 1 / Skip Standby. Only trips
  with a separate Standby Area have it; School Run and School Bus runs have no standby in Convoy OS, so the prototype's "school trip within
  0.9 km of Point 1" guess is not used.
- **Arrived at Point n** lasts until the driver leaves the point (Leave / Skip); the last point stays "Arrived" until the trip ends.
- Point numbers are the Driver app's (a School Bus run counts the school: last in the morning, Point 1 in the afternoon).
- `distance_m` / `eta_at`: straight line from the bus's last position (ETA at 30 km/h, only with a fix in the last 180 s and after Start).
- `on_contractor_app: true`: the driver continues in the main contractor's app; nothing about the road reaches us (no points, no GPS).

**`device.status`** → label (icon, colour) and detail line "Phone · …" / "GPS tracker · …" (`source` `phone` | `tracker`; a tracker
wins over the phone, as on Live Map):

| `status` | Label | Detail |
| --- | --- | --- |
| `app_not_open` | App Not Open (`phonelink_off`) | "last seen …" (`last_seen_at`, "never" when null) |
| `signed_off` | Signed Off Trip (`smartphone`, grey) | "trip ended HH:MM" (`trip_status.ended_at`) |
| `no_gps` | No GPS Signal (`location_off`, red) | "last location N min ago" (`last_fix_at`; "no location yet" when null) |
| `online` | Online (`smartphone`, green) | "GPS Ns ago · moving / not moving" (`last_fix_at`, `moving`) |

- Checked in this order. `app_not_open` = no Convoy Driver app sign-in now (also for a typed-in driver with no app account).
- No GPS = the last fix is over **180 s** old (or none).
- `urgent: true` → red: App Not Open on a run not done, from 20 min before the first pick-up (only for a driver with an app account);
  No GPS Signal (not while `on_contractor_app`). Otherwise grey / green as above.

The old `app` / `gps` objects stay (the V5 page still draws the Driver App and GPS columns); drop them when the FE no longer reads them.

### 1.2 Trip details drawer and Locate (V5-D3)

`GET /ops_control/runs/:id` — click a row (or its Locate button). Same access as the board. Only runs of today or yesterday
(past midnight); others → 404.

`data` = the row from § 1 (all its fields: `trip_status`, `device`, `alerts`, `driver` with `phone` and `shift`, …) plus:

```json
{ "vehicle": { "id": 52, "plate": "PD6604E", "make": "Mercedes-Benz", "model": "Sprinter" },
  "progress": { "points_done": 2, "points_total": 3, "percent": 67 },
  "stops": [
    { "number": 1, "position": 0, "name": "Blk 101 Bedok North", "lat": 1.3305, "lng": 103.9373, "kind": "pick_up", "school": false,
      "planned_at": "2026-11-03T06:30:00+08:00", "state": "done", "done_at": "2026-11-03T06:31:00+08:00", "skipped": false, "about_at": null,
      "students": { "expected": 2, "boarded": 1, "no_show": 1 } },
    { "number": 2, "name": "Blk 32 Siglap", "state": "next", "about_at": "2026-11-03T06:52:00+08:00",
      "students": { "expected": 1, "boarded": 0, "no_show": 0 }, "…": "…" },
    { "number": 3, "name": "St. Stephen's School", "kind": "drop_off", "school": true, "state": "upcoming", "students": null, "…": "…" } ],
  "students": { "total": 3, "boarded": 1, "on_board": 1, "no_show": 1, "not_riding": 1, "all_dropped_off": false },
  "position": { "lat": 1.325, "lng": 103.932, "recorded_at": "2026-11-03T06:49:40+08:00", "source": "phone", "device_status": "moving",
                "location_off": null, "off_shift_since": null, "gps_lost_minutes": null, "google_maps_url": "https://www.google.com/maps/search/?api=1&query=1.325000,103.932000" } }
```

- `position.device_status` = the [Live Map](live-map.md) ring (V6-B2): for a phone also `location_off` (`location_off { reason, since }`:
  `perm` / `svc` / `signal` from the Driver app, `app` when the phone is silent 3 min) or `off_shift` (`off_shift_since`), from the
  run's driver's Driver app report (Live Map § 1.2.1). The row's `device` column (§ 1.1: `app_not_open` / `signed_off` / `no_gps` /
  `online`) is unchanged: a phone with location off shows `no_gps` there once 180 s pass; use `position.location_off.reason` to say why.

Drawer:
- Header: `title`, `trip_label` · `client.name`, `route`; Trip Status and Device as in § 1.1; vehicle and driver (+ shift).
- Progress bar: `progress.percent`, "`points_done` of `points_total` points done".
- List title: `school` → "Pick-up Order", else "Stops". Per stop: number, `name`, "Planned HH:MM" (`planned_at`), and by `state`:
  `done` / `current` → "Done HH:MM" (`done_at`; "Skipped" when `skipped`); `next` → "Next · about HH:MM" (`about_at`: the ETA with a
  fresh fix, else the planned time); `upcoming` → nothing. `kind`: `pick_up` | `drop_off` | `both` | `via` (road pin).
- Students (school trips only; **counts only**, names stay in School Live Ops), `stops[].students` on pick-up points:
  `done` → "`boarded` of `expected` boarded"; `current` → "Boarding now"; else "`expected` to pick up". A drop-off point: "School · drop-off"
  when `school`, else "Drop-off". Children not riding today (Bus Not Required, Not Boarding) are left out of `expected`.
- Total line: "`students.boarded` of `students.total` students on board", + " (all dropped off)" when `all_dropped_off`.
- Call: `tel:` + `driver.phone` ("Call {first name}").

Locate (dialog): title "Locate {plate}", sub "{driver} · {title}", Trip Status and Device lines, map with the stops (`stops[].lat/lng`,
numbered pins, tooltip `name`) and the bus at `position`. `position.gps_lost_minutes` set → "No GPS for N min. The bus is shown
where the {source} last reported it (hh:mm:ss of `recorded_at`)". Coordinates `lat, lng` (5 decimals), Open in Google Maps
(`google_maps_url`), Call. `position: null` = the bus has never reported. Refetch while open (every 10–15 s, as the board).

## 2. Rules

These are the same as the prototype. They are fixed values returned in `meta.rules`, so the Rules card text can be static.

| Kind | Raised when | Warning | Action |
| --- | --- | --- | --- |
| `login` | Driver not logged in to the app before the first pick-up | 20 min before | 10 min before |
| `start` | Trip not started (the message adds "Driver is N m away" when under 1 km) | 15 min before | 5 min before |
| `eta` | Started; ETA to the first pick-up is late by | more than 2 min | more than 5 min |
| `miss` | Not at the first pick-up 2 min after the scheduled time | — | always |
| `late` | Reached the first pick-up more than 2 min late (shown for 10 min after arriving) | always | — |
| `gps` | Started, and no GPS for | 3 min | 6 min |
| `early` | The driver used **Start Trip Early** (more than 60 min before the first pick-up; no approval). **Info, severity `0`** (teal fast-forward icon): message "Started early: 75 min before first pick-up (Start Trip Early). No action needed". No alarm, no escalation, **not** in At Risk / Action Now, the tab `needs_action`, the red banner or `kpis`. Raised at the start (within a minute, even when the first pick-up is over 2 hours away), shown until 10 min after the first pick-up (`meta.rules.early_shown_minutes`); acknowledge it like the others | — | — |
| `gps_off` | The driver started with **Continue Without GPS** (Convoy Driver app: "If you continue without GPS, your company will be notified."). Message "Started without GPS at 7:48 AM". Raised at start (within a minute), stays until the run ends, acknowledge it like the others | — | always |

- Severity is `0` for Info (only `early`: a trip with just that alert has row `severity: 0`, so it is not on the Needs Action tab), `1` for Warning (At Risk) and `2` for Action.
- An alert **clears** by itself when its condition stops. For example, the driver logs in, or the warning becomes an
  action, which is a new alert.
- Action alerts not acknowledged within 3 minutes are **escalated** (`escalated: true`) to the Ops Manager. Only the time
  is recorded; no message is sent yet.
- Runs that have ended raise nothing, nor do runs the driver continues on the main contractor's app (`gps.status: "on_contractor_app"`).

## 3. Acknowledge

`POST /ops_control/runs/:id/acknowledge` (`:id` = the row `id` or the banner `occurrence_id`) returns:

```json
{ "acknowledged": 2, "at": "2026-11-02T08:04:00+08:00", "by": "Nur Aisyah" }
```

- Info alerts (`early`) can be acknowledged too (`can_acknowledge` is true while one is open).
- It acknowledges every open alert of the run, as the signed-in user (the person on duty, `meta.duty`).
- It stops the alarm and the escalation. The trip **stays flagged** until the problem clears.
- Returns 422 "Nothing to acknowledge on this trip" when nothing is open and unacknowledged.
- Reload the board afterwards.

## 4. Alert Log

`GET /ops_control/log` returns the alerts raised today, newest first (60):

```json
{ "data": [ { "id": 21, "occurrence_id": 37, "kind": "login", "severity": 2, "message": "Driver not logged in to the Convoy Driver app",
              "raised_at": "…", "plate": "SBA0001A", "title": "WEN Shuttle", "trip_label": "TID000001", "client": "Google",
              "status": "acknowledged", "acknowledged_at": "…", "acknowledged_by": "Nur Aisyah", "escalated_at": null, "cleared_at": null } ],
  "meta": { "count": 1 } }
```

- `message` is the text at the time the alert was raised. `kind: "early"` has `severity: 0`: teal fast-forward icon.
- `status` maps to these chips: `open` (danger / warning), `acknowledged` (info), `escalated` (danger), `cleared`
  (success).
- The sub-line is the trip and client, plus "Acknowledged HH:MM by Name".
- The count reads "`meta.count` alerts today".

## 5. Front-end only

The FE handles these without the API:

- The alarm sound on new red alerts: compare alert `id`s between polls.
- Full Screen, How It Works and the ⓘ explainers.
- The clock (`meta.now` plus elapsed time) and the company / date header.

The Convoy OS "Requests" banner above Ops Overview (School Bus applications) is fed by `GET /bus_requests/alerts`
([school-bus-parents § 6](school-bus-parents.md#6-alerts-and-the-0800-email)).
