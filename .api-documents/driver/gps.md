# Driver app — GPS, geofence and settings

The phone is the bus's GPS: it sends its position while a trip runs or is coming, and the 30 m geofence of each point
starts the Arrive countdown. The office sees the bus in Live Map, Ops Control and School Live Ops; parents and clients on
tracking links; Trip History keeps the trace.
Conventions: [README.md](README.md). Paths start with `/api/v1`. Needs a picked company.

## Contents

1. [App settings](#1-app-settings-get-driverconfig)
2. [Send positions](#2-send-positions-post-driverpositions)
3. [Geofence alert](#3-geofence-alert-post-driverrunsidgeofence)
4. [How an arrival is confirmed](#4-how-an-arrival-is-confirmed)
5. [On Shift / Off Shift: `PUT /driver/shift`](#5-on-shift--off-shift-put-drivershift)
6. [Still here: `POST /driver/shift/still_here`](#6-still-here-post-drivershiftstill_here)
7. [Started without GPS](#7-started-without-gps)

---

## 1. App settings: `GET /driver/config`

Read on sign-in and after Switch Company:

```json
{ "data": {
  "gps": { "accuracy": "best", "interval_seconds": 5, "distance_filter_m": 10, "heartbeat_seconds": 300, "geofence_radius_m": 30,
           "arrive_countdown_seconds": 10, "leave_countdown_seconds": 10, "after_trip_minutes": 15, "max_points": 500,
           "warm_up_seconds": 60, "idle_distance_filter_m": 100, "idle_interval_seconds": 60, "idle_radius_m": 200,
           "idle_minutes": 30, "network_fix_seconds": 900 },
  "shift_reminder": { "after_trip_minutes": 30, "next_trip_hours": 5, "gaps_minutes": [30, 30, 120, 240], "mute_minutes": 120 },
  "start_early_minutes": 60, "late_warning_minutes": 30, "pickup_grace_minutes": 2,
  "reasons": { "skip_stop": ["No Passengers", "..."], "skip_trip": ["Traffic Congestion", "..."], "force_end": ["Vehicle breakdown", "..."] },
  "date_format": "dmy", "time_format": "24",
  "earnings": { "visible": true, "scope": "live", "own": true }
} }
```

- `gps` is the same for every company (no per-company settings): best accuracy (iOS `kCLLocationAccuracyBest`, Android
  `PRIORITY_HIGH_ACCURACY`), a point every `interval_seconds` **and** at least `distance_filter_m` moved (nothing while
  stopped at a light), a forced point every `heartbeat_seconds` when not moving, a native geofence of
  `geofence_radius_m` around each point, and positions for `after_trip_minutes` after the trip ends.
- On shift with **no trip** (the second row of keys; V2 24/11/2026): after going On Shift ask for precise fixes for `warm_up_seconds`,
  then one fix per `idle_distance_filter_m` moved and at most one per `idle_interval_seconds`. After `idle_minutes` within
  `idle_radius_m`, switch the GPS chip off: register an OS geofence of `idle_radius_m`, take one network (Wi-Fi / cell) fix every
  `network_fix_seconds` (15 min) and send [Still here](#6-still-here-post-drivershiftstill_here) instead of the same position. The geofence
  exit (or a network fix outside the circle) turns GPS back on. On a trip use the trip numbers above; after it ends go back to these.
  Off shift nothing is sent.
- `shift_reminder` ("Still working?", local notifications on the phone; the server sends nothing): the first one comes when the driver
  is On Shift, no trip is under way, `after_trip_minutes` have passed since the last trip ended (or since going On Shift) and the
  next trip is more than `next_trip_hours` away (or none is left today). If ignored it comes again after each of `gaps_minutes`
  in turn (30, 30, then 120, then 240 for ever: "Reminders now come less often."); **I'm Still Working** mutes it `mute_minutes`
  (or until the next trip if sooner) and the count starts again; **Go Off Shift** = `PUT /driver/shift`. A trip starting, or a trip
  assigned within `next_trip_hours`, cancels the reminders; reschedule them when the runs change. Never switch the driver off by itself.
- `start_early_minutes` / `late_warning_minutes`: Swipe to start opens 60 minutes before; more than 30 minutes late shows
  the warning. `pickup_grace_minutes` (the company's setting, 0–30, default 2): at a pick-up point with names, wait for
  every child expected there until the point's `planned_time` + this many minutes ("Wait for 2 children · you may leave
  at 07:12 · 2 min after the scheduled time"); after that Leave is allowed (the server still answers `attendance_needed`
  until the children are ticked or Leave is sent with `force: true`). `reasons`: the lists for Skip, Skip Trip and Force End ([driving.md § 13](driving.md#13-errors-and-reasons)).
- `date_format` (`dmy`, `mdy`, `ymd`, `dmon`) and `time_format` (`24`, `12`): the company's defaults for the Configurations
  screen (the driver may change them on the phone).
- `earnings`: the My Earnings row (`visible`, `scope` `live` / `confirmed`, `own`), the company's Show Pay to Drivers
  setting ([earnings § 1](earnings.md#1-when-to-show-the-row-get-driverconfig)).

## 2. Send positions: `POST /driver/positions`

`{ points: [ { at, lat, lng, speed_kmh, heading, accuracy_m, battery_pct, gsm_bars } ] }` → `{ recorded, run_id, vehicle, arrived }`.

```json
{ "data": { "recorded": 12, "run_id": 812, "vehicle": { "id": 7, "plate": "PD997M" }, "arrived": [0], "shift": true } }
```

- Send in batches (every 15–30 s while driving is fine; up to `max_points` points), oldest first or in any order.
  When offline, keep the points and send them when back: late points go into the trip's trace and do not move the bus
  back on the map.
- `at` ISO 8601 (required), `lat` / `lng` (required), `speed_kmh`, `heading` (degrees), `accuracy_m` (the phone's
  accuracy: shown to the office as GPS Good / Fair / Poor), `battery_pct`, `gsm_bars` (0–4). Points older than 48 hours
  are dropped; times in the future count as now.
- Off shift (and no trip on the road) nothing is stored: `recorded: 0`, `shift: false`. `shift` in every answer is the driver's flag.
  On shift with no trip the newest point is kept as the driver's latest place under the company picked on the phone (one place, no history).
  A driver on shift with **no vehicle** is shown to that company in Convoy OS Live Map (On Shift, No Vehicle; V4-A4): the app must keep sending
  these points (idle numbers in [§ 1](#1-app-settings-get-driverconfig)) while On Shift with no vehicle, not only around trips. Switch Company clears the place for the old company.
- The points go to the trip the driver has on the road (or the bus's run at that time) and to the bus the driver is on
  (`vehicle`). A driver on no bus today: `recorded: 0, vehicle: null` (nothing stored).
- `arrived`: positions of points the server just marked as arrived from these points (§ 4) — refresh Trip Details.
- `422` "Each point needs at (ISO 8601), lat and lng", "Send 500 points at most".

## 3. Geofence alert: `POST /driver/runs/:id/geofence`

`{ position, event: "enter" | "exit", at }` — at once, when the phone's geofence fires for a point of the trip on the road
(also start the app's 10-second Arrive countdown). → `{ position, entered_at, exited_at, arrived_at }`.

- `enter`: the server starts its 15-second clock for the point, and arrives at once when the bus's last report is slow
  (5 km/h or less) — `arrived_at` is then set.
- `exit` before arriving = drove past: the clock is cleared.
- The driver's Arrive ([driving.md § 3](driving.md#3-arrive-at-a-point-post-driverrunsidarrive)) still records the
  arrival; send it after the countdown as usual (the first arrival time is kept).
- `422` code `not_started` when the trip is not on the road; "event must be enter or exit".
- Point 1 while a separate standby area is open (not left or skipped, [driving § 14](driving.md#14-standby-area-post-driverrunsidstandby_arrive--standby_leave--standby_skip)):
  ignored (nothing recorded, `entered_at` null). The app should not start the Arrive countdown for Point 1 then either.

## 4. How an arrival is confirmed

Dual trigger (decided 26/10/2026): the phone's geofence gives the fast alert; the server confirms from the GPS. The next
point not reached yet is marked arrived when the bus is inside its 30 m circle **and** either slow (5 km/h or less) or
inside for 15 seconds (from the alert, or the first point inside). A bus driving past in the next lane does neither.
Point 1 is never confirmed while a separate standby area is open (the bus is at or heading to the standby area).
This fills an arrival the driver did not send (the phone in a pocket, the app closed); Leave stays the driver's.

## 5. On Shift / Off Shift: `PUT /driver/shift`

The switch on the Drive tab. **One flag for the driver** (not per company): it survives a reinstall or a second phone
(`shift` in `GET /driver/session`). `{ on: true | false, at }` → `{ data: { on, changed_at } }`.

- Flip at once in the app and send it; `at` is when the switch was flipped on the phone (an older `at` than the last change is
  ignored and the answer shows the real state, so an offline replay never undoes a newer change). The same state again changes nothing.
- `422` code `on_a_trip` "You cannot go Off Shift while a trip is under way": a trip is started and not ended at **any** company
  the driver works for. Show the "You're on a trip" sheet and keep the switch on.
- Starting a trip or a disposal puts the driver On Shift by itself ([driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart),
  [disposal § 2](disposal.md#2-start-the-disposal-post-driverrunsiddisposal_start)); show the "You'll go On Shift" dialog before. After the trip the
  driver stays on shift until they switch off.
- Off shift the app sends no position and `POST /driver/positions` stores none. Convoy OS shows no shift for now; the server keeps
  the changes with their time for later.

## 6. Still here: `POST /driver/shift/still_here`

`{ at }` → `{ data: { on } }`. The parked phone (GPS chip off, [§ 1](#1-app-settings-get-driverconfig)) says it is still there without a position, so the
office does not think it went silent and the last place is kept. Send it with each network fix that stays inside the circle. Off shift it
does nothing (`on: false`; stop the timer).

## 7. Started without GPS

At Start (and Start Disposal) with the phone's GPS off the app shows "GPS is off": **Turn On GPS**, or **Continue Without GPS**. The second
one sends `gps_off: true` with the start action ([driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart)); ask once per trip. The
server stores `gps_off_at` on the run (run list, Trip Details, Trip History), Ops Control raises the alert `gps_off` "Started without GPS at 07:48"
and Trip History writes the same line. If GPS comes back during the trip, tracking goes on as normal.
