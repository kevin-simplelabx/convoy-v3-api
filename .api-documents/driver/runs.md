# Driver app — Drive, Plan and Trip Details

Drive (Today / Tomorrow trip cards), Plan (the month and a day), the floating on-going trip, Trip Details (route,
contacts, map and stop list, names, Before You Go) and the New badge. Driving actions (On the way, Arrive, Leave,
attendance…): [driving.md](driving.md).
Conventions: [README.md](README.md). Paths start with `/api/v1`. Every call here needs a picked company
(`422` "Pick a company first").

A run is one trip (or School Bus route) on one day, as the company's Scheduler planned it: the driver's runs are the
runs of the bus they drive that day, plus runs a replacement took from them (shown as **Replaced**). A run leaves the
driver's list **only when its driver changes**: when the office changes only the bus (Scheduler › Replace › Vehicle) the run
stays with the same driver, with `replacement` carrying the new `vehicle_plate` ("Replacement Vehicle: X"); `status` is not
`replaced` then. Runs exist up to
120 days ahead; days further out have none yet.

## Contents

1. [Drive: the day's runs](#1-drive-the-days-runs-get-driverruns)
2. [Plan: days with runs](#2-plan-days-with-runs-get-driverrunsschedule)
3. [The on-going trip](#3-the-on-going-trip-get-driverrunson_going)
4. [Trip Details](#4-trip-details-get-driverrunsid)
5. [Mark as seen](#5-mark-as-seen-post-driverrunsidseen)
6. [Values reference](#6-values-reference)

---

## 1. Drive: the day's runs: `GET /driver/runs`

| Screen | Call |
| --- | --- |
| Drive › Today | `GET /driver/runs` (today) |
| Drive › Tomorrow | `GET /driver/runs?date=YYYY-MM-DD` |
| Plan › a day | `GET /driver/runs?date=YYYY-MM-DD` |
| Plan › week strip | `GET /driver/runs?from=YYYY-MM-DD&to=YYYY-MM-DD` (31 days at most) |

→ `{ data: [card], meta: { from, to, vehicle_switches, route_changes } }`, in start time order (`vehicle_switches`: the Switch Vehicle
cards, [vehicle.md § 2](vehicle.md#2-the-switch-vehicle-card-on-drive); `route_changes`: the coming route changes,
[driving § 16](driving.md#16-route-changes-got-it-post-driverroute_changesidseen)). A card:

```json
{ "id": 812, "date": "2026-11-03", "start_time": "06:30", "end_time": "07:20",
  "starts_at": "2026-11-03T06:30:00+08:00", "ends_at": "2026-11-03T07:20:00+08:00",
  "trip_label": "TID260921", "title": "SSS AM 1", "label": "AM 1",
  "kind": "school", "kind_label": "School Bus", "repeat": null, "direction": "Heading to School",
  "client": { "name": "St. Stephen's School", "via": null },
  "status": "scheduled", "status_label": "Scheduled", "seen": false, "assigned_at": "2026-11-01T17:20:00+08:00", "assigned_after_start": false, "started_at": null, "ended_at": null, "gps_off_at": null, "early_min": null, "late_min": null, "driver_end": null, "office_done": null,
  "points_count": 4, "first_point": "Blk 123 Tampines St 11", "last_point": "St. Stephen's School",
  "standby": null, "legs_before": [], "legs_after": [], "expected_pax": 13, "requires": "attendance", "contractor": null, "vehicle": { "id": 7, "plate": "PD997M" }, "replaced_by": null, "dry_run": null,
  "time_change": { "from": "07:15", "to": "06:30", "note": "Early dismissal for Sports Day", "by": "Rachel Tan", "at": "2026-11-02T10:02:00+08:00" },
  "cancelled": null, "back": null, "route_change": null, "next_route_change": null }
```

- `route_change` / `next_route_change` (V9-D1): the change this run is the first to run with / on an earlier run, the next one of the same route. See
  [driving § 16](driving.md#16-route-changes-got-it-post-driverroute_changesidseen).

- `cancelled` (V8-A3): `{ at, by }` while `status` is `cancelled` (the office cancelled it): when, and who (`by` = the office
  user's name, `"Client"` when the client cancelled it, `null` = "Your company"); else `null`. Never the reason or a fee.
  Cancelled card: "Cancelled `at` by `by`".
- `back` (V8-A3): `{ at, by }` once the office restored a cancelled run (the latest restore), else `null`. Card line "Back on
  `at` by `by`". The run keeps the bus and time the office gave it.

- `time_change` (V5-A2): the office moved **this run only** (This Date Only), else `null`. `from` = usual start (V8-R6: before
  a school calendar's Early / Late too), `to` = start
  now (= `start_time`), `note` = the office's Why (null: hide the Why line), `by` = the office user (null: "Your company"), `at`
  = the latest change. Only on the changed date (the next run of the trip has its own, usually `null`). Drive card: amber
  chip **Time changed** "was `from`"; Trip Details: amber banner "Time changed for this trip", "Starts at `to`, not `from`.
  All stops move by the same time.", **Why** `note`, **Changed by** `by`. Every stop time already includes the change.

- `dry_run`: `null`, or on a Dry Run (`kind: "dry_run"`) `{ goal, goal_name, asked_stop_ids, due_at, note, briefed_at, done_at, results_updated_at }`; `client.name` can be `null` there ([driving § 15](driving.md#15-dry-runs-post-driverrunsiddrybriefed--dryphotos--drydone-put-driverrunsiddrystopsstop_id)).
- `repeat` (V7-L1): a trip that runs more than once, else `null` (one-off, School Bus): `{ "from": "2026-12-22", "until": null,
  "days": [1, 2, 3, 4, 5] }`. `days` 1 = Monday … 7 = Sunday; `until: null` = no end date. Trip Details: "Every weekday | no
  end date" (12345; "Every day" = all seven; else the day names; then "until `until`") and "First trip `from`". On the card and
  the detail. Not the same as the detail's `series` (Day n of N of a booking).
- `kind_label` of `adhoc` is **Recurring** when `repeat` is set, else **Ad Hoc**. Other kinds keep their own name.
- `seen: false` → the New badge (until Trip Details is opened, § 5; it comes back when the run's time, bus or driver changes).
- `client.via`: on a sub-contracted trip, the main contractor ("Google Asia Pacific · via ABC Transport").
- `standby`: the standby this run needs, or null (none on the trip, a shuttle run not ticked for it, a way back without
  its own, School Bus, School Run, disposal): `{ same, at_first_point, location, minutes, report_time, pickup_time,
  times: { arrived_at, left_at, skipped_at } }`. The Drive card's P line: separate → "Standby 06:35 · `location`" until
  `times.left_at`; `at_first_point` → "Report by `report_time` at Point 1" until Point 1 is arrived. `report_time` =
  this run's first planned pick-up (`pickup_time`) − `minutes`. See [driving § 14](driving.md#14-standby-area-post-driverrunsidstandby_arrive--standby_leave--standby_skip).
- `legs_before` / `legs_after` (V8-R1): the drives before Point 1 (in driving order) and after the last point: standby and the bus attendant's pick-up / drop-off. Trip Details adds each leg's `photos`. See [driving § 14.1](driving.md#141-legs-before-and-after-the-stops-v8-r1-leg_arrive--leg_leave--leg_skip--leg_board).
- `expected_pax`: School Bus = children on the route less Bus Not Required; others = the planned passengers.
- `requires`: what the app asks at each point (label **Scan** on School Bus, **Attendance** on a School Run with a name list,
  **Count** otherwise). `attendance` = School Bus, School Run with a name list (tick names; QR scan on School Bus);
  `count` = School Run **without** a name list (an excursion) and a Corporate Shuttle with Head Count; `null` = Ad Hoc /
  Charter, Airport Transfer, Disposal: no count step, no "passengers not counted" warning, go straight to Start Trip. Convoy OS
  has no count option for those kinds (`head_count` is only kept on a Corporate Shuttle).
- `partner_app`: the app to open for a run the main contractor wants in its own app (`contractor.requires_app` true and the trip form's Which App picked), else
  null: `{ "name": "Eastern Coaches Driver", "android_package": "sg.easterncoaches.driver", "ios_app_id": "1590012345", "ios_url_scheme": "easterndriver://" }`
  (`ios_url_scheme`, `ios_app_id` or `android_package` can be null). See [driving § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice) for what the button does.
- `contractor`: on a sub-contracted trip, the main contractor and its own driver app, else null:
  `{ "name": "Eastern Coaches", "requires_app": true, "choice": "contractor", "chosen_at": "2026-11-03T07:35:00+08:00" }`.
  `name` is also the app's name ("Continue on Eastern Coaches"). `requires_app: true` = the main contractor wants the
  driver on its app (trip form: Require Main Contractor App). `choice` = what the driver picked after Start, null until
  then: `stay` (Stay on Convoy Driver App, drive as usual) or `contractor` (Continue on `name`: the card can say "On
  Eastern Coaches' app"). `app_name` = the same name, for "Requires ABC Driver App for this trip" and the **Main Contractor** card
  (Trip Details: `name`, `requires_app`, and once `choice` is set "Run on … · confirmed `chosen_at`" / "Stayed on Convoy Driver ·
  chose at `chosen_at`"; the card also has the main contractor's contact in `contacts`). `contractor` is sent whenever the trip is
  sub-contracted, not only when the app is required. See [driving § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice).
- `status: "replaced"` → `replaced_by: { driver_name, vehicle_plate }` ("Replaced by Siti · PD4472H"); the run is read-only.
  **Drive list** (V2 27/11): the app groups the day as a one-line **Finished** group on top (`done / total`, "n completed ·
  n handed over · n skipped or cancelled", a progress bar, collapsible), then the runs still to drive. Finished = `ended`, `missed`, `after`,
  `skipped`, `cancelled` and **`replaced`**, which the app labels **Handed Over** (grey chip, "Handed to {`replaced_by.driver_name`}",
  no standby / report line, never counted as done, left out of the "of n" total; the chip text is the app's, `status_label`
  stays "Replaced"). Once per run the app shows the note "{time} {name} is now with {driver} · You do not need to drive it."
  with OK (kept on the device). If the office takes the replacement driver off, the run comes back as `scheduled`.
- `driver_end`: how the driver ended the run, null until then (and for a run the office ended):
  `{ "kind": "forced", "at": "2026-11-03T14:05:00+08:00", "reason": "Accident", "on_board": 4 }`.
  `kind` `completed` (Complete Trip / End Disposal; `reason` null), `forced` (Force End Trip: "Force ended at 14:05 · Accident ·
  4 still on board"; "after Point N" = the last point with `record.departed_at`), `skipped` (Skip Trip: "Skipped at HH:MM"
  + `reason`; `at` is set even when the trip was skipped before the start, while `ended_at` stays null). `on_board` is null on a skip.
- `422` "Ask for 31 days at most", "to must be on or after from", "Dates are YYYY-MM-DD, months YYYY-MM".

## 2. Plan: days with runs: `GET /driver/runs/schedule`

`?month=YYYY-MM` (default this month) → the dots on the month calendar:

```json
{ "data": { "month": "2026-11", "days": [ { "date": "2026-11-03", "runs": 9, "route_change": false }, { "date": "2026-11-04", "runs": 8, "route_change": true } ] } }
```

`route_change` (V9-D1): a route change starts on that day (amber dot).

## 3. The on-going trip: `GET /driver/runs/on_going`

→ the card (§ 1) of the run the driver has started and not ended (the floating bar on every tab), or `data: null`.
A started run stays here past its end time until the driver ends it; a run never started never shows (§ 6).
Ask on app start and after each driving action.

## 4. Trip Details: `GET /driver/runs/:id`

The card fields plus:

```json
{ "data": {
  "...": "the card fields",
  "trip_value": "1.5",
  "notes": "Wait at the lobby",
  "airport": { "direction": "arrival", "flight_number": "SQ 231", "flight_time": "20:40", "flight_city": "Sydney", "terminal": "T3", "wait_minutes": 60,
               "meet_and_greet": true, "signboard_name": "GOOGLE · MS CHEN",
               "luggage": { "cabin": 2, "medium": 0, "large": 4, "extra_large": 0, "oversized": 0 } },
  "disposal": { "hours": 4.0, "suggested_start_odometer": 45252, "record": null },
  "series": { "day": 2, "of": 3, "title": "SD26000123" },
  "standby": { "same": false, "at_first_point": false, "location": "Expo loading bay", "minutes": 15, "report_time": "11:45",
               "pickup_time": "12:00", "times": { "arrived_at": "2026-11-03T11:40:00+08:00", "left_at": null, "skipped_at": null },
               "address": "10 Bayfront Ave", "lat": 1.284, "lng": 103.8607, "note": "Report to the coordinator",
               "street_view_url": null, "photos": [] },
  "attachments": [ { "url": "/api/v1/downloads/...", "name": "Route 3 rider list.pdf", "size": 48211, "content_type": "application/pdf" } ],
  "contacts": [ { "role": "requestor", "name": "Priya", "phone": "+6591110000", "note": null },
                { "role": "guest", "name": "Mr Chen", "phone": "+6592220000", "note": null } ],
  "replacement": null,
  "driver_feedback": { "note": "Clementi pick-up B is blocked by roadworks", "at": "2026-11-03T08:40:00+08:00" },
  "points": [
    { "position": 0, "number": 1, "name": "Jurong East MRT", "address": "10 Jurong East St 12", "lat": 1.333, "lng": 103.742,
      "planned_time": "08:00", "note": "Point B", "pickup": true, "dropoff": false, "waypoint": false, "school": false,
      "photos": [ { "url": "...", "thumb_url": "..." } ], "street_view_url": null, "vias": [ { "lat": 1.32, "lng": 103.75 } ],
      "pickups": 0, "dropoffs": 0,
      "record": { "arrived_at": "2026-11-03T07:58:00+08:00", "departed_at": "2026-11-03T08:02:00+08:00", "skipped": false,
                  "skipped_at": null, "skip_reason": null, "boarded": 7, "alighted": 0, "on_board": 7, "left_early": null } }
  ],
  "passengers": [
    { "id": "S-1", "name": "Aaron Lee", "gender": "M", "level": "P3", "address": "Blk 123 Tampines St 11 #08-21",
      "parent_name": "Jason Lee", "parent_phone": "+6598224417", "parent_phone2": "+6581234567", "parent_phone2_name": "Mr Lim",
      "contact2": { "name": "Mr Lim", "phone": "+6581234567" },
      "marks": [ { "kind": "bus_not_required", "at": "2026-11-02T20:14:00+08:00", "position": null, "point": null, "how": "bus_not_required",
                   "by": { "name": "Jason Lee", "role": "parent" } },
                 { "kind": "boarded", "at": "2026-11-03T06:52:00+08:00", "position": 0, "point": "Blk 123 Tampines St 11", "how": "scan",
                   "by": { "name": "Kumar", "role": "driver" } } ],
      "note": "Allergic to peanuts",
      "photo": { "url": "/api/v1/downloads/eyJfcmFpbHMi...", "thumb_url": "/api/v1/downloads/eyJfcmFpbHMi...", "name": "aaron.jpg",
                 "size": 48213, "content_type": "image/jpeg" },
      "has_pass": true, "pickup_position": 0, "dropoff_position": 5, "state": "expected", "reason": null,
      "boarded_at": null, "board_method": null, "board_position": null, "board_off_point": false, "alighted_at": null,
      "alight_method": null, "alight_position": null, "alight_off_point": false, "marked_by": null }
  ],
  "before_you_go": { "not_riding": [ { "id": "S-2", "name": "Emma Lim", "position": 0, "point": "Blk 201 Tampines St 21", "state": "bus_not_required",
                                       "reason": "Unwell. Fever" } ], "skipped_points": [] }
} }
```

- `trip_value`: the driver pay multiplier, shown for **own drivers only**; null for managed drivers, disposals and replaced runs.
- `airport.flight_city`: the other city of the flight (may be null): arrival → "From Sydney"; departure → "Flight to
  London · be at the terminal 2.5 hours before".
- `airport`, `disposal`, `series` (Day `day` of `of` for a booking over several days), `standby`, `replacement`:
  null when they do not apply.
- `standby` = the card's (§ 1) plus the place: `address`, `lat` / `lng` (S pin, dashed line to Point 1), `note`,
  `street_view_url`, `photos` (photo tile, Street View tag). When `at_first_point` there is no S row / S pin: show
  "Report by `report_time` · `minutes` min before pick-up" on Point 1 (`location` is null for At the First Pick-up Point;
  a pin within 20 m keeps its saved place, still no S row). `disposal.record` and the actions: [disposal.md](disposal.md).
- `contractor` (the main contractor's app, with the driver's choice) is a card field (§ 1).
- `contacts` = Point of Contact, `{ role, name, phone, note }`: on trips the requestor, the guest (when not the requestor)
  and the main contractor's contact; on a **disposal** first the `coordinator` who directs the bus: the booking's
  coordinator (`name`, `phone`, `note` = their organisation or role, e.g. "Event transport coordinator"; gap 1.7 "Directed by") when the trip came from a booking, else the requestor
  (then not listed again as `requestor`); on **School Bus** the route's attendant (`note` = the office's note, e.g. "Travels on
  the bus. Call first if a child is not at the stop") and the school office (the school's contact in Convoy OS). Only the
  attendant and the coordinator have a `note`. The company's Operations line is on [`GET /driver/company`](profile.md#5-transport-company-get-drivercompany).
- `passengers[].contact2` (V3 I3, 1.5): the second parent contact `{ name, phone }` ("2nd number", "Call 2nd number"), `null` when there
  is none. The name comes from the School Run route list (`phone2_name`; the Trip form's student row takes `phone2_name` next to
  `phone2`); School Bus children have one parent contact, so `contact2` is `null`. `parent_phone2` / `parent_phone2_name` stay.
- `passengers[].marks` (V3 I3, 1.5): **today's marks** on this run, oldest first, the TODAY list of the passenger card; `[]` =
  "Nothing marked yet today". Each: `kind` `boarded` | `alighted` | `not_boarded` | `cleared` (mark cleared) | `trip_skipped` | `bus_not_required`;
  `at`; `position` + `point` (the point's name, `null` for a cleared mark, Bus Not Required); `how` `scan` (Boarding pass scan) |
  `tick` (Ticked on the list) | `not_boarded` (Marked not boarded) | `all` (All boarded / All got off) | `correction` (Corrected in
  All passengers) | `trip_skipped` | `bus_not_required` (Bus Not Required in the Convoy App) | `office` (the Scheduler's Passenger
  List); `by` `{ name, role }`, role `driver` | `attendant` | `parent` | `office` (the app shows "you" when it is the signed-in driver).
  Bus Not Required comes from the parent's absence (the `at` is when they reported it, possibly the day before) and leads the list.
  The state before the trip (Edit Route "not boarding") is a plan, not a mark. One query per run, no N+1.
- `series` = Day n of N: worked out, not stored. `day` = the day's place among the booking's days by date, `of` = all the booking's
  days (cancelled days included); `null` unless the booking has 2 or more days. Nothing else to ask the server.
- `disposal.record` (gap 1.2) already carries everything the Disposal Record shows: `block_starts_at`, `started_at`, `early_start`,
  `late_minutes` (the start line), `start_odometer` + `start_photo` and `end_odometer` + `end_photo` (the dash photos; their time is
  `started_at` / `ended_at`), `km` (Distance), `clock` (time used, overtime), `released_by` + `release_signature` ("Not signed" when
  null) and `extensions[]` (`at`, `from_minutes` → `to_minutes`, `signed_by` = agreed with, `operations_told`). See [disposal.md](disposal.md).
- **Stop picture** (V3 I8, One stop picture; also the Convoy App's stop photo): the stop's picture is `photos[0]` (CarrierWave signed
  link, `url` / `thumb_url`); "Street View exists" = `street_view_url` is present. Photo only → photo; Street View only → the
  no-photo placeholder with Street View; neither → hidden. Nothing new on the server, on points and on `standby`.
- `replacement` (when this run's driver or bus was replaced): `{ kind, reason, driver_name, vehicle_plate, original_vehicle_plate }`.
- `driver_feedback`: the Driver's Feedback on an ended trip (Complete Trip, Force End Trip — "Force ended: <reason>" when
  the driver wrote nothing —, End Disposal), or null.

**Points** (map pins and the stop stepper), in driving order:

- `number` 1, 2, 3… for the stepper; `position` names the point in the [driving actions](driving.md).
- `pickup` / `dropoff`: the arrow; `waypoint: true` = a "Via" row (drive through, nobody boards; no number pin needed);
  `vias` = road pins set between this point and the next (diamonds on the route line).
- `school: true` (School Bus): the school, last in the morning and first in the afternoon.
- `was_at`, `was`, `is_new` (V9-D1): the old time, the old place, a new point, on the first day of a route change ([driving § 16.1](driving.md#161-where-it-is)).
- `photos`, `street_view_url`: the company's stop photos (trips), or the Stop Library's photo and Street View of the point
  (School Bus). Empty when there is none.
- `planned_time` may be null for middle points of a trip without stop times.
- `pickups` / `dropoffs`: how many names board / alight here (before the trip: "pick-up 2 children").
- `record`: what was recorded (null before the bus gets there): arrival, departure, skipped, boarded and alighted counts, and
  - `on_board`: passengers on the bus after the point ("Passenger Count");
  - `skipped_at`: when the point was skipped on the road ("Skipped: 07:41"); null for a point skipped in Edit Route until
    the bus passes it (§ 5 `auto: true`) or the trip is force ended;
  - `skip_reason` when skipped: the reason picked, `No one boarding today` (skipped on the way, nobody to board),
    `Skipped by the driver before the trip` (Edit Route) or `Trip force ended`;
  - `left_early`: `{ "missing": 2, "until": "07:12" }` when the driver left with children not boarded ("left before 07:12,
    2 not boarded"); `until` = the point's planned time + the company's `pickup_grace_minutes` (null when the point has no time).

**Passengers** (School Bus and School Run with a name list; `[]` for other runs): every name with their pick-up and drop-off point
(`position`), `state` (§ 6) and `has_pass`: the child is signed in on their own phone (Convoy App Child Login), so they can
show the rotating boarding pass; scan it with [driving § 6.1](driving.md#61-scan-a-boarding-pass-post-driverrunsidscan)
(the server checks it: the app cannot). Children with `has_pass: false` (and every child when the phone is offline) are
ticked by hand. Always `false` on School Run. The static `qr_code` of earlier builds is gone.
`reason`: why Bus Not Required. `parent_phone` for Call Parent; `parent_phone2` = a
second parent phone (School Run, when the route list has one), or `null` (always on School Bus). `photo` (School Bus):
the child's photo from the parent's Convoy App (`{ url, thumb_url, name, size, content_type }`, signed links) for the
child photo view and the list avatar; `null` when the child is not linked to a Convoy App child or has no photo, and
always `null` on School Run — show the initials then. `boarded_at`, `board_method`,
`alighted_at`, `alight_method`, `marked_by`: what was recorded (All Passengers).
`board_position` / `alight_position`: the **point** (`position`) where the child was ticked on / off (null until then);
`board_off_point` / `alight_off_point`: true when that point is not the child's own pick-up / drop-off point (the parent's
alert says where, Trip History flags it). They are
what every count comes from and what Take Attendance prefills on a re-edit: at a point show the children with
`board_position` = this point as ticked Boarded (also when they alighted later) and those with `alight_position` = this
point as ticked Alighted. All Passengers groups each point into **Pick up** (children whose `pickup_position` is the point)
and **Drop off** (`dropoff_position`); a point can have both. Marks made without a place (the office's Passenger List, older
runs) count at the child's own pick-up / drop-off point.

**Before You Go**: `not_riding` = children not riding today (Bus Not Required from the parent, or marked not boarding) at
their own stop: `position` = that point's `points[].position` (place the child by it; `point` is its name); `skipped_points` = points that will be skipped ([Edit Route](driving.md#8-edit-route-patch-driverrunsidroute)).

## 5. Mark as seen: `POST /driver/runs/:id/seen`

Send when Trip Details opens → the card with `seen: true`.

## 6. Values reference

| Field | Values |
| --- | --- |
| `kind` / `kind_label` | (`adhoc`: `Ad Hoc`, or `Recurring` when `repeat` is set) `school` School Bus, `school_run` School Run, `shuttle` Shuttle, `disposal` Disposal, `airport` Airport Transfer, `adhoc` Ad Hoc, `dry_run` Dry Run ([driving § 15](driving.md#15-dry-runs-post-driverrunsiddrybriefed--dryphotos--drydone-put-driverrunsiddrystopsstop_id)) |
| `status` / `status_label` | `scheduled` Scheduled, `on_the_way` On the Way (started, first point not left yet), `started` Started, `ended` Ended, `missed` Missed (not started 120 minutes after `starts_at`, V7-A1), `after` Assigned After Start (the same, but `assigned_after_start`; V7-L1), `skipped` Skipped (the driver skipped the trip), `replaced` Replaced, `cancelled` Cancelled |
| `office_done` | `{ by, at }` when the office marked the run Completed (V7-A3), else null. Show **Completed** (green, under Finished) and "Marked completed by your office" with who and when; it wins over Missed and Assigned After Start. `status` is `ended`, `ended_at` null, no swipe. `runs_changed` is sent when it is set or removed |
| `assigned_at` / `assigned_after_start` | When this driver got the run (null on a `replaced` card). `assigned_after_start` true = after `starts_at`, a swap from another driver included (Scheduler trips only). Such a run has `status: "after"` instead of `missed` 2 hours after its start: it does not count against the driver. Before the 2 hours are up it is a normal late run that can be started |
| `direction` | `Heading to School`, `Heading Home` (School Bus, School Run), `Outbound`, `Return` (shuttle, ad hoc return), `One Way`, `Arrival`, `Departure`, `As Directed` |
| `requires` | `attendance`, `count`, null (Ad Hoc / Charter, Airport, Disposal) |
| `passenger.state` | `expected`, `bus_not_required` (from the parent), `not_boarding` (marked before the trip), `boarded`, `not_boarded` (ticked as not there), `alighted` |
| `contact.role` | `coordinator` Coordinator (disposals), `requestor` Requester, `guest` Guest, `main_contractor` Main Contractor, `attendant` School Attendant, `school_office` School Office |
| `airport.direction` | `arrival`, `departure` |

`ended` with `started_at: null` = **the run was not driven in the app**: a School Bus run whose end time passed without a Start
(the office counts it as done for pay and invoices), or the office ended it. Every other run becomes `missed` instead, 2 hours after
its start (also when its end time is earlier: until then it can still be started). It cannot be started or driven any more (every action
answers `422` code `ended`, [driving § 13](driving.md#13-errors-and-reasons)) and never shows in `on_going` (§ 3). Show
it as Ended with no times; the app has no separate "not driven" status.

A run the driver started stays `on_the_way` / `started` after its end time passes, until the driver completes or force
ends it (`ended_at`); it stays the on-going trip (§ 3) and every action still works.

Sample drivers to try each kind of trip: [README.md § Sample accounts](README.md#sample-accounts-staging-and-local-seed).
