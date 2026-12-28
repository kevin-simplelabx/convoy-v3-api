# Driver app — My Vehicle Today, Switch Vehicle, Vehicle History

The office gives each driver a bus for the day (Edit Vehicle › Default Driver, from a date and now also a time of day).
When the driver moves to another bus during the day (for example from 06:30), Drive shows the Switch Vehicle card;
before taking the bus over the driver does the handover inspection: six photos (marked up where something is wrong)
and the declaration. The runs already follow the office's plan; the handover is the record.
Conventions: [README.md](README.md). Paths start with `/api/v1`. Needs a picked company. Files as `multipart/form-data`.

## Contents

1. [My Vehicle Today](#1-my-vehicle-today-get-drivervehicle)
2. [The Switch Vehicle card on Drive](#2-the-switch-vehicle-card-on-drive)
3. [Handover inspection](#3-handover-inspection-post-drivervehiclehandovers)
4. [Vehicle History](#4-vehicle-history-get-drivervehiclehistory)
5. [A vehicle assigned in Convoy OS](#5-a-vehicle-assigned-in-convoy-os)

---

## 1. My Vehicle Today: `GET /driver/vehicle`

```json
{ "data": {
  "current": { "id": 7, "plate": "PC8812K", "name": "Toyota Coaster", "seats": 29, "fuel": "diesel", "photo": { "url": "...", "thumb_url": "..." },
               "since": "2026-10-01", "since_time": null },
  "switches": [ { "vehicle": { "id": 9, "plate": "PC1234X", "name": "Toyota Coaster", "seats": 29, "fuel": "hybrid", "photo": null, "since": null, "since_time": null },
                  "starts_at": "2026-11-03T06:30:00+08:00", "handover_done": false } ],
  "handovers": [ { "id": 3, "at": "...", "vehicle": { "id": 9, "plate": "PC1234X" }, "photos": ["..."], "highlights": [] } ]
} }
```

- `current`: the bus the driver is on **now** (also the plate in the Drive header), or null ("None planned").
  `since` / `since_time`: "Assigned to you from 06:30 today" (`since_time` null = from the start of that day). Managed
  drivers: their operator's bus (`since` null). `fuel` (Fuel row): `diesel` Diesel, `petrol` Petrol, `electric`
  Electric, `hybrid` Hybrid, or null (not entered on the bus in Convoy OS: hide the row). Same on `switches[].vehicle`.
- `switches`: buses the driver takes over later today or tomorrow (Switch Vehicle row: "PC1234X at 06:30", "Handover
  inspection needed" until `handover_done`).
- `handovers`: today's handovers (My Vehicle Today shows their photos and time).

## 2. The Switch Vehicle card on Drive

[`GET /driver/runs`](runs.md#1-drive-the-days-runs-get-driverruns) has `meta.vehicle_switches` for the days asked:

```json
{ "meta": { "from": "2026-11-03", "to": "2026-11-03",
            "vehicle_switches": [ { "starts_at": "2026-11-03T06:30:00+08:00", "vehicle": { "id": 9, "plate": "PC1234X" }, "handover_done": false } ] } }
```

Place the card among the trip cards by `starts_at`. Each run card's `vehicle` already shows the bus for that run.

## 3. Handover inspection: `POST /driver/vehicle/handovers`

Multipart:

| Field | |
| --- | --- |
| `client_id` | a UUID made by the app (sending it again answers the same handover, `meta.replayed: true`) |
| `vehicle_id` | the bus taken over: `current` or one of `switches` |
| `photos[front]`, `photos[left]`, `photos[right]`, `photos[back]`, `photos[odometer]`, `photos[inside]` | the six photos (all required) |
| `marked[<side>]` | the marked-up copy of a photo (optional) |
| `marks[<side>]` | the shapes drawn on it, JSON (optional): e.g. `[{"kind":"circle","x":120,"y":200,"r":30}]` in 400 × 300 photo units |
| `highlights[0][photo]`, `highlights[0][marked]`, `highlights[0][marks]`, `highlights[1][…]` … | "Anything to Highlight?" (optional): up to 10 extra photos (a scratch, a warning light), each with its marked-up copy and shapes like `marked` / `marks`. Number them 0, 1, 2… in the order shown; a photo removed in the app is simply not sent |
| `declaration` | `true`: "I have checked the vehicle…" (required) |
| `at` | when it was done (ISO 8601; default now) |
| `note` | "Note for the office" under the highlights, optional ("Scratch on the rear bumper") |

→ `201` the handover: `{ id, at, declared_at, note, vehicle { id, plate }, photos: [{ side, label, photo, marked_photo, marks }],
highlights: [{ id, photo, marked_photo, marks }] }` (`photos` = the six sides).

- `photos[].id` is the photo's id. Marks are shapes on a **400 × 300** grid, the same as Anything to Highlight (`circle`: `x`, `y`, `r`
  or `rx` / `ry`; `path`: `d`; `color`); anything that is not an object is dropped.
- `422` code `photos_needed` with `details.missing: ["inside"]`; `declaration_needed`; `not_your_bus`; "Each highlight needs
  a photo" / "Add 10 highlight photos at most" (`details.highlights`).
- Photos and marks are kept for the office (incidents, damage claims).

### 3.1 Mark a photo up again: `PATCH /driver/vehicle/handovers/:handover_id/photos/:id`

The pencil on a taken tile (V3 I3, gap 1.6). `:id` = the photo's `id` or its `side` (`front`…`inside`). Multipart or JSON:
`marks` (the whole set of shapes; `[]` clears them, so the pencil turns off) and `marked` (the photo with the marks drawn on it,
optional). → `200` the handover (as § 3). Only your own handovers (`404` otherwise). The pencil is red when `marks` is not empty.

## 4. Vehicle History: `GET /driver/vehicle/history`

`?month=YYYY-MM` (default this month) → the buses driven each day and the month's handovers. A run counts once the driver
has started it in the app (`started_at` set; ended and force-ended runs included). Runs still to come, and runs the
office / the end-of-run job closed without a Start (`status: "ended"`, `started_at: null`), are not counted, so days
after today never show:

```json
{ "data": { "month": "2026-11",
            "days": [ { "date": "2026-11-03", "vehicles": [ { "id": 7, "plate": "PC8812K", "runs": 1 }, { "id": 9, "plate": "PC1234X", "runs": 4 } ] } ],
            "handovers": [ "..." ] } }
```

## 5. A vehicle assigned in Convoy OS

When the office sets the driver as a vehicle's Default Driver (Edit Vehicle › Default Driver) from **today or later**, the
driver gets a bell line `vehicle_assigned` ("Vehicle assigned: PD3318K") and a push ([notifications § 1](notifications.md)).
Nothing is sent for a removal, an entry that starts in the past, or the same entry saved again; the driver it was taken
from gets nothing new. It replaces the `vehicle_switch` line for new entries (old `vehicle_switch` lines stay in the bell).

- Bell `vehicle`: `{ id, plate, make, model, first }`. `first` is true when the driver had no default vehicle when the line
  was written: the sheet reads **Your vehicle is ready** (take-over title "You are taking over vehicle"); otherwise
  **New vehicle assigned**. The date is in `body` ("From Mon 21 Dec", "From 6:30 AM tomorrow", "From today"). The rest of the sheet (company, seats,
  photo) comes from `GET /driver/vehicle`.
- **Take Over Now** → [handover](#3-handover-inspection-post-drivervehiclehandovers) with `vehicle_id`. **Later** keeps the
  **Take Over** card on Drive.
- Take Over until done: a bus whose entry started **today** and is the driver's bus now stays in `switches` (and in
  `GET /driver/runs` › `meta.vehicle_switches`) with `handover_done: false`, even after its start time, until the
  handover is done today. Later days it is just `current`. Buses starting later today or tomorrow are in `switches` as before.
