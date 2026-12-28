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
6. [Status message: `POST /driver/status`](#6-status-message-post-driverstatus)
7. [Started without GPS](#7-started-without-gps)
8. [Shift History: `GET /driver/shifts`](#8-shift-history-get-drivershifts)

---

## 1. App settings: `GET /driver/config`

Read on sign-in and after Switch Company:

```json
{ "data": {
  "gps": { "accuracy": "best", "interval_seconds": 5, "distance_filter_m": 10, "heartbeat_seconds": 300, "geofence_radius_m": 30,
           "arrive_countdown_seconds": 10, "leave_countdown_seconds": 10, "after_trip_minutes": 15, "max_points": 500,
           "warm_up_seconds": 60, "idle_distance_filter_m": 100, "idle_interval_seconds": 60, "idle_radius_m": 200,
           "idle_minutes": 30, "status_seconds": 120 },
  "shift_reminder": { "after_trip_minutes": 30, "next_trip_hours": 5, "gaps_minutes": [30, 30, 120, 240], "mute_minutes": 120 },
  "start_early_minutes": 60, "late_warning_minutes": 30, "pickup_grace_minutes": 2,
  "reasons": { "skip_stop": ["No Passengers", "..."], "skip_trip": ["Traffic Congestion", "..."], "force_end": ["Vehicle breakdown", "..."] },
  "date_format": "dmy", "time_format": "12",
  "earnings": { "visible": true, "scope": "live", "own": true }
} }
```

- `gps` is the same for every company (no per-company settings): best accuracy (iOS `kCLLocationAccuracyBest`, Android
  `PRIORITY_HIGH_ACCURACY`), a point every `interval_seconds` **and** at least `distance_filter_m` moved (nothing while
  stopped at a light), a forced point every `heartbeat_seconds` when not moving, a native geofence of
  `geofence_radius_m` around each point, and positions for `after_trip_minutes` after the trip ends.
- On shift with **no trip** (the second row of keys; V2 24/11/2026): after going On Shift ask for precise fixes for `warm_up_seconds`,
  then one fix per `idle_distance_filter_m` moved and at most one per `idle_interval_seconds`. After `idle_minutes` within
  `idle_radius_m`, switch the GPS chip off and register an OS geofence of `idle_radius_m`: its exit turns GPS back on. On a trip use the
  trip numbers above; after it ends go back to these. A parked phone is not silent: the [status message](#6-status-message-post-driverstatus)
  goes every `status_seconds` (2 min) while On Shift, with or without a position. Off shift only the one Off Shift message is sent.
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
  screen (the driver may change them on the phone; send Time Format to
  `PATCH /driver/account` too, [auth § 7.4a](auth.md#74a-time-format-patch-driveraccount)).
- `earnings`: the My Earnings row (`visible`, `scope` `live` / `confirmed`, `own`), the company's Show Pay to Drivers
  setting ([earnings § 1](earnings.md#1-when-to-show-the-row-get-driverconfig)).

## 2. Send positions: `POST /driver/positions`

`{ points: [ { at, lat, lng, speed_kmh, heading, accuracy_m, approximate, mock, battery_pct, gsm_bars } ] }` → `{ recorded, run_id, vehicle, arrived }`.

```json
{ "data": { "recorded": 12, "run_id": 812, "vehicle": { "id": 7, "plate": "PD997M" }, "arrived": [0], "shift": true } }
```

- Send in batches (every 15–30 s while driving is fine; up to `max_points` points), oldest first or in any order.
  When offline, keep the points and send them when back: late points go into the trip's trace and do not move the bus
  back on the map.
- `at` ISO 8601 (required), `lat` / `lng` (required), `speed_kmh`, `heading` (degrees), `accuracy_m` (the phone's
  accuracy: shown to the office as GPS Good / Fair / Poor), `battery_pct`, `gsm_bars` (0–4). Points older than 48 hours
  are dropped; times in the future count as now. Send `-1` or leave out `speed_kmh` / `heading` when the phone does not know them.
- `approximate` (boolean): the driver allowed **Approximate** location only (iOS reduced accuracy / Android coarse);
  `mock` (boolean): the OS flags the fix as a mock location (Android `isMock` / `isFromMockProvider`, iOS
  `sourceInformation.isSimulatedBySoftware`). Leave them out or `false` otherwise.
- The office's Live Map ring (device status) comes from these points: Moving at 2 km/h or more (or about 25 m moved when the
  phone gives no speed), Idle when stopped on a trip, Parked when stopped with no trip, **Weak GPS** when `accuracy_m` is over
  100 m, `approximate` or `mock`. A GPS tracker on the same bus wins over the phone while it reports.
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

The switch on the Drive tab. **One state for the driver** (not per company): it survives a reinstall or a second phone
(`shift` in `GET /driver/session`). The server keeps it as **periods** (On … Off), read back in [§ 8](#8-shift-history-get-drivershifts) and by the office.

`{ on: true | false, at, source?, event_id? }` → `{ data: { on, since } }`

| Field | |
| --- | --- |
| `on` | required |
| `at` | when it changed on the phone (ISO 8601; later than now = now) |
| `source` | `manual` (the switch, default) or `reminder` (**Go Off Shift** on the "Still working?" reminder). Trip / disposal starts are recorded by the server |
| `event_id` | a unique id the phone gives each change (≤ 64 chars). Send every change at once; **queue it while offline and send in order** with the same `event_id`: a repeat changes nothing |

- Answer `since`: when the current state began (On: the period's start; Off: the last end). `since: null` with `on: true` = never
  switched in the app (the app starts On; that start is not logged). Header line "since 06:12" (date too when not today) from it.
- An `at` older than the last change is ignored and the answer shows the real state, so an offline replay never undoes a newer change.
  The same state again changes nothing.
- `422` code `on_a_trip` "You cannot go Off Shift while a trip is under way": a trip is started and not ended at **any** company
  the driver works for. Show the "You're on a trip" sheet and keep the switch on.
- Starting a trip or a disposal puts the driver On Shift by itself ([driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart),
  [disposal § 2](disposal.md#2-start-the-disposal-post-driverrunsiddisposal_start)); show the "You'll go On Shift" dialog before. After the trip the
  driver stays on shift until they switch off.
- Off shift the app sends no position and `POST /driver/positions` stores none. Practice Mode sends nothing.
- Convoy OS sees the periods from the day the driver joined that company (Fleet > Drivers > Shift Log, Ops Overview).

## 6. Status message: `POST /driver/status`

`{ shift, loc, perm: { loc, always, batt, notif }, at }` → `{ data: { recorded, shift } }`. Tells the office **why** a phone may be
missing (permission off, phone Location off, no GPS fix, battery saver) and that it is alive. It replaces the old "Still here"
call (`POST /driver/shift/still_here` and `network_fix_seconds` are gone).

| Field | |
| --- | --- |
| `shift` | required, `true` / `false`: the app's On Shift switch. It is a cross-check: the shift itself changes only with [`PUT /driver/shift`](#5-on-shift--off-shift-put-drivershift) (which keeps the `on_a_trip` rule) |
| `loc` | required: `ok`, `perm` (no location permission), `bg` (Only while using the app), `svc` (phone Location turned off), `signal` (GPS fix lost), `saver` (battery saver / battery optimisation on, Android). Priority when several apply, and `ok` when Off Shift: `perm` > `bg` > `signal` (or `svc` when the phone's Location switch is off) > `saver` > `ok` |
| `perm.loc` | `precise` (default), `approximate` (`approx` also accepted) or `off` |
| `perm.always` | `true` = location All the time; `perm.batt` = `true` when battery optimisation is **off** (unrestricted; iOS: send `true`); `perm.notif` = notifications allowed. A key left out counts as `true` |
| `at` | when it happened on the phone (ISO 8601; later than now = now) |

When to send (the app's rules):

- **At once** when `shift`, `loc` or any `perm` value changes: going On / Off Shift, permission changed, phone Location off, GPS fix lost or back,
  battery saver on or off. Do not wait for the next position.
- **Every 2 minutes** (`gps.status_seconds`) while On Shift, on a trip or not, also while parked with the GPS chip off.
- **Off Shift**: send one message (`shift: false`, `loc: "ok"`), then stop.
- No data: keep only the **latest** message and send it when back online; `at` keeps the time it happened.

Answer: `recorded: false` = an older message than the one stored (by `at`), ignored; `shift` = the server's shift (as in the
[positions](#2-send-positions-post-driverpositions) answer): if it differs from the app's switch, follow the server and fix it with `PUT /driver/shift`.
Any message, even an ignored one, tells the server the phone is alive: with a position it is the "last heard from the phone" the office
uses (about 3 minutes of silence = Location Off, 10 minutes = Offline). One row per driver, overwritten; no history.
`422` for a missing `shift`, an unknown `loc` / `perm.loc` or a bad `at`. Practice Mode sends nothing.

## 7. Started without GPS

At Start (and Start Disposal) with the phone's GPS off the app shows "GPS is off": **Turn On GPS**, or **Continue Without GPS**. The second
one sends `gps_off: true` with the start action ([driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart)); ask once per trip. The
server stores `gps_off_at` on the run (run list, Trip Details, Trip History), Ops Control raises the alert `gps_off` "Started without GPS at 7:48 AM"
and Trip History writes the same line. If GPS comes back during the trip, tracking goes on as normal.

## 8. Shift History: `GET /driver/shifts`

Account > **Shift History** (and the Account row "Today X h Y min"). `?from=&to=` (dates, default the last 14 days ending today, 62 days at most;
`from` after `to` = 422). Days in the picked company's time zone.

```json
{ "data": {
  "now": { "on": true, "since": "2026-12-19T06:12:00+08:00" },
  "days": [
    { "date": "2026-12-19", "total_minutes": 98,
      "periods": [ { "from": "2026-12-19T06:12:00+08:00", "to": null, "continues": false, "continued": false, "started_by": "manual", "ended_by": null } ] },
    { "date": "2026-12-17", "total_minutes": 584,
      "periods": [ { "from": "2026-12-17T00:00:00+08:00", "to": "2026-12-17T01:10:00+08:00", "continues": false, "continued": true, "started_by": null, "ended_by": "manual" },
                   { "from": "2026-12-17T05:38:00+08:00", "to": "2026-12-17T14:12:00+08:00", "continues": false, "continued": false, "started_by": "manual", "ended_by": "manual" } ] },
    { "date": "2026-12-16", "total_minutes": 510,
      "periods": [ { "from": "2026-12-16T15:30:00+08:00", "to": "2026-12-17T00:00:00+08:00", "continues": true, "continued": false, "started_by": "manual", "ended_by": null } ] }
  ]
} }
```

- Only days with periods, newest first; periods oldest first. `to: null` = still on ("06:12 – now"; counted to now in `total_minutes`).
- A shift past midnight is **split**: `continues: true` on the first day (`to` = that midnight, show "midnight"), and the hours after
  midnight count on the next day (`continued: true`, from 00:00). (The prototype dropped them; the API keeps the real hours.)
- `started_by` / `ended_by`: `manual` | `trip_start` | `disposal_start` | `reminder`, on the piece that holds that start / end, else null.
- Row text: "05:52 – 14:40"; total "8 h 48 min" from `total_minutes`. The Account row shows today's total only when today has a period.

