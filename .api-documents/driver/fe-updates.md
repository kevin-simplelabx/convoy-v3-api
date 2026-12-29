# Convoy Driver app — notes for the front-end

Things the app does by itself (no server field or call) and changes the app has to act on. Newest first.

## 29/12/2026 — Answers to API-ISSUES #55 and #58

| # | Issue | Class | Answer |
| --- | --- | --- | --- |
| 1 | #58 Time Format when the driver has not picked one, company on 24-hour | Doc gap | Confirmed: the screens follow the company's `time_format` (`GET /driver/config`) and the server's texts follow the account's. The app sending the format it shows (also after Switch Company) is right, so a 24-hour company's driver gets `"24"`. The server does not copy the company's format into the account. [auth § 7.4a](auth.md#74a-time-format-patch-driveraccount) |
| 2 | #55 A sample driver with attendant legs | FE answer | **Lee Kok Wah `+65 9002 3344`** (OTP `123456`) drives Red Swastika AM 13 (SimpleDrive): a pick-up leg for Mdm Rosnah at another place at 6:05 AM before Point 1, a drop-off leg after the school and a standby bay. School holidays until then: the first run is **Mon 4 Jan 2027**. St. Stephen's + Bedok Green PM 13 has attendant legs but no driver in the seed |

## 29/12/2026 — Route changes: What Changed, Got It, "Next stop moved" (V9-D1)

Nothing was renamed or removed. All in [driving § 16](driving.md#16-route-changes-got-it-post-driverroute_changesidseen).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Run card and Trip Details: + `route_change` (the first day with the change) and `next_route_change` (earlier runs of that route). Trip Details: `joins`, `moves`, `leaves`, `last_day`; each point + `was_at`, `was`, `is_new` | [driving § 16.1](driving.md#161-where-it-is) |
| 2 | `GET /driver/runs` `meta.route_changes` (cards at the top of Drive), `GET /driver/runs/schedule` `days[].route_change` (amber dot) | same |
| 3 | **Got It:** `POST /driver/route_changes/:id/seen { trip_id, seen_at }`, kept offline and sent later | [driving § 16.2](driving.md#162-got-it) |
| 4 | Bell: `route.changed` lines are now `important` until Got It; + `route_changes`. New kind **`route.changed_now`** with `stops`: the large card "Next stop moved" | [driving § 16.3](driving.md#163-the-bell-push-and-next-stop-moved) |
| 5 | **New push channel and sound to ship:** Android channel `route_alerts` with `res/raw/alert_stop_moved`, iOS `alert_stop_moved.caf`. Without them the phone plays its default sound. Push `data` + `route_change_id`, `route_change_from` | [notifications § 5.3](notifications.md#53-the-message) |
| 6 | Differences with the prototype: points are named by `position` (as everywhere in this API), not `stop_id`; one change per trip, so a morning and an afternoon trip have two (put cards with the same `from` together) | [driving § 16.1](driving.md#161-where-it-is) |

Sample: Eric Pang (`+65 9210 4100`), "St. Stephen's Van AM" on the next school day.

## 29/12/2026 — Route changes are told on their own (V9-R3)

| # | What to change | Doc |
| --- | --- | --- |
| 1 | New bell / push kind `route.changed`: the office edited a trip (times, stops, students, days, notes) from a date. Sent at the time the office picked (default: the last working day before, 9:00 AM), and once more at 5:00 PM the day before. `run` = the first run with the change: a tap opens it (the What Changed page: V9-D1, above). Sound as `run_changed` | [notifications § 6](notifications.md#6-values-reference) |
| 2 | "Trip changed" (`run_changed`, a new time), "New trip assigned" for a run added to a trip, and "Trip removed" for one taken off are not sent for a run whose route change still waits (told once, in the route change) | same |

## 28/12/2026 — Times with AM / PM (V9-A1), bell texts in the driver's format (V9-R6)

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Time Format starts on 12-hour (`5:35 PM`, capital AM / PM). `GET /driver/config` `time_format` is now `"12"` for every company | [gps](gps.md) |
| 2 | New `time_format` (`"12"` / `"24"`, default `"12"`) on the driver account (session, profile). **Send it with `PATCH /driver/account { account: { time_format } }`** when the driver changes Configurations › Time Format | [auth § 7.4a](auth.md#74a-time-format-patch-driveraccount) |
| 3 | Texts from the server have their times in that format: bell `body`, push, `too_early` "You can start this trip from 7:00 AM", `attendant_line` "Pick up Mdm Siti 6:20 AM \| …". **If the app translates these by matching the English text, update the patterns** (was `07:30`): `h:mm`, a non-breaking space (U+00A0), `AM` / `PM`, or `HH:MM` for 24-hour | [notifications](notifications.md) |
| 4 | After a change of format, fetch the bell again: lines already there change too (only lines made before this release keep `07:30`). Fields are the same (`title`, `body`) | same |

Fields that are only a time (`start_time`, `planned_time`…) stay `HH:MM`.

## 26/12/2026 — Bus attendant on a School Run (V8-D4)

- Card: + `attendant_line`, `start_opens_at` (Swipe to start opens 60 min before the first leg before Point 1 with a
  time, e.g. the attendant's pick-up); Trip Details `contacts` start with the attendant (`role: "attendant"`).
- On Board / Not Here = `leg_board { boarded }`; Go to Attendant Drop-Off needs the last point left (`leave`), They Got
  Off Here = `leg_skip` on the drop-off. Leaving the last point ends the client's trip (Portal / Convoy App) but not the run.
  See [driving § 14.1](driving.md#141-legs-before-and-after-the-stops-v8-r1-leg_arrive--leg_leave--leg_skip--leg_board).

## 26/12/2026 — Legs before and after the stops (V8-R1)

- Run card + Trip Details: + `legs_before`, `legs_after` (standby and, from V8-D3, the bus attendant's pick-up / drop-off),
  in driving order ([driving § 14.1](driving.md#141-legs-before-and-after-the-stops-v8-r1-leg_arrive--leg_leave--leg_skip--leg_board)).
  `standby` stays as it was.
- New actions `leg_arrive`, `leg_leave`, `leg_skip` `{ leg }` and `leg_board { boarded }`. Move the standby buttons to
  `leg_*` with `leg: "standby"`; `standby_arrive` / `standby_leave` / `standby_skip` still work (same code) for older
  app builds.
- New error codes `leg_open`, `leg_order`, `leg_too_soon`, `no_leg`, `leg_not_arrived`, `leg_arrived`, `leg_left`,
  `leg_done`, `board_closed`. Standby keeps its `standby_*` codes.

## 25/12/2026 — Stop times follow the trip's time on that day

Stop / point `planned_time` now moves with the whole run on its date: an Every Run From change and a school calendar's
Changed Times / Early Dismissal / Late Arrival, not only This Date Only. Before, a stop with its own time kept the old time
while the trip start moved. Nothing to change.

## 25/12/2026 — Cancelled / back-on trips (V8-A3) — **breaking: notification kinds**

- Bell line + push `kind` renamed (old lines renamed too): `run_cancelled` → **`trip.cancelled`**; the "Trip back on" line
  was `run_changed` → **`trip.restored`**. Match on the new names (both play `alert_new_trip`). Push `data` of these two adds
  `trip_id` (= the run id), `at`, `by`; never the reason or a fee ([notifications § 5.3](notifications.md)).
- Run card + Trip Details: + `cancelled { at, by }` (status `cancelled`) and `back { at, by }` (restored) ([runs](runs.md)).
- A trip cancelled mid-way keeps what you recorded so far (start, points, passengers); a restore carries on from there (API-ISSUES #54).
- While a trip is cancelled the office may move it or change its time: no line comes until it is restored, and it comes
  back on the bus / time it has then (maybe another driver's: that driver gets `trip.restored`).
- `time_change.from` = the usual start before any school calendar Early / Late too (same as before on other trips).

## 24/12/2026 — Trip status follows the driver, not the clock (V8-A2)

- My Earnings run `status`: new value **`not_started`** (the start time passed and you have not pressed Start; not paid until
  completed). `running` now only once you pressed Start.
- Server side: a run on the road past its planned end stays on the road (the server no longer completes it at its end), and a
  School Bus run you did not start within 2 hours of its start is Missed (`trip_missed`), like other runs. Nothing else to change.

## 24/12/2026 — One table for uploaded files (V8-R7)

Handover photos, dry run photos, stop / standby photos and trip files are kept in the server's one file table now. Same
JSON, same upload requests, same handover photo ids. Links made before the release stop working (they expire after 1
hour anyway). Nothing to change.

## 24/12/2026 — Clearer Driver app errors (V8-B7, pass 7)

About 125 errors rewritten in plain words (sign-in, OTP, profile, licence, password / email / mobile change, runs, handover, geofence, shifts, earnings); show `message`, do not match on it. `fields` now names the param (`phone`, `country`, `code`, `vehicle_id`, `from`, `to`, `month`...). Wrong code: `code_expired` / `code_wrong` (field `code`), `too_many_codes`. New codes: `verified`, `wrong_password`, `waypoint`, `already_reached`, `out_of_range`, `no_change`, `expired`, `password_needed`, `email_needed`, `already_verified`, `log_in_again`, `run_open`, `no_run`, `no_ack_needed`. A blank `phone` on the code endpoint is still 400 `bad_request`.


## 24/12/2026 — Clearer run errors (V8-B7, passes 2–3)

Start / end / passenger 422 texts are rewritten ("This run has already ended. Refresh your trips"); show `message`, do not match on it. Same `code`s.

## 24/12/2026 — Errors name the field (V8-B7, pass 1)

Every error body adds **`fields: [{ field, code, message }]`** (always there, `[]` when no field is to blame); `code`, `message` and `details` stay. `field` is the param you sent (`name`, `client_id`, `stops_attributes[1].name`); mark it and move to the first. A model's 422 `message` is now the first problem only, as a whole sentence (before: every problem joined in one Rails sentence); the rest are in `fields`. Codes and shape: [../README.md](../README.md) § Errors. Area wording follows in the next passes.

## 23/12/2026 — Phone numbers (V7-G4)

Run `contacts[].phone` and passenger `phone` / `phone2` / `contact2.phone` are formatted with spaces ("+65 9111 2233"); strip spaces for tel: and WhatsApp links. A driver's own number and sign-in are unchanged.

## 23/12/2026 — Wording (V7-M1)

The boarding pass scan `text` and the time-off `label` use " | " instead of " · ".

## 23/12/2026 — Recurring trips (V7-L1)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run card and detail | + `repeat` `{ from, until, days 1..7 }` / null ([runs § 1](runs.md)) | Trip Details: repeat words + "First trip". The prototype calls it `series`; here `series` stays Day n of N of a booking |
| 2 | `kind_label` of `adhoc` | "Ad Hoc" → "Recurring" when `repeat` is set | Show as is |
| 3 | Run `status` | + `after` / "Assigned After Start" (was `missed` with `assigned_after_start: true`) | Grey chip, Finished group; do not count it as missed |
| 4 | Bell + push | A new recurring series: one `run_assigned` "New recurring trip" instead of one per date, also when it starts after tomorrow ([notifications § 1](notifications.md)) | Nothing new: tap opens `run` |

## 23/12/2026 — Completed by the office (V7-A3)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run card and detail | + `office_done` `{ by, at }` / null ([runs § 6](runs.md#6-values-reference)) | When set: "Completed" + "Marked completed by your office"; `status` is `ended`, `ended_at` null |
| 2 | WebSocket | `runs_changed` when the office turns it on or off | Refetch as usual |
| 3 | `GET /driver/earnings` `days[].runs[].status`, statement | + `after`, `amount` null (was `running` / `missed`) | Show "Assigned After Start"; not paid |

## 23/12/2026 — Assigned After Start (V7-A2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Run card and detail | + `assigned_at`, `assigned_after_start` ([runs § 6](runs.md#6-values-reference)) | `missed` + `assigned_after_start` = "Assigned After Start" instead of Missed; otherwise no change |

## 23/12/2026 — Missed after 2 hours, `trip_missed` (V7-A1)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /driver/runs/:id/start` | any time until the planned end → until **120 minutes after `starts_at`** (also past the planned end), then `422` `trip_missed` with `details.start_closed_at` ([driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart)) | Hide the swipe from 120 minutes; banner "can no longer be started here, tell the office if it was driven" |
| 2 | Offline start | — | Send `at` = the time of the swipe. In time by the phone = accepted, even when the run already shows `missed` |
| 3 | Run `status` | + `missed` / "Missed" (was `ended` with `started_at: null`; School Bus runs still become `ended` at their end time) | Finished group, red mark |
| 4 | Any other action on a missed run | `ended` → `trip_missed` | Refresh |
| 5 | `GET /driver/earnings` `days[].runs[].status`, statement | + `missed`, `amount` null | Show "Missed"; not paid |

"Completed by your office" follows with V7-A3 / L1.

## 21/12/2026 — API-ISSUES #50: driver status (v8 note) is built

`#50` was written against `a921dba`; the status message is in `5eea223` (V6-B1, section below). Not on staging until the next
deploy. It differs from the note in four places:

| # | #50 note | Answer | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /drivers/me/status` | `POST /driver/status` (every Driver app path is singular `/driver`) ([gps § 6](gps.md#6-status-message-post-driverstatus)) | Change the URL; turn `DriverStatusNotifier.endpointLive` on once staging has it |
| 2 | Every 5 min while On Shift | Every **2 min**: `gps.status_seconds` (120) in `GET /driver/config` | Read the timer from the config |
| 3 | Not in the note | `POST /driver/shift/still_here` and `gps.network_fix_seconds` are **removed** (404) | Delete the Still here timer and the 15-minute network fix |
| 4 | Not in the note | iOS parked mode cancels the location stream, so iOS suspends the app and the 2-minute message stops: the office sees Location Off after 3 min, Offline after 10 | Keep a wake-up (significant change / region monitoring / low-power stream) while On Shift |
| 5 | Server marks `app` when silent 3 min with a live push token; Offline 10 min | Built as asked (V6-B2, Convoy OS Live Map) | Nothing in the app |

Body, answer (`{ recorded, shift }`) and the 422s are as in gps § 6. The rows of the old-app table in API-ISSUES (forced update,
passenger count on GPS points, road ETA) are not planned and need no API.

## 21/12/2026 — Status message replaces Still here (V6-B1)

**Breaking for the parked-phone code:** `POST /driver/shift/still_here` and `gps.network_fix_seconds` are removed (nothing is released yet).
New: `POST /driver/status` ([gps § 6](gps.md#6-status-message-post-driverstatus)).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /driver/status { shift, loc, perm: { loc, always, batt, notif }, at }` | new → `{ data: { recorded, shift } }` | Send at once when the shift, a permission, phone Location or the GPS fix changes (`loc`: `ok` / `perm` / `bg` / `svc` / `signal` / `saver`), and **every 2 minutes while On Shift** (on a trip or not, also parked with the GPS chip off). Off Shift: send once (`shift: false`, `loc: "ok"`), then stop. Offline: keep only the latest and send it when back (`at` = when it happened) |
| 2 | `POST /driver/shift/still_here`, `gps.network_fix_seconds` | removed | Delete the Still here timer and the 15-minute network-fix heartbeat; the status message replaces it. The OS geofence exit still wakes the GPS |
| 3 | `GET /driver/config` › `gps` | + `status_seconds` (120) | Use it as the timer |
| 4 | Office | Any message (position or status) counts as "the phone is alive": silence of about 3 minutes while On Shift shows Location Off, 10 minutes Offline (Live Map, V6-B2) | Nothing to show in the app |
| 5 | **iPhone parked mode** | The location stream is cancelled when parked, so iOS suspends the app and **no message goes out**: the office would see Location Off after 3 minutes and Offline after 10 | App team: keep the app able to send the 2-minute message when parked on iOS (for example a significant-change or region-monitoring wake-up, or keep a low-power location stream running while On Shift). Until then a parked iPhone looks silent |

## 21/12/2026 — Runs paid by the bus's vehicle type (V6-A3)

Not breaking, nothing to change in the app. My Earnings pays each run by the vehicle type picked on the bus in Convoy OS
(else the type suggested from its seats, as before), so a VIP MPV run can pay a different rate from a 6-seat MPV.

## 20/12/2026 — GPS points: Approximate and mock location (V5-D2)

Not breaking (new optional fields).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `POST /driver/positions` points | + `approximate` (boolean: the driver allowed Approximate location only), `mock` (boolean: the OS flags a mock location) ([gps § 2](gps.md#2-send-positions-post-driverpositions)) | Send both on every point; `accuracy_m` is now stored too. Unknown speed / heading: `-1` or leave out |
| 2 | Office Live Map | Shows Weak GPS for these points (or accuracy over 100 m) | Nothing to show in the app |

## 19/12/2026 — Suspended by Convoy (V5-A4)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Every sign-in (code, email + password, biometric, new-device code) | A suspended account answers `403 code suspended` "Your Convoy Driver account is suspended. Contact Convoy for help" ([auth § 2.3](auth.md#23-suspended-by-convoy-v5-a4)) | Show the message on the log-in screen (no screen in the prototype) |
| 2 | Signed-in phones | Suspending signs the driver out everywhere: calls answer `401`, the socket closes | As any `401`: back to Log in |

## 19/12/2026 — Regions: open / Coming soon (V5-A3)

Not breaking (new endpoints). `GET /countries` unchanged (`live` = `open`).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | Select Your Region | New public `GET /driver/regions` → `[{ code, name, open, phone_prefix }]` ([auth § 1.1](auth.md#11-select-your-region-list)) | Grey out regions with `open: false` and the **Coming soon** pill; fall back to Singapore when the saved region is closed |
| 2 | Log-in and sign-up | A closed region is refused: `422 code region_closed` on `POST /driver/session/code` and every sign-in | Show the error and send the driver back to Select Your Region |

## 19/12/2026 — Time changed for one date: chip, banner, notification (V5-A2)

Not breaking (new key, new bell kind).

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | run card + Trip Details | New `time_change { from, to, note, by, at } \| null` (This Date Only, that date only; no files in the app) | Amber chip **Time changed** "was `from`" on the Drive card and in Trip Details; amber banner with Starts at / Why (hidden when `note` is null) / Changed by (`by` null → "Your company") |
| 2 | Bell + push | New kind `time_changed` ("Time changed: Thu 24 Dec", opens the run). A This Date Only change now sends this instead of `run_changed`, for **any date** in the horizon (was today / tomorrow only). A change back to the usual time still sends `run_changed` ("Trip changed", today / tomorrow) | Treat it like `run_changed` (trip alert sound, `run.open`) |

Details: [runs § 1](runs.md) (also Trip Details § 4), [notifications](notifications.md).

## 19/12/2026 — Shift log: since, Shift History (V5-A1)

**Breaking:** `changed_at` is renamed `since` in `shift` (session) and in the `PUT /driver/shift` answer.

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | `shift` in `GET /driver/session`, `PUT /driver/shift` answer | `{ on, changed_at }` → `{ on, since }` | Drive header "since 06:12" (+ date when not today) while On |
| 2 | `PUT /driver/shift` | New optional `source` (`manual` \| `reminder` = Go Off Shift on the Still Working reminder) and `event_id` (unique per change; a repeat changes nothing) | Send each change at once, queue offline in order with its `event_id`; Practice Mode sends nothing |
| 3 | New `GET /driver/shifts?from&to` | Days with periods (`from`, `to` / null, `continues` / `continued` past midnight, `started_by` / `ended_by`) + `total_minutes` | Account > Shift History page + the Account row "Today X h Y min". A shift past midnight shows "– midnight" and its hours after midnight on the next day |

Details: [gps § 5](gps.md#5-on-shift--off-shift-put-drivershift), [gps § 8](gps.md#8-shift-history-get-drivershifts), [auth](auth.md).

## 19/12/2026 — Main contractor's own app (V5-F2)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 | run `partner_app` (list, Trip Details) | Also built from the app the office typed on the trip: `{ name, android_package, ios_app_id, ios_url_scheme: null }` (`name` may be null) | Hide Open when both `android_package` and `ios_app_id` are null; iOS opens the App Store page (no scheme) |

Details: [driving.md § 12](driving.md).

## 16/12/2026 — API-ISSUES #47, #48 (v6 notes of 14/12)

Both are built. **On staging (`e82664b`, data wiped and re-seeded 16/12/2026)**: sample accounts as before.

| # | Issue | Answer | Doc |
| --- | --- | --- | --- |
| 47 | Dry runs | Done (V4-D2). Differences from the guess in #47: the run has `kind: "dry_run"` + a `dry_run` block (`goal`, `asked_stop_ids`, `due_at`, `note`, `briefed_at`), not `dry {…}`; Got It = `POST /driver/runs/:id/dry/briefed`; the photo's multipart field is `photo` (not `image`); `POST …/dry/done` takes `{ client_id, done_at, photos_expected, notes_expected }`, completes the run itself and answers `complete: false` until everything queued has arrived (keep "Sending…" and retry); Trip Details has `dry_run_stops` to resume after a restart | "Dry runs (V4-D2)" below, [driving § 15](driving.md#15-dry-runs-post-driverrunsiddrybriefed--dryphotos--drydone-put-driverrunsiddrystopsstop_id) |
| 48 | Vehicle assigned: push and sheet | Done (V4-A3): bell kind `vehicle_assigned` ("Vehicle assigned: PD3318K") + push; the bell's `vehicle` has `make`, `model`, `first` (first = "Your vehicle is ready", else "New vehicle assigned"), the from date is in `body`; Later keeps Take Over in `switches` / `meta.vehicle_switches` until done. An open app gets `notifications_changed` on `DriverChannel` | "Vehicle assigned notice and Take Over (V4-A3)" below, [vehicle § 5](vehicle.md#5-a-vehicle-assigned-in-convoy-os) |

## 16/12/2026 — Bus Change Notices (V4-E1)

Not breaking (no new kind). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Doc: [notifications.md](notifications.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | A bell line `kind: "run_changed"` may now have the title **"Bus change"** ("<route> on Thu 19 Nov, 07:30: now on PD5126A (was PC8841T)." or "from …"), with `vehicle` = the new bus and `occurrence_id` = the first changed run. It comes when the office sends a Bus Change Notice for a run beyond tomorrow (pushed like other trip lines, channel `trip_alerts`). Draw it like "Trip changed"; tap opens the run when it is in the Drive tabs, else nothing | [notifications.md](notifications.md) |
| 2 | Moving a run to another bus for **one date** in the Scheduler now rings the bell for runs today / tomorrow ("New trip assigned" / "Trip given to another driver" / "Trip changed") and marks the run New again, as other changes already did. Nothing to change | same |

## 15/12/2026 — Dry runs (V4-D2)

Not breaking for existing screens: the run card and Trip Details get a new `kind: "dry_run"` and a `dry_run` block (`null` on every other run); Trip Details gets `dry_run_stops`. On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Full contract: [driving § 15](driving.md#15-dry-runs-post-driverrunsiddrybriefed--dryphotos--drydone-put-driverrunsiddrystopsstop_id).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Dry Run card, tag and Trip Details card** from `kind` / `dry_run` (`goal`, `asked_stop_ids`, `due_at`, `note`). No passengers: `expected_pax` 0, `requires` null | [driving § 15](driving.md#15-dry-runs-post-driverrunsiddrybriefed--dryphotos--drydone-put-driverrunsiddrystopsstop_id) |
| 2 | **Briefing** "Got It, Start the Dry Run" → `POST /driver/runs/:id/dry/briefed` (show it when `dry_run.briefed_at` is null) | same |
| 3 | **Stop photo** (Take Stop Photo / Retake) → `POST …/dry/photos` multipart `stop_id`, `taken_at`, `photo`; retake replaces; **note** and **Leave Without Photo reason** → `PUT …/dry/stops/:stop_id` `{ note }` or `{ miss: nosafe \| blocked \| other }`. Save on the phone first and retry until 2xx | same |
| 4 | **Send to the Office** → `POST …/dry/done` `{ client_id, done_at, photos_expected, notes_expected }`; it also completes the run (no separate `complete`). Keep "Sending…" and retrying while the answer has `complete: false` | same |
| 5 | **Resume** from `dry_run_stops` (photo, note, miss per stop) after a restart; photo links expire after an hour | same |

## 15/12/2026 — School Bus run moved for one date (V4-C4)

Not breaking, no new field. The office can now move a School Bus route run for one date (This Date Only). The run's `start_time` / `end_time` and every stop's `planned_time` already come moved in `GET /driver/runs` and the run detail; a moved run rings the bell like any time change (today and tomorrow).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Nothing, as long as the app shows the stop times the server sends (`stops[].planned_time`) and not times of its own | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |

## 15/12/2026 — Main contractor's app: open it if installed, else the store (V4-B3)

Not breaking. A run card and Trip Details get `partner_app` (`null` when the office picked no app). Docs: [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns), [driving § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Continue on {name}** opens `partner_app`: Android intent by `android_package` (else Play Store by the same id), iOS by `ios_url_scheme` when set (else the App Store page by `ios_app_id`). When `partner_app` is null keep today's behaviour (no app to open) | [driving § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice) |

## 15/12/2026 — On Shift with no vehicle: keep sending GPS, send the phone model (V4-A4)

Not breaking. Convoy OS Live Map now shows a driver who is On Shift with no vehicle (name, on shift since, phone, position). Docs: [gps § 2](gps.md#2-send-positions-post-driverpositions), [notifications § 5.1](notifications.md#51-register-the-push-token-put-driverdevice).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Send GPS while On Shift with no vehicle**, not only around trips: keep the idle schedule of `GET /driver/config` › `gps` (warm-up, one fix per `idle_distance_filter_m` / `idle_interval_seconds`, then Still here) running whenever the switch is On, also when `GET /driver/vehicle` has no bus. Batches go to `POST /driver/positions` as now (answer `vehicle: null`, `recorded: 0` is normal: the place is kept for the office). Today the app stops sending when there is no trip coming | [gps § 2](gps.md#2-send-positions-post-driverpositions) |
| 2 | **Send the phone model**: `PUT /driver/device { device: { platform, push_token, model: "iPhone 15" } }` (up to 100 characters; the marketing name is best). Optional; the office shows an empty model until it arrives, and a call without `model` keeps the last one | [notifications § 5.1](notifications.md#51-register-the-push-token-put-driverdevice) |
| 3 | **The place belongs to the company picked on the phone.** A driver of two companies is shown only at the one they are working for; Switch Company moves it. After switching, the next position is stored under the new company, so keep sending | [gps § 2](gps.md#2-send-positions-post-driverpositions) |

## 15/12/2026 — Vehicle assigned notice and Take Over (V4-A3)

Not breaking: one new bell kind, three new fields. Doc: [vehicle § 5](vehicle.md#5-a-vehicle-assigned-in-convoy-os), [notifications](notifications.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **New bell kind `vehicle_assigned`** ("Vehicle assigned: PD3318K"), written and pushed when Convoy OS sets the driver as a vehicle's Default Driver from today or later (not on removal, a past entry or the same entry saved again). Tap opens the **Your vehicle is ready** / **New vehicle assigned** sheet. Push data is as for other lines (`vehicle_id`); sound `default`. | [notifications § 1, § 6](notifications.md) |
| 2 | **Bell `vehicle` has `make`, `model`, `first`** (all lines with a vehicle). `first` = the driver had no default vehicle before: use **Your vehicle is ready** and "You are taking over vehicle". The date is in `body`. | [vehicle § 5](vehicle.md#5-a-vehicle-assigned-in-convoy-os) |
| 3 | **Take Over stays until done**: a bus given from today that is the driver's bus now stays in `GET /driver/vehicle` › `switches` and `GET /driver/runs` › `meta.vehicle_switches` (`handover_done: false`) until today's handover is done, also after its start time. | [vehicle § 2, § 5](vehicle.md) |
| 4 | **`vehicle_switch` is no longer written** for new entries (`vehicle_assigned` replaces it, also for a switch later today or tomorrow). Keep showing old `vehicle_switch` lines. | [notifications § 6](notifications.md#6-values-reference) |

## 09/12/2026 — Push sound for new trips and notices; live flight status (API-ISSUES #46, #45)

#46 not breaking (pushes only). Doc: [notifications § 5.3](notifications.md#53-the-message).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **#46 New trip or notice sound**: pushes of `run_assigned`, `run_changed`, `run_cancelled`, `run_removed` and of `notice` lines whose notice is Acknowledge (`ack`) now carry `android.notification.channel_id` `trip_alerts` + `sound` `alert_new_trip`, and `apns.payload.aps.sound` `alert_new_trip.caf`, as you asked. Not on `run_unassigned` (the trip is taken off you), Open (`view`) notices, `vehicle_switch`, `connection_request`, `welcome`: those keep `default`. (Before this, normal pushes sent `sound` `default` on both, not "no sound".) Play the same sound yourself only for these kinds when a push comes in while the app is open | [notifications § 5.3](notifications.md#53-the-message) |
| 2 | **#45 Live flight status: not built, postponed.** No flight-status provider has a free plan that allows commercial use, so it waits until a paid plan is bought (backlog, decided 08/12). Keep the On Route / Trip Details flight card on the planned flight (`flight_time`, "Lands …", "Wait until … · n min after landing") and hide the live chip and "Est. landing". When it is built the shape will be the one you proposed: `airport.live { eta, status, late, landed }`, `null` until a lookup is made; we will add a row here | [runs § 1](runs.md) |

## 08/12/2026 — Gap list 1.2–1.7 data, Skip Trip with passengers on board, stop picture (V3 I3, I5, I8)

Not breaking (new fields, new optional params, one rule relaxed). Docs: [runs § 4](runs.md#4-trip-details-get-driverrunsid), [driving § 6, § 11](driving.md), [vehicle § 3](vehicle.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **1.5 Passenger card**: `passengers[].contact2 { name, phone }` ("2nd number", "Call 2nd number"; `null` when none) and `passengers[].marks[]` = TODAY (kind, at, point, how, by `{ name, role }`; includes Bus Not Required from the Convoy App). Attendance marks may send `how` (`scan` / `tick` / `not_boarded` / `all` / `correction`) and the call `marked_by_role` (`driver` / `attendant`); the server works `how` out when you do not | [runs § 4](runs.md#4-trip-details-get-driverrunsid), [driving § 6](driving.md#6-take-attendance-post-driverrunsidattendance) |
| 2 | **1.6 Handover markup**: send `marks[<side>]` (400 × 300 shapes) as before; the pencil after the upload is `PATCH /driver/vehicle/handovers/:handover_id/photos/:id { marks, marked }`. Handover photos now have an `id` | [vehicle § 3.1](vehicle.md) |
| 3 | **1.3 Main Contractor**: `contractor` also has `app_name`, and is sent whenever the trip is sub-contracted (name, `requires_app`, `choice`, `chosen_at`) | [runs § 1, § 4](runs.md) |
| 4 | **1.2 Disposal record, 1.4 Day n of N, 1.7 Directed by**: no change, the fields are already on Trip Details (`disposal.record`, `series`, `contacts[role=coordinator]`). `series` is `null` unless the booking has 2+ days; `of` counts cancelled days | [runs § 4](runs.md#4-trip-details-get-driverrunsid), [disposal.md](disposal.md) |
| 5 | **4.4 Skip Trip with passengers on board**: `POST /driver/runs/:id/skip` is allowed after Point 1 while anyone is on board; they are recorded as got off at the current point (each child's last mark `trip_skipped`), `meta.alighted_on_skip` = how many. With nobody on board after Point 1 it is still `started` (use Force End Trip) | [driving § 11](driving.md#11-skip-the-whole-trip-post-driverrunsidskip) |
| 6 | **I8 One stop picture**: nothing new. Picture = `photos[0]`, Street View exists = `street_view_url` present (photos stay signed links) | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |

## 08/12/2026 — Preferred Name and Name Shown to Customers (V3 I4, G4)

Not breaking (new field, new object). Doc: [profile § 1–2, § 5](profile.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Preferred Name** (optional, 20 characters, "What people call you. The app greets you with it."): send `profile.preferred_name` on `PATCH /driver/profile` from Complete My Profile and Personal Details; it is editable even when the Full Name is verified with Singpass. Returned as `preferred_name` on the session account and `GET /driver/profile` (`null` when empty). Greeting = `preferred_name`, else `name`. Over 20 characters: `422` `details.preferred_name` | [profile](profile.md) |
| 2 | **Name Shown to Customers** (Account › Transport Company): `membership.shown_to_customers` `{ set, name, photo, set_by, set_at }` on `GET /driver/company` (also in `GET /driver/companies` rows and `GET /driver/companies/:key`). Read only. `set: false` → "Not set" + "Customers see the name and photo you shared"; `set: true` → `name` with "Set by `set_by` for its customers. Ask Operations to change it". Each company sends only its own value | [profile § 5](profile.md#5-transport-company-get-drivercompany) |

## 08/12/2026 — Start Trip Early and late start (V3 I1, I2)

Not breaking (one new optional param, two new fields). Doc: [driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Start Trip Early** Confirm sends `POST /driver/runs/:id/start { client_id, at, early: true }` (the swipe before the 60-minute window still sends nothing and gets `too_early`). No approval; the office sees it in Ops Control and the bell. Not for disposals (`early_not_offered`) and **nothing is sent in Practice Mode** (the app stays local) | [driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart) |
| 2 | Run list card, Trip Details and Trip History have `early_min` / `late_min` (whole minutes against Point 1's planned time, the other `null`). The "more than 30 min late, confirm" dialog stays the app's own | [driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart) |

## 08/12/2026 — What's new (V3 I6)

Not breaking (a new public call). Doc: [whats-new.md](whats-new.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Replace `relLive()` (localStorage `convoy.releases.v1` / `data/releases-seed.js`) with `GET /apps/driver/releases?up_to=<installed version>&lang=<en\|zh-Hans\|zh-Hant>`: no sign-in, live releases only, newest first, Chinese already falls back to English. Keep `last_seen_version` on the device | [whats-new § 1–2](whats-new.md) |

## 02/12/2026 — API-ISSUES #39–#42: fuel, disposal coordinator, `not_riding` position, sample data

**Live on staging** (`3dd914c`, deployed and re-seeded 02/12; each row checked on staging). No breaking change: three new
fields and new sample data.

| # | Answer | Doc |
| --- | --- | --- |
| 39 | New `fuel` on `current` and on each `switches[].vehicle`: `diesel`, `petrol`, `electric`, `hybrid`, or `null` = not entered on the bus (hide the Fuel row; drop the fixed "Diesel"). The office sets it on Edit Vehicle in Convoy OS. Seed: every own bus has one (Eric's PD997M diesel, Frankie's PC7939R hybrid, Ah Beng's PE1290S electric) | [vehicle § 1](vehicle.md#1-my-vehicle-today-get-drivervehicle) |
| 40 | New contact role `coordinator`, on disposals only and listed first: the booking's coordinator (`note` = their organisation) when the trip came from a booking, else the trip's requestor (then not listed again as `requestor`). Show it on the disposal screen ("Directed by" + Call) in place of the fixed "Event Transport Coordinator"; keep the label when there is none. Eric's daily DBS Roadshow Disposal (08:00) has no booking or requestor, so it still has none; the new DBS evening disposal below has Alex Hwang · DBS Events | [runs § 4](runs.md#4-trip-details-get-driverrunsid), [disposal § 1](disposal.md#1-the-disposal-block-in-trip-details) |
| 41 | New `position` on each `before_you_go.not_riding[]` row: the child's own point (`points[].position`). Place the child by it and stop matching by name. The server had the same name-matching problem on School Run route lists (two stops with the same name both took the first point): it now matches them in order | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |
| 42 | Seeded, see below. | |

**#42: where to find each state** (staging run ids of 02/12 in brackets; other databases: look the runs up by title and date)

| State | Account | Run |
| --- | --- | --- |
| Disposal started, with an extension (ended) | Eric `+65 9210 4100` | **DBS Roadshow evening** (DBS Asia Central, 18:00, 4 h) **yesterday** (4937, 01/12): Trip History / Trip Details show `disposal.record`: started 18:00, `extension_minutes: 30` signed by Alex Hwang, two runs, ended 22:50 with the odometer, released by Alex Hwang · coordinator |
| Booking over several days (`series`) | Eric | The same booking, three evenings: yesterday `{ day: 1, of: 3 }` (4937), **today** `{ day: 2, of: 3 }` (4938, 02/12), the day after tomorrow `{ day: 3, of: 3 }` (4939, 04/12); `title` = the booking number. Today's and Day 3 are **free to drive** (start, runs, Extend Time, End): a re-seed does not reset them |
| `parent_phone2` | Lee Kok Wah `+65 9002 3344` | **Red Swastika AM 13** (School Run, PD4472H; e.g. 1739): Lim Jia Hui at Bedok Court Main Gate has `parent_phone2: "81234567"`. School Bus routes (e.g. St. Stephen's) never have a second phone: the school's rider record holds one parent contact |
| Driven in the main contractor's app | Eric | **NYP Industry Visit** (16:00) on the **last day before today** (3312, 01/12): started, `contractor.choice: "contractor"`, completed on Eastern Coaches' app (`driver_end: completed`, feedback "Completed on Eastern Coaches…"). Today's and later ones are still free to drive both ways |
| School Bus run in term | — | Not seeded: School Bus runs follow the school calendar and it is the year-end holidays until January 2027. The January runs already exist (inside the 120-day horizon): open them in Plan to read them (Siti's St. Stephen's AM 1). They can be started from 60 minutes before their time, so not before January. We will not fake a term in the core calendar |

Runs you may drive for testing (a re-seed keeps what you did, except the runs named above as seed records):
Eric's DBS evening disposal today and on Day 3, his daily DBS Roadshow Disposal (08:00) and NYP Industry Visit from today;
Kumar s/o Rajan's runs (`+65 9001 2233`). Leave Siti's past runs alone: the seed re-drives them when their record changes.

## 01/12/2026 — API-ISSUES #35–#38: Earnings 500, region error, seeded attendance, Company Profile metrics

**Live on staging** (`012b0d3`, deployed and re-seeded 01/12; each row checked on staging with Siti). No breaking change.

From now on a breaking change gets its section here **before** it reaches staging, and the section says
"Live on staging" with the date once deployed. The 30/11 sections below were deployed with `694a253` and now say so.

| # | Answer |
| --- | --- |
| 35 | Fixed. Any month with a School Bus run answered 500 (Siti's November; HR › Earnings in Convoy OS too). `month` must be exactly `YYYY-MM`: `2026-11-01` now answers 422 "Month must look like 2026-11" (earnings § 2) instead of reading it as November. |
| 36 | Fixed. `POST /driver/session/code` without `country` answers 422 "Pick your region" with `details.country`, like every sign-in call (auth § 1). The 30/11 sections say "Live on staging" now. A 422 "This phone has no device id" is right: send `device_id` (auth § 1). |
| 37 | Seed fixed. Siti's St. Stephen's AM 1 on 20/11 (run 1841 on staging) is driven again after the re-seed: position 0 boarded 5 with 1 missing (Ethan), position 1 skipped ("Passengers are late"), position 2 Ethan boards by QR (`board_off_point: true`, at that point's time), position 3 (school): 6 alight. Every child has `board_position` / `alight_position`; the counts come from the records (`points[].record` boarded 5 / 1 / alighted 6). |
| 38 | A record's metrics count runs from the day the driver joined to the day they left (`from` → `to`); runs before `from` are no longer counted, so Total trips and Hours drop (Company Profile, Career Metrics, Employment History). Distance adds up only runs recorded with GPS (auth § 10.5, profile § 1): a run without GPS counts as a trip and hours, no distance. Seed: every past run of the sample drivers (Siti, Eric, Tony…) now has a GPS record, and no driver joins after their first run. Staging, Siti (`driver-7`): `from` 2026-09-14 (her first run; was 19/10), 278 trips, 75.6 h, 301.1 km. 75.6 h for 278 trips was right: most of her runs are 16-minute shuttles. For a real driver who joined after their first runs, Total trips and Hours now drop. |

## 30/11/2026 — Scan Boarding Pass: the server checks the rotating pass (V2 29/11: task B10)

**Live on staging** (`694a253`, checked 01/12). **Breaking:** `passengers[].qr_code` is gone (the static `CVR1-…` pass is retired).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Scan Boarding Pass: send each scanned QR text to `POST /driver/runs/:id/scan { code, mode, position }` (`mode` = open tab: Pick-up `board`, Drop-off `alight`) and flash `text` in the colour of `tone`; put `set` on the sheet for `passenger_id`. Stop matching codes with `qr_code` on the phone | [driving § 6.1](driving.md#61-scan-a-boarding-pass-post-driverrunsidscan) |
| 2 | Confirm on the sheet saves scanned children (also from other points) with `attendance`, `method: "qr"` and the sheet's `position`. A child already ticked on the open sheet → show "Already on board" / "Already got off" yourself (the server only knows what is saved) | [driving § 6](driving.md#6-take-attendance-post-driverrunsidattendance) |
| 3 | Offline: scanning needs the server → "No connection, tick by hand" (`method: "tick"`) | [driving § 6.1](driving.md#61-scan-a-boarding-pass-post-driverrunsidscan) |
| 3b | Bell: a parent may now set **today's afternoon** Bus Not Required after their child asked (until the afternoon run starts or its planned leaving time, whichever comes first): new `run_changed` line "Passenger change" · "Ethan Tan does not need the bus on SSS PM 1 today, 13:50 (Bus Not Required from the parent)." + push, and `runs_changed` on the socket → refetch the run (the child shows `bus_not_required`; auto-skip may now apply to that point) | [notifications](notifications.md) |
| 4 | Passengers: new `has_pass` (the child can show a pass; others are ticked by hand) and `board_off_point` / `alight_off_point` (ticked at a point that is not the child's own). Remove the prototype chips ("Tap a code to simulate", "(other point)", "Old code (screenshot)") | [runs § 4](runs.md) |

Try it: Ethan Tan (St. Stephen's AM, Rachel Tan's son) is signed in on his own phone in the seed: his passenger row has
`has_pass: true`; make his pass text on the server (`ConvoyApp::ChildLogin::Pass.text(ChildSession.find_by(dependant: …))`)
or from his child session's `pass_key`.

## 30/11/2026 — Auto-skip, Finished group, Complete Trip, disposal Force End (V2 27/11: tasks E2, B13, R19)

**Live on staging** (`694a253`, checked 01/12; one server change: Force End on a disposal). No breaking change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Auto-skip: send `skip_stop` with `auto: true` for a point with nobody today **when the driver leaves the point before it** (not on reaching it); never for the first or last point; the server ignores skipped points when it confirms an arrival | [driving § 5](driving.md#5-skip-a-point-post-driverrunsidskip_stop) |
| 2 | Drive list: Finished group on top; `status: "replaced"` is shown as **Handed Over** (grey, "Handed to {replaced_by.driver_name}"); a run moved to another bus **with the same driver** stays in the list with "Replacement Vehicle: X" (it leaves only when the driver changes) | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |
| 3 | Complete Trip: no sheet; the feedback box sits on On Route above the Complete Trip button, which calls `complete` with `feedback` at once | [driving § 9](driving.md#9-complete-the-trip-post-driverrunsidcomplete) |
| 4 | **Force End Trip now works during a disposal**: `force_end` closes the block with no odometer (`end_odometer` / `km` null); show the same Force End menu item on a disposal | [disposal § 5.1](disposal.md#51-force-end-a-disposal) |

## 30/11/2026 — My Earnings and the statement (V2 24/11: tasks B4–B6)

**Live on staging** (`694a253`, checked 01/12). New screen, no breaking change.

- **My Earnings** (Account › Company): `GET /driver/earnings?month=` ([earnings § 2](earnings.md#2-the-month-get-driverearningsmonth2026-11)):
  `months` for the switcher, the card (`total`, `status`, `parts`, `deductions`, `held`), Trips this month by day. Replace
  the prototype's `earnData` sample; the pay rules have no meal allowance, so the lines are the API `parts`
  (basic, trip pay, school route pay, hourly pay, incentives, guarantee top-up, bonuses).
- **The row** follows the company: `earnings { visible, scope, own }` in `GET /driver/config` replaces the prototype's
  "Company Shows Pay to Drivers" tweak. `scope: "confirmed"` → the note "Your company shows your pay once a month is
  confirmed." and only confirmed months; `visible: false` → no row (`GET /driver/earnings` answers `403 earnings_hidden`).
- **Operator drivers and new drivers**: `state` `not_own_driver` / `no_earnings` instead of the card (texts in the doc).
- **Download Statement (PDF)**: no file from the server. `statement` (earlier months) carries the same data as Convoy OS
  Export Statement; build the page and print / share it on the phone; `confirmed: null` → "Provisional, not yet confirmed".

| Breaking | Change | Doc |
| --- | --- | --- |
| no (new) | `GET /driver/earnings?month=` | [earnings § 2–3](earnings.md#2-the-month-get-driverearningsmonth2026-11) |
| no (new) | `earnings { visible, scope, own }` in `GET /driver/config` | [earnings § 1](earnings.md#1-when-to-show-the-row-get-driverconfig) |

## 30/11/2026 — Connection requests and Company Profile (V2 24/11: tasks A12, A13)

**Live on staging** (`694a253`, checked 01/12). **Breaking**: the bell now answers with **no company picked**, and `meta` / every line gains fields (additive);
Welcome lines appear on every account.

- **The bell without a company** (`GET /driver/notifications`, no `422` "Pick a company first" any more): with no company
  picked it holds the account's own lines only (connection requests and Welcome). With one picked, those are mixed into
  that company's lines, newest first. `POST /driver/notifications/:id/read` and `read_all` work on them too.
- **New kinds** `connection_request` and `welcome` ([notifications § 7](notifications.md#7-connection-requests)). A request has
  `request { key, state, company { …, verified }, requested_by, sent_at, expires_at, answered_at }`; the card, Decline and Accept
  use `request.key` with `POST /driver/companies/:key/decline | accept`. The 48-hour countdown runs from `expires_at`.
- **Important / Recent**: every line has `important` (pending request, unacknowledged Acknowledge notice); `meta.important`
  counts them. No local filtering needed (the "App permission required" card stays local).
- **Expiry**: after 48 hours the server declines the request ("This request was automatically declined after 48 hours
  without response.", `state: "expired"`); the company sees Expired. Accepting late answers `422` "…has expired…": refetch the bell.
- **Push** for a new / resent request: `data.kind: "connection_request"`, `membership` = the request key. **Do not Switch
  Company** for it (a pending record cannot be picked): open the bell. Welcome is not pushed.
- **Company Profile**: `GET /driver/companies/:key` ([auth § 10.5](auth.md#105-company-profile-get-drivercompanieskey)):
  name, `initial` (no logo yet), `verified`, email, phone, website, and the metrics tiles (`total_trips`, `hours_driven`,
  `distance_km`, `avg_rating` always `null` → "-"), `connected` / `ended_on`. Works for pending, declined and expired requests too
  (`metrics: null`: "Your metrics with this company start once you connect…").
- Declined and expired answers are final: `GET /driver/companies` no longer lists them; the company must send a new request.

| Breaking | Change | Doc |
| --- | --- | --- |
| **yes** | `GET /driver/notifications` works with no company; includes account lines (Welcome on every account) | [notifications § 1, § 7](notifications.md#7-connection-requests) |
| no (new) | `important`, `request`, `meta.important`; kinds `connection_request`, `welcome` | [notifications § 7](notifications.md#7-connection-requests) |
| no (new) | `GET /driver/companies/:key` Company Profile | [auth § 10.5](auth.md#105-company-profile-get-drivercompanieskey) |
| no (new) | `422` "…has expired…" on accept / decline after 48 hours | [auth § 10](auth.md#10-companies-invitations-employment-history) |

## 30/11/2026 — Change mobile, Delete Account, licence capture, profile checklist (V2 24/11: tasks A8, A10, B11, R12, R13)

**Live on staging** (`694a253`, checked 01/12). **Breaking**: `completeness` keys and counts, `residential_status` values.

- **Change Mobile Number** ([auth § 7.4](auth.md#74-change-mobile-number-drivermobile)): `POST /driver/mobile/code` (needs a verified
  email: `422` code `email_needed` → "Add an email first" screen, `email_unverified`) → `POST /driver/mobile/number { code, phone }`
  → `PATCH /driver/mobile { change_token, code }`. Other phones stay signed in; companies see the new number at once.
- **Delete Account** ([auth § 7.5](auth.md#75-delete-account-driveraccount)): `POST /driver/account/code` → `DELETE /driver/account { code }` →
  `{ deletion_requested_at, delete_on }`. Every phone is signed out (stop calling with the token), the driver is disconnected from
  every company. **Logging in within 30 days cancels it**: the sign-in answer has `notice: { kind: "deletion_cancelled",
  message: "Deletion cancelled" }` (show once). The companies must send new connection requests. The first sign-in on a phone
  after deleting asks for the email code (phones are forgotten) when the account has a verified email.
- **Licence capture** ([profile § 4.4](profile.md#44-capture-a-licence-post-driverlicencescapture)): one call, `POST /driver/licences/capture`
  (multipart) with `kind` `dl|vl`, `card_version` `physical` (front + back) / `digital` (one Singpass screenshot, Singapore
  region only), `expires_on` (optional for `dl`, required for `vl`). Licence payload gains `card_version`, `captured`,
  `captured_at` for the View screen. A new submission replaces the photos.
- **Profile checklist** ([profile § 1](profile.md#1-the-profile-get-driverprofile)): `completeness.items` is now `phone`,
  `personal_details` (name + date of birth; the only `required: true`), `email_password`, `driving_licence`,
  `vocational_licence`, `photo`, `address` (7 items, each with `required`); `required_done` = "Later, go to my trips" may show.
  A captured licence counts without classes. **Breaking**: the keys `name`, `date_of_birth`, `licences` are gone, `total` is 7.
- **Residential status** values are now `Citizen`, `Permanent Resident`, `Work Pass`, `Other` (default shown: `Citizen`);
  `id_label` is `FIN` for Work Pass. **Breaking**: `Singapore Citizen`, `Employment Pass`, `S Pass`, `Work Permit` are refused
  (`422`); existing values were converted. Singpass stays unused (no button).

| Breaking | Change | Doc |
| --- | --- | --- |
| **yes** | `completeness.items[].key` list, `total` 7, `required` per item, `required_done` | [profile § 1](profile.md#1-the-profile-get-driverprofile) |
| **yes** | `residential_status` values; `id_label` FIN = Work Pass | [profile § 7](profile.md#7-values-reference) |
| no (new) | `POST /driver/mobile/code`, `/number`, `/resend`, `PATCH /driver/mobile` | [auth § 7.4](auth.md#74-change-mobile-number-drivermobile) |
| no (new) | `POST /driver/account/code`, `DELETE /driver/account`, `notice` in the session answer | [auth § 7.5](auth.md#75-delete-account-driveraccount) |
| no (new) | `POST /driver/licences/capture`; `card_version`, `captured`, `captured_at` on a licence | [profile § 4.4](profile.md#44-capture-a-licence-post-driverlicencescapture) |

## 30/11/2026 — Region, new device, passwords, Logged-in Devices, biometric log-in (V2 24/11: tasks A6, A7, A9, A11)

**Live on staging** (`694a253`, checked 01/12). **Breaking**: every sign-in call needs `country` and `device_id`; numbers need `+`; several phones stay
signed in; password rules are stricter. Everything is in [auth.md](auth.md) (renumbered: § 1 region and device, § 4 new
device, § 5 biometric, § 6 Forgot Password, § 7 Account Security).

- **Region** (Select your region): send it as `country` (`SG` `MY` `TW` `TH` `HK`) with `POST /driver/session/code` and
  every sign-in; the account keeps the latest one (`account.country`). The app still keeps the region itself for dial
  code, Singpass, maps and Practice Mode; currency, km and dd/mm/yyyy stay fixed.
- **Mobile numbers must start with `+`** (the region's dial code): `"9123 4567"` is now `422` "Enter a valid mobile number".
- **`device_id`**: make a random id once per install, keep it in secure storage, send it with every sign-in (also
  `device_name`, `platform`). Reinstalling the app = a new device.
- **Codes last 30 minutes** (5 tries): `expires_in` comes with every code answer ("The OTP will be valid for 30 minutes").
- **New device**: a code or password sign-in may answer `{ next: "new_device", email_masked, pending_token }` instead of a
  session (account with a verified email, phone never used) → Extra Verification screen → `POST /driver/session/new_device`.
  Check for `data.token` before treating an answer as signed in.
- **Add Email now verifies the email**: `PATCH /driver/profile/email` answers `email_code` when the email is new → email OTP
  step → `POST /driver/profile/email/verify` (Skip for now allowed). `account.email_verified` in the session.
- **Forgot Password** = 6-digit email code (`/driver/password/code` → `/verify` → `/reset`); the old "Send Link" page is
  not used. Unknown emails get the same answer. After the reset every phone is logged out: go to Log in with the email.
- **Change Password**: `PATCH /driver/password` (current + new); other phones are logged out (`signed_out` count).
- **Password rules**: 8+ with lower, upper, number, special character (same list as the HTML ticks).
- **Several phones at once** (decision 30/11 reverses "one phone at a time"): a sign-in no longer logs the other phone
  out; each sign-in has its own push token. **Logged-in Devices** = `GET /driver/sessions`; **Log Out of All Other
  Devices** = `DELETE /driver/sessions/others`.
- **Biometric log-in**: EC P-256 key in Secure Enclave / Keystore (biometric-bound, Class 3 on Android), public key to
  `PUT /driver/biometric` right after a code / password sign-in (later: `confirm_needed` → `POST /driver/biometric/code`
  then `PUT` with `code`); log in = `POST /driver/session/challenge` → sign → `POST /driver/session/biometric`. `422`
  `biometric_off` → show "… log-in is not on for this phone yet". The switch state is `this_phone.biometric` in the session.
  Offer "Log in faster next time?" once per phone (the app remembers it).
- **Staging**: emailed codes come back as `dev_code`; real email only to `@simplelabx.io` / `@convoy.sg`.

| Breaking | Change | Doc |
| --- | --- | --- |
| **yes** | `country` + `device_id` required on `POST /driver/session`, `/session/email`; `country` on `/session/code`; `+` required on `phone` | [auth § 1–3](auth.md#1-region-phone-and-the-sign-in-device) |
| **yes** | a sign-in may answer `next: "new_device"` (no token) | [auth § 4](auth.md#4-new-device-extra-verification) |
| **yes** | signing in no longer logs out the other phone; push token per phone | [auth § 7.2](auth.md#72-logged-in-devices-get-driversessions), [notifications § 5.1](notifications.md#51-register-the-push-token-put-driverdevice) |
| **yes** | password rules 8+ with lower, upper, number, special | [auth § 11](auth.md#11-values-reference) |
| no (new) | `PATCH /driver/password`, `POST /driver/password/code`, `/verify`, `/reset`, `GET /driver/sessions`, `DELETE /driver/sessions/others` | [auth § 6–7](auth.md#6-forgot-password) |
| no (new) | `PUT` / `DELETE /driver/biometric`, `POST /driver/biometric/code`, `POST /driver/session/challenge`, `/biometric` | [auth § 5](auth.md#5-biometric-log-in-fingerprint-face-id-face-unlock) |
| no (new) | `email_code` in `PATCH /driver/profile/email`, `POST /driver/profile/email/verify`, `/code`, `account.email_verified`, `account.country`, `this_phone`, `expires_in` | [profile § 3](profile.md#3-email-and-password-patch-driverprofileemail), [auth § 8](auth.md#8-the-session-get-driversession) |

## 30/11/2026 — On / Off Shift, off-shift reminder and starting without GPS (V2 24/11: tasks B1, B2, B3)

**Live on staging** (`694a253`, checked 01/12). All new; nothing existing breaks except the positions answer (one more field).

- **Shift is the driver's, not the company's.** `PUT /driver/shift { on, at }` ([gps § 5](gps.md#5-on-shift--off-shift-put-drivershift)); `shift: { on, changed_at }` in `GET /driver/session`
  (read it on sign-in and Switch Company, and set the switch from it). `422` code `on_a_trip` when going off during a trip (any company): show "You're on a trip".
  Start and Start Disposal put the driver on shift themselves (show "You'll go On Shift" before).
- **GPS numbers from the server** (`GET /driver/config` → `gps.warm_up_seconds` 60, `idle_distance_filter_m` 100, `idle_interval_seconds` 60,
  `idle_radius_m` 200, `idle_minutes` 30, `network_fix_seconds` 900 = 15 min, the HTML's value, not the note's 5) and `shift_reminder`
  (`after_trip_minutes` 30, `next_trip_hours` 5, `gaps_minutes` [30, 30, 120, 240], `mute_minutes` 120). The reminders are local
  notifications; the server sends none.
- **Off shift nothing is stored**: `POST /driver/positions` answers `recorded: 0, shift: false`. New field `shift` in its answer.
- **Parked phone**: ~~`POST /driver/shift/still_here`~~ replaced on 21/12/2026 by the [status message](gps.md#6-status-message-post-driverstatus) (V6-B1).
- **Continue Without GPS**: send `gps_off: true` with `start` / `disposal_start` ([driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart)), once per trip.
  `gps_off_at` comes back in the run list and Trip Details.

| Breaking | Change | Doc |
| --- | --- | --- |
| no (new) | `PUT /driver/shift`, ~~`POST /driver/shift/still_here`~~ (now `POST /driver/status`), `shift` in the session, `gps` keys + `shift_reminder` in the config, `gps_off` on start / disposal_start, `gps_off_at` on runs | [gps § 5–7](gps.md#5-on-shift--off-shift-put-drivershift) |
| no | `POST /driver/positions` answer has `shift` | [gps § 2](gps.md#2-send-positions-post-driverpositions) |

## 30/11/2026 — Attendance place and counts, who is counted (V2 24/11: tasks B9, B12)

**Live on staging** (`694a253`, checked 01/12). New fields; `requires` changes for some trips.

- **`board_position` / `alight_position`** on each passenger (Trip Details, attendance answer): the point where the child was
  ticked on / off, null until then. Prefill a re-edit with them: Boarding tab = `board_position` is this point; Alighting tab =
  children on board plus those with `alight_position` = this point. Saving again **replaces** (`expected` takes a tick off);
  nothing adds twice. Marks sent without `position` use the point the bus is at.
- **Undo an alight** = send `boarded` (or `expected` with `position` = the child's `alight_position`): back on the bus, the
  boarding is kept. `expected` anywhere else clears the child completely.
- **Counts come from the records**: `record.boarded` / `alighted` / `on_board` of every point are recounted by the server after each
  attendance call and Complete; do not add them up in the app (take `record` and `before_you_go` as they are). A point
  can now show `boarded: 0` after Complete.
- **All Passengers** per point: Pick up (`pickup_position` = point) and Drop off (`dropoff_position` = point); "On Board" in the Drop
  off list for `state: boarded`, "Boarded" in Pick up for a child who has since alighted.
- **Re-count replaces** (`POST count`): counting a point again overwrites its numbers (the HTML added them: a bug).
- **`requires`**: `attendance` School Bus and School Run **with** a name list; `count` School Run **without** a list and Corporate
  Shuttle with Head Count; **`null`** Ad Hoc / Charter, Airport Transfer, Disposal (no Count step, no "not counted" warning).
  Card label: Scan (School Bus) / Attendance (other lists) / Count; none when `requires` is null.

| Breaking | Change | Doc |
| --- | --- | --- |
| no (new) | `board_position` / `alight_position` on passengers; `position` on attendance marks | [runs § 4](runs.md#4-trip-details-get-driverrunsid), [driving § 6](driving.md#6-take-attendance-post-driverrunsidattendance) |
| yes (rule) | `requires`: School Run without a list = `count`; ad hoc / charter / airport = `null` | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |

## 30/11/2026 — Standby area (V2 27/11: separate standby + standby at the first pick-up point; tasks B7, B8)

**Live on staging** (`694a253`, checked 01/12). New, nothing removed.

- **Run card + Trip Details `standby`** changed shape: `{ same, at_first_point, location, minutes, report_time,
  pickup_time, times: { arrived_at, left_at, skipped_at } }` (Trip Details adds `address`, `lat`, `lng`, `note`,
  `street_view_url`, `photos`). `report_time` is now **per run** (a shuttle: that run's first stop; was the trip's start).
  `standby: null` when this run has no standby step: shuttle runs not ticked in Convoy OS, a way back without its own,
  disposals. The card now has `standby` too (Drive card P line).
- **`at_first_point: true`** = no standby leg (Convoy OS "At the First Pick-up Point", or the standby pin within 20 m of
  Point 1; the server decides, do not measure in the app): no S pin / S row, "Report by {t} at Point 1", Late to report vs
  Late for pick-up from `report_time` / `pickup_time`. Arrival at Point 1 is the report: nothing extra to send.
- **New actions** (same `client_id` / `at` rules): `POST /driver/runs/:id/standby_arrive` (Arrive at Standby Location),
  `standby_leave` (Go to Point 1), `standby_skip` (Skip Standby, only before arriving; also sets `left_at`). Send them;
  Trip History in Convoy OS shows Reported At / On time / Late / Skipped from them.
- **Arrive at Point 1 is refused while the separate standby is open** (`standby_open`); the server's geofence ignores Point
  1 then, and the geofence `enter` for Point 1 is ignored too. New error codes: `standby_open`, `no_standby`,
  `standby_not_arrived`, `standby_arrived`, `standby_left`, `standby_done`.

| Breaking | Change | Doc |
| --- | --- | --- |
| yes (shape) | `standby` object in the run card and Trip Details: new fields, `report_time` per run, null when not needed | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns), [§ 4](runs.md#4-trip-details-get-driverrunsid) |
| no (new) | `standby_arrive` / `standby_leave` / `standby_skip` | [driving § 14](driving.md#14-standby-area-post-driverrunsidstandby_arrive--standby_leave--standby_skip) |
| yes (rule) | Point 1 can't be arrived (hand or geofence) while the separate standby is open | [driving § 3](driving.md#3-arrive-at-a-point-post-driverrunsidarrive), [gps § 3](gps.md#3-geofence-alert-post-driverrunsidgeofence) |

Sample: Eric Pang (`+65 9210 4100`): the 14:00 MBC → Changi T3 transfer (on his bus tomorrow) waits at MBC Tower 1 Bus Bay
(separate, 15 min); the 16:00 NYP run reports at Point 1 (15 min). Yesterday's three 05:30–07:20 one-off runs show the
recorded standby in Plan.

## 25/11/2026 — #20 new Firebase project, #21 token registration at the same moment (no API change)

**Live on staging** (deployed `5575e0f` 25/11; Firebase checked from the server: project `convoy-v3-transport-company`, sign-in OK).

**#20 — move the Driver app to Firebase project `convoy-v3-transport-company`.** We were wrong that the old Convoy apps
used `convoy-transport-company-stg`. Neither old project is used: v3 has its own project, the one that already hosts the
staging web app, for the Driver app and the Convoy App both. To do on your side (ask the project owner for access):

1. Add the Android apps `com.simplelabx.convoydriver` and `com.simplelabx.convoydriver.staging` with the debug and
   release SHA-1s, and the iOS app(s); replace `google-services.json`, `GoogleService-Info.plist` and
   `firebase_options.dart`.
2. Upload the APNs key (.p8, Key ID, Team ID) under Project settings → Cloud Messaging → Apple app configuration.
3. If the Android API key in Google Cloud → Credentials has app restrictions, add both packages with their SHA-1s (the
   403 you fixed in `convoy-1131e`).
4. Nothing changes in the calls: the app registers the new token with `PUT /driver/device` as now (a new project gives
   a new token at start-up).

A token from another Firebase project is no longer dropped by the server: the push fails and we see the error in our
logs, and the token stays until the app registers a new one. So until step 1 is on the phone, nothing arrives.

**#21 — fixed.** Registrations sent at the same moment for one sign-in now wait for each other: each answers `204`, one
token is kept per sign-in (the last call's). You may keep sending one at a time; it is not needed any more.

| # | Breaking | Change / answer | Doc |
| --- | --- | --- | --- |
| 20 | no (set-up) | Firebase project is `convoy-v3-transport-company` for the Driver app (and the Convoy App); register the apps + APNs key there. A wrong-project token is kept and the error logged, no longer dropped. | [notifications § 5](notifications.md#5-push-notifications) |
| 21 | no | `PUT` / `PATCH /driver/device` sent at the same moment: all `204`, one token per sign-in (the 500 is fixed). | [notifications § 5.1](notifications.md#51-register-the-push-token-put-driverdevice) |

## 23/11/2026 — #18 Push notifications (new endpoints, no breaking change)

**Live on staging** (deployed `0f13284` 23/11; Firebase checked from the server). The WebSocket and the reload on
start / resume stay as they are; push is added on top for a closed or background app.

**Set up.** ~~Firebase project `convoy-transport-company-stg` (the same one as the old Convoy apps).~~ Replaced 25/11:
project `convoy-v3-transport-company`, see #20 above. Register the Driver
app there (`google-services.json` / `GoogleService-Info.plist`). On iOS turn on Push Notifications and Background Modes →
Remote notifications. iOS needs no APNs setup from you: the server sends through Firebase only.

1. **After sign-in, and on every new token from Firebase**: `PUT /driver/device { device: { platform: "ios" | "android",
   push_token } }` → `204`. No company needs to be picked.
2. **Sign Out** removes the token by itself. `DELETE /driver/device` is for "notifications off on this phone".
3. **Every new bell line** (all 7 kinds, from **every** company the driver works for) arrives as a push: `title` / `body`
   as in the bell, `data` = `type: "driver_notification"`, `id`, `kind`, `company_id`, `membership`, and `run_id` /
   `run_date`, `notice_id` or `vehicle_id` (all strings).
4. **Tap**: Switch Company to `membership` if it is not the current one, fetch the bell, open line `id` as a tap there.

No badge count, and no sound per kind (not in the HTML): the default sound.

| # | Breaking | Change | Doc |
| --- | --- | --- | --- |
| 18 | no | `PUT` / `DELETE /driver/device`; push for each new bell line; Sign Out removes the token. | [notifications § 5](notifications.md#5-push-notifications) |

## 23/11/2026 — #16 Main contractor app (new endpoint and fields, no breaking change)

**Live on staging** (deployed `0f13284` and re-seeded 23/11). Drop the phone-only `extChoice` and follow the flow below.
Sample: Eric Pang's "NYP Industry Visit" (Eastern Coaches, weekdays 16:00) requires the main contractor's app.

**How to use it.** It applies to runs where `contractor.requires_app` is `true`. `contractor` is on every run card.

1. **Start.** The driver swipes to start as usual (`POST /driver/runs/:id/start`). If `contractor.requires_app` is true
   and `contractor.choice` is null, show the "Continue on {`contractor.name`}" sheet.
2. **Stay on Convoy Driver App.** The driver ticks "I confirm to stay on Convoy Driver App", then Continue →
   `POST /driver/runs/:id/app_choice { client_id, at, choice: "stay" }`. They then drive as usual (arrive / leave / …)
   and end with the normal Complete Trip or Force End Trip.
3. **Continue on {name}.** The app sends `POST /driver/runs/:id/app_choice { client_id, at, choice: "contractor" }`
   right away. The driver works in the contractor's app; send no stops, counts or GPS for this run.
4. **Back in our app.** The driver ticks "I have completed my trip on {name}", then Continue →
   `POST /driver/runs/:id/complete { client_id, at, on_contractor_app: true }` (`feedback` optional). The run ends as
   completed. Career Metrics count it as usual.
5. **After a restart**, read `contractor.choice` from the run (`on_going` or Trip Details):
   - `contractor`: reopen the step 4 dialog.
   - `stay`: normal driving.
   - `null`: ask again (step 1).

Every call is queued and replayed by `client_id` like other driving actions. The answer is Trip Details with the
updated `contractor`.

| # | Breaking | Change | Doc |
| --- | --- | --- | --- |
| 16 | no | `contractor` is now on every run card (`GET /driver/runs`, `on_going`, Trip Details, driving answers), not only Trip Details: `{ name, requires_app, choice, chosen_at }` or null (not a sub-contracted trip). `name` = the main contractor = the app's name ("Continue on Eastern Coaches"); there is no separate app-name field. `choice`: null / `stay` / `contractor`. | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |
| 16 | no | New `POST /driver/runs/:id/app_choice`. The driver can change the choice (stay ↔ contractor) until the run ends. Errors: `not_required` (the run does not require the contractor's app), `not_started` (before Start), `ended`, `invalid` (`details.choice`). | [driving § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice) |
| 16 | no | `complete` takes `on_contractor_app: true`. Before `choice: "contractor"`: `422 choose_contractor_first`. The answer: `status: "ended"`, `driver_end: { kind: "completed", on_board: null }`, every `points[].record` null, `driver_feedback.note` "Completed on {name}. Stops and counts recorded there." unless you send `feedback`. | [driving § 9, § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice) |
| 16 | no | `driving.md` § 12 "Errors and reasons" is now § 13 (new codes `not_required`, `choose_contractor_first`). | [driving § 13](driving.md#13-errors-and-reasons) |

**To test** (once live): sign in as **Eric Pang** (`+65 9210 4100`, OTP `123456`). The run "NYP Industry Visit"
(Nanyang Polytechnic via Eastern Coaches) is every weekday 16:00–16:45 and can be started from 15:00. On the day after a
re-seed (the bus swap day) Frankie Ho (`+65 9247 4471`) has it instead. The office sees the choice in Ops Control (GPS
column "On Eastern Coaches' app", no alerts) and Trip History ("Completed on Eastern Coaches' app").

## 23/11/2026 — #15 fixed (seed only, no API change)

**Live on staging** (deployed `8c425ed`, re-seeded twice 23/11, checked with `GET /driver/runs/:id` as Siti).

| # | Breaking | Change / answer | Doc |
| --- | --- | --- | --- |
| 15 | no | Fixed in the seed. Siti's ended runs are no longer tied to "yesterday" (a weekend or the school holidays has no school run): the School Bus record is on the **last school day before the seed**, the shuttle records on the **last day before the seed with her shuttles**. In the current holidays both are **Fri 20/11/2026**: SSS AM 1 (run 1841) → first point `record.left_early: { missing: 1 }`, second point skipped ("Passengers are late"), completed with feedback; the first two of her MBC Campus Shuttles that day (on staging 08:15 = run 603 force ended (Accident), 08:45 = run 605 skipped (Traffic Congestion); 07:45 is a Replaced run). Other sample data can no longer overwrite them, and a run of hers left started on those days (a test that never ended) is cleared by the seed. Please re-check and close #15. | [README § Sample accounts](README.md#sample-accounts-staging-and-local-seed) |

## 23/11/2026 — Answers to API-ISSUES #15–#19

API-ISSUES.md re-checked 23/11 at 5bc9041. No API change in this entry.

| # | Breaking | Change / answer | Doc |
| --- | --- | --- | --- |
| 15 | no | **Re-opened: a seed bug, not test data.** Our 20/11 answer was wrong: Siti's SSS AM 1 is driven by the seed but nobody is left behind, so no point has `left_early`. Cause: the live simulator had already ticked every child on that run before the seed drove it, so no child was left to leave behind. **Fixed and live: see "#15 fixed" above.** | [README § Sample accounts](README.md#sample-accounts-staging-and-local-seed) |
| 16 | — | Main contractor handover: planned, not built yet. Keep the phone-only choice (`extChoice`) meanwhile; the endpoint and its field on the run will be announced here. **Built: see "#16 Main contractor app" above.** | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |
| 17 | — | Update with Singpass: **not planned for now**. Keep the button hidden; fields already verified stay locked. You can move #17 to Closed ("not planned"). | [profile § 1](profile.md#1-the-profile-get-driverprofile) |
| 18 | — | Push notifications: planned, not built yet. WebSocket while open + reload on start / resume stays the contract until the device-token endpoint and push payloads are announced here. **To prepare now:** pushes go through Firebase Cloud Messaging for Android and iOS, Firebase project `convoy-transport-company-stg` (the same one as the old Convoy apps; iOS needs no APNs setup from you or us, the Apple key is already in that project). Register the Driver app there (`google-services.json` / `GoogleService-Info.plist`), turn on Push Notifications + Background Modes → Remote notifications on iOS, and get the FCM token. **Built: see "#18 Push notifications" above.** | [notifications.md](notifications.md), [../websocket.md](../websocket.md) |
| 19 | — | **Staging only; there is no production API yet.** Keep the prod flavor / `PRODUCTION_BASE_API_URL` on staging; the prod host will be announced here. You can move #19 to Closed. | [../integration.md § 2](../integration.md#2-environments-and-test-accounts) |
