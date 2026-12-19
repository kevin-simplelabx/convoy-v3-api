# Dry Runs — API Guide

**Plan & Dispatch › Dry Runs** (under Records, after Trip History) lists every dry run and what the driver collected, and
lets the office put it to use on the original trip. Dry runs are made in the Scheduler (Create Dry Run,
[scheduler.md § 5.8](scheduler.md#58-create-dry-run-v4-d1)) or in New Trip > Dry Run ([trips.md](trips.md#dry-runs-v4-d1));
the driver does them in the Convoy Driver app ([driver/driving.md § 15](../driver/driving.md)). Conventions are in
[README.md](../README.md); paths start with `/api/v1`. Every company user reads the page; a Convoy Admin sees the company's
dry runs read only (the "use" calls answer `403`).

**`:id` is the dry run's own id** (`id` of a list row), not the trip's id. A row also carries `trip_id` (the Dry Run trip),
`occurrence_id` and `date`, which is what **Open Scheduler** needs (go to that date, select the run).

## Contents

1. [The list](#1-the-list)
2. [A dry run's record](#2-a-dry-runs-record)
3. [Use on the original trip](#3-use-on-the-original-trip)
4. [Export CSV and Download Photos](#4-export-csv-and-download-photos)
5. [The bell](#5-the-bell)
6. [Front-end only](#6-front-end-only)

---

## 1. The list

`GET /dry_runs?tab=&q=&page=` — newest first (by run start), paged (`meta.page / limit / count / pages`).

| Param | Values |
| --- | --- |
| `tab` | `all` (default), `upcoming`, `due_soon`, `done`, `overdue` |
| `q` | text: the dry run's title, the original trip's title, a Trip ID (`TID123`), the bus plate, the driver |

`meta.counts` = `{ all, upcoming, due_soon, done, overdue }` for the tab labels. Counts ignore `q`.

A dry run is in **one** status:

| `status` | When |
| --- | --- |
| `done` | The driver sent it to the office (`done_at`) |
| `cancelled` | Its run was cancelled and nothing came back. Only under `all` (no tab) |
| `overdue` | The deadline (`due_at`; with none, the end of the run) has passed and nothing came back |
| `due_soon` | That time is within 3 days |
| `upcoming` | Later |

```json
{ "data": [
    { "id": 12, "trip_id": 884, "occurrence_id": 5120, "date": "2026-12-16", "start_time": "10:30", "due_at": "2026-12-17T18:00:00+08:00",
      "trip_code": "TID104522", "title": "Dry Run: East Coast to Changi Business Park",
      "source_trip": { "id": 301, "title": "East Coast to Changi Business Park", "kind": "corporate_shuttle", "trip_code": "TID103716", "deleted": false },
      "stops_count": 3, "goal": "learn", "goal_name": "Learn the Route",
      "vehicle": { "id": 4, "plate": "PD997M" }, "driver_name": "Eric Pang",
      "status": "due_soon", "status_name": "Due Soon",
      "photos": { "taken": 2, "asked": 3 }, "done_at": null, "results_updated_at": null } ],
  "meta": { "page": 1, "limit": 25, "count": 1, "pages": 1, "tab": "all",
            "counts": { "all": 4, "upcoming": 1, "due_soon": 1, "done": 1, "overdue": 1 } } }
```

- Row text in the prototype: date + time (+ "by <due_at>"), `source_trip.title` (else `title`), `trip_code`,
  "`stops_count` stops · Record the times / Learn the route", bus (`vehicle` null → "No vehicle yet"), `driver_name` (null → "-"),
  status badge (`status_name`; tones `upcoming` info, `due_soon` warning, `done` success, `overdue` danger), and
  "`photos.taken` of `photos.asked` photos" (`asked` 0 → "No photos asked").
- `source_trip` is `null` for a dry run made in New Trip > Dry Run, and `deleted: true` when the original trip was deleted.
- `driver_name` is whoever drove it (the driver who briefed / sent it), else the run's driver.
- Empty states: no dry runs at all → "No dry runs yet. Open a trip in the Scheduler and pick Create Dry Run, or pick Dry Run in
  New Trip."; nothing in the tab / search → "No dry runs match".
- Dry runs whose trip was deleted are not listed.

## 2. A dry run's record

`GET /dry_runs/:id` — the row above plus:

```json
{ "data": { "...the row...": "",
    "end_time": "11:30", "note": "Check where the bus can wait", "briefed_at": "2026-12-16T10:18:00+08:00",
    "drive_time": { "driven_minutes": 59, "planned_minutes": 60, "estimated": false },
    "stops": [
      { "stop_id": 9001, "number": 1, "name": "Labrador Park MRT", "address": "Exit A",
        "planned": "10:30", "estimated": false, "arrived": "10:30", "departed": "10:32",
        "skipped": false, "diff_minutes": 0, "diff_state": "on_time", "leg_minutes": null,
        "photo_asked": true,
        "photo": { "id": 55, "url": "…", "thumb_url": "…", "name": "…", "taken_at": "…", "used_at": null, "can_use": true },
        "miss_reason": null, "note": "Wait on the left of the bus bay", "note_used_at": null, "can_use_note": true, "source_photos": 1 } ],
    "uses": { "source_gone": false, "times_kind": "end_time", "can_use_times": true, "times_used_at": null, "times_message": null } } }
```

- **Header** (prototype `kv`): Purpose `goal_name`, Date `date` + `start_time`, Deadline `due_at` (null → "None (fixed start)"),
  Vehicle, Driver, Original trip (`source_trip.title` + `trip_code`; null → "None (made in New Trip)"; `deleted` → "No longer in the
  Scheduler"), Done `done_at` (null → "Not yet"), Drive time. The driver's note is `note`.
- **Drive time**: `driven_minutes` = last driven arrival − first driven arrival, `planned_minutes` the same on the plan (`estimated`
  adds ", estimated"). `driven_minutes` is `null` until the first and last stop both have a time.
- **Planned** (`planned`, "HH:MM"): the stops' own times when **every** stop has one (School Run, Ad Hoc with stop times), moved so
  the first stop is the run's start; else the run's start to end shared evenly over the stops (`estimated: true` → show "(est.)").
  Only real stops are listed, not waypoints.
- **Driven**: `arrived` / `departed` ("HH:MM", null when the driver never reached the stop), `skipped`. `diff_minutes` = arrived −
  planned; `diff_state` `on_time` (within 2 min, green) / `late` (orange) / `early` (teal), null without a driven time.
  `leg_minutes` = minutes from the stop before.
- **Photo**: one per stop (a retake replaced it). `can_use` = the original trip still has that stop and the photo is not used yet;
  `used_at` set → show **Used**. `source_photos` = how many photos the original stop has (3 → the oldest goes when you use one).
  `miss_reason` (`nosafe`, `blocked`, `other`): why no photo was taken ("No safe place to stop" / "Blocked" / "Other"); null once a
  photo exists.
- **Note**: `note_used_at` set → **Copied**; `can_use_note` = a note exists, not copied, and the original stop still exists.
- **Waiting** (no `done_at`): show "Nothing back from the driver yet, and the time has passed." for `overdue`, else "Results show here
  once the driver finishes the dry run in the Driver app." Photos and notes that already arrived are in `stops` even before that.
- Results can arrive after Send to the Office: `results_updated_at` is set (show "Updated <time>"); the record always shows the latest.
- `uses` — the three buttons:
  - `times_kind` `school_run` → "Use These Times on the School Run" (sets every stop time from the first pick-up, as driven);
    `end_time` → "Use This Drive Time on the Trip" (end time = start + `driven_minutes`); `shuttle` → no button, show `times_message`
    ("A shuttle timetable is changed in the trip form") once done. `null` when the original trip is gone (`source_gone: true`).
  - `can_use_times`: the original trip exists, it is not a shuttle and the drive time is known. `times_used_at` → show **Used** (it can
    still be used again after the trip changed).
- **Open Scheduler**: use `date`, `trip_id` / `occurrence_id` of the row; show it only when `source_gone` is false.

## 3. Use on the original trip

Each call changes the **original trip** through the normal trip save (validated, audited, the Scheduler's runs follow) and answers
`200` with the refreshed record (same body as § 2). Needs the same right as editing a trip.

| Call | Does |
| --- | --- |
| `POST /dry_runs/:id/photos/:photo_id/use` | **Use as Stop Photo**: the photo becomes the original stop's **first** photo; at most 3 stay (the oldest goes). `photo_id` = `stops[].photo.id` |
| `POST /dry_runs/:id/stops/:stop_id/use_note` | **Copy to Stop Note**: the driver's note is added on a new line to the original stop's driver note. `stop_id` = `stops[].stop_id`. A stop with no driver note (or one the driver recorded nothing for) is `422` "This stop has no note", code `invalid` |
| `POST /dry_runs/:id/use_times` | School Run: every stop that has a driven time takes it, counted from the first pick-up (the first keeps its time); the trip's start / end follow its first / last stop. Other trips: `end_time` = start + `driven_minutes` (an Ad Hoc trip with stop times also moves its last stop's time) |

### Check the times first (V5-B2)

The dialog **Check the Stop Times** (School Run) / **Check the End Time** (other kinds) opens before `use_times`, and `use_times` saves what the admin typed. Nothing changes until it is sent.

- Prefill from the record: per `stops[]` `current` (the original stop's time now; the first stop falls back to the trip's start; `null` = none), `driven` (as `arrived`) and `prefill` (the original's first stop time + the driven gaps; `null` when not driven). **−5 min / +5 min** and **Dry Run Times** are done on the FE. For other kinds `uses.end_time` = `{ start, current, prefill }` (start read only; `prefill` = start + `driven_minutes`); it is `null` for School Run / shuttle.
- Body (all optional; no body = the driven times as before):
  - School Run: `stop_times: [{ "stop_id": <stops[].stop_id>, "time": "HH:MM" }]` — **every** point, plain `HH:MM`, each the same or later than the one before (no past midnight). The trip's start / end become the first / last point. Error `422` code `stop_times`: "Every stop needs a time, and each stop must be the same or later than the one before."
  - Other kinds: `end_time: "HH:MM"` — after the trip's start. Error `422` code `end_time`: "The end time must be after the start (HH:MM)."
  - A shuttle still answers `422` `shuttle`.
- `uses.times_used_at` is set after the call (show **Used**).

Each photo and note can be used once. Undo on the Scheduler page takes a use back (it is a normal trip change); the dry run keeps
saying Used / Copied.

Errors (`{ error: { code, message } }`, `422` unless noted):

| `code` | When |
| --- | --- |
| `source_gone` | The original trip is deleted, or (photo / note) that stop was removed from it, or the dry run was made in New Trip |
| `already_used` | That photo / note was already used |
| `shuttle` | `use_times` on a shuttle: "A shuttle timetable is changed in the trip form" |
| (no code) | "No drive time yet…" (first or last stop not driven); "This stop has no note"; the trip save refused it (for example "Stop times must not go back" when the new end is earlier than a stop's time) |
| `403` | Convoy Admin |
| `404` | Unknown dry run / photo / stop, or another company's |

## 4. Export CSV and Download Photos

- `GET /dry_runs/:id/export.csv` — `text/csv`, one row per stop: `Stop, Name, Planned, Driven, Difference, Photo asked, Photos,
  Driver note`. Planned has " (est.)" when estimated; Difference is "+5 min" / "-1 min"; Photos is the file name used in the zip.
  File name `Dry run 2026-12-16 <original trip>.csv` (`Content-Disposition`). A cell that starts with `=`, `+`, `-` or `@`
  (driver text) is prefixed with `'` so a spreadsheet keeps it as text.
- `GET /dry_runs/:id/photos.zip` — `application/zip`, every photo named `Stop n - <stop name>.jpg` (n = `number`; the extension is the
  file's own). `422` `no_photos` when the driver sent none yet (hide Download Photos when `photos.taken` is 0).

Both are plain downloads: fetch with the Bearer token and save the response (a browser `<a href>` cannot send the header).

## 5. The bell

`GET /trip_notifications` ([trips.md](trips.md#trips-section-start-trip-early-v3-g3)) now also lists **dry run results** in the Trips
section, with `kind: "dry_run_results"`, when a driver has sent a dry run to the office in the last 14 days; a note or photo that arrives
**after** sending moves it up again and makes it unseen. They share `meta.unseen_count` and `PATCH /trip_notifications/seen` with the
Started Early items; the list is one list, newest first (`occurred_at`).

```json
{ "id": "dry_run-12", "kind": "dry_run_results", "message": "Dry run | East Coast to Changi Business Park",
  "detail": "Eric Pang. Dry run done: 2 of 3 photos, 2 notes. Open Dry Runs to use the results",
  "driver_name": "Eric Pang", "photos_taken": 2, "photos_asked": 3, "notes_count": 2, "updated_after_sent": false,
  "occurred_at": "2026-12-16T11:40:00+08:00", "unseen": true, "dry_run_id": 12, "trip_id": 884 }
```

Click → open Dry Runs on that record (`dry_run_id`). Same permission as the bell's other Trips items (Ops Control: `vehicles` or `plans`).

## 6. Front-end only

- Tab labels `All (4)`, `Upcoming (1)` … come from `meta.counts`; the search box sends `q` (debounce).
- Tone of `diff_minutes` and the "Photo asked" tag, the "Sample" tag of the prototype (not built: results are always real), and the
  **Used** / **Copied** labels are drawn from the fields above.
- The prototype's per-photo download button is the zip (`photos.zip`), or open `photo.url`.
