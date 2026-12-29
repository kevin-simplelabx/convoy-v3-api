# Driver app — Driving a trip

On Route: Swipe to start (On the Way), Arrive and Leave (by hand or after the geofence countdown), Skip a point,
Take Attendance (tick or QR scan), Count passengers, Edit Route, Complete Trip, Force End Trip, Skip Trip, the main
contractor's app (Continue on {app} / Stay on Convoy Driver App).
Conventions: [README.md](README.md). Paths start with `/api/v1`. The trip and its points: [runs.md](runs.md).

## Contents

1. [How every action works](#1-how-every-action-works)
2. [Start the trip](#2-start-the-trip-post-driverrunsidstart)
3. [Arrive at a point](#3-arrive-at-a-point-post-driverrunsidarrive)
4. [Leave a point](#4-leave-a-point-post-driverrunsidleave)
5. [Skip a point](#5-skip-a-point-post-driverrunsidskip_stop)
6. [Take attendance](#6-take-attendance-post-driverrunsidattendance) (6.1 [Scan a boarding pass](#61-scan-a-boarding-pass-post-driverrunsidscan))
7. [Count passengers](#7-count-passengers-post-driverrunsidcount)
8. [Edit Route](#8-edit-route-patch-driverrunsidroute)
9. [Complete the trip](#9-complete-the-trip-post-driverrunsidcomplete)
10. [Force End Trip](#10-force-end-trip-post-driverrunsidforce_end)
11. [Skip the whole trip](#11-skip-the-whole-trip-post-driverrunsidskip)
12. [Main contractor app](#12-main-contractor-app-post-driverrunsidapp_choice)
13. [Errors and reasons](#13-errors-and-reasons)
14. [Standby area](#14-standby-area-post-driverrunsidstandby_arrive--standby_leave--standby_skip)
15. [Dry runs](#15-dry-runs-post-driverrunsiddrybriefed--dryphotos--drydone-put-driverrunsiddrystopsstop_id)
16. [Route changes](#16-route-changes-got-it-post-driverroute_changesidseen)

---

## 1. How every action works

Every action is `POST /driver/runs/:id/<action>` (Edit Route: `PATCH /driver/runs/:id/route`) with at least:

```json
{ "client_id": "6b1f0c2e-7d7a-4f53-9b0e-1f2a3c4d5e6f", "at": "2026-11-03T07:58:12+08:00" }
```

- `client_id`: a new UUID made by the app **for each action** (keep it with the action until the server answers).
  Sending the same `client_id` again does nothing the second time and answers `meta.replayed: true`. So when there is no
  signal, queue the actions with their `client_id` and `at`, and send them in order when back online ("You're offline,
  actions will be sent later").
- `at`: when it happened on the phone (ISO 8601). Times in the future count as now. Optional (now).
- The answer is the trip as in [`GET /driver/runs/:id`](runs.md#4-trip-details-get-driverrunsid) after the action, plus
  `meta: { replayed }`. Refresh the screen from it (points `record`, passengers `state`, `status`).
- `position` names a point: the `position` of `points` in Trip Details (not the number shown).
- Only the run's driver can act: a replaced trip answers `422` code `replaced`; cancelled `cancelled`; after the end
  `ended` (attendance can still be corrected). A School Bus run whose end time passed without a Start (`status: "ended"`,
  `started_at: null`, [runs § 6](runs.md#6-values-reference)) answers `ended` to every action, attendance and disposal
  actions included; any other run not started within 2 hours of its start is `missed` and answers `trip_missed`. A started run stays drivable after its end time until Complete / Force End.

The usual order for each point: arrive → (attendance or count) → leave. At the last point: arrive → complete.
With a separate standby area: start → standby_arrive → standby_leave (or standby_skip) → arrive at Point 1 … (§ 14).

## 2. Start the trip: `POST /driver/runs/:id/start`

Swipe to start (On the Way). `{ client_id, at }`.

- Allowed from 60 minutes before the start, or before the first leg before Point 1 with a time (V8-D4: the bus
  attendant's pick-up, the standby report time) when that is earlier: the card's `start_opens_at`. `422` code
  `too_early` "You can start this trip from 7:00 AM" (show the countdown until then). Starting more than 30 minutes late is allowed, up to 120 minutes after `starts_at` (the app shows its warning from `starts_at`; the
  "more than 30 min late, confirm" dialog is the app's own, the server does not ask).
- **More than 120 minutes after `starts_at`** (V7-A1): `422` code `trip_missed` "This trip can no longer be started here. If it was
  driven, tell your office", `details.start_closed_at`. Judged by `at` (the swipe on the phone), not by when the server gets it: a
  swipe made in time while offline still starts the trip, even when the run already shows `missed`. `starts_at` is the current start:
  when the office moves the trip, the 120 minutes count from the new time. Skip Trip on an unstarted run follows the same rule.
- **Start Trip Early** (⋮ menu → Start Trip Early → Confirm after its 5-second countdown): send `early: true` with the start. It is
  accepted before the 60-minute window with **no office approval**; without `early: true` the same call answers `too_early`.
  Inside the window the flag is ignored. Not for a disposal (`422` `early_not_offered`: its Start sheet has "Now · early start"),
  and **not in Practice Mode** (the app sends nothing there). The office is told: Ops Control shows an Info line and the bell
  a Trips line ([ops-control § 2](../convoy-os/ops-control.md#2-rules)).
- The server records how early or late the start was against Point 1's planned time, in whole minutes: `early_min` (started
  before it; over 60 = Start Trip Early) or `late_min` (after it), the other `null`. Both are on the run list card, Trip Details
  and Trip History. A disposal records neither (its own `late_minutes` / `early_start` are on the disposal record).
- One trip on the road at a time: `422` code `busy` with `details.run_id` (show the other trip as Busy).
- `422` code `started` if it was started already.
- Starting puts the driver **On Shift** at once (if they were off; [gps § 5](gps.md#5-on-shift--off-shift-put-drivershift)). The app shows its "You'll go On Shift" dialog first.
- `gps_off: true` = the driver chose **Continue Without GPS** in the "GPS is off" dialog (once per trip; send it with the start). The run keeps the time
  (`gps_off_at` in the run list and Trip Details), Ops Control raises "Started without GPS" and Trip History shows "Started without GPS at 7:48 AM".
- After it: `status: "on_the_way"`; `"started"` once the first point is left.

## 3. Arrive at a point: `POST /driver/runs/:id/arrive`

`{ client_id, at, position }`. Arrive by hand, or when the 10-second countdown after the geofence ends.

- `422` code `not_started` before Start; "… is a waypoint: drive through it" for a `waypoint` point.
- Arriving again keeps the first arrival time.
- Point 1 while a separate standby area is open (not left or skipped): `422` code `standby_open` "Go to Point 1 from the
  standby area first, or skip it" (§ 14). The server's geofence also never arrives Point 1 then.

## 4. Leave a point: `POST /driver/runs/:id/leave`

`{ client_id, at, position, boarded, alighted, on_board, force }`.

- `422` code `not_arrived` "Arrive at … first".
- **Names (School Bus, School Run)**: every child who should board here (or alight, except at the school) must be ticked
  first: `422` code `attendance_needed` with `details: { missing: 2, names: ["Aaron Lee", "Megan Lee"] }` → show the
  Leave without attendance warning. `force: true` leaves anyway and records "left early, 2 not there". `boarded` /
  `alighted` are counted from the names; do not send them.
- **Count (`requires: "count"`)**: count first with § 7, or send `boarded` / `alighted` here. Without a count:
  `422` code `count_needed`; `force: true` leaves without one.
- `on_board`: passengers on the bus after the point; optional (worked out from the counts).
- Leaving the last point does not end the trip: use Complete (§ 9).

## 5. Skip a point: `POST /driver/runs/:id/skip_stop`

`{ client_id, at, position, reason, auto }`.

- `reason`: one of § 12 (or any short text). `auto: true` = the app skips a point where nobody rides today (everyone Bus
  Not Required or not boarding, or skipped in Edit Route) — no reason needed ("No one boarding today"; a point skipped in
  Edit Route keeps "Skipped by the driver before the trip").
- **When the app sends `auto`** (V2 27/11): as soon as the driver **leaves the point before** (`leave`), not when the bus
  reaches the skipped point. On Route then goes straight to the next point with someone at it (card, ETA, Arrive,
  navigation from the last point visited) and shows "Point 4 skipped · no one there today" under the ETA. The **first and
  last points are never skipped this way** (the app's rule; send `auto` only for the points between). Several empty points
  in a row are sent one after the other. A parent who changes Bus Not Required after the bus left the point before is too
  late for that run (the office can call the driver). The server never arrives a skipped point: the geofence and
  `ConfirmArrival` ignore a point that is already `skipped`; the app should not call `arrive` on it either.
- `422` "… was already reached" after leaving it.

## 6. Take attendance: `POST /driver/runs/:id/attendance`

`{ client_id, at, position, marked_by_role?, marks: [ { id, state, method, how?, lat, lng, position } ] }` — one or many children at once (Confirm on
the sheet, each QR scan, a correction in All Passengers).

- `id`: the passenger `id` in Trip Details. A boarding pass scan is checked first with § 6.1, then saved here with
  `method: "qr"` on Confirm.
- `state`: `boarded`, `not_boarded` (Not Boarded: not at the stop), `alighted`, or `expected` to undo a tick.
- `how` (optional, V3 I3): how the mark was made, for the TODAY list on the passenger card: `scan` (boarding pass), `tick` (ticked on
  the list), `not_boarded` (Marked not boarded), `all` (All boarded / All got off), `correction` (Corrected in All passengers).
  When missing the server works it out (`method` qr / card / palm → `scan`, state `not_boarded` → `not_boarded`, else `tick`).
  `marked_by_role` (optional): `driver` (default) or `attendant`, who is marking on the bus. Every change of state is kept as an event
  (see [runs § 4 `passengers[].marks`](runs.md#4-trip-details-get-driverrunsid)); ticking the same state again adds nothing.
- `position`: the point where it happens (a mark's own, else the call's, else the point the bus is at: arrived, not left yet).
  Stored as `board_position` / `alight_position` on the passenger. `422` "Unknown point" for a point not on this trip. Boarding keeps
  its first point and time; a child ticked Alighted who never boarded is boarded too. To move a boarding to another point
  (correction in All Passengers), send `expected` first, then `boarded` with the new `position`.
- **Re-editing a stop**: Take Attendance opens with what was saved (from the passengers' `board_position` / `alight_position`).
  Confirm again **replaces** the stop's records, it never adds: send every child whose tick changed, `expected` for a tick taken
  off. Switching between the Boarding and Alighting tabs is the app's own state.
- **Undo an alight**: send `boarded` (the child is back on the bus, still boarded where they were), or `expected` with the
  child's `alight_position` as `position`; both clear `alighted_at` / `alight_position` and keep `board_position`. `expected` at any
  other point clears the whole record (back to not ticked).
- **Counts** are never added up as you go: after every attendance call and Complete the server recounts, from the children's
  records, `record.boarded` / `record.alighted` of each point the bus has left and `record.on_board` = boarded so far minus alighted
  so far. Complete alights whoever is still on board at the last point (recorded there, `alight_position` = last point).
  Bus Not Required and Not Boarding Today children are not counted.
- `method`: `tick` (default), `qr`, `card`, `palm`. `lat` / `lng`: where the phone was (optional; shown to the school).
- `422` code `not_on_trip` "S-9 is not on this trip".
- Allowed after the end too, to correct a mark.

### 6.1 Scan a boarding pass: `POST /driver/runs/:id/scan`

**Scan Boarding Pass** on the attendance sheet (School Bus). The child's pass changes every 30 seconds and only the server
can check it, so each scan is one call (no `client_id`; nothing is saved, so sending it again is harmless):

`{ "code": "<the QR text>", "mode": "board" | "alight", "position": 2 }` → `200`

```json
{ "data": { "result": "boarded_other_point", "tone": "warning", "text": "Ethan Tan | Boarded here. Usually gets on at Point 3",
            "passenger_id": "E-1", "name": "Ethan Tan", "set": "boarded" } }
```

- `mode` = the open tab: **Pick-up** → `board`, **Drop-off** → `alight`. `position` = the point of the sheet (optional while
  the bus is at a point: arrived, not left).
- **Nothing is saved.** `set` (`boarded` / `alighted` / null) is the tick to put on the sheet for `passenger_id`; **Confirm**
  sends it with § 6 as usual, with `method: "qr"` and the sheet's `position` (also for children from other points). A tick
  can still be taken off before Confirm.
- The server answers from what is **saved**. A child already ticked on the open sheet but not confirmed yet: show the grey
  "Already on board" / "Already got off" yourself.
- `tone` → flash colour: `success` green (`check_circle`), `warning` amber (`warning`), `info` grey (`info`), `danger` red
  (`error`). `text` as sent (names first, as the HTML).

| `result` | `text` | `set` |
| --- | --- | --- |
| `boarded` | Ethan Tan · Boarded | boarded |
| `boarded_other_point` | Ethan Tan · Boarded here. Usually gets on at Point 3 | boarded |
| `already_on_board` | Ethan Tan · Already on board (a second scan never undoes) | — |
| `got_off` | Ethan Tan · Got off | alighted |
| `got_off_other_point` | Ethan Tan · Got off here. Usually gets off at Point 5 | alighted |
| `already_got_off` | Ethan Tan · Already got off | — |
| `not_on_board` | Ethan Tan · Not on board. Check with the bus crew before letting them go (Drop-off tab, child not on board) | — |
| `not_on_trip` | Not on this trip (not a Convoy pass, another trip's child, or the child was signed out) | — |
| `old_code` | Old code. Ask the child to open the live pass in the Convoy app (a photo / screenshot, older than about a minute) | — |

- "Point N" = the point's place in the trip (the afternoon school is Point 1), as the app numbers them.
- **No connection:** scanning needs the server. Show "No connection, tick by hand" and tick the children on the sheet
  (`method: "tick"`); queued attendance goes later as usual.
- `422`: "Only School Bus trips have boarding passes" (`no_passes`), "Send mode board or alight", "Unknown point N",
  "Send the point (position) of the scan" (not at a point and no `position`). `429` after 60 scans a minute by one driver.

## 7. Count passengers: `POST /driver/runs/:id/count`

`{ client_id, at, position, boarded, alighted }` (0 or more each). Runs without names (`requires: "count"`: School Run without a
name list, Corporate Shuttle with Head Count); then leave (§ 4). A count **replaces** the point's earlier one (counting again does
not add to it). Ad Hoc / Charter, Airport Transfer and Disposal have no count (`requires: null`).

- `422` code `not_started` before Start. Arriving at the point first is not needed (count while boarding).

## 8. Edit Route: `PATCH /driver/runs/:id/route`

`{ client_id, at, skip: [positions], not_boarding: [passenger ids] }` — the **whole set** each time (what the sheet shows
when Done is tapped): points skipped today and children not riding today. Before the trip or on the way.

- A skipped point shows `record.skipped: true` (skip it on the road with § 5 `auto: true`, or just drive on); points
  already reached are not changed.
- Children listed get `state: "not_boarding"` (Before You Go); children taken off the list go back to `expected`.
  Bus Not Required from the parents is not changed here.

## 9. Complete the trip: `POST /driver/runs/:id/complete`

`{ client_id, at, feedback }` at the last point. **No sheet any more** (V2 27/11): On Route at the last point shows, from top
to bottom, Take Attendance (when the trip has a name list), Passengers on vehicle with the count, "Alight all passengers and
Complete trip", the Driver's Feedback box (optional) and **Complete Trip**; Complete Trip calls this at once with the text of
the box as `feedback`. Nothing covers the screen, so drop-off attendance and the passenger check stay possible first.
(Disposals end with `disposal_end`, unchanged.)

- Everyone still on the bus alights (names: `state` → `alighted`); the last point gets its arrival and departure if not
  sent; the trip ends (`status: "ended"`). `feedback` goes to the office (Trip History › driver report).
- `422` code `not_started` before Start.
- On a run driven in the main contractor's app: `{ client_id, at, on_contractor_app: true, feedback }` (§ 12).

## 10. Force End Trip: `POST /driver/runs/:id/force_end`

`{ client_id, at, reason, called_operations: true, feedback }` (the warning: call operations, pick a reason, tick that
operations was called).

- `reason`: one of § 13. Without `called_operations: true`: `422` code `call_operations`.
- The trip ends where it is: points not reached are recorded as skipped ("Trip force ended"); who is still on the bus is
  recorded for the office. Trip History shows "Force ended: <reason>".
- **A disposal** can be force ended too (V2 / R19): once started, the block closes at `at` with no odometer, photo or
  release: an open run ends, `record.ended_at` and the clock (`used_minutes`, `overtime_minutes`) are fixed, `end_odometer`
  / `km` / `released_by` stay null (the next day's `suggested_start_odometer` is then null). The trip ends as `forced`;
  `disposal_end` afterwards answers `422` code `ended`. See [disposal § 5.1](disposal.md#51-force-end-a-disposal).

## 11. Skip the whole trip: `POST /driver/runs/:id/skip`

`{ client_id, at, reason }`. `reason`: one of § 13. Allowed before leaving the first point, **and later while anyone is on board**
(Skip Trip stays offered then; V3 I5).

- The trip is not run: `status: "skipped"` ("Skipped"); Trip History shows Skipped by Driver; the client is not charged
  and the driver is not paid for it (as a trip cancelled by the company).
- **Passengers on board**: everyone on the bus is recorded as **got off at the point the bus is at** (arrived, not left; between
  points, the next one): the point's `record.alighted` counts them, `on_board` goes to 0, each child's `state` is `alighted` and their
  last `marks[]` entry is `{ kind: "trip_skipped", how: "trip_skipped", position, point }` ("Trip skipped"). The response meta says how
  many: `meta.alighted_on_skip` (`0` when nobody was on board; also `end_on_board` on the run). The app's orange sheet text
  ("3 passengers are on board. Skipping records them as getting off at Point 2…") uses the number of children it shows as on board.
- After the first point is left with **nobody** on board: `422` code `started` "This trip has started. Use Force End Trip".

## 12. Main contractor app: `POST /driver/runs/:id/app_choice`

When the run's `contractor.requires_app` is true ([runs § 1](runs.md#1-drive-the-days-runs-get-driverruns)), the main
contractor wants the driver on its own app. On Start the app asks "Continue on {`contractor.name`}" (sheet: "Please
continue using {name} and return to Convoy Driver App when the trip is completed").

`{ client_id, at, choice }`, after Start:

- `choice: "stay"`: Stay on Convoy Driver App (the driver ticked "I confirm to stay on Convoy Driver App"). Drive as
  usual; end with Complete Trip (§ 9) or Force End Trip (§ 10).
- `choice: "contractor"`: Continue on {name}. The driver drives in the contractor's app; nothing is sent here (no
  points, counts or GPS). When they come back and tick "I have completed my trip on {name}" → Continue:
  `POST /driver/runs/:id/complete { client_id, at, on_contractor_app: true }`. The run ends as completed
  (`driver_end.kind: "completed"`, `on_board: null`), no point gets a record, and `driver_feedback` is "Completed on
  {name}. Stops and counts recorded there." unless `feedback` is sent.
- **Continue on {name}** uses the run's `partner_app` ([runs § 1](runs.md#1-drive-the-days-runs-get-driverruns), also in Trip Details): open the app if it is
  installed, else its store page. Android: an intent with `android_package` (store: Play Store `market://details?id=<android_package>`). iOS: `ios_url_scheme`
  when it is not null (`canOpenURL`), else the App Store page `https://apps.apple.com/app/id<ios_app_id>`. `partner_app` is the listed app or the one the office typed on the trip (`ios_url_scheme` is then always null, `name` may be null); it is null when the office did not pick an app: keep
  the button as today, without opening anything. Hide Open when both `android_package` and `ios_app_id` are null.
- The answer has `contractor.choice` and `chosen_at`. The choice is saved on the server: after a restart, a run with
  `choice: "contractor"` reopens the "I have completed my trip on {name}" dialog instead of asking again. It can be
  changed (stay ↔ contractor) until the run ends.
- The office sees it: Ops Control shows the GPS column as "On {name}'s app" with no alert for the run; Trip History
  shows "Completed on {name}'s app".
- Errors: `not_required` (`contractor.requires_app` is not true), `not_started` (before Start), `ended`, `invalid`
  (`details.choice`). `complete` with `on_contractor_app: true` while `choice` is not `contractor`: `choose_contractor_first`.

## 13. Errors and reasons

| `error.code` | When | App |
| --- | --- | --- |
| `too_early` | Start more than 60 min before, without `early: true` | countdown (⋮ → Start Trip Early) |
| `early_not_offered` | `early: true` on a disposal | — |
| `busy` | another trip is on the road (`details.run_id`) | Busy |
| `started` | Start twice; Skip Trip after leaving a point with nobody on board | — / Force End instead |
| `not_started` | arrive, leave, skip a point, count, complete, force end, app choice before Start | Swipe first |
| `not_arrived` | leave before arriving | arrive first |
| `attendance_needed` | leave with names not ticked (`details.missing`, `names`) | Leave without attendance warning → `force: true` |
| `count_needed` | leave a counted run without a count | Count sheet, or `force: true` |
| `not_on_trip` | attendance for a child not on the list | Not on this trip |
| `call_operations` | force end without `called_operations` | tick the box |
| `not_required` | `app_choice` on a run whose main contractor does not require its app | — |
| `choose_contractor_first` | `complete` with `on_contractor_app: true` before `app_choice` `contractor` | ask Continue on {name} |
| `trip_missed` | start or Skip Trip more than 120 minutes after `starts_at` (by `at`), or any other action on a `missed` run | no swipe; tell the driver to tell the office if it was driven |
| `replaced`, `cancelled`, `ended` | the trip is no longer the driver's to drive (`ended`: after Complete / Force End, or the end time passed without a Start — then before `not_started` too) | refresh |
| `disposal_not_started`, `disposal_end_needed`, `not_disposal`, `tell_operations` | disposal actions ([disposal.md](disposal.md)) | — |
| `standby_open` | arrive at Point 1 while the separate standby area is open | Go to Point 1 / Skip first |
| `no_standby` | a standby action on a run whose `standby` is null or `at_first_point` (or a disposal) | — |
| `standby_not_arrived`, `standby_arrived`, `standby_left`, `standby_done` | standby_leave before arriving; standby_skip once there; a standby action after leaving / skipping it; after arriving at Point 1 | refresh |
| `invalid` | a missing or wrong field (`details.<field>`): no `client_id` (UUID), unknown `position`, reason or `choice` not on the list | — |

Reasons:

| Action | `reason` values |
| --- | --- |
| Skip a point | `No Passengers`, `Passengers are late`, `Traffic Congestion`, `Instruction given by supervisor/client` |
| Skip Trip | `Traffic Congestion`, `Permission granted by Supervisor/Manager` |
| Force End Trip | `Vehicle breakdown`, `Accident`, `Road closed`, `Medical emergency`, `Instructed by operations`, `Other` |

## 14. Standby area: `POST /driver/runs/:id/standby_arrive` · `standby_leave` · `standby_skip`

Read the run's `standby` ([runs § 4](runs.md#4-trip-details-get-driverrunsid)); null = no standby step.

**Separate standby** (`standby.at_first_point: false`): buttons Swipe to start → **Arrive at Standby Location**
(`standby_arrive`) → **Go to Point 1** (`standby_leave`) → **Arrive at Point 1** (`arrive`, `position` of Point 1) →
Go to Point 2 … `{ client_id, at }` like every action.

- `standby_skip` = **Skip Standby** ("Skip the standby area? Go straight to Point 1. The office will see that you
  skipped standby."): only while heading there (before `standby_arrive`); it also counts as left
  (`times.skipped_at` = `times.left_at`). Trip Details then shows "Skipped: HH:MM" on the standby row.
- Phase for the app: `times.arrived_at` null and `left_at` null = heading there ("On the way", Skip shown); `arrived_at`
  set, `left_at` null = "At standby"; `left_at` set = heading to Point 1 (hide the P line / S leg).
- Late to report: `at` / now after `report_time` ("Late to report", "Reported late"; green "Reported on time").
- The server does not arrive Point 1 (hand or geofence) until the standby is left or skipped (`standby_open`).
- The times are for the transport company only (Convoy OS Trip History: Reported At, On time / Late / Skipped). Clients
  never see standby: from the swipe the Client Portal, the Convoy App and tracking links show the bus on the way to Point 1.

**At the first pick-up point** (`standby.at_first_point: true`: set so in Convoy OS, or the standby pin is within 20 m of
Point 1): no standby step and no S pin. Swipe to start → **Arrive at Point 1** → … The Drive card line "Report by
`report_time` at Point 1" until Point 1 is arrived; On Route: "Report by 12:45 · Pick-up 13:00" (`report_time`,
`pickup_time`), ETA On Time → **Late to report** (past `report_time`) → Behind Schedule (past `pickup_time`); at Point 1
"Reported on time" / "Late to report · on time for pick-up" / "Late for pick-up". The arrival at Point 1 is the
reporting record: nothing extra is sent. Standby actions answer `no_standby`.

Errors: `not_started`, `no_standby`, `standby_not_arrived`, `standby_arrived`, `standby_left`, `standby_done`, and the
usual `replaced` / `cancelled` / `ended` (§ 13). Disposals have no standby step (`standby: null`).

### 14.1 Legs before and after the stops (V8-R1): `leg_arrive` · `leg_leave` · `leg_skip` · `leg_board`

Standby and the bus attendant's pick-up / drop-off (School Run, V8-D3) are **legs**. The card and Trip Details carry
`legs_before` (between Swipe to start and Point 1, **in the order to drive them**) and `legs_after` (after the last
point), each:

```json
{ "kind": "attendant_pickup", "side": "before", "position": 0, "at": "else", "drive": true,
  "time": "06:20", "time_estimated": false, "minutes": null,
  "attendant": { "name": "Mdm Siti", "phone": "+65 9111 2222" },
  "name": "Blk 139 Tampines St 11", "address": "…", "lat": 1.3459, "lng": 103.9441, "note": "Void deck", "street_view_url": null,
  "photos": [ … ],
  "event": { "arrived_at": null, "left_at": null, "skipped_at": null, "boarded": null, "boarded_at": null } }
```

- `kind`: `standby` | `attendant_pickup` | `attendant_dropoff`. `drive: false` = no drive of its own (a standby at the
  first pick-up point, a pick-up at the first stop, a drop-off at the last stop): no place, nothing to tap. `time`:
  standby = its report time; attendant = the time set, else `time_estimated: true` (drop-off "about"; never judge the
  driver late on it); `null` = show `--:--`. `minutes` = standby minutes. `note` = the driver's note only. `photos` only in
  Trip Details. A standby leg comes with `standby` as before (§ 14).
- Actions `{ client_id, at, leg }` (`leg` = the kind): `leg_arrive`, `leg_leave`, `leg_skip` (before arriving; also
  counts as left). `standby_arrive` / `standby_leave` / `standby_skip` are the same as `leg_*` with `leg: "standby"`.
- Order: a leg before the stops needs the ones before it left or skipped (`422 leg_order` "Finish the bus attendant's
  pick-up first, or skip it"). Point 1 can't be arrived at while one is open (`standby_open` for the standby, `leg_open`
  for another). A leg after the stops needs the last point reached (`leg_too_soon`).
- `leg_board { client_id, at, boarded: true | false }`: the bus attendant got on or not, at their pick-up or at Point 1
  (pick-up at the first stop). It can change until the bus leaves Point 1 (`board_closed`). `boarded: false` = no
  drop-off (`legs_after` loses it).
- Errors: `no_leg` / `no_standby` (no such leg to drive), `leg_not_arrived` / `standby_not_arrived`, `leg_arrived` /
  `standby_arrived`, `leg_left` / `standby_left`, `leg_done` / `standby_done`, `leg_order`, `leg_too_soon`,
  `board_closed`; field `leg` `not_in_list`, `boarded` `required`.
- No automatic arrive / leave at these places (the geofence is for points only). Clients, parents and riders never see them.

**Bus attendant on a School Run (V8-D4).** The card has `attendant_line` ("Pick up Mdm Siti 06:20 | Blk 139 Tampines St
11", "--:--" with no time, or "Mdm Siti gets on at Point 1"; null = none) and `start_opens_at`; Point of Contact lists the
attendant first (`role: "attendant"`). Buttons:
- Before Point 1 (pick-up `drive: true`): Arrive at Attendant Pick-Up (`leg_arrive`), On Board, Go to Point 1 / Go to
  Standby (`leg_board { boarded: true }` + `leg_leave`), Not Here → Go Without an Attendant (`leg_board { boarded: false }`
  + `leg_skip`). At the first stop (`drive: false`): On Board / Not Here at Point 1 with `leg_board`, changeable until the
  bus leaves Point 1 (`board_closed`). Not answered stays `boarded: null` (the office sees "Not answered").
- `boarded: false` puts "Left without the bus attendant" in the office bell at once (queue it offline like any action);
  On Board later takes it away. No drop-off then.
- After the last point (drop-off `drive: true`): leave the last point (`leave`) → Go to Attendant Drop-Off
  (`leg_arrive`, `422 leg_too_soon` "Leave the last point first" before) → Complete Trip. They Got Off Here = `leg_skip`
  on the drop-off (from the arrival at the last point). At the last stop (`drive: false`): nothing to tap.
- **The client's trip ends when the bus leaves the last point** (run `last_point_left_at`; Client Portal and Convoy App
  show Ended), the run stays open for the driver until Complete Trip.
- Dry runs have no attendant (no legs, no bell).

---

## 15. Dry runs: `POST /driver/runs/:id/dry/briefed` · `dry/photos` · `dry/done`, `PUT /driver/runs/:id/dry/stops/:stop_id`

A dry run is a run with `kind: "dry_run"` (label "Dry Run"). It has no passengers (`expected_pax: 0`, `requires: null`, `passengers: []`) and
is driven with the normal actions (`start`, `arrive`, `leave`, `skip_stop`), which record the stop times. The card and Trip Details carry:

```json
"dry_run": { "goal": "learn", "goal_name": "Learn the Route", "asked_stop_ids": [812, 813], "due_at": "2026-12-16T18:00:00.000+08:00",
             "note": "Take a photo of where to wait", "briefed_at": null, "done_at": null, "results_updated_at": null }
```

`goal` is `learn` or `time`; `asked_stop_ids` are the stops asked for a photo (never waypoints); `due_at` is the deadline ("Any time before …", null = none).
Trip Details also has `dry_run_stops` (every stop but waypoints, in order), so the app can resume after a restart or a new phone:
`{ stop_id, position, name, asked, photo: { url, thumb_url, name, size, content_type, taken_at } | null, note, miss }`. Photo links are signed
and expire after an hour, like every other file.

These calls are **only for the run's own driver** (another driver: 404; the driver it was taken from: `replaced`; a trip that is not a dry run:
`not_dry_run`; a cancelled run: `cancelled`). They need no `client_id` (except `dry/done`, below) because every one can be sent again with the same result.
Save locally first, upload in the background, retry until the server answers 2xx. They keep working after the run ended.

| Call | Body | What it does |
| --- | --- | --- |
| `POST …/dry/briefed` | `{ at }` | **Got It, Start the Dry Run**: sets `briefed_at` once (a second call keeps the first time) |
| `POST …/dry/photos` | multipart `stop_id`, `taken_at`, `photo` (JPEG, longest side about 1600 px) | The stop's photo. **Retake replaces it** (the newest `taken_at` wins; an older upload sent again is ignored). A photo clears the stop's missed-photo reason |
| `PUT …/dry/stops/:stop_id` | `{ note }` or `{ miss }` | `note`: the note for the next driver (up to 1000 characters; an empty string clears it). `miss`: `nosafe` \| `blocked` \| `other`, why there is no photo (ignored when the stop already has a photo) |
| `POST …/dry/done` | `{ client_id, done_at, photos_expected, notes_expected }` | **Send to the Office**: completes the run like `complete` (needs the run started: `not_started`) and sets `done_at` |

Every call answers `data`:

```json
{ "briefed_at": "…", "done_at": "…", "results_updated_at": null,
  "photos": { "expected": 2, "received": 1 }, "notes": { "expected": 1, "received": 1 }, "complete": false }
```

`photos_expected` / `notes_expected` are the counts the phone has queued (stops with a photo, stops with a note). **`complete` is `false` until
`done_at` is set and `received` has reached `expected` for both**: show "Sending…" in Finished and send the queued photos and notes, then call `dry/done` again
(the run is completed only once; `client_id` repeats the same action). When `complete` is `true` the result is with the office.

**Late results:** a photo, note or missed photo that arrives after `done_at` is still kept; it sets `results_updated_at` so the office sees the dry run changed.
After Send to the Office the result is read-only on the phone (the app's rule, not the server's).

Errors: 422 with `details` for a stop that is not on the trip, a waypoint, a missing `photo`, a bad `miss`, or a call with neither `note` nor `miss`.
Convoy OS reads the results on the Dry Runs page (V4-D3).

## 16. Route changes, Got It: `POST /driver/route_changes/:id/seen`

V9-D1. The office changed a trip from a date: a time, a stop, who rides. The driver is told early, again the evening before, and at once while the bus is on
the way. The words are the app's (three languages); the numbers and names come from the server. Prototype: `logic/route-change.js`, page `rchg`.

### 16.1 Where it is

| Screen | Data |
| --- | --- |
| Cards at the top of Drive ("Route changes from Mon 4 Jan", "Changes start tomorrow", "Changes start today") | `GET /driver/runs` → `meta.route_changes`: every coming first day of this driver, whatever dates were asked. Put those with the same `from` on one card. Show while `seen_at` is null and `status` is `scheduled`; from 5:00 PM the day before also once more until opened (kept on the phone) |
| Amber line at the bottom of an earlier trip of that route | the card's `next_route_change` (null = none). Amber until `seen_at`, then teal "You have seen them" |
| Trip card / Plan row / Trip Details on the first day (CHANGED) | the card's `route_change` (null on every other day) |
| Amber dot in Plan | `GET /driver/runs/schedule` → `days[].route_change: true` |
| What Changed, All Stops | `GET /driver/runs/:id` → `route_change` + `points[].was_at`, `was`, `is_new` |

All are null on a run that is ended, missed, cancelled, skipped or handed to another driver. A relief driver has the same marks and their own Got It. If the first
day is cancelled, the next run becomes the first day. School Bus routes and every kind of trip have it (one change = one trip or route; morning and afternoon are two).

```json
{ "id": 7, "from": "2027-01-04", "one_day": false, "by": "Marcus Lim", "at": "2026-12-28T14:50:00+08:00",
  "run_id": 9120, "title": "SSS AM 1", "direction": "Heading to School", "status": "scheduled",
  "start_time": "06:40", "start_was": "06:45", "end_time": "07:20", "end_was": null,
  "counts": { "joins": 2, "leaves": 1, "moves": 1, "stops_added": 1, "stops_moved": 1, "stops_removed": 0, "times": 3 },
  "more": [ { "kind": "notes", "text": "Notes", "was": null, "note": "Changed" } ],
  "seen_at": null }
```

- `from` = the first day with the change; `run_id` = this driver's first run that day (`next_route_change`, `meta.route_changes`: open Plan on `from`, or this run).
  `one_day: true` = that date only. `by` may be null ("Your company"); `at` = when the driver was told.
- `start_was` / `end_was`: null when it stays ("Reach school 7:20, no change"). Show the old time struck through; a screen reader says "was 6:45 AM".
- `counts` make "2 new students, 1 leaves, 1 new stop, new times" (students on `school` / `school_run`, passengers otherwise). `times` = points with another time.
- `more`: what the counts leave out (days, date, hours, a stop taken off, another order, standby, flight, notes): ready lines, English, in the driver's Time Format;
  `was` is struck through. Same lines as the office's Changes box.
- Several edits told for the same first day are one: the marks are the difference with the trip before the first of them, `id` is the latest. A new edit after Got It
  has a new `id` and `seen_at: null` again.

Trip Details adds to `route_change`:

```json
{ "joins": [ { "passenger_id": "S-15", "name": "Zara Rahman", "level": "P1", "position": 2, "note": "Comes with her helper" } ],
  "moves": [ { "passenger_id": "S-10", "name": "Ryan Koh", "level": "P4", "position": 2, "old_stop_name": "Blk 210", "old_position": 3 } ],
  "leaves": [ { "name": "Hannah Ong", "level": "P5", "stop_name": "Blk 5", "position": 4 } ],
  "last_day": "2027-01-01" }
```

- `passenger_id` = `passengers[].id` (phone, photo, address there). `position` = `points[].position` of the child's own point (pick-up in the morning, drop-off in the
  afternoon). `moves`: also show the child in grey at `old_position` (null when that point is gone). `leaves[].position` null = their point is gone too.
- `last_day`: for "Last day Fri 1 Jan" on `leaves`; null for a one-day change (they ride again the day after). **Never say why a student leaves**; the server does not send it.
- A child who only does not ride today stays in `before_you_go`, not here.
- On each point: `was_at` "HH:MM" (the old time, null = same), `was` `{ name, lat, lng }` (it moved; work out the metres for "Was Blk 5, 80 m away"; `lat` / `lng` may be
  null), `is_new`. Null / null / false on every other run.

### 16.2 Got It

`POST /driver/route_changes/:id/seen` `{ "trip_id": 9120, "seen_at": "2026-12-28T15:02:00+08:00" }` → `{ "data": { "id": 7, "seen_at": "2026-12-28T15:02:00.000+08:00" } }`

- `:id` = `route_change.id`; `trip_id` = the run id (optional: a run of this driver with the change, else `404`); `seen_at` = when it was tapped, on the phone. Offline: keep it and send it later.
- Send it as often as needed: the first time stays. A time before the change was sent, or in the future, is moved to the nearest possible one. `422` when it is not a time.
- `404`: not a change of this driver. One Got It covers all runs of that trip on the day (a shuttle's timings), for this driver only.
- The office stops chasing. Mark as Told in the office does **not** set `seen_at`: the card stays until Got It.

### 16.3 The bell, push, and "Next stop moved"

[notifications § 6](notifications.md#6-values-reference): `route.changed` (told, and the evening before when not seen: "Changes start tomorrow") and `route.changed_now`.

`route.changed_now` comes when the office changes a trip this driver has started, at once, and only when a point **still ahead** moved, is new or has a new time: the large
card with one OK button and its own sound. The bell line has `stops`, the one for the title first:

```json
{ "kind": "route.changed_now", "title": "Next stop moved", "body": "Blk 63 Chai Chee Rd, 110 m from Blk 61 Chai Chee Rd.", "important": true,
  "run": { "id": 9120, "date": "2027-01-04", "open": true }, "route_changes": [ { "id": 8, "from": "2027-01-04", "seen_at": null } ],
  "stops": [ { "position": 3, "number": 4, "next": true, "kind": "moved", "name": "Blk 63 Chai Chee Rd", "at": "07:04", "was_at": null,
               "was": { "name": "Blk 61 Chai Chee Rd", "lat": 1.3275, "lng": 103.9242 }, "metres": 110 } ] }
```

- `kind` `moved` | `added` | `time`; `next: true` → "Next stop moved" / "Next stop, new time", else "Point `number` moved" / "Point `number`, new time". `metres` null without pins.
- **OK** = `POST /driver/notifications/:id/read` (it leaves Important). Fetch the run again: `runs_changed` is sent too, `points` are the new ones, what was recorded stays with its point.
- Only points already passed changed, or only a student: an ordinary `route.changed` line.
