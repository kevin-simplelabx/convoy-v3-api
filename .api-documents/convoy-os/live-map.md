# Live Map — API Guide

The Live Map menu (rail icon `map`) shows every bus now: on a trip, available or offline. You can open a bus to see its
device and the stops of its run, trace it, or replay a run. You need the `vehicles` or `plans` permission (read only; a
Convoy Admin sees it too). Conventions are in [README.md](../README.md); paths start with `/api/v1`.

Positions come from the **last report of each bus's device**: the Convoy Driver app on the driver's phone, or a GPS
tracker fitted to the bus. Progress on a run comes from what was recorded at its stops. The prototype ran on a demo clock
with sample routes. The API has no clock: **"now" is the server time**. Poll `GET /live_map` (every 10–15 s is enough) and
let markers glide between reports on the front end.

> The Convoy Driver app now sends real positions (its phone shows as a `driver_app` device named after the phone; see
> [driver/gps.md](../driver/gps.md)); GPS trackers have no ingest yet. Staging also has sample data. `bin/rails live_map:simulate` writes "now"
> for the seed company (buses on a run get GPS points and stops passed; others park; two are offline). `LOOP=10` keeps it
> moving. It only produces buses "On Trip" while runs are in progress, so run it during the day.

## Contents

1. [The board](#1-the-board) (+ [On Shift, No Vehicle](#11-on-shift-no-vehicle-drivers_without_vehicle), [Device status ring](#12-device-status-ring-device_status))
2. [One bus](#2-one-bus)
3. [Trace and Replay](#3-trace-and-replay)
4. [Front-end only](#4-front-end-only)

---

## 1. The board

`GET /live_map?q=&state=&team_id=` returns the Fleet panel, the markers and the counts:

```json
{ "data": [
    { "id": 4, "plate": "SBA3546A", "make": "Mitsubishi", "model": "Rosa", "seats": 29, "ownership": "own", "operator": null,
      "team": { "id": 1, "name": "East", "color": "#008C95" },
      "driver": { "name": "Tan Wei Ming", "phone": "+65 9123 4471" },
      "state": "on_trip", "online": true, "on_map": true,
      "device_status": "moving", "alarm_type": null, "location_off": null, "off_shift_since": null,
      "position": { "lat": 1.2801, "lng": 103.8102, "speed_kmh": 38, "heading": 90, "accuracy_m": null,
                    "recorded_at": "2026-11-02T08:19:55+08:00" },
      "last_reported_at": "2026-11-02T08:19:55+08:00", "road": null,
      "device": { "kind": "gps_tracker", "name": "OTW GPS T-8 tracker", "source": "tracker" },
      "run": { "id": 492, "trip_label": "TID103716-3", "title": "MBC Campus Shuttle", "client": "Google Asia Pacific", "school": null,
               "date": "2026-11-02", "key": "t8|2026-11-02|2|1|1", "kind": "corporate_shuttle", "kind_name": "Corporate Shuttle",
               "trip_id": 8, "school_route_id": null,
               "starts_at": "2026-11-02T08:15:00+08:00", "ends_at": "2026-11-02T08:30:00+08:00",
               "points": 3, "points_done": 1,
               "next_stop": { "position": 1, "number": 2, "last": false, "name": "Alexandra Road (Opp Blk 1)",
                              "planned_at": "2026-11-02T08:22:00+08:00", "at_stop": false, "arrived_at": null,
                              "eta_at": "2026-11-02T08:24:00+08:00", "late_minutes": 2 } },
      "next_run": { "id": 494, "trip_label": "TID103716-5", "title": "MBC Campus Shuttle", "client": "Google Asia Pacific",
                    "starts_at": "2026-11-02T08:45:00+08:00" },
      "last_run": null } ],
  "meta": { "counts": { "on_trip": 6, "available": 5, "offline": 2 }, "now": "2026-11-02T08:20:00+08:00",
            "teams": [ { "id": 1, "name": "East", "color": "#008C95" } ], "offline_after_minutes": 10,
            "map_cut_hours": 72 } }
```

- Every kept bus is listed (own, managed and external), sorted by plate. `q` matches the plate or the driver's name;
  `state` and `team_id` filter. `meta.counts` covers all buses and is not filtered, which suits the On Trip / Available /
  Offline chips. Group by team on the FE with `team` (no team = "No Team", grey).
- `state`:
  - `on_trip`: the bus has a run that has started and not ended.
  - `available`: the device reported in the last `offline_after_minutes` (a bus driven with the Driver app: a position or a
    status message from its driver's phone, V6-B2).
  - `offline`: no report for that long, or no device at all.
  
  A bus on a trip whose device went quiet keeps `on_trip` with `online: false`.
- An offline bus stays on the map at its last position (grey marker) for `meta.map_cut_hours` (72). After that, or when
  the bus has never reported (`position: null`), `on_map: false`: the bus stays in the list ("Not on map") but is not drawn.
  `position` is still the last report (use it for "Offline since …"). `speed_kmh` is 0 when offline.
- `operator`: `{ id, name }` of the managed / external operator that owns the bus, `null` for an own bus (`ownership: "own"`).
  The **All / Own / Managed** filter uses `ownership`; Managed groups the list by `operator.name`. Filtering is on the FE.
- **Hide offline 48h+** is a FE filter: hide rows with `state: "offline"` and `last_reported_at` over 48 hours ago (and
  drivers with no vehicle whose `recorded_at` is that old). It hides no-vehicle drivers under Managed too (they are own drivers).
  The KPI chips follow the FE filters: count the rows you show (`meta.counts` is unfiltered).
- `driver`: the run's driver, or the bus's default driver today.
- Row text:
  - **On a trip:** `run.client | run.title | to Point {next_stop.number} of {run.points}`. The right side shows
    `ETA {next_stop.eta_at}`, or `Arrived {arrived_at}` when `next_stop.at_stop` is true (the chip then reads "Arrived";
    otherwise "On the way"). "Last Point" when `next_stop.last`.
  - **Available:** "Next trip starts {next_run.starts_at}", or `{last_run.title} | ended {last_run.ended_at}`.
    `next_run`: `{ id, trip_label, title, client, school, starts_at }` (`school` = the school of a School Bus route, else `null`:
    "School Route | <school>"); `last_run` (only when the bus has no run now; the last run of
    the day that ended): `{ id, trip_label, title, client, school, ended_at }` (`ended_at` = when it ended, else its planned end), e.g.
    `{ "id": 812, "trip_label": "T-0042-AM", "title": "Labrador Park → Google Mapletree", "client": "Google Asia Pacific", "ended_at": "2026-11-02T09:05:00+08:00" }`.
  - **Offline:** "Since {last_reported_at}" plus how long ago.
- `eta_at` is estimated as a straight line at 30 km/h from the last position. It is the planned time when there is no
  fresh position. `late_minutes` = ETA (or arrival) minus the planned time, never below 0.
- `road` is always `null` for now (road names need a map service). Hide the Road line.

### 1.1 On Shift, No Vehicle: `drivers_without_vehicle`

`GET /live_map` also returns, next to `data` and `meta`, the drivers who are On Shift in the Convoy Driver app but have no bus
(teal person markers and the **On Shift, No Vehicle (n)** panel section):

```json
{ "data": [ ... ], "meta": { ... },
  "drivers_without_vehicle": [
    { "id": 9, "kind": "driver", "name": "Haziq Rahman", "phone": "+6590077811", "on_shift_since": "2026-11-02T07:15:00+08:00",
      "device_model": "iPhone 15", "lat": 1.2816, "lng": 103.8636, "recorded_at": "2026-11-02T08:19:00+08:00", "stale": false,
      "device_status": "parked", "location_off": null, "source": "phone", "speed_kmh": 0, "heading": null, "accuracy_m": 8 } ] }
```

- `kind` is `driver` (own) or `operator_driver` (managed). `id` is that record's id; `name` / `phone` are the company's own record.
- `on_shift_since`: when the driver went On Shift (start of the open shift period; `null` when never switched in the app, which starts On). `device_model`: the phone ("iPhone 15"); `null` until the app sends it.
- Times are ISO 8601 in the company's time zone and may carry milliseconds (`2026-11-02T07:15:00.000+08:00`); parse them, do not compare text.
- `stale: true` when `recorded_at` is more than 5 minutes ago (grey marker; show "n min ago" instead of "GPS live").
- `device_status` (§ 1.2): `moving` / `parked` / `weak` from the phone (a driver here is never on a trip, so never `idle`), or
  `location_off` (with `location_off { reason, since }`) / `offline` by the same Driver app rule as a bus (§ 1.2.1): offline when
  neither a position nor a status message came for **10 minutes** (was 20 before V6-B2). Never `off_shift` (off-shift drivers are
  not listed). `heading` only when moving; `speed_kmh` 0 unless the status is moving / parked / idle / weak / alarm.
- Listed only when all of these hold: the driver works for this company (active), is On Shift, has **no vehicle now** (no default-driver entry
  in force; a managed driver has no bus), has **no run on the road** at any company, and the app sent a position in the last 12 hours
  **while working for this company**. A driver who works for two companies is shown only at the company picked in the app; Switch Company
  in the app takes them off the old company's map. Not listed: off shift, no position, an older position, another company's drivers.
- `q` filters the list too (name or phone). `state` and `team_id` do not (they are about buses); the list is not paged, sorted by name. Poll with the board. Clicking a row = move the map to `lat` / `lng`. A driver who is given a bus, or starts a trip, leaves the list.

### 1.2 Device status ring: `device_status`

Each marker has an outer ring in the colour of `device_status` (the six GPS tracker statuses, plus two for buses driven with the
Driver app; colours are fixed on the FE: Moving green, Parked blue, Idle cyan, Alarm red pulsing, Weak GPS yellow dashed, Offline
grey with the disc faded, Location Off purple dotted `#8E44D9`, Off Shift dark grey `#5F6B73` with the disc greyed). The trip
state (`state`: On Trip / Available / Offline) is a different thing and stays in the Fleet panel.

| `device_status` | When (worked out by the server when the position arrives, except the last three: on read) |
| --- | --- |
| `moving` | 2 km/h or faster; a phone that sends no speed: about 25 m moved since its fix before (and more than the fix's accuracy) |
| `idle` | Stopped, engine on: a tracker's ignition on; without ignition (phones), stopped while on a trip |
| `parked` | Stopped, engine off: a tracker's ignition off; without ignition, stopped and not on a trip |
| `alarm` | A GPS tracker sent an alarm; `alarm_type` = `sos` / `overspeed` / `vibration` / `power_cut` / `other`. The phone sends none yet |
| `weak` | No valid fix: accuracy worse than 100 m, Approximate location only, a mock location, a tracker with no fix (0,0) |
| `offline` | Nothing received for `meta.offline_after_minutes` (10), or never; worked out when you read |
| `location_off` | Driver app only (§ 1.2.1): On Shift but the phone sends no location; `location_off { reason, since }` |
| `off_shift` | Driver app only (§ 1.2.1): the driver went Off Shift in the Driver app; `off_shift_since` |

- `position.heading` is given only when `moving` (else `null`): draw the arrow on the ring (round to 15° if you like).
- `alarm_type` is `null` unless `device_status` is `alarm`.
- `device.source` is `tracker` (GPS tracker) or `phone` (Convoy Driver app). When a bus has both, the **tracker wins**: the
  phone's position is used only after the tracker has been quiet for 10 minutes. Device text: `device.name`, and "GPS tracker
  reporting every 10 s" (`tracker`) / "Driver app sharing in the background" (`phone`).
- `position.accuracy_m`: the phone's accuracy in metres (rounded; `null` from a tracker).
- A tracker point at 0,0 does not move the bus: the last place stays and the ring shows Weak GPS.
- Drivers with no vehicle (§ 1.1) have `device_status` too (`moving` / `parked` / `weak` / `location_off` / `offline`; Offline after 10 minutes).

#### 1.2.1 Off Shift and Location Off (V6-B2)

For a bus driven with the Convoy Driver app (`device.source: "phone"`, or no report yet and no GPS tracker fitted), the server
also reads its driver's Driver app report: the shift and the status message (`POST /driver/status`, sent every 2 minutes while
On Shift and at once on any change). The driver = the current run's driver, else the bus's default driver today. A bus on a
**GPS tracker never gets these two** (no shift, no permissions): it keeps the six statuses above. A driver with no Driver app
account: the six statuses.

Order (the first that holds):

1. `off_shift`: the driver is Off Shift (the shift log). Wins over everything, even Offline. `off_shift_since` = when.
2. `offline`: nothing from the phone (position **or** status message) for 10 minutes.
3. `location_off` with `location_off { reason, since }`:
   - `reason: "app"` when nothing came from the phone for **3 minutes** and a push token is registered (the app is not
     responding); `since` = the last message.
   - else the last status message (received in the last 10 minutes) says `perm` (location permission off), `svc` (phone
     Location off) or `signal` (no GPS fix); `since` = when that reason started.
4. The status of the last position (`moving` / `parked` / `idle` / `weak` / `alarm`).

```json
{ "device_status": "location_off", "location_off": { "reason": "perm", "since": "2026-11-02T08:01:00+08:00" }, "off_shift_since": null }
{ "device_status": "off_shift", "location_off": null, "off_shift_since": "2026-11-01T15:00:00+08:00" }
```

- `location_off` is `null` unless `device_status` is `location_off`; `off_shift_since` is `null` unless it is `off_shift`.
- "Only while using the app" (`bg`), battery saver (`saver`) and Approximate location do **not** change the ring (the location
  still comes through); they are in the vehicle window's `device.driver_report` (§ 2) for troubleshooting.
- A status message keeps the bus online (`online`, `state: "available"`) like a position.
- `position.speed_kmh` is 0 and `heading` `null` for `off_shift` / `location_off` / `offline`.
- Vehicle window rows (prototype): **Status**, then for Location Off **Why** (`reason` text below, "(since hh:mm)") and **What
  to Do**; for Off Shift **Shift**: "Off shift since hh:mm".

  | `reason` | Why | What to Do |
  | --- | --- | --- |
  | `perm` | Location permission turned off | Ask {first name} to allow location All the time for the Driver app |
  | `svc` | Phone location turned off | Ask {first name} to turn on Location in the phone settings |
  | `signal` | No GPS signal | Usually clears in the open; call the driver if it lasts |
  | `app` | The Driver app is not responding | Ask {first name} to open the Driver app |

## 2. One bus

`GET /live_map/vehicles/:id` is used when a bus is clicked (the Vehicle and Device window and the trip drawer). It
returns the same row plus:

```json
{ "device": { "id": 4, "kind": "gps_tracker", "name": "OTW GPS T-8 tracker", "source": "tracker", "sharing_enabled": true,
              "report_interval_seconds": 10, "battery_pct": 78, "gps_signal": "good", "gsm_bars": 2,
              "driver_report": null },
  "run": { "…": "as in the board",
           "on_board": 6, "eta_last": "2026-11-02T08:32:00+08:00",
           "stops": [ { "position": 0, "name": "Labrador Park MRT Exit A", "use": "pu", "lat": 1.2722, "lng": 103.8025,
                        "planned_at": "2026-11-02T08:15:00+08:00", "arrived_at": "2026-11-02T08:15:00+08:00",
                        "departed_at": "2026-11-02T08:15:40+08:00", "skipped": false, "state": "done",
                        "students": [ { "key": "…", "name": "Aiden Tan", "class_name": "P3A", "status": "boarded",
                                        "boarded_at": "…", "alighted_at": null } ] } ] } }
```

- Vehicle and Device rows:

  | Row | Source |
  | --- | --- |
  | Vehicle | `plate`, `make` / `model` |
  | Current Driver | `driver.name` |
  | Speed | `position.speed_kmh`; N/A when offline |
  | Current Trip | `run.title`, `run.trip_label`, `run.client` |
  | Timestamp / Last Online | `last_reported_at` |
  | Device | `device.name` |
  | GPS Signal | `device.gps_signal`: good / fair / poor / none ("No fix" when none) |
  | GSM Signal | `device.gsm_bars` of 4 |
  | Battery Level | `device.battery_pct` ("at last report" when offline) |

- `device.driver_report` (V6-B2; `null` for a GPS tracker or when the driver's app has sent no status message): what the Driver
  app last said, for troubleshooting:
  `{ "loc": "saver", "perm": { "location": "approximate", "always": false, "battery": false, "notifications": true },
  "reported_at": "…", "received_at": "…" }`. `loc`: `ok` / `perm` / `bg` (location only while using the app) / `svc` / `signal` /
  `saver` (battery saver stopping location); `perm.location`: `precise` / `approximate` / `off`; `always`: location allowed All the
  time; `battery`: battery optimisation off for the app; `notifications`: notifications allowed. Only `perm` / `svc` / `signal`
  change the ring (§ 1.2.1).
- Location Sharing is "Enabled" when `device.sharing_enabled` and the bus is online. The note under it reads "GPS tracker
  reporting every {report_interval_seconds} s" for `gps_tracker`, or "Driver app sharing in the background" for
  `driver_app`. The **Check** button has no API yet (it needs the driver app). Hide it, or refetch this endpoint.
- Trip drawer:
  - Points `points_done` of `points`, `on_board` (boarded minus alighted so far), ETA Last `eta_last`.
  - Stops in travel order. `state` is `done` (reached or skipped), `current` (heading there) or `upcoming`. Show
    `arrived_at` for done stops and `planned_at` for the rest.
  - `students` is filled for School Run trips and School Bus routes (matched by stop name); School Bus students add `address`
    (home; show the part before the first comma) and `class_name` is the level. `status` is `boarded` / `alighted` / `not_boarded`
    / `not_boarding` / `expected`. The label depends on the stop:
    - at a pick-up that is done: Picked up / Absent (`not_boarded`, `not_boarding`)
    - at the current stop: Waiting
    - otherwise: Not yet
    - at the last stop: Dropped off / On board
- Draw the route line through the stops' `lat` / `lng` (the API has no road geometry).
- `run` is `null` when the bus is not on a trip. In that case show "No trip running now" with the available / offline
  text from section 1.

## 3. Trace and Replay

**Trace** (live, only for a bus on a trip): `GET /live_map/runs/:run_id/track` gives the points so far. After that,
`?since={last point's at}` returns only the new ones:

```json
{ "columns": ["at", "lat", "lng", "speed_kmh", "heading"],
  "points": [ ["2026-11-02T08:15:00+08:00", 1.2722, 103.8025, 0.0, 120] ],
  "speed_limit_kmh": 80,
  "stops": [ { "position": 0, "name": "Labrador Park MRT Exit A", "lat": 1.2722, "lng": 103.8025,
               "planned_at": "…", "arrived_at": "…", "departed_at": "…", "skipped": false } ] }
```

A `since` that is not ISO 8601 → `422` "since must be an ISO 8601 time". Colour each segment by speed on the FE (< 20, < 40, < 60, < 80, < 100, ≥ 100 km/h, as in the prototype).

**Replay**: pick a date and a bus, then load `GET /live_map/vehicles/:id/runs?date=2026-11-02`:

```json
{ "data": [ { "id": 492, "key": "t8|2026-11-02|2|1|1", "trip_label": "TID103716-3", "title": "MBC Campus Shuttle",
              "client": "Google Asia Pacific", "status": "completed", "starts_at": "…", "ends_at": "…",
              "points": 46, "track_from": "…", "track_to": "…" } ],
  "meta": { "date": "2026-11-02" } }
```

Runs with `points: 0` have no GPS and cannot be replayed. A `date` that is not `YYYY-MM-DD` → `422` "Date must look like 2026-11-02". Load the chosen run with `GET /live_map/runs/:id/track` and
play it on the FE. The range is `track_from` to `track_to`; speeds are 1×, 10× and 60×. Runs that are over can also be
opened in Trip History (`GET /trip_history/:id`).

## 4. Front-end only

The FE handles these without the API:

- Map themes (Grey, Muted, Standard, Satellite) and the Plates, Drivers and Route Lines toggles.
- Fit, the panel toggle, hover highlight and the clock.
- Replay play / pause and speed.

Not built yet:

- **Rain** (radar plus the NEA 2-hour forecast) and **Traffic** (LTA speed bands): hide these toggles.
- **Road** name.
- The location **Check** button.
