# Live Ops — API Guide

Live Ops (menu **Today › Right Now › Live Ops**, page id `lvops`; V5-D1, 20/12/2026) shows the user's saved **views** as tabs.
Each view watches **one corporate or school client** today: filters, KPIs, a map, Needs Attention and a trip table, plus a
trip drawer. It replaces Saved Live Views (no menu items per view; old `lv_<id>` links open that tab).

Access is the same as [Ops Overview](ops-control.md): the `vehicles` or `plans` permission. A Convoy Admin sees shared views
read only (no add / edit / delete). Conventions are in [README.md](../README.md); paths start with `/api/v1`.

What the server does that the prototype did in the browser:

| Prototype | API |
| --- | --- |
| `cfg.lviews` | `live_views` table (`GET/POST/PATCH/DELETE /live_views`) |
| `localStorage convoy.lvops.v1 {ord, last}` | `PUT /live_views/prefs` (kept per user, any browser) |
| `lwTrips`, `lwVals` (status, attention, KPIs, filters, rows, map) | `GET /live_views/:id/board` |
| drawer `dw` | `GET /live_views/:id/runs/:key` |
| `lwClients` + dialog count | `GET /live_views/clients` |
| `lwSeed` sample view | Seed: "Google Shuttles" (SimpleDrive, shared) |

Left out: customer names typed on trips that are not Managed Clients (`nm:<name>`), ghost rows. Filters are **not saved**
(keep them in page state per view id; they reset on reload). Clock, Full Screen, map style / layers (rain, traffic, trains)
are FE only (same feeds as the [Live Map](live-map.md)).

---

## 1. Views

### 1.1 List (tabs)

`GET /live_views`

The views the user can see — their own private ones (`share: "me"`) and every shared one (`share: "all"`) — in the user's
tab order (views not in the saved order go last, oldest first).

```json
{
  "data": [
    { "id": 3, "name": "Google Shuttles", "client_id": 1, "client": { "id": 1, "name": "Google Asia Pacific", "archived": false },
      "share": "all", "created_by": { "id": 2, "name": "Kevin Ops" }, "mine": false, "can_edit": true,
      "lock_version": 0, "created_at": "…", "updated_at": "…" }
  ],
  "meta": { "count": 1, "last_view_id": 3, "view_ids": [3] }
}
```

- Open the tab `meta.last_view_id` (the last tab the user opened, else the first). No views → empty state with **New View**.
- Lock icon on the tab when `share` is `me`. Header: "Shared with the company" / "Only you", "Made by {created_by.name}".
- **Edit View** / **Delete** only when `can_edit` (anyone who can see the view, except a Convoy Admin; hide both in Full Screen).
- `client.archived`: the client was archived; the board still works (show "Client archived" if you like).

### 1.2 New / Edit View dialog

`GET /live_views/clients` — the client select (corporate and school clients; individuals and transport companies are not offered):

```json
{ "data": [ { "id": 1, "name": "Google Asia Pacific", "school": false, "sites": 5, "trips_today": 12 },
            { "id": 7, "name": "St. Stephen's School", "school": true, "sites": 0, "trips_today": 30 } ] }
```

Label `name (School)` when `school`. Line under the select: "{trips_today} trips today for {name}. Filter them by trip type,
route, vehicle or site inside the view." (`trips_today` includes cancelled runs, as the prototype.)

`POST /live_views { client_id, name, share }` → 201 view. `name` optional (blank = the client's name, ≤ 60). `share` `me`
(default, Only Me) or `all` (Everyone in the Company). The new view becomes the user's last tab (open it).

`PATCH /live_views/:id { client_id, name, share, lock_version }` → 200 view. Send `lock_version`: someone else may have
changed a shared view (409, "… just changed this. Reload and try again").

`DELETE /live_views/:id?lock_version=` → 204. Only the view goes; trips are not changed. Confirm text: "Delete the view
"{name}"? Only the saved view goes. Trips are not changed."

Errors (422): `client` "must be a corporate or school client" / "must be one of your clients", `share` "must be me or all",
`name` too long. 404 for another user's private view.

### 1.3 Tab order and last tab

`PUT /live_views/prefs { view_ids: [3, 9, 4], last_view_id: 9 }` → `{ data: { view_ids, last_view_id } }`

- Send `view_ids` after a tab drag (the full order), `last_view_id` when a tab is picked. Either may be left out.
- Ids the user cannot see are dropped; a `last_view_id` they cannot see is saved as `null`.

---

## 2. Board

`GET /live_views/:id/board?kinds[]=&routes[]=&vehicle_ids[]=&site_ids[]=&tab=`

Poll every 30 s while the tab is open (refetch on filter / tab change). `tab` = `all` (default), `attention`, `running`,
`not_started`, `ended`.

### 2.1 Which trips

The client's runs **today** (company time zone):

- every trip the client is a party of (V7-R1 `parties[]`, any role): our own trips for it, and sub-contracted trips where it
  is the End Customer (a Managed Client that is also on the main contractor's End Customer list). Service For text is no
  longer matched by name;
- the **School Bus routes** of the client's school, or of a school linked to one of its sites ("This Site Is a School").

Left out: removed runs, Dry Runs, the second leg of a handover.

### 2.2 Response

```json
{
  "data": {
    "view": { "id": 3, "name": "Google Shuttles", "...": "as § 1.1" },
    "client": { "id": 1, "name": "Google Asia Pacific", "school": false, "archived": false },
    "date": "2026-12-21",
    "filters": {
      "kinds": { "shown": true, "options": [ { "value": "corporate_shuttle", "label": "Corporate Shuttle", "on": false } ] },
      "routes": { "shown": true, "options": [ { "value": "Changi Loop", "label": "Changi Loop", "on": false } ] },
      "vehicle_ids": { "shown": true, "options": [ { "value": "none", "label": "No vehicle", "on": false }, { "value": "12", "label": "SG1001A", "on": true } ] },
      "site_ids": { "shown": false, "options": [] }
    },
    "filters_on": 1,
    "filters_available": true,
    "trips_today_unfiltered": 12,
    "kpis": { "trips_today": 4, "running_now": 1, "next_2_hours": 2, "needs_attention": 1, "ended": 1 },
    "attention": [ { "id": 881, "key": "t12|2026-12-21|0|4|1", "start_time_hm": "09:45", "title": "Google Changi", "status": "scheduled",
                     "attention": [ { "code": "no_vehicle", "message": "No vehicle assigned" } ] } ],
    "tab": "all",
    "counts": { "all": 5, "attention": 1, "running": 2, "not_started": 1, "ended": 1 },
    "rows": [ { "…": "§ 2.4" } ],
    "map": { "lines": [ "…" ], "buses": [ "…" ] }
  },
  "meta": { "now": "2026-12-21T09:00:00+08:00" }
}
```

### 2.3 Filters

- Options come from **today's runs before filtering**; draw a row only when `shown` (2 values or more). `on` = picked.
- Send the picked `value`s back: `kinds[]` (trip kind; School Bus = `school_route`), `routes[]` (Route Label, School Bus route
  label, else the trip name), `vehicle_ids[]` (vehicle id, or `none` for no vehicle; own, operator and external buses),
  `site_ids[]` (only offered when the client has sites). Nothing picked = all.
- **Filters** button: hide it when `filters_available` is false; text "Filters ({filters_on})" when `filters_on > 0`.
  **Clear Filters** = send none.
- Filters change `kpis`, `attention`, `counts`, `rows` and `map`.

### 2.4 Statuses, attention, KPIs, tabs

Row:

```json
{ "id": 881, "key": "t12|2026-12-21|0|4|1", "date": "2026-12-21", "trip_label": "TID00012", "title": "Google Changi",
  "route": "Changi Loop", "kind": "corporate_shuttle", "kind_name": "Corporate Shuttle", "site": { "id": 4, "name": "Google Asia Pacific" },
  "start_time_hm": "09:45", "end_time_hm": "10:30", "starts_at": "…", "ends_at": "…", "started_at": null, "ended_at": null,
  "vehicle": { "id": 12, "plate": "SG1001A", "ownership": "own" }, "driver": { "kind": "own", "id": 5, "name": "Ali" },
  "status": "scheduled", "attention": [] }
```

Table: time `start_time_hm–end_time_hm`, `title`, sub line = [`route` if ≠ `title`, `kind_name`, `site.name`] joined by " · ",
plate (`vehicle.plate`, else "No vehicle"), driver (`driver.name`, else "No driver" when there is a vehicle), status, attention
messages joined by " · ". Rows are sorted by start time.

`status` (label, tone):

| status | Label | When |
| --- | --- | --- |
| `cancelled` | Cancelled (neutral) | cancelled or skipped |
| `ended` | Ended (neutral) | the driver ended it, or the office marked it Completed / Force Ended it |
| `running` | Running (success) | the driver pressed Start (also past its planned end, until it is ended) |
| `missed` | Missed (danger) | a run with a bus nobody started within 2 hours of its start (V7-A1; School Bus routes too, V8-A2) |
| `not_started` | Not Started (warning, orange) | V8-A2: its start time passed and the driver has not pressed Start (a run with no bus too, until it gets one) |
| `on_the_way` | On the Way (warning) | starts within 30 min |
| `scheduled` | Scheduled (info) | otherwise |

The status follows the driver (V8-A2): the clock never makes a run Running or Ended.

`attention` (only on runs not ended / missed / cancelled), in this order: `not_started` "Not started. Due at 9:00 AM" (V8-A2; a
run with a bus, status `not_started`), `no_vehicle` "No vehicle assigned", or `no_driver` "No driver
on {plate}"; `time_changed` "Time changed today (+15 min)" (`minutes`); `starts_soon` "Starts in 45 min" (`minutes`; scheduled,
no vehicle, ≤ 60 min). Show `message`.

**Route changes the driver has not seen (V9-D2)** come first in the board's `attention`, whatever the filters and tab: `title` "St. Stephen's PM changes tomorrow", one reason
`{ "code": "route_change_not_seen", "message": "Ahmad bin Rahman has not seen the changes", "route_change_id": 7, "from": "2027-01-04", "drivers": [{ "kind", "id", "name", "phone" }] }`.
`id` / `key` / `start_time_hm` are the first run with the change, maybe tomorrow's: a click opens [Route Changes](scheduler.md#route-changes-dialog) with `route_change_id`, **not the
trip drawer**, and the same run may be in the list a second time for another reason. Counted in the KPI `needs_attention`, not in the tab counts (`rows` are today's trips).

KPIs: Trips Today = not cancelled (sub "With the filters" when `filters_on`, else "For this client"); Running Now = `running`;
Next 2 Hours = scheduled / on the way starting within 2 hours; Needs Attention = runs with attention (orange when > 0);
Ended = `ended` (missed runs are not counted).

Tabs (label + `counts`): All · Needs Attention (`attention`) · Running (`running` = running + on the way) · Not Started
(`not_started` = scheduled + not_started) · Ended (`ended` = ended + missed + cancelled). `rows` holds only the asked tab.

Needs Attention card: `attention` (all of them; the prototype shows the first 6) — "{start_time_hm} {title}", reasons. Click
opens the drawer.

Empty table text: no runs today → "No trips today for this client" (`trips_today_unfiltered` 0 and no rows), else with
filters on → "No trips match the filters", else "No trips here".

### 2.5 Map

```json
"map": {
  "lines": [ { "key": "t12|…", "status": "running", "points": [[1.334, 103.962], [1.276, 103.799]] } ],
  "buses": [ { "key": "t12|…", "id": 881, "title": "Google Changi", "plate": "SG2002B", "driver_name": "Ben", "status": "running",
               "lat": 1.30, "lng": 103.85, "source": "gps", "recorded_at": "…", "device_status": "moving", "location_off": null,
               "off_shift_since": null, "heading": 90 } ]
}
```

- `lines`: runs not cancelled with 2+ points (stops in travel order; a School Bus route includes its school). Colour by
  status as the prototype (running dark teal, ended grey, scheduled dashed).
- `buses`: runs `running` / `on_the_way`. `source: "gps"` = the bus's last report within 10 min (`device_status` as the
  [Live Map](live-map.md) ring, `heading` only when moving; V6-B2: a bus driven with the Driver app can also be `location_off`
  with `location_off { reason, since }` or `off_shift` with `off_shift_since`, the run's driver's report, Live Map § 1.2.1); `source: "timetable"` = placed by the timetable along the stops
  (on the way = at the first stop). Show the map note "Buses are placed by the timetable until the Driver app sends their
  location" only when some bus has `source: "timetable"`. Label: plate (Plates layer), `driver_name` (Drivers layer). Click a
  bus → drawer (`key`).

---

## 3. Trip drawer

`GET /live_views/:id/runs/:key` — `key` from a row / attention item / bus (URL-encode the `|`). 404 when the run is not one of
the view's runs today.

Returns the row (§ 2.4) plus:

```json
{ "client": { "id": 1, "name": "Google Asia Pacific" },
  "vehicle": { "id": 13, "plate": "SG2002B", "make": "Toyota", "model": "Hiace", "ownership": "own" },
  "driver": { "kind": "own", "id": 6, "name": "Ben", "phone": "+6591110002" },
  "pax": 12,
  "when": { "started_minutes_ago": 35 },
  "stops": [ { "number": 1, "name": "Changi Business Park", "address": "1 Changi Business Park", "time": "08:30", "lat": 1.334, "lng": 103.962 } ],
  "position": { "lat": 1.30, "lng": 103.85, "source": "gps", "recorded_at": "…", "device_status": "moving", "location_off": null,
                "off_shift_since": null, "heading": 90 } }
```

- `when`: `started_minutes_ago` while running ("Started 35 min ago"), `due_minutes_ago` when `not_started` ("Due 12 min ago",
  V8-A2), `starts_in_minutes` before the start ("Starts in 45 min"), `{}` otherwise.
- Rows: Client, Trip Type (`kind_name`), Route (when ≠ title), Site, Vehicle ("plate · make model"), Driver, Driver Mobile, Passengers.
- `stops[].time`: the stop's planned time; the first / last fall back to the run's start / end.
- **Open in Scheduler**: Scheduler on `date` with the run `key` selected. Switching tabs closes the drawer.
