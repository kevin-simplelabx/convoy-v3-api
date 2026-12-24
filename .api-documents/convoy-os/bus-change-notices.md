# Bus Change Notices — API Guide

**Plan & Dispatch › Bus Change Notices (n)** (under the Dispatch sub header) lists every notice about a bus change on a
fixed (recurring) trip, and lets the office send the pending ones. Notices are made by a Scheduler move
([scheduler.md § 3](scheduler.md#3-drag-and-drop)) and by a Plan apply or approval (V4-F3, `source: "plan"`, `fleet_plan_draft_id`,
message ending "Changed in Plan"; a School Bus route notice has `trip_id: null` and `school_route_id`; [plan.md § 9.2](plan.md#92-telling-drivers-riders-and-parents)).
Conventions are in [README.md](../README.md); paths start with `/api/v1`. Every company user reads the page; a Convoy Admin
sees the list read only (`meta.can_act: false`, the POSTs answer `403`).

## Contents

1. [The rule](#1-the-rule)
2. [Who is told and how](#2-who-is-told-and-how)
3. [The list](#3-the-list)
4. [Send, Delay To and Don't Send](#4-send-delay-to-and-dont-send)
5. [The bell](#5-the-bell)
6. [Front-end only](#6-front-end-only)

---

## 1. The rule

Counted to the start of the **first changed run** (prototype `Convoy.plan.notice` / `sendLater` / `sendHours`):

| Hours before | `window` | Choices (`notice`), default first |
| --- | --- | --- |
| under 1 h | `soon` | `send_now`, `dont_send` ("This trip starts in 45 minutes. Send now?"). Anything else answers `422` |
| 1 h – 7 days (both included) | `ask` | `send_later` (+ `send_at`), `send_now`, `keep_pending`, `dont_send`. When no full hour is left for Send Later, the default is `keep_pending` |
| over 7 days | `opt` | Nothing unless **Notify … now** (`notify_now: true`, off by default); then sent at once |
| — | `none` | No notice: one-off trips, dry runs, School Bus routes moved in the Scheduler, a drop on the same bus, a drop on Unassigned |

Boundaries: 59 min = `soon`, exactly 1 h = `ask`, exactly 7 days = `ask`, 7 days + 1 min = `opt`.

**Send Later** goes out on a full hour only. The first hour offered is the next one 15 minutes or more away (10:40 → 11:00,
10:45 → 11:00, 10:50 → 12:00); the last is 1 hour before the trip, at most 14 days after the first. `send_at` is ISO 8601 with
its offset; left out = the first hour. **Keep Pending** (`send_at: null`) waits for someone to send it, and Convoy sends it by
itself 1 hour before the trip.

The window and texts come from `GET /occurrences/:id/move_preview` → `data.notice` ([scheduler.md § 3.1](scheduler.md#31-before-the-dialog-get-occurrencesidmove_previewvehicle_id)):

```json
{ "notice": { "window": "ask", "hours": 74.5, "first_run_at": "2026-11-19T07:30:00.000+08:00",
              "audience": ["driver", "riders", "client"], "audience_text": "Driver, riders and client", "no_fixed_bus": false,
              "auto_send_at": "2026-11-19T06:30:00.000+08:00",
              "send_later_default": "2026-11-16T06:00:00.000+08:00", "send_hours": ["2026-11-16T06:00:00.000+08:00", "…"],
              "messages": { "one": "MBC Campus Shuttle on 19/11/2026 07:30: now on PD5126A (was PC8841T). Changed in the Scheduler",
                            "later": "MBC Campus Shuttle from 19/11/2026 07:30: now on PD5126A (was PC8841T). Changed in the Scheduler" } } }
```

`send_hours` is empty outside `ask`. `{ "window": "none" }` alone when there is no notice. The dialog wording is built by the front-end.

**Moved again before it was sent:** the older notice is closed (`changed_again`) and the new one keeps the first bus as "was"
(A → B → C says "was A"). Moved back to the first bus: closed as `moved_back`, no new notice (`meta.notice: null`).

## 2. Who is told and how

| Trip | `audience` |
| --- | --- |
| Corporate Shuttle | `driver`, `riders`, `client` |
| School Run | `driver`, `parents`, `client` |
| Other recurring trips | `driver`, `client` |
| School Bus route (Plan, V4-F3) | `driver`, `parents` |
| No Fixed Bus (any kind) | `driver`, `client` (riders are never told) |

**One message per person per send time.** Notices that go out together (the hourly Send Later / automatic job, Send N Selected,
a Plan apply) are merged for each driver and rider: title "3 bus changes", one line per change, earliest first, at most 5 then
"and N more"; it opens the earliest run. One notice alone keeps its own title and text.

Delivery when a notice is sent (`sent` or `auto`):

- **Driver:** a bell line in the Convoy Driver app (`kind: "run_changed"`, title "Bus change") + push, to each driver of the moved
  runs on the first date. Not sent when the move was made while that run was today / tomorrow and not started: the driver was
  already told by the normal "Trip changed / New trip assigned" line at the time of the move. `drivers_told` = how many.
- **Riders** (Corporate Shuttle): a Convoy App alert `kind: "bus_change_notice"` + push to riders with a live link whose Alert
  Settings for the route are on, with Bus Change ticked for a moved timing (and that weekday, for one date), while alerts are not
  paused. `accounts_told` = how many. The Convoy App's own "Different bus" alert (1 hour before the rider's stop) is then not sent
  for that run.
- **Parents** (School Run) and **client**: recorded only (no channel yet). They still see the new bus in their apps.

Before sending, Convoy checks the moved runs: when none is still on the new bus the notice is closed as `not_sent` with
`closed_reason: "changed_again"`; when they are all over / cancelled, `closed_reason: "run_over"`. Nobody is told then.

**A deleted trip's notices** are left out everywhere: the list, its `counts`, `pending_total`, and the bell (`GET /trip_notifications`).
A pending one is never sent (its runs are gone; it is closed as `run_over` when due). Nothing to delete by hand.

## 3. The list

`GET /bus_change_notices?tab=&sent_by=&source=&window=&q=&page=` — paged (`meta.page / limit / count / pages`). Soonest first
(on `all`, the ones to send on top); `window=past` newest first.

| Param | Values |
| --- | --- |
| `tab` | `to_send` (default: Send Later and Keep Pending), `sent`, `not_sent`, `all` |
| `sent_by` | On `sent` only: `admin` (Send Now, Send, Send Later), `automatic` (Keep Pending sent by Convoy). Blank = both |
| `source` | `all` (default), `plan`, `scheduler` |
| `window` | Trip date: `all` (default), `today`, `next_2_days`, `next_7_days`, `past` (first run already started) |
| `q` | words in the trip name, the message or who is told |

`meta`: `tab`, `sent_by`, `source`, `window` (as applied), `counts { to_send, sent, not_sent, all }` (under the source / window / q
filters, for the tabs), `pending_total` (every pending notice: the menu badge **(n)**, Not Sent not counted), `total` (every notice,
no filter at all: `0` = show "No notices yet", `total > 0` with no rows = "No notices match"), `can_act`.

Row:

```json
{ "id": 12, "source": "scheduler", "status": "pending", "closed_reason": null,
  "trip_id": 81, "trip_kind": "corporate_shuttle", "school_route_id": null, "fleet_plan_draft_id": null,
  "scope": "one", "effective_from": "2026-11-19", "first_run_at": "2026-11-19T07:30:00.000+08:00",
  "occurrence_ids": [5531], "occurrence_date": "2026-11-19",
  "from_vehicle": { "id": 3, "plate": "PC8841T" }, "to_vehicle": { "id": 9, "plate": "PD5126A" },
  "audience": ["driver", "riders", "client"], "audience_text": "Driver, riders and client",
  "title": "MBC Campus Shuttle", "message": "MBC Campus Shuttle on 19/11/2026 07:30: now on PD5126A (was PC8841T). Changed in the Scheduler",
  "created_by": { "id": 2, "name": "Ops" }, "created_at": "…", "decided_by": null, "decided_by_name": null, "decided_at": null, "sent_at": null,
  "drivers_told": 0, "accounts_told": 0, "minutes_left": 4470, "send_at": null, "auto_send_at": "2026-11-19T06:30:00.000+08:00", "urgent": false,
  "can_send": true, "send_later_default": "2026-11-16T06:00:00.000+08:00" }
```

- `scope`: `one` (Just this date: "on") or `later` (From this date on: "from").
- `status`: `pending` (To Send), `sent` (By Admin), `auto` (Automatic), `not_sent`. `closed_reason`: `changed_again` | `moved_back` | `run_over` (closed by Convoy).
- `send_at`: the Goes Out hour; `null` on a pending row = Keep Pending (`auto_send_at` then says when Convoy sends it).
- `can_send`: show the tick box / Send Now (pending, or Don't Send while the trip has not started).
- `send_later_default`: first hour of the Goes Out picker (`null` = only Send Now). Hours run on to 1 hour before `first_run_at`, at most 14 days.
- `decided_by_name`: who sent / dropped it; `"Convoy (automatic)"` for `auto` and for rows closed by Convoy; `null` while pending.
- `minutes_left`: to the first changed run (`null` once it has started). `auto_send_at`: Keep Pending only.
- `urgent`: pending and the trip is under 6 hours away (orange edge).
- **Open Scheduler** from a row: go to `occurrence_date`, select `occurrence_ids[0]`.

Empty list text: "No notices waiting to be sent." on To Send, else "No notices match these filters." (front-end).

## 4. Send, Delay To and Don't Send

| Action | Call | Answer |
| --- | --- | --- |
| Send Now (row), Send N Selected, Send in the bell | `POST /bus_change_notices/send { "ids": [12, 13] }` (at most 200) | `data`: the rows sent; `meta { sent_count, skipped: [ids] }` — skipped = already sent, closed by Convoy, over or unknown. Takes To Send and Not Sent (until the trip starts) |
| Goes Out picker, Delay To, Keep Pending | `POST /bus_change_notices/delay { "ids": [12, 13], "send_at": "2026-11-16T12:00:00+08:00" }` (`send_at: null` = Keep Pending; the key is required) | `data`: the rows changed (a Not Sent row is pending again); `meta { delayed_count, skipped }`. `422` when the hour is off the hour, past, or less than 1 hour before the **earliest** trip picked; also for Keep Pending once that trip is under 1 hour away (only Send Now is left) |
| Don't Send | `POST /bus_change_notices/:id/drop` | `data`: the row (`status: "not_sent"`, `decided_by`); `422` `code: "not_pending"` when it was already decided |

Safe against double sends: two people (or the job) sending the same notice tell people once.

## 5. The bell

`GET /trip_notifications` ([trips.md](trips.md) bell, Ops Control permission) also returns:

| `kind` | When | Extra fields |
| --- | --- | --- |
| `bus_change_pending` | Every pending notice ("Bus Changes to Tell"): `message` "Bus Changes to Tell \| <trip>", `detail` = message, who to tell, time left, then "Goes out <date> HH:MM" or "Convoy sends it by itself at HH:MM". `occurred_at` = when it was made | `bus_change_notice_id`, `trip_id`, `source`, `first_run_at`, `minutes_left`, `send_at`, `auto_send_at`, `urgent` |
| `bus_change_auto` | Sent by Convoy in the last 14 days ("Sent automatically: <trip>"). `occurred_at` = `sent_at` | same |

`meta.bus_changes_pending` = pending count. Both count in `meta.unseen_count` (made / sent after the user last opened the bell).
**Send** on a bell item = `POST /bus_change_notices/send { ids: [bus_change_notice_id] }`; clicking the item opens this page.

## 6. Front-end only

- The move and Apply dialogs' choice list, the day / hour picker, the Notify Now tick and their texts (`pnSendV`, `pnHourV`).
- Drawer No Fixed Bus hint text.
- The prototype's `plan.ntf` config list is replaced by this API (no `cfg.plan.ntf` writes).
