# Driver app — Notifications and notices

The bell on Drive (red dot when unread) and the Notifications tab: what changed for the driver's trips today and
tomorrow, a bus to take over, and notices from the office — **Open** notices (a detail page) and **Acknowledge** notices
(the office needs them read; the time is recorded).
Conventions: [README.md](README.md). Paths start with `/api/v1`. The bell works **with no company picked** (a new account, or
several companies and none picked): it then holds the connection requests and the Welcome line only (§ 7); the other
lines are the picked company's. The push token (§ 5) needs no company either.
Fetch the list on app start, when the app comes to the front, and when the WebSocket says `notifications_changed`
([../websocket.md](../websocket.md)); no polling. Every new line is also sent as a **push notification** (§ 5), so a
closed app hears about it too.

## Contents

1. [The bell](#1-the-bell-get-drivernotifications)
2. [Mark as read](#2-mark-as-read)
3. [Open a notice](#3-open-a-notice-get-drivernoticesid)
4. [Acknowledge a notice](#4-acknowledge-a-notice-post-drivernoticesidacknowledge)
5. [Push notifications](#5-push-notifications)
6. [Values reference](#6-values-reference)
7. [Connection requests, Welcome, Important and Recent](#7-connection-requests)

---

## 1. The bell: `GET /driver/notifications`

The last 30 days, newest first (100 at most), and the unread count for the red dot:

```json
{ "data": [
    { "id": 41, "kind": "notice", "title": "Route change from Friday: Siglap Road side gate closed",
      "body": "St. Stephen's School closes the side gate for works. Drop off at the main gate on Siglap View. Please acknowledge.",
      "at": "2026-11-02T08:10:00+08:00", "read": false, "run": null, "vehicle": null,
      "notice": { "id": 3, "kind": "ack", "acknowledged_at": null } },
    { "id": 40, "kind": "run_assigned", "title": "New trip assigned",
      "body": "St. Stephen's AM on tomorrow, 6:45 AM. Open it to see the stops.", "at": "...", "read": true,
      "run": { "id": 812, "date": "2026-11-04", "open": true }, "vehicle": null, "notice": null },
    { "id": 38, "kind": "run_assigned", "title": "New trip assigned",
      "body": "Google Shuttle on tomorrow, 8:00 AM. Open it to see the stops.", "at": "...", "read": true,
      "run": { "id": 790, "date": "2026-11-04", "open": false }, "vehicle": null, "notice": null },
    { "id": 39, "kind": "vehicle_switch", "title": "Vehicle switch today",
      "body": "Switch to PC1234X from 6:30 AM today. Do the handover inspection before you take it.", "at": "...", "read": false,
      "run": null, "vehicle": { "id": 9, "plate": "PC1234X", "make": "Toyota", "model": "Coaster", "first": false }, "notice": null },
    { "id": 42, "kind": "vehicle_assigned", "title": "Vehicle assigned: PC1234X",
      "body": "From Mon 21 Dec. Take it over before your first trip: walk around it, check it and take the photos the app asks for.",
      "at": "...", "read": false, "run": null,
      "vehicle": { "id": 9, "plate": "PC1234X", "make": "Toyota", "model": "Coaster", "first": true }, "notice": null }
  ],
  "meta": { "unread": 2, "important": 1 } }
```

Every line also has `important` (true = the **Important** block, otherwise **Recent**) and `request` (null except on
connection requests, § 7). `meta.important` counts the Important lines (red count square; the bell's red dot shows while
`important > 0` or `unread > 0`).

Tap a line — every tap marks it read (§ 2) first:

| Line | Opens |
| --- | --- |
| `run.open: true` | Trip Details of `run.id` ([runs.md § 4](runs.md#4-trip-details-get-driverrunsid)) |
| `run.open: false` (any run kind; always for `run_unassigned` / `run_removed`) | nothing; toast "This trip is no longer assigned to you" |
| `route.changed` | **View Changes**: Plan on `route_changes[0].from` ([driving § 16](driving.md#16-route-changes-got-it-post-driverroute_changesidseen)) |
| `route.changed_now` | the card "Next stop moved" on top of the trip; **OK** marks it read ([driving § 16.3](driving.md#163-the-bell-push-and-next-stop-moved)) |
| `vehicle_switch` (`run: null`; older lines) | Switch Vehicle ([vehicle.md](vehicle.md)) |
| `vehicle_assigned` (`run: null`) | the **Your vehicle is ready** (`vehicle.first: true`) / **New vehicle assigned** sheet: plate, `make` + `model`, the date from `body`; **Take Over Now** opens the handover ([vehicle.md § 5](vehicle.md#5-a-vehicle-assigned-in-convoy-os)), **Later** closes it |
| `notice` (`run: null`) | the notice (§ 3) |
| `connection_request` | nothing to open: the card has View Company Profile, Decline and Accept (§ 7) |
| `welcome` | nothing; mark it read |

- `run.open`: `true` when Trip Details opens for this driver now — the run is still theirs, or a replacement took it
  (it shows as Replaced), cancelled runs included; `false` when it was given to another driver or is no longer planned.
  Worked out on each fetch, so every line of the same run says the same, and the old lines open again if the run
  comes back to the driver (the bell refetches on `notifications_changed`). Use it instead of looking at the run's
  newest line. Keep the `404` on Trip Details as a safety net (the run was taken between the fetch and the tap).
- Optional: show `open: false` lines dimmed.
- Lines come for trips **today and tomorrow** that have not started: a trip given to the driver, moved (new time or bus),
  cancelled or back on by the office, given to another driver (a replacement), or no longer planned. Changes further
  ahead show as New on the trip card. A cancelled trip the office moves or re-times gives no line until it is restored
  (V8-A3); the driver it has then gets `trip.restored`.
- **New recurring trip** (V7-L1): a driver who gets a recurring trip (2 or more dates at once, none held before) gets **one**
  `run_assigned` line and push for the whole series instead of one per date, also when it starts after tomorrow:
  title `New recurring trip`, body `Hotel Staff Transport. First trip Mon 28/12/2026, 06:15. Every weekday | no end date.`
  (date in the company's date format). `run` is the first trip: tapping opens it. One date of a recurring trip (This Date
  Only, a replacement) keeps the normal per-run line.
- `notice.acknowledged_at`: null on an Acknowledge notice not acknowledged yet (keep the line marked).

## 2. Mark as read

### 2.1 Mark one line read: `POST /driver/notifications/:id/read`

When a line is opened → `204`.

### 2.2 Mark all as read: `POST /driver/notifications/read_all`

→ `204`.

Acknowledge notices are not marked read by these: they stay unread until acknowledged (§ 4). Opening a notice (§ 3)
reads an Open notice's line.

## 3. Open a notice: `GET /driver/notices/:id`

The detail screen (`notice.id` from the bell). Opening it records that the driver read it.

```json
{ "data": { "id": 3, "kind": "ack", "title": "Route change from Friday: Siglap Road side gate closed",
            "summary": "St. Stephen's School closes the side gate…", "body": "From Friday the Siglap Road side gate is closed…",
            "image": { "url": "...", "thumb_url": "..." }, "image_caption": "Main gate and bay 2 (photo from the school)",
            "link": { "url": "https://simpledrive.sg/maps/sss-gate", "label": "Open the new gate map" },
            "from_name": "SimpleDrive Operations", "starts_at": "...", "ends_at": null,
            "read_at": "...", "acknowledged_at": null, "needs_ack": true } }
```

- `needs_ack: true` → show the Acknowledge button. `image`, `link` may be null.
- `404` for a notice not sent to this driver.

## 4. Acknowledge a notice: `POST /driver/notices/:id/acknowledge`

→ the notice with `acknowledged_at` (the office sees who acknowledged and when). Again is fine (the first time stays).
`422` "This notice needs no acknowledgement" on an Open notice.

## 5. Push notifications

Firebase Cloud Messaging, Android and iOS. Firebase project **`convoy-v3-transport-company`** (staging; the same project
as the Convoy App and the staging web app). Register the app's Android packages and iOS bundle ids there and upload the
APNs key (.p8) in its Cloud Messaging settings; the server sends through Firebase only. Each new bell line (§ 1, every kind) is pushed once to **every phone the
driver is signed in on** (each sign-in registers its own token), **from every company the driver works for**, not only the picked one. Nothing else is pushed.

### 5.1 Register the push token: `PUT /driver/device`

`{ device: { platform, push_token, model } }` → `204`. `platform` is `ios` or `android`; `push_token` is the FCM registration
token (up to 4096 characters); `model` (optional, up to 100 characters) is the phone, e.g. `iPhone 15`, shown to the office in Live Map
(V4-A4). A call without `model` keeps the one sent before. `PATCH` works the same; flat parameters (`{ platform, push_token }`) are accepted too.
Call it after sign-in and whenever Firebase gives a new token (`onTokenRefresh`). No company needs to be picked.

- One token per sign-in: a second call replaces it. A token another sign-in registers moves to that sign-in.
- Calls sent at the same moment (start-up and `onTokenRefresh`) are fine: they wait for each other, each answers `204`,
  and the last one wins.
- The token goes with the sign-in: **Log Out** on this phone (or Log Out of All Other Devices / a password change on
  another phone) removes it. Signing in on another phone does not (several phones may be signed in; each has its own token).
- A token Firebase answers as gone (app removed, token expired) is dropped by the server; register again on the next
  token from Firebase.
- `422` an unknown `platform` (`details`); `400` / `422` when `push_token` is missing.

### 5.2 Remove it: `DELETE /driver/device`

→ `204`. For "stop notifications on this phone" (the OS permission turned off). Sign Out removes it too.

### 5.3 The message

`notification` = the bell line's `title` and `body`. Sound:

| Lines | Android | iOS (`aps.sound`) |
| --- | --- | --- |
| `run_assigned`, `run_changed`, `time_changed`, `route.changed`, `trip.cancelled`, `trip.restored`, `run_removed`, and `notice` lines of an Acknowledge notice (`notice.kind = ack`) | `channel_id` **`trip_alerts`**, `sound` `alert_new_trip` | `alert_new_trip.caf` |
| `route.changed_now` (V9-D1) | `channel_id` **`route_alerts`**, `sound` `alert_stop_moved` | `alert_stop_moved.caf` |
| every other kind (`run_unassigned`, `vehicle_switch`, `vehicle_assigned`, Open notices, `connection_request`, `welcome`) | `sound` `default` (no channel: the default one) | `default` |

The app creates the Android channel `trip_alerts` with `res/raw/alert_new_trip` ("New trip or notice", two-note bell) and
ships `alert_new_trip.caf` in the iOS bundle; the same for `route_alerts` with `alert_stop_moved` (a sound the driver can tell from a new trip); a missing channel or file falls back to the default sound.

`data` (all values are strings; keys with no value are left out):

```json
{ "type": "driver_notification", "id": "41", "kind": "run_assigned", "company_id": "3", "membership": "driver-12",
  "run_id": "812", "run_date": "2026-11-04" }
```

| Key | Meaning |
| --- | --- |
| `type` | always `driver_notification` |
| `id` | the bell line (`GET /driver/notifications` → `data[].id`) |
| `kind` | as § 6 |
| `company_id`, `membership` | the company of the line; `membership` is the key for Switch Company ([auth § 4.1](auth.md#91-switch-company-patch-driversession)) |
| `run_id`, `run_date` | run lines (`run_*`, `time_changed`, `route.changed`, `route.changed_now`, `trip.*` kinds) |
| `trip_id`, `at`, `by` | `trip.cancelled` / `trip.restored` (V8-A3): `trip_id` = the run id (same as `run_id`), `at` = when the office cancelled / restored it (ISO 8601), `by` = the office user's name, `Client` when the client cancelled, left out when unknown. Never the reason or a fee |
| `route_change_id`, `route_change_from` | `route.changed`, `route.changed_now` (V9-D1): the first change of the line and its first day (View Changes opens Plan on it) |
| `notice_id` | `notice` lines |
| `vehicle_id` | `vehicle_switch` and `vehicle_assigned` lines |

**Tap** (app opened from the push):
1. (Not for `connection_request`: see § 7.) If `membership` is not the current one (`GET /driver/session` → `current`), Switch Company to it first
   (`PATCH /driver/session { membership }`). A membership no longer active answers `422` (or `404`): just open the bell.
2. Fetch the bell (§ 1) and open line `id` as a tap on it there (mark read, then open by `run.open` / kind). If the
   line is not in the list any more, open the bell.

**In the foreground** the WebSocket already refreshes the bell (`notifications_changed`); show the push as a banner or
not, as the app prefers.

## 6. Values reference

| Field | Values |
| --- | --- |
| `kind` | `run_assigned`, `run_changed` ("Trip changed"; "Bus change" = the office sent a Bus Change Notice about a run further ahead (V4-E1), `vehicle` = the new bus; several changes sent together are one line, title "2 bus changes", `body` one change per line (at most 5, then "and N more"), `run` = the earliest; "Passenger change" = a parent set today's afternoon Bus Not Required after their child asked, School Bus), `time_changed` (V5-A2: the office moved one run for its date only, any date in the horizon; title "Time changed: Thu 24 Dec", body "<trip> now starts at 12:15 instead of 13:00." + " Why: <note>" when the office had saved one; `run` opens Trip Details), `route.changed` (V9-R3: the office changed the route, its times, stops or students from a date; title "<trip> changes from Mon 4 Jan", body "Start 7:10 AM (was 7:15 AM). 1 new student, 1 stop moved."; the evening before, when not seen: "Changes start tomorrow"; several at once: "2 route changes"; `run` = the first run with the change; `route_changes` `[{ id, from, seen_at }]`), `route.changed_now` (V9-D1: a point still ahead moved, is new or has a new time while the bus is on the way: "Next stop moved", "Point 5 moved", "Next stop, new time"; `stops`), `run_unassigned`, `trip.cancelled` (V8-A3, was `run_cancelled`: "Trip cancelled", "<trip> today, 08:30 was cancelled."), `trip.restored` (V8-A3, was `run_changed` "Trip back on": "<trip> today, 08:30 is back on."), `run_removed`, `vehicle_switch` (older lines), `vehicle_assigned`, `notice`, `connection_request`, `welcome` |
| `request.state` | `pending`, `accepted`, `declined`, `expired` |
| `notice.kind` | `ack` (Acknowledge), `view` (Open) |

## 7. Connection requests

A company invites a driver by mobile number (Drivers › Invite, or Resend). The driver sees it on the bell at once, even when
no company is picked and before any trip exists, and is **pushed** like any other line (a driver with no account yet sees
it after the first sign-in with that number). The prototype shows the card in Notifications and on the setup screen after
the first sign-in; the same bell data feeds both.

```json
{ "id": 52, "kind": "connection_request", "title": "Connection request",
  "body": "Kevin Wang from Island Coaches wants to connect with you as a driver.",
  "at": "2026-11-30T10:00:00+08:00", "read": false, "important": true, "run": null, "vehicle": null, "notice": null,
  "request": { "key": "driver-12", "state": "pending",
               "company": { "id": 5, "name": "Island Coaches", "display_name": "Island Coaches", "logo": null, "verified": false },
               "requested_by": "Kevin Wang", "sent_at": "2026-11-30T10:00:00+08:00", "expires_at": "2026-12-02T10:00:00+08:00",
               "answered_at": null } }
```

- **Card** (`important: true`, `state: "pending"`): label "Connection Request" with the time (`at`), company name with the
  **Verified** / **Unverified** badge (`company.verified`), "Requester: `requested_by`" (null when the company did not name
  a user: hide the line), **View Company Profile** (`GET /driver/companies/<request.key>`, [auth § 10.5](auth.md#105-company-profile-get-drivercompanieskey)),
  the grey box "By accepting, you'll be connected to <company> as a driver. You can disconnect at any time from your profile.
  You have **47h 58m** left to accept this request." (count down from `expires_at` on the phone), then **Decline** /
  **Accept** ([auth § 10.2, § 10.3](auth.md#102-accept-an-invitation-post-drivercompanieskeyaccept)). `request.key` is the
  membership key those two calls take.
- **Expiry**: a request not answered within **48 hours** of `sent_at` is declined by the server (job every 5 minutes; an
  answer after `expires_at` is refused with `422` "has expired"). The line moves to Recent with `request.state: "expired"` and
  the body "This request was automatically declined after 48 hours without response." The company sees it as Expired
  (Drivers › Declined tab, `expired: true`) and may send a new request. Once `expires_at` has passed the bell already
  answers `state: "expired"` and `important: false`, before the job has run.
- **Answered**: the same line stays, now `important: false`, `read: true`, with the body "You accepted. You are now connected
  as a driver for <company>. Your trips will show on Drive once they assign you." or "You declined this request."; `request.state` is
  `accepted` / `declined`, `answered_at` when. Refetch the bell after the call (and on `notifications_changed`).
- A **resend** from the company replaces the line (a fresh 48 hours, the line is new and unread again).
- A driver can accept more than one company; the first stays the main one.
- **Welcome** (`kind: "welcome"`, `company: null`, in Recent): one line per account, created when the account is made
  (title "Welcome to Convoy"). Mark it read like any line.

**Important / Recent split.** `important: true` = a pending request, an Acknowledge notice not acknowledged yet, a `route.changed` line without
Got It while its first day is still ahead for this driver (reading it is not enough), or a `route.changed_now` line not read yet; everything
else is Recent (newest first, `read` = the red dot, **Mark all as read** = `POST /driver/notifications/read_all`, which leaves
unanswered requests and unacknowledged notices unread). The local "App permission required" card is not a server line: the
app adds it to Important itself while a phone permission is off.

**Push for a request** (§ 5): `data.kind: "connection_request"`, `membership` = `request.key` (a pending record cannot be
picked, so **do not call Switch Company** for this kind: open the bell on that line). `data.company_id` is the inviting company.
A Welcome has no `membership` or `company_id`.
