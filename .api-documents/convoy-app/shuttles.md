# Convoy App — Shuttles (staff who ride a company shuttle)

The **Shuttles** service tile, the employer's route list, **My Usual Shuttle**, a **route** (14-day strip, timings, buses,
changes, stops with the bell), **View Schedule**, **Alert Settings** per route and **Pause Alerts**. Design:
`Convoy App.dc.html` screens `shuttle`, `shRoute`, `shSched` and the sheets `usual`, `alr`, `pause`. Conventions:
[README.md](README.md); how a person gets an employer: [organisations.md](organisations.md). Paths start with `/api/v1/app`.
Times are `"HH:MM"` in the transport company's time zone (Singapore); `*_at` fields are ISO timestamps; dates `YYYY-MM-DD`.

## Contents

1. [Who sees what](#1-who-sees-what)
2. [Route list: `GET /app/shuttles`](#2-route-list-get-appshuttles)
3. [My Usual Shuttle](#3-my-usual-shuttle)
4. [Pin and bell](#4-pin-and-bell)
5. [Route page: `GET /app/shuttles/:employer_id/routes/:id`](#5-route-page)
6. [View Schedule](#6-view-schedule)
7. [Alert Settings and Pause Alerts](#7-alert-settings-and-pause-alerts)
8. [Alerts the app receives (inbox)](#8-alerts-the-app-receives-inbox)
9. [Errors](#9-errors)

---

## 1. Who sees what

- A person sees an employer only through a **live staff link**: they accepted it ([organisations.md](organisations.md)), the
  office has not removed it, and the **work email that matched is still verified** (12 months; past that the link is *paused*).
  A paused or removed link, an invited (not yet accepted) link and an employer of someone else give **nothing**: the list says
  `employers: []` and every `/shuttles/:employer_id/…` call is `404`.
- `:employer_id` is the `id` of an employer in `GET /app/shuttles` (the link id), not the client id. All of an employer's data
  is read in its transport company; "today" is that company's today.
- A route = a corporate shuttle of the employer (Convoy OS › Trips). Routes that ended are not listed. `tags` (site names +
  the route's own tags) are still on the route page, but the list no longer has tag chips (V3 H1).
- **Regions (V3 H1).** The same employer (work email domain) can have shuttles with several transport companies, one region each
  (§2). Each region is its own `employer_id`; only links the person accepted count.
- **Dates.** Real runs exist from today to 120 days ahead (no virtual runs). The route page takes a date from today to today + 92
  days; past days and days beyond that are `422`. Changes (another bus, relief driver, cancelled) show for **any** day in range,
  not only today.
- No staff link yet: the Shuttles tile opens "Shuttles Come From Your Employer" (Suggest Convoy). `GET /app/shuttles` →
  `employers: []` tells the FE to show it; invitations are on `GET /app/organisations`.

## 2. Route list: `GET /app/shuttles`

**Rebuilt 09/12/2026 (V3 H1, note `2026-12-01-app-shuttles-list.md`).** The tag chips and the Morning / Evening lines are gone.
The page = **Your Shuttles** (at most 5 cards), **Find a Route** (search, Going to, all routes) and, for an employer with
shuttles in more than one region, **Travelling?** One call gives everything; call it again when the search, the Going to chip,
the region or the phone's location changes.

Query (all optional):

| Param | Meaning |
| --- | --- |
| `employer_id` | any `id` from `employers` (the employer switch). Default: the first employer |
| `region_id` | a region picked by hand (`travel[].employer_id`, or `home_region.employer_id` for **Back to Singapore**). Default: the region the phone is in, else the home region |
| `lat`, `lng` | the phone's location. Leave out when Location is off. Used only for "near you" and to switch region on arrival; it never hides a route |
| `q` | search "Route label, stop or road": matches the label, route name, either end, any stop name or address (case-insensitive). Fills `found` |
| `site` | a Going to chip (`sites[]`, case-insensitive). Fills `found`; send nothing to clear it |

```json
{ "data": {
  "employers": [ { "id": 1, "name": "Google Asia Pacific", "mark": "GA", "by": "SimpleDrive", "company_id": 1, "region": { "code": "SG", "name": "Singapore" } } ],
  "employer": { "id": 1, "name": "Google Asia Pacific", "mark": "GA", "by": "SimpleDrive", "company_id": 1, "region": { "code": "SG", "name": "Singapore" } },
  "region": { "employer_id": 1, "code": "SG", "name": "Singapore", "by": "SimpleDrive", "client": "Google Asia Pacific", "sites": ["CBP Tower 1", "East Coast Office"], "routes": 7 },
  "home_region": { "employer_id": 1, "code": "SG", "name": "Singapore", "…": "" },
  "away": null,
  "travel": [ { "employer_id": 68, "code": "TW", "name": "Taiwan", "by": "Taipei Star Coaches", "client": "Google Taiwan", "sites": ["TPKD"], "routes": 3 } ],
  "location": { "given": true, "counts": true },
  "usual": { "trip_id": 8, "route": "MBC Campus Shuttle", "route_label": "F", "direction": 1, "run_id": 1, "stop_id": 15, "time": "07:45", "stop": "Alexandra Road" },
  "mine": [ { "id": 8, "why": "usual", "distance_m": 16444 }, { "id": 85, "why": "pinned", "distance_m": null }, { "id": 78, "why": "near", "distance_m": 56 } ],
  "sites": ["CBP Tower 1", "East Coast Office", "Mapletree Business City", "WEN"], "q": null, "site": null, "found": null,
  "groups": [ { "site": "CBP Tower 1", "route_ids": [85, 76, 77] } ],
  "routes": [ { "…": "one card per route, below" } ] } }
```

**Route card** (`routes[]`, every route of the region on show, sorted by `route_label`; `mine`, `found` and `groups` point to
them by `id`):

```json
{ "id": 78, "name": "Evening Express to Punggol", "label": "seed-…", "route_label": "Punggol / Sengkang / Office",
  "route_color": "#1E8E3E", "route_text_color": "#FFFFFF", "by": "SimpleDrive", "pinned": false, "no_fixed_bus": false,
  "shape": "one_way", "from": "East Coast Office", "to": "Punggol MRT, Exit C",
  "stops": ["East Coast Office, Lobby A", "Sengkang MRT, Exit B", "Punggol MRT, Exit C"],
  "site": "East Coast Office", "sites": ["East Coast Office"], "distance_m": 56,
  "direction": 1, "dest": "To Punggol MRT, Exit C", "every_minutes": 30, "back": null,
  "next": { "stop": { "id": 301, "name": "Sengkang MRT, Exit B" }, "date": "2026-12-09", "day": "today",
            "times": ["18:25", "18:55", "19:25"], "more": 2, "last": "20:25" },
  "late_minutes": null,
  "next_change": { "date": "2026-12-10", "weekday": 4, "state": "changed", "reason": null, "resumes_on": null, "changes": ["time"],
                   "shifts": [ { "direction": 1, "name": "Morning", "dest": "To Punggol MRT, Exit C", "minutes": -60 } ],
                   "time_changes": [ { "direction": 1, "name": "Morning", "minutes": -60, "cancelled": [],
                                       "runs": [ { "run_id": 1, "usual_time": "07:45", "time": "06:45", "minutes": -60 } ] } ],
                   "your_run": { "run_id": 1, "usual_time": "07:45", "time": "06:45", "minutes": -60 } },
  "directions": [ { "direction": 1, "name": "Morning", "dest": "To Punggol MRT, Exit C", "timings": 5, "first": "18:00", "last": "20:00", "every_minutes": 30 } ],
  "now": { "state": "next", "time": "18:00" }, "usual": null }
```

- **Label band**: `route_label` (the Route Label set in Convoy OS, else the trip name) on `route_color` with `route_text_color`
  (dark on Yellow). `route_color` is `null` only for routes saved before G1: use teal-800.
- **Line 1, where it goes** from `shape`: `both` "`from` ⇄ `to`", `one_way` "`from` → `to`", `loop` "Loop: " + `stops` joined by
  " · ". `from` / `to` = the first and last stop of Direction 1, named by their client site when they have one. Then **why it is
  here** from `mine[].why`: `usual` "Your usual", `pinned` "Pinned", `near` "Stop 200 m away" (`distance_m`: under 1000 → round to
  100 m, else km with one decimal).
- **Line 2**: `next.day` `today` → "Next · `next.stop.name`", else "Tomorrow · …" (`day` `tomorrow`; `later` = a later date,
  e.g. after a weekend: show the date), then `next.times` and "+`more`" when `more` > 0 (only today). `next.stop` = the usual
  boarding stop on the usual route and direction, else the boarding stop nearest the phone, else the first stop. `next.times`
  are the real runs (cancelled runs left out, calendar shifts included). `next.day` `null` = nothing runs in the next 7 days.
- **Line 3, one fact**, first that applies: `late_minutes` > 0 "Running N min late" (orange; a run on the road, from the
  bus's live position as on the route page); `shape` `loop` "Loops every `every_minutes` min until `next.last`"; `one_way`
  "One way to `to` only · last bus `next.last`"; `every_minutes` "Every N min until `next.last`" + "· back `back.first`–`back.last`";
  else "Last bus `next.last`" (+ back). `every_minutes` = the gap when 3+ timings of the card's `direction` are evenly spaced.
- **Card direction** (`direction`, `dest`): the usual direction on the usual route; else the direction whose next run today
  leaves first; else Direction 1. Tap a card → the route page with `direction` (and the usual `run_id` on the usual route).
- **Notice line** (`next_change`, or `null`): the first day in the next 7 days (from tomorrow) the route normally runs that has no
  service (`state` `no_service`, `reason` e.g. "Deepavali"), changed times (`changed`, `shifts`, minutes < 0 = earlier) or a
  changed run (`changes`: `cancelled`, `bus`, `driver`, set in the Scheduler for Just This Date). **Weekends and other days the
  route never runs are never a change.** Text: "Fri 16: evening 60 min earlier" (orange, `schedule`), "Mon 9: no shuttle
  (Deepavali)" (grey, `event_busy`); for `changes` only, e.g. "Thu 10: different bus". Tap → the route page on that `date`.
  **V8-A4 one-day times:** build the line from `time_changes` ([§ 5.1](#51-times-changed-for-one-day-v8-a4)): on the usual route
  when `your_run` is set, "Tomorrow: your 18:15 bus leaves at 17:30" / "Tomorrow: your 18:15 bus is cancelled"; else
  "Tomorrow: evening buses leave 2 hours earlier".
- Old fields kept for the current screen: `label` (the office's own trip label, not the bus sign), `directions[]`, `now`,
  `usual` (only on the usual route: "Your usual: 07:45 from Alexandra Road").

**Your Shuttles** = `mine` (max 5): the usual first, then pinned routes, then routes with a **home-end stop within 1.5 km** of
the phone, nearest first. The home end = Direction 1 stops that are not at a client site (the work end); a route with no site
uses all but its last stop; loops never count. With no card: `location.counts` true → "No route stops near you yet. Find one
below and pin it, or choose your usual shuttle."; `away` set and `location.counts` false → "Pin a route here to keep it at the
top while you are there."; else "Location is off. …". Below the cards: **Choose / Change My Usual Shuttle** (`usual`, §3).

**Find a Route**: the search box sends `q`; **Going to** chips = `sites` (show only when 2+); a chip sends `site` (tap again
= send nothing). `found` = matching route ids (`null` when neither `q` nor `site` is sent): result line "1 route matching
"sengkang"" / "No routes match "x". Try a route label or a stop name.", rows as two-line rows (label chip, line 1; "Next bus
**07:10** · from `next.stop.name` · every 20 min" / "tmrw 06:40" when `next.day` is not today). **Show All N Routes** (N =
`routes.size`, folded by default) = `groups` ("CBP Tower 1 · 3"); a route is listed under its `site` (the site at the end of
Direction 1, else at its start).

**Regions** (Always "Region", never "Country"). A region = one transport company's account where the employer runs shuttles.
Riders get one employer per work email domain: if the person has **accepted** the staff link of Google in two transport
companies (Organisations), `employers` lists Google once and the other company is a region. An invited, not accepted link
gives nothing (accept it on Organisations first).
- Home region (`home_region`) = the one with the person's usual shuttle, else the first link. Day to day only it shows.
- `travel` (only while the home region is on show): "Travelling? See shuttles at other offices", a row per region:
  "`name` · `sites` · `routes` routes · run by `by`". Tap → call with `region_id: travel[].employer_id`.
- `away` (`null` at home): `from_location` true → "You are in `region.name`. Showing `region.name` shuttles (`region.sites`)."
  (the phone is there); false → "Showing `region.name` shuttles (…)." Button **Back to `home_region.name`** → call with
  `region_id: home_region.employer_id`.
- The phone is "in" a region when one of its stops is within 60 km. `location.counts` = the location is inside the region on
  show (only then are routes "near").
- Use `employer.id` (the region on show) for every `/shuttles/:employer_id/…` call of a route on the page.

More menu: Alert Settings (§7 list), Report a Lost Item / Contact Transport Desk (the shared contact page, Phase 4b), Send
Feedback is Coming Soon (not built).

## 3. My Usual Shuttle

One per employer: the route, the **timing** (required) and **where you board** (the alighting stop is the last stop).

- `GET /app/shuttles/:employer_id/usual` → `{ employer, usual: { trip_id, run_id, stop_id, direction } | null, routes: [ { id, name,
  route_label, route_color, directions: [ { direction, name, dest, timings: [ { run_id, time } ], stops: [ { id, name } ] } ] } ] }`
  (`dest` "To East Coast Office" / "Loop" names the direction, V3 H1). `stops` are the stops where
  riders **board** in that direction (the evening list starts from the other end and swaps pick-up and drop-off). Changing the
  route or the direction resets the timing and the stop in the FE.
- `PUT /app/shuttles/:employer_id/usual { trip_id, run_id, stop_id? }` (**Save as My Usual**) → the same body as GET. `stop_id`
  missing = the first boarding stop. `422 "Pick your usual timing"` (no `run_id`), `422 "Pick where you board"` (not a boarding
  stop). Saving again replaces the usual of that employer.
- `DELETE /app/shuttles/:employer_id/usual` (**Clear**) → the same body (`usual: null`).
- If the office deletes the run or the stop in Convoy OS the usual disappears (`usual: null`): show "Choose My Usual Shuttle".

## 4. Pin and bell

Both are set **to a value**, so repeating a tap never flips it back.

- `PUT /app/shuttles/:employer_id/routes/:id/pin { pinned: true|false }` → `{ data: { pinned } }`. A pinned route gets the
  No or Changed Service alerts until the rider turns its alerts off (V8-A4, [§ 7](#7-alert-settings-and-pause-alerts)); un-pinning
  keeps a setting the rider saved.
- `PUT /app/shuttles/:employer_id/routes/:id/stops/:stop_id/bell { direction: 1|2, on: true|false }` → `{ data: { on } }`. A bell is
  per stop and direction (all timings). With no saved choice the **usual boarding stop** of the usual direction is on; the route
  page returns the effective `bell`. (The bell is stored; stop reminders are not sent yet, see §8.)

## 5. Route page

`GET /app/shuttles/:employer_id/routes/:id` — query `date` (default today), `direction` (`1` Morning, `2` Evening; default the
usual's direction, else the first), `run_id` (the timing; default **the run on the road, else the next, else the first**).
One call gives the whole page; calling it again with another `date` / `direction` / `run_id` is the date strip, the swap
button and the timing pills.

```json
{ "data": {
  "employer": { "id": 1, "name": "Google Asia Pacific", "mark": "GA", "by": "SimpleDrive", "company_id": 1, "region": { "code": "SG", "name": "Singapore" } },
  "route": { "id": 8, "name": "MBC Campus Shuttle", "label": "mbc", "route_label": "F", "route_color": "#3267D6", "route_text_color": "#FFFFFF",
             "shape": "both", "from": "Labrador Park MRT Exit A", "to": "Mapletree Business City", "site": "Mapletree Business City",
             "sites": ["Mapletree Business City"], "tags": ["Campus", "Staff"], "no_fixed_bus": false, "pinned": true, "usual": true,
             "directions": [ { "direction": 1, "name": "Morning", "dest": "To Mapletree Business City" }, { "direction": 2, "name": "Evening", "dest": "To Labrador Park MRT Exit A" } ] },
  "today": "2026-11-16", "date": "2026-11-17", "direction": 1, "direction_name": "Morning", "direction_dest": "To Mapletree Business City",
  "day": { "state": "service", "reason": null, "resumes_on": null, "shifts": [] },
  "strip": [ { "date": "2026-11-16", "weekday": 1, "state": "service", "reason": null, "resumes_on": null, "shifts": [], "changes": [], "run_day": true },
             { "date": "2026-11-17", "weekday": 2, "state": "service", "changes": ["driver", "bus"], "run_day": true, "…": "" },
             { "date": "2026-11-21", "weekday": 6, "state": "no_service", "reason": "Weekend", "resumes_on": "2026-11-23", "changes": [], "shifts": [], "run_day": false } ],
  "next_change": { "date": "2026-11-17", "state": "service", "reason": null, "resumes_on": null, "shifts": [], "changes": ["driver", "bus"] },
  "usual": { "run_id": 1, "direction": 1, "time": "07:45", "stop": { "id": 15, "name": "Alexandra Road" } },
  "timings": [ { "run_id": 1, "time": "07:45", "usual_time": "07:45", "shift_minutes": 0, "state": "scheduled", "state_label": "Scheduled", "live": false, "past": false,
                 "usual": true, "change": "driver", "buses": 2 } ],
  "selected_run_id": 1,
  "timing": { "…": "see below" },
  "stops": null } }
```

**Day and strip.** `state`: `service`, `changed` (the day's times moved: `shifts: [ { direction, name, minutes } ]`, minutes
negative = earlier: "Evening 120 min earlier. Timings below are for <date>") or `no_service` (`reason`: a public holiday or
the client's day off by its name, `"Weekend"`, `"Not a service day"`, `"Not running yet"`, `"Service ended"`; `resumes_on` =
"Service resumes <date>", the next day with a run within 14 days or `null`). Dot colours: grey `no_service`, orange `changed`.
`strip[].changes` lists what happened on runs that day: `cancelled`, `bus`, `driver`, `time` (V8-A4: a run at another time than
usual; use them for a red / orange dot). `day`, every `strip[]` entry and `next_change` also carry `time_changes` and `your_run`
(§ 5.1).
`next_change` = the first day in the next 7 days (from tomorrow) the route normally runs with no service, changed times or a
changed run (`changes`), the same as the list card's notice line (the "Next change" banner; tap → that date) or `null`.
**Weekends and other days the route never runs are left out** (V3 H1): `run_day: false` on the strip = no dot on the date
dropdown. On a `no_service` day `timings` is `[]`, `timing` is `null` and `stops` lists the stops with `time: null` ("—") plus
`address`, `note`, `photos`, `street_view_url` (the picture row still works).

**Header (V3 H1).** Label band under the header = `route.route_label` on `route.route_color` / `route_text_color`, full width,
up to 2 lines. Name up to 2 lines; under it "`direction_dest` · `employer.name`" ("To East Coast Office · Google Asia Pacific").
Directions are named by `directions[].dest` ("To East Coast Office" / "To Bedok", or "Loop"); a route with one direction has no
swap button. Date dropdown: "Today ▾" / "Tomorrow" / "Fri 16" (tinted when not today), with a dot on a day of `strip` when
`run_day` and (`state` ≠ `service` or `changes` any): orange `changed` or a changed run, grey `no_service`. The 14 date buttons
stay folded until the dropdown is tapped. On the selected day a banner under the band when `day.state` ≠ `service`.

**Timing pills** (`timings`, one per run of the direction, in time order): `time` (already moved by `shift_minutes`),
`state` `scheduled | on_the_way | started | ended | missed | cancelled`, `live` (on the road → teal-100), `past` (ended or missed → grey),
`usual` (outlined), `change` `cancelled | bus | driver | null` (red / orange change dot), `buses` (how many vehicles run the
timing: 1 or more; **every vehicle is shown**), `occurrence_ids` (its runs, for the WebSocket). Past days are not offered (the strip starts today).

**`timing`** (the selected pill):

```json
{ "run_id": 1, "occurrence_id": 600, "time": "07:45", "state": "scheduled", "state_label": "Scheduled", "late_minutes": null,
  "status": { "key": "scheduled", "departs_at": "2026-11-17T07:45:00+08:00",
              "next_stop": { "name": "Alexandra Road", "planned_at": "…", "eta_at": "…" },
              "arrived": { "stop": "Mapletree Business City", "at": "…" },
              "next_bus": { "run_id": 2, "time": "08:15", "from": "Labrador Park MRT" } },
  "buses": [ { "occurrence_id": 600, "slot_no": 1, "part": 1, "plate": "PD5126A", "description": "Toyota Coaster", "seats": 23, "photo": { "…": "" },
               "no_fixed_bus": false,
               "driver": { "name": "Daniel Wong", "photo": { "…": "" }, "relief": false, "regular_name": null },
               "change": { "kind": "bus", "set_at": "…", "usual_bus": { "plate": "PC8841T", "description": "Mitsubishi Rosa", "seats": 23 },
                           "alert": { "stop": "Alexandra Road", "alert_at": "2026-11-17T06:40:00+08:00", "alerted_at": null } } } ],
  "stops": [ { "position": 0, "stop_id": 14, "name": "Labrador Park MRT", "address": "Exit A", "planned_time": "07:45", "planned_at": "…",
               "boarding": true, "alighting": false, "my_stop": false, "bell": false, "done": false, "next": false, "arrived_at": null,
               "note": "Bus bay outside Exit A",
               "photos": [ { "url": "/api/v1/downloads/…", "thumb_url": "/api/v1/downloads/…", "name": "stop.png", "size": 12213, "content_type": "image/png" } ],
               "street_view_url": "https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=1.2722,103.8026", "lat": 1.2722, "lng": 103.8026 } ],
  "line": [ [1.2722, 103.8026], [1.2779, 103.8009] ],
  "position": { "lat": 1.27, "lng": 103.80, "speed_kmh": 28, "heading": 90, "recorded_at": "…" } }
```

- **Status line** from `status.key`: `scheduled` "Trip has not started · Departs <first stop> at `departs_at`" (plus "usually
  HH:MM" from the usual when different); `on_the_way` / `started` "Driver is on the way" + `next_stop` ETA; `ended` "Trip
  completed · Arrived at `arrived`"; `missed` "This bus did not run" (`state_label` "Missed"; the driver did not start it within 2 hours); `cancelled` "Cancelled today" + `next_bus` ("Next bus 08:15 from Labrador Park MRT") or, when
  `next_bus` is `null`, "No more buses this morning / evening". `late_minutes` > 0 while on the road: "<route> Bus <plate> is
  running N min late on this timing" (the FE may show it from a few minutes). `position` and `line` feed the map (the bus only
  while the run is on the road); Centre on bus / Fit route are FE. `occurrence_id` = the lead bus (the one `position` is of).
- **Live**: `TrackChannel` `screen: "shuttle_route"` with `employer_id`, `route_id` and the picked `date`, `direction`,
  `run_id` ([../websocket.md § 4](../websocket.md#4-convoy-app-screens-trackchannel)): `position` moves the bus (`run_id` =
  `occurrence_id`), `run_changed` (any run of the day's timings, `timings[].occurrence_ids`) → fetch again. No polling.
- **Crew row** per `buses[]` (several rows for a timing with two vehicles): `driver.name` / `photo`, "<description> · <company>",
  the `plate` chip, "Relief Driver" badge when `driver.relief`. No phone number, no attendant. `plate: null` = no bus assigned
  yet (show nothing for the bus). `no_fixed_bus: true` → autorenew icon: "Bus changes daily on this route. Check the plate before
  you board: on this timing today it is <plate>." (never a change card, never an alert).
- **Change card** per bus (`change`, not shown on a past run):
  - `cancelled` (`at`, `by` = the transport company): "<by> cancelled it at <at>. Next bus: <status.next_bus>." + button "See the 08:40" (→ `run_id`).
  - `driver`: "<driver.name> is driving instead of <driver.regular_name>. Same bus, <plate>." + Relief Driver badge. No push for it.
  - `bus`: **Look For** box (photo, `plate`, "<description> · <seats> seats", "Usual bus: <usual_bus.plate>, <usual_bus.description>"). Sub text
    from `alert` (the stop riders are told about: the usual boarding stop of the usual direction, else the first belled stop, else the
    first boarding stop): `alerted_at` set → "You were alerted at <alerted_at>, 1 hour before the bus reaches <alert.stop>."; else
    "Set by <company> at <set_at> and may still change. You will be alerted at <alert_at>, 1 hour before the bus reaches <alert.stop>.";
    no `alert` → "Riders are alerted 1 hour before the bus reaches their stop."
- **Stops**: number, `planned_time` (already shifted), `boarding` (orange up) / `alighting` (green down), `my_stop` badge (the
  usual boarding stop on the usual timing), `bell`, `done` (grey strike-through), `next` (filled), `arrived_at`, `address`.
  On the evening direction pick-up and drop-off are already swapped.
- **Stop picture (V3 H2, note `2026-12-07-app-shuttle-stop-photo.md`)**, the same data as the Driver app's stop viewer:
  `note` = the stop's **rider note** (Convoy OS trip form › "Add a note for riders", max 500 characters; V5-F1: the driver note is
  never sent to the app; shown under the stop name and in the viewer, `null` when none); `photos` = the stop photos (up to 3, signed download links; **the app shows
  `photos[0]`**, `thumb_url` for the 104 px picture); `street_view_url` = the Street View link (**Street View exists** when it is
  not `null`; the still comes from the Google Street View Static API at the stop's `lat` / `lng`, the button opens the link).
  Picture on the row: `photos[0]` labelled "Photo"; no photo but `street_view_url` → the placeholder `stop-no-photo.svg`
  labelled "Street View"; neither → no picture. The viewer opens on the photo when there is one, else on Street View; its Street
  View tab is hidden when `street_view_url` is `null`.
- Header actions: bell → Alert Settings (§7); swap_vert → the same call with the other `direction`; menu: Set as My Usual (§3),
  View Schedule (§6), Legends / Alert Settings (FE).

### 5.1 Times changed for one day (V8-A4)

The office changes a day's times in Convoy OS (Scheduler › Change a Day = the calendar's Changed Times / Early / Late, or a run
moved for **Only This Date**) or cancels a run for the day. The next day everything is back to usual by itself (nothing to undo).

- **Every timing** (`timings[]`, `timing`, View Schedule `timetable.timings[]`) has `time` (that day's time, **bold**) and
  `usual_time` (the timetable time; also on a cancelled run, for its crossed-out time) and `shift_minutes` = time − usual
  (minus = earlier). When `time` ≠ `usual_time`, show the new time in bold with the usual time crossed out under it (time buttons
  and each stop: stop `planned_time` / `planned_at` are already the new times). Timings are listed **in the order of the new times**.
- A bus's `change` can now be `{ "kind": "time", "minutes": -45, "usual_time": "07:30" }` (when no cancel / bus / driver change
  applies); a timing's `change` (and `strip[].changes`) can be `"time"`.
- **Day data** `time_changes` (on `day`, `strip[]`, `next_change`, View Schedule `days[]` and `timetable.day`), one entry per
  direction that changes, Morning first; `[]` on a normal day:

```json
"time_changes": [ { "direction": 2, "name": "Evening", "minutes": -120,
                    "runs": [ { "run_id": 4, "usual_time": "17:30", "time": "15:30", "minutes": -120 },
                              { "run_id": 5, "usual_time": "18:15", "time": "16:15", "minutes": -120 } ],
                    "cancelled": [ { "run_id": 6, "usual_time": "19:00", "time": "19:00" } ] } ],
"your_run": null
```

  `minutes` is set only when **every running bus of that direction moves by the same minutes** (else `null`); `runs` = the moved
  timings (by new time), `cancelled` = timings cancelled that day (by usual time). `your_run` = the rider's usual timing when it
  moves (`{ run_id, usual_time, time, minutes }`) or is cancelled (`{ run_id, usual_time, time, cancelled: true }`), only on the
  usual route, else `null`.
- **Banner** (the prototype's `shDayOf`; no reason text, the system does not know it): title "Changed times tomorrow only" (or
  "today only" / the date). Line per direction: `minutes` set → "Evening buses leave 2 hours earlier" (`minutes` < 0 earlier,
  > 0 later); else one line per bus, "The 18:15 bus leaves at 17:30"; each `cancelled` → "The 18:15 bus is cancelled"; more than
  two single lines → "3 buses have changed times". When only the other direction changes, add See Evening Times / See Morning Times
  (open the route page with that `direction`). The words are FE text (English, Simplified and Traditional Chinese).

## 6. View Schedule

`GET /app/shuttles/:employer_id/routes/:id/schedule` — query `direction` (default the first), `month` (`YYYY-MM`, default the month
of `date`), `date` (the picked day, default today).

```json
{ "data": { "employer": { "…": "" }, "route": { "…": "" }, "direction": 1, "direction_name": "Morning",
  "month": "2026-11", "first_month": "2026-11", "last_month": "2027-02", "today": "2026-11-16", "date": "2026-11-16",
  "days": [ { "date": "2026-11-15", "weekday": 0, "state": "no_service", "reason": "Weekend", "changes": [], "past": true, "beyond": false, "shifts": [], "time_changes": [] } ],
  "timetable": { "day": { "state": "service", "reason": null, "time_changes": [], "your_run": null },
                 "stops": [ { "stop_id": 14, "name": "Labrador Park MRT" } ],
                 "timings": [ { "run_id": 1, "time": "07:45", "usual_time": "07:45", "shift_minutes": 0, "state": "scheduled", "usual": true, "change": null, "times": ["07:45", "07:52", "08:00"] } ] } } }
```

- Month grid: Monday first (`weekday` 0 = Sunday); `past` days disabled; `beyond` days (after today + 92) disabled; previous / next
  month between `first_month` and `last_month` (anything else is `422`). Dots: grey `no_service` (public holiday / day off /
  not a run day), orange `changed`. Footer: "<date> · <label>" or "No shuttle this day".
- **Timetable** of the picked day: header = `stops` (size the columns by stop count: routes differ), a row per timing with the
  time at each stop in `times` (`null` = that run skips the stop). `usual` row, `change` dot as on the route page. On a day with no
  service `timings` is `[]`. Footer text: "Times are planned. Public holidays and the client's calendar days off are skipped …".
- Tapping a timing = go back to the route page with `date`, `direction`, `run_id`.

## 7. Alert Settings and Pause Alerts

**Per route** (the `alr` sheet from the route's bell or from Account › Notifications › Shuttle Alerts).

- `GET /app/shuttles/:employer_id/routes/:id/alerts` →

```json
{ "data": { "route": { "id": 8, "name": "MBC Campus Shuttle", "tags": ["…"] }, "employer": { "…": "" },
  "timings": [ { "run_id": 1, "direction": 1, "name": "Morning", "time": "07:45" }, { "run_id": 4, "direction": 2, "name": "Evening", "time": "17:30" } ],
  "setting": { "enabled": true, "run_ids": [1], "weekdays": [1, 2, 3, 4, 5], "lead_minutes": 5,
               "notify": { "bus_change": true, "service_days": true, "late": true, "notices": true }, "saved": false },
  "paused_until": null } }
```

- `setting` is what applies. `saved: false` = never saved: the **usual route** is on with the usual timing, Mon–Fri, 5 minutes and all
  four changes on; a **pinned route** (V8-A4) is on with **No or Changed Service only** (`run_ids: []`, Mon–Fri, the other three
  off) until the rider turns it off (that saves the setting, and un-pinning keeps it); every other route is off. `weekdays`: **0 Sunday … 6 Saturday** (the same as a route's days).
- `PUT …/alerts { enabled, run_ids: [..], weekdays: [..], lead_minutes: 5|10|15, bus_change, service_days, late, notices }` → the same body as GET.
  A field that is missing keeps what the sheet showed: the saved value, or on a route never saved (`saved: false`) the
  default above, so the list switch `{ enabled }` keeps the usual timing; switching on a route that has no default timing that
  way ticks **every** timing of the route. `run_ids` replaces the ticked timings. The HTML's messages (422): on with no timing
  and no change type → "Pick a timing to be reminded for, or a change to hear about, or turn alerts off"; timings but no day →
  "Pick at least one day"; a timing of another route → "Pick a timing of this route"; `lead_minutes` other than 5 / 10 / 15 → 422.
  Turning alerts off is always allowed ("Nothing for this route. Safety notices from <company> still come").
- Screen wording: **Alerts for This Route** = `enabled`; **Remind Me for These Timings** = `run_ids` (Morning and Evening pills from
  `timings`); **On These Days** = `weekdays`; **How Early** = `lead_minutes`; **Tell Me About** = `notify` (Bus or Driver Change,
  No or Changed Service "the day before at 12:00", Running Late, Notices).

**List** (Account › Notifications › Shuttle Alerts): `GET /app/shuttles/alerts` →
`{ paused_until, routes: [ { employer, route: { id, name }, enabled, run_ids, weekdays, lead_minutes, notify, saved, timings } ] }`
(every route of every live employer; row = route name, "<timings> timings · <lead_minutes> min before · <days>" or "Off · <employer>";
the switch = `PUT …/alerts { enabled }`; a tap opens the sheet; `employer.id` builds the path).

**Pause Alerts** (all employers and routes; safety notices still come):
`PUT /app/shuttles/pause { until: "2026-11-30" }` → `{ data: { paused_until } }` (`422 "Pick a date after today"`; the quick
1 week / 2 weeks / 1 month buttons are FE dates); `DELETE /app/shuttles/pause` (Resume) → `{ paused_until: null }`.
`paused_until` is `null` again once the date has come.

## 8. Alerts the app receives (inbox)

A background job (every 5 minutes) writes rows into the account's **inbox** (the Alerts tab, [home.md § 4](home.md#4-alerts-tab-inbox);
each is pushed too, [home § 4.1](home.md#41-push-notifications)); they also show on Home as banners until the run (or day) ends. Only the change alerts of the HTML and route
**notices** exist; **Remind Me (5 / 10 / 15 min before the stop) and Running Late are saved settings only** for now. A notice Convoy
OS sends to the route's riders comes as `shuttle_notice` while **Notices** is ticked ([home.md § 5](home.md#5-which-alerts-are-written-and-when)).

| Alert | When | Text |
| --- | --- | --- |
| `shuttle_bus_change` "Different bus" | 1 hour before the bus reaches the rider's stop (see `alert` in §5), once; **again at once** when the bus changes again; a change made later than that alerts at once. Today and tomorrow's runs | "Look for PD5126A on the 7:30 AM <route> shuttle today instead of PC8841T. It reaches <stop> at 7:40 AM." |
| `bus_change_notice` "Bus change: PD5126A" (V4-E1) | when the office sends a Bus Change Notice for a bus change on the route (Send Now / Notify Now / Send on its notices page), or Convoy sends it by itself (its Send Later hour, or 1 hour before the run for one kept pending). Notices that go out together are one alert per rider: title "2 bus changes", one line each (at most 5, then "and N more"), opening the earliest run. Any date ahead. Only for riders whose Alert Settings for the route are on with **Bus change** ticked for a moved timing (and that weekday for one date); not while Pause Alerts is set; never on a No Fixed Bus route. The run then gets **no** `shuttle_bus_change` for the same bus | "On 19/11/2026, the 7:30 AM <route> shuttle runs on PD5126A instead of PC8841T." (one date) / "From 19/11/2026, …" (from that date on). Tap opens the route (`target: shuttle_route`). Home banner until the run ends (one date only) |
| `route_change` "<route> changes from Wed 25 Nov" (V9-R3) | when the office changes the timetable, stops or days from a date (or "on" one day) and at the time it picked (now by default). One line per change (at most 5). For riders whose alerts for the route are on (saved, their usual route or a pinned one), not while Pause Alerts is set | "8:45 AM run (was 8:30 AM): 15 min later." |
| `shuttle_cancelled` "Shuttle cancelled" | at once, for runs in the next 14 days (every vehicle of the timing cancelled) | "<route> 7:30 AM on tomorrow was cancelled by <company>. Next bus 8:30 AM from <stop>." |
| `shuttle_restored` "Shuttle back on" (V8-A4) | at once, to a rider who got `shuttle_cancelled` for that run, when the office restores it (not after the run ended). Whatever the route's Alert Settings are now (not while Pause Alerts is set). A run cancelled again after that gets a new `shuttle_cancelled` | "The 7:30 AM <route> shuttle tomorrow is back on." |
| `shuttle_service_day` (V8-A4) | **the day before at 12:00** for a day with no service (public holiday, the client's day off) or changed times (calendar Changed Times / Early / Late, a run moved for Only This Date, a run cancelled); a change made **after 12:00 the day before, or on the day, at once**. For the whole route (not only the ticked timings), on the **usual route and pinned routes**; a route whose alerts are off gets none. Once per change set: a further change for the same day alerts again. Today's only while a changed run has not ended | Off: "No service tomorrow" / "No service today", "No shuttle on <route> tomorrow (<reason>). Service resumes Mon 23 Nov." Changed, usual bus moved: "Tomorrow your 6:15 PM bus leaves at 5:30 PM" / "Your 6:15 PM bus is cancelled tomorrow", body "<route>. Tomorrow only."; else "Shuttle times change tomorrow", body "<route>. Evening buses leave 2 hours earlier." (the banner's lines, § 5.1). Home banner until the end of that day |

Sent (except `shuttle_service_day`, which covers the whole route on the ticked weekdays, and `shuttle_restored`) only for the timings and weekdays ticked in the route's Alert Settings, while the route's alerts are on and not paused
(Pause Alerts), for a live link, and never for runs that have ended. **Never** for a relief driver alone, never on a No Fixed Bus
route. In the inbox a shuttle alert's `target` is `{ kind: "shuttle_route", id: <employer_id>, trip_id: <route id> }`.

## 9. Errors

| Code | When |
| --- | --- |
| `401` | missing / wrong token |
| `403 profile_required` | Create Your Account not finished |
| `404` | `GET /app/shuttles` with an `employer_id` / `region_id` that is not one of the person's live links (`region_id` must be a link of the same employer); an employer or route that is not the person's (no live link, paused link, another person's `employer_id`, an ended route, another employer's route) |
| `422` | the messages above (usual, alert settings, pause), a date outside today … today + 92 days (`"Pick a day from today to 2027-02-16"`), a month outside `first_month … last_month`, a direction the route does not run |

> **Driver name (V3 G4):** every driver `name` / `photo` here is what the company shows its customers: its Display Name and Display Photo for the driver, else the driver's first name and the photo they shared. The full name is never sent.
