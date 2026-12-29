# Convoy App — Child Login and child mode

An older child signs in on **their own phone** by scanning a code on a parent's phone, and then sees only their own bus
(child mode). No account, mobile or password on the child's phone. Parent side: [household § 10](household.md#10-child-login).
Conventions: [README.md](README.md). Paths start with `/api/v1/app`.
Screens: V2 `Convoy App.dc.html` (`v.scan` Child Sign-In, `v.kidLogin`, child mode `kidMode`: `v.kidHome`, `v.kidStops`,
`v.kidAcct`, `v.kidPass`, `v.kidLive`). Notes `changes/2026-11-28-app-child-sign-in.md`, `2026-11-28-app-child-account.md`.

**Built (30/11/2026):** task D2 = Child Sign-In, the child session, the boarding pass key, the WebSocket ticket; task D3a =
Home, My Stops, Account, notifications + push (§ 8–12); task D3b + B10 = Ask My Parent (§ 13), Watch Live (§ 14) and the
bus crew's scan of the pass (§ 5, Driver app [runs.md](../driver/runs.md) / [driving.md § 6.1](../driver/driving.md)).

## Contents

1. [The rules](#1-the-rules)
2. [Child Sign-In: `POST /app/child/session`](#2-child-sign-in-post-appchildsession)
3. [The child token](#3-the-child-token)
4. [App start: `GET /app/child/session`](#4-app-start-get-appchildsession)
5. [Boarding pass key](#5-boarding-pass-key)
6. [WebSocket: `POST /app/child/cable_ticket`](#6-websocket-post-appchildcable_ticket)
7. [Security notes for the app](#7-security-notes-for-the-app)
8. [Which bus the child sees (next leg)](#8-which-bus-the-child-sees-next-leg)
9. [Home: `GET /app/child/home`](#9-home-get-appchildhome)
10. [My Stops: `GET /app/child/stops`](#10-my-stops-get-appchildstops)
11. [Account: `GET / PATCH /app/child/account`](#11-account-get--patch-appchildaccount)
12. [Notifications and push](#12-notifications-and-push)
13. [Ask My Parent: `POST /app/child/skip_request`](#13-ask-my-parent-post-appchildskip_request)
14. [Watch Live: `GET /app/child/live`](#14-watch-live-get-appchildlive)

---

## 1. The rules

- A parent opens Household › child › Child Login › **Let [first] Sign In** → a QR code ([household § 10.2](household.md#102-let-first-sign-in-post-apphouseholddependantsdependant_idchild_logincode)).
  The code works **once** and only for **2 minutes**; a newer code or Cancel kills the older one.
- Who may show the code and sign the child out: the child's **Mother / Father**, the **Family Admin**, and adults switched
  on as that child's **guardian** (Authorised Guardians). Others see the state only.
- **No expiry.** The child **cannot sign out**; an adult signs them out from Household (ends at once: the next call is `401`).
- **One child per phone** (a code for another child on this phone replaces the first child: their parents get an alert)
  and **one phone per child** (signing in on a new phone ends the old phone).
- Every adult with rights gets the alert "[first] signed in · Child Login on an iPhone 13, by scanning your code / Rachel's
  code. Sign out from Household any time."

## 2. Child Sign-In: `POST /app/child/session`

Public (no token). Log In › **Child Sign-In** (top right) → camera → send the text the camera read, as it is.

```json
{ "code": "CVK1.Qm9yZGluZy1wYXNzLW9mLXRoZS1kYXk…", "device_id": "<the app's own id for this phone>", "device_name": "iPhone 13", "platform": "ios" }
```

`device_id` is required (the same id the app sends on every log-in; it decides "one child per phone"). `platform` = `ios`
| `android` | omitted.

→ `201`

```json
{ "data": {
  "token": "cvc_3q2-…", "token_type": "Bearer",
  "pass_key": { "id": "Xk2pQ9aB7cDe", "secret": "9f86d081884c7d65…(64 hex)", "period": 30, "format": "CVP1.<id>.<step>.<code>",
                "server_time": "2026-11-30T07:12:03.418+08:00" },
  "child": { "id": 12, "name": "Ethan Tan", "first_name": "Ethan", "level": "Primary 6", "school_name": "St. Stephen's School", "photo": null },
  "signed_in_by": { "member_id": 1, "name": "Rachel Tan" },
  "since": "2026-11-30T07:12:03+08:00", "device": "iPhone 13", "server_time": "2026-11-30T07:12:03.418+08:00", "time_format": "12"
} }
```

Success screen: "Signed in as {child.first_name}" + **Show My Bus**.

`time_format` (`"12"` / `"24"`, also in `GET /app/child/session` and `GET /app/child/account`) = the child's transport company's
(`"12"` when the child rides with none): the server's texts in child mode use it; format every `HH:MM` the app shows with it too.

Refusals (`422`, `error.code` → the HTML screen; `error.message` = its title):

| `error.code` | Screen (title · text · button) |
| --- | --- |
| `code_expired` | "This code has expired" · "Codes change every 2 minutes so nobody else can use them. Ask your parent to open the code again, then scan the new one." · Scan Again (orange) |
| `code_used` | "This code was already used" · "Each code signs in one phone, once. Ask your parent for a new code. If you did not sign in on another phone, tell your parent." · Scan Again (**red**) |
| `code_not_recognised` | "This is not a Convoy sign-in code" · "Scan the code in your parent's Convoy app: Household, then your name, then Let You Sign In." · Scan Again (orange). Also when the child or the Family no longer exists |
| `try_again` | rare race on the same phone: show "Scan a new code" |
| `invalid` + `details.device_id` | the app sent no `device_id` (app bug) |

"No internet connection" and "Camera is off for Convoy" are decided on the phone (no call). The FE may skip the call
when the text does not start with `CVK1.` and show `code_not_recognised` at once.

Rate limit: 10 calls a minute per IP (`429`, [auth § 13](auth.md#13-codes-and-rate-limits)).

## 3. The child token

- Send it as `Authorization: Bearer cvc_…` on `/app/child/*` only. It is refused (`401`) on every parent call, and a
  parent's token is refused on `/app/child/*`.
- Keep it (and the pass key) in the phone's secure storage (Keychain / Android Keystore), never in plain storage or logs.
- `401` on any child call = the child was signed out (by a parent, or someone signed in on this phone / signed this child
  in on another phone): go back to Log In. There is no sign-out call for the child (HTML: no Sign Out in child mode).

## 4. App start: `GET /app/child/session`

→ `200` the same `data` as § 2 **without** `token`, `token_type`, `pass_key`. Use `server_time` to correct the phone's
clock for the boarding pass (offset = `server_time` − phone time when the answer arrived).

## 5. Boarding pass key

The Boarding Pass QR changes every 30 seconds and is made **on the phone, offline**, from `pass_key`:

```
step = floor((phone time in unix seconds + clock offset) / 30)
code = HMAC-SHA256(key = bytes of hex-decoded pass_key.secret, message = "<pass_key.id>:<step>" in ASCII)
       → hex, lower case, first 20 characters
QR   = "CVP1.<pass_key.id>.<step>.<code>"
```

Test vector (any HMAC-SHA256 library): secret `00…00` (64 zeros = 32 zero bytes), id `abc`, step `60000000` → message
`abc:60000000` → code `c86654a84a7137d51a8f` → QR `CVP1.abc.60000000.c86654a84a7137d51a8f`.
Redraw the QR when `step` changes; the bar under it runs down to the next step.

`pass_key` = `{ "id": "a8Kq2Zp0LmXy", "secret": "<64 hex>", "period": 30, "format": "CVP1.<id>.<step>.<code>", "server_time": "2026-11-03T06:40:00.123+08:00" }`.

- **Clock offset:** keep `offset = server_time − phone time when the answer arrived` (also in every `GET /app/child/session`
  answer) and draw codes on phone time + offset. A phone clock that is a minute off then still makes good passes.
- `GET /app/child/pass_key` → `{ data: <pass_key> }` when the phone lost its copy (the child token is enough). Refresh the
  offset on each app start.
- Store the secret in the **Keychain (iOS) / Keystore (Android)**, never in plain storage, logs or backups.
- The server accepts the current step ± 1 (about 60–90 s). A photo or screenshot stops working after that, and every pass
  of a phone stops at once when the child is signed out (the scan answers "Not on this trip").
- **The scan:** the bus crew scans the QR in the Driver app; the server checks it and the open tab (Pick-up / Drop-off)
  decides boarding or getting off ([driving.md § 6.1](../driver/driving.md#61-scan-a-boarding-pass-post-driverrunsidscan)).
  Nothing to do on the child's phone. Pass screen text as the HTML: "Show this to the bus crew when you get on and when
  you get off. A photo or screenshot will not work. Turn up your screen brightness if it does not scan."
- The static `CVR1-…` pass of earlier builds is gone.

## 6. WebSocket: `POST /app/child/cable_ticket`

→ `201 { data: { ticket, expires_in: 60, url: "/cable" } }`; open `wss://<host>/cable?ticket=…` and subscribe
`{ "channel": "ChildChannel" }`. Message `{ "type": "notifications_changed" }` = a new bell row (bus near, late, change…):
fetch `GET /app/child/home` (badge, status) and, when open, the bell again. When the child is signed out the server closes
the socket (do not reconnect on `unauthorized`; go back to Log In). Guide: [../websocket.md](../websocket.md).
Watch Live uses a second subscription on the same socket: `{ "channel": "TrackChannel", "screen": "child_live" }` (§ 14);
any other screen is refused for a child.

## 7. Security notes for the app

- Never log or show the QR text, the token or the pass secret; do not send them to analytics or crash reports.
- The parent's QR screen should ask for a new code when `expires_in` runs out and clear it when the child is signed in
  (the parent gets `child_login_changed` on `AppChannel`).
- If the child's phone is lost: a parent taps Sign Out (Household › child). Signing the child in on a new phone also ends
  the old phone.

## 8. Which bus the child sees (next leg)

One **leg** = the morning bus (home stop → school) or the afternoon bus (school → home stop) on one bus day. **Only
morning / afternoon** (no CCA bus in child mode). The server picks the leg; the app only shows it.

- The **morning** bus until it reaches school (the driver's End at the school; else the planned arrival plus the delay
  while the bus is on the road), then the **afternoon** bus until that run ends, then the next bus day's morning bus
  (`day` "Tomorrow" or "Mon 7 Dec"). A child with only one leg sees that leg.
- When a parent set Bus Not Required for the leg, it still shows (status `not_required`) until its time passes.
- No bus in the next 15 days (holidays, not riding yet): `leg: null` → show "No school bus in the next 2 weeks" (not drawn
  in the HTML; keep it short).
- The ETA is the same as the parents' Live Tracking (planned time + delay from the stops reached and the bus GPS), so the
  child's map and the parents' map open at the same moment (10 minutes before the bus reaches the stop).
- Refetch on `notifications_changed` (§ 6), when the app comes to the front, and every 60 s while Home is open (the
  countdown is not pushed on every GPS point).

## 9. Home: `GET /app/child/home`

→ `200`

```json
{ "data": {
  "child": { "id": 12, "name": "Ethan Tan", "first_name": "Ethan", "level": "P4", "school_name": "St. Stephen's School", "photo": null },
  "unread": 2,
  "leg": {
    "session": "am", "label": "Morning bus", "date": "2026-11-03", "day": "Today", "occurrence_id": 5012,
    "status": { "key": "on_the_way", "text": "Bus on the way | about 16 min | running 6 min late", "minutes": 16, "late_minutes": 6 },
    "not_required": null,
    "time": "07:26", "time_label": "Pick-up | usually 7:20 AM",
    "where": "At Blk 412 Bedok North, to St. Stephen's School",
    "stop": { "name": "Blk 412 Bedok North" }, "school_name": "St. Stephen's School",
    "route_label": "AM 1",
    "bus": { "plate": "SBA3546K", "description": "40-seater | 40 seats | Yutong ZK6107", "photo": { "url": "…", "thumb_url": "…" } },
    "crew": [
      { "role": "Driver", "name": "Keith Lee", "photo": { "url": "…" }, "covering_today": true },
      { "role": "Bus Attendant", "name": "Mdm Siti", "photo": null, "covering_today": false }
    ],
    "change": { "text": "Today a relief driver, Keith Lee, is driving your bus instead of Adha bin Ali." },
    "watch_live": { "open": false, "text": "The live map opens 10 minutes before the bus reaches your stop." }
  },
  "coming_up": { "when": "This afternoon", "kind": "bus", "title": "You will take a different bus", "big": "PC7475L",
                 "sub": "Instead of SBA3546K. Same PM 1 and driver.", "photo": null, "date": "2026-11-03", "session": "pm" },
  "after_school": { "title": "After school: bus leaves at 1:50 PM", "sub": "Home around 2:30 PM | SBA3546K", "not_required": false, "date": "2026-11-03",
                    "ask": { "open": true, "asked": null,
                             "reasons": [ { "value": "family", "label": "Going home with family" }, { "value": "activity", "label": "After-school activity" },
                                          { "value": "unwell", "label": "Not feeling well" }, { "value": "other", "label": "Something else" } ] } },
  "help": "Need help? Tell your bus attendant or your teacher. They can call Rachel and David."
} }
```

- **Header:** "Hi, {first_name}", `level` · `school_name`, the bell with `unread` (orange badge, "9+" above 9).
- **Status strip** (`status.key` → colour; `text` as sent):

  | `key` | When | Strip (HTML colour) |
  | --- | --- | --- |
  | `scheduled` | leg on a later day, or more than 30 min away and the run has not started | "Pick-up at 7:20 AM" / "Tomorrow \| pick-up at 7:20 AM" / "Bus leaves school at 1:50 PM" (teal). Not in the HTML: avoids "about 600 min" |
  | `on_the_way` | 30 min or less, or the run started | "Bus on the way \| about N min" (teal) |
  | `near` | 10 min or less | "The bus is N min away. Get ready!" (green) |
  | `here` | 1 min or less, or the bus is at the stop | "The bus is almost here!" (green) |
  | `on_board` | morning: the child is marked on board / the bus left the stop; afternoon: the run started | "On the bus \| at school about 7:41 AM" / "On the bus \| home about 2:30 PM" (teal; not in the HTML) |
  | `not_required` | a parent set Bus Not Required for this leg | "No bus for you this morning" (grey) + `not_required.text` under it; hide time, Watch Live, the pass |

  A stop with no time yet: `time: null`, the status reads "Pick-up, time to be confirmed", and `where` / `after_school.sub`
  leave the time out.

  `text` already ends with " | running N min late" when late. `minutes` is null on a later day and for `not_required`.
  Afternoon: the countdown is to the bus leaving school (as the HTML).
- **Time block:** big `time`, small `time_label`, then `where`.
- **Vehicle and crew:** the teal ROUTE tile = `route_label` (bigger than the plate), `bus.plate`, `bus.description`,
  `bus.photo` on the right (default bus picture when null; `bus` is null when no bus is set yet). One row per `crew`
  entry: photo (initials when null), name, role; `covering_today` → "Driver · covering today". Driver `name: null` →
  "Driver to be confirmed". The Bus Attendant row only when the route has one. **No phone numbers** are sent (no call
  buttons in child mode). A relief attendant cannot be set in Convoy OS yet, so attendants are never `covering_today`.
- **`change`** (orange strip **above** the bus card) when today's bus or driver is not the usual one; null otherwise. The
  bus card already shows today's bus.
- **Watch Live:** `watch_live.open` false → disabled button + `text`; true → enabled, opens § 14.
  `text` null with `not_required`.
- **Coming up** (orange card): the leg after the one shown, only when the transport company changed its bus (`kind: bus`)
  or driver (`kind: driver`); header `when` ("This afternoon", "Tomorrow morning", "Monday morning"), `title`, `big`, `sub`,
  `photo` (bus or driver). Null when nothing changes.
- **After school** (in the morning, when the child also rides home that day): `title`, `sub`. `not_required: true` = a
  parent already set Bus Not Required for the afternoon. `ask` = Ask My Parent (§ 13): `open` → show **Not Taking This
  Bus? Ask My Parent**; `asked` → show `asked.text` instead of the button. `ask` is null on a later day's card.
- **Help line** at the bottom: `help` as sent ("bus driver" when the leg has no attendant). The parents' names are the
  adults who can sign the child out (§ 11).

## 10. My Stops: `GET /app/child/stops`

→ `200`

```json
{ "data": {
  "stops": [
    { "kind": "home", "label": "Home stop", "text": "Get on in the morning, get off in the afternoon", "name": "Blk 412 Bedok North",
      "where_to_wait": "At the sheltered bay beside the letterboxes", "photos": [ { "url": "…", "thumb_url": "…" } ],
      "lat": 1.3236, "lng": 103.93, "street_view_url": "https://maps.google.com/…",
      "times": [ { "label": "Morning | get on", "value": "7:20 AM" }, { "label": "Afternoon | get off", "value": "about 2:30 PM" } ] },
    { "kind": "school", "label": "At school", "text": "Get off in the morning, get on after school", "name": "Gate 2 bus bay",
      "where_to_wait": "Under the canopy by Gate 2", "photos": [], "lat": 1.3138, "lng": 103.9283, "street_view_url": null,
      "times": [ { "label": "Morning | get off", "value": "about 7:40 AM" }, { "label": "After school | get on", "value": "1:50 PM" } ] }
  ],
  "footer": "Stop changed? Your parent and the bus company will tell you. Photos are from the bus company."
} }
```

- Two cards as the HTML: the **home stop** (the morning stop; the afternoon stop for a child with no morning bus) and the
  **school bus bay** (the school's Bus Bay from Convoy OS; name "[School] bus bay" when the company has not filled it).
  `times` only lists the child's legs. Stops come from the routes on the child's next bus day.
- `photos` empty → "No photo of this stop yet"; more than one → swipe. Only the transport company's photos.
- `where_to_wait` null → hide the line. **Street View** = `street_view_url` (hide when null); **Open in Maps** = `lat` / `lng`.
- `stops: []` when the child is not on a route yet. Only the child's own stops are ever sent.

## 11. Account: `GET / PATCH /app/child/account`

`GET /app/child/account` → `200`

```json
{ "data": {
  "child": { "id": 12, "name": "Ethan Tan", "first_name": "Ethan", "level": "P4", "school_name": "St. Stephen's School", "photo": null },
  "family": [
    { "member_id": 1, "name": "Rachel Tan", "first_name": "Rachel", "relationship": "Mother", "photo": null, "signed_you_in": true },
    { "member_id": 2, "name": "David Tan", "first_name": "David", "relationship": "Father", "photo": null, "signed_you_in": false }
  ],
  "signed_in": { "by": "Rachel Tan", "since": "2026-11-30T07:12:03+08:00", "device": "iPhone 13",
                 "text": "Rachel signed you in on this phone. Rachel and David can sign you out, from their Convoy app." },
  "notifications": { "notify_near": true, "notify_changes": true },
  "quiet_time": { "from": "21:00", "to": "06:35", "text": "Quiet time 9:00 PM to 6:35 AM | Pop-ups still show, with no sound." },
  "time_format": "12"
} }
```

- **Your Family** = the adults who can sign the child out: Mother / Father, the Family Admin, and adults switched on as
  that child's guardian (Admin with no relationship → "Parent"). Names, relationship and photo only. `signed_you_in` →
  "Signed you in". Below: `signed_in.text`.
- **Notifications:** Bus Is Coming (`notify_near`, "When your bus is 10 minutes away") and Bus Changes (`notify_changes`,
  "A different bus or time today"). They only turn phone pop-ups on or off; the bell keeps everything. Show
  `quiet_time.text` under them.
- `PATCH /app/child/account { "notify_near": false }` (either or both, JSON `true` / `false`) → `200` the same `data`.
  `422` when a value is not true / false.
- Bigger Text, Language, About Convoy stay on the phone. No Sign Out.

## 12. Notifications and push

**Bell:** `GET /app/child/notifications` → `200`

```json
{ "data": [
  { "id": 31, "kind": "near", "icon": "directions_bus", "tone": "success", "title": "Your bus is 9 min away",
    "body": "Get ready at Blk 412 Bedok North. Look for Route AM 1, SBA3546K.", "at": "2026-11-03T07:17:00+08:00",
    "group": "today", "read": false, "target": "watch_live" }
], "meta": { "unread": 1, "empty_text": "No notifications yet. When your bus is coming, late or changed, you will see it here.",
             "kept_text": "Notifications are kept for 7 days." } }
```

- The last 7 days, newest first (max 100); groups Today / Earlier by `group`. Unread: orange dot + pale background.
- Opening the list: `POST /app/child/notifications/read_all` → `{ data: { updated, unread: 0 } }` (the HTML marks them read
  after 1.5 s).
- Tap → `target`: `watch_live` (Watch Live, § 14), `home`, `stops` (My Stops).

| `kind` | Example | When (only the child's own bus) | Pop-up switch |
| --- | --- | --- | --- |
| `near` | "Your bus is 9 min away" · "Get ready at Blk 412 Bedok North. Look for Route AM 1, SBA3546K." | morning bus 10 min or less from the child's stop | Bus Is Coming |
| `at_stop` | "Your bus is at your stop" · "Get on at Blk 412 Bedok North. Look for Route AM 1, SBA3546K." | the morning bus reached the stop and the child is not on board | Bus Is Coming |
| `late` | "Your bus is running 6 min late" · "New pick-up time about 7:26 AM." | 5+ min late before the child's stop, again at each 5 more minutes; morning ("pick-up") and afternoon ("drop-off") | Bus Changes |
| `change_today` | "Bus change today" · "Today a different bus: look for PC7475L, not SBA3546K. Same route, same driver." | a different bus or a relief driver on today's leg, from 1 hour before the child's stop | Bus Changes |
| `coming_up` | "Coming up: this afternoon" · "You will take a different bus: PC7475L. Instead of SBA3546K. Same PM 1 and driver." | the transport company changed the bus or driver of the child's next leg (the Home Coming up card) | Bus Changes |
| `notice` | "Notice from SimpleDrive" · the notice text | a School Bus notice to **Students** (Send To ticks Students; V5-B3) for the child's school / route | always |
| `parent_ok` | "Rachel said OK" · "No afternoon bus for you today. Rachel told the bus." / "Your parent said OK" · "No afternoon bus for you today. The bus company has been told." | a Bus Not Required entry for the afternoon the child asked about appeared (§ 13) | always |

Never: fees, Family, bookings, shuttles, Discover, other children. Nothing is sent for a leg with Bus Not Required.

**Push:** register the phone's FCM token after sign-in and whenever it changes:
`PUT /app/child/push_token { "push_token": "…", "platform": "ios" | "android" }` → `204`; `DELETE /app/child/push_token`
→ `204` (notifications turned off in the phone settings). The token goes with the child session (a parent's Sign Out
removes it). Push `data`: `{ type: "child_alert", id, kind, target }` → open `target` as above.
**Quiet time** (21:00 until 45 min before the child's next morning pick-up; 06:00 when there is none): the pop-up still
shows but has **no sound**: iOS gets no `sound`; Android gets channel **`quiet`**, which the app must create without
sound (normal pushes use the default channel with sound).

## 13. Ask My Parent: `POST /app/child/skip_request`

The **After school** card, in the morning: **Not Taking This Bus? Ask My Parent** → "We send a message to Rachel and David.
They decide, and tell the bus if you are not coming." → reason chips (`after_school.ask.reasons`, first one selected) →
**Ask My Parent**.

`{ "reason": "family" | "activity" | "unwell" | "other" }` → `201 { data: <after_school.ask> }`, e.g.

```json
{ "data": { "open": false, "reasons": [ … ],
  "asked": { "reason": "unwell", "label": "Not feeling well", "at": "2026-11-03T06:41:00+08:00", "answered": false,
             "text": "You asked Rachel and David: not taking the afternoon bus (not feeling well). They decide and tell the bus." } } }
```

Show "Sent to your parent" and replace the button with `asked.text`.

- **When:** only while Home shows today's **morning** bus and the child also rides home that day (as the HTML). Once a
  day; no cancel. The child never sets Bus Not Required.
- **What the parents get:** an inbox alert + push for every adult in Your Family (§ 11), as the HTML: "Ethan asked to skip
  the afternoon bus today" · "Reason: Not feeling well. To confirm, set Bus Not Required for Ethan this afternoon (before
  the bus leaves school at 13:50)." (`kind: child_skip_request`, `target: bus_not_required`, `target_id` = the child).
  For this afternoon only, the parent may set it past the 20:00 cut-off, until the bus leaves school
  ([school § 10](school.md#10-bus-not-required): `today_open`); the driver is told at once.
- **The answer:** when a Bus Not Required entry for that afternoon appears, the child gets `parent_ok` (§ 12) and
  `asked.answered: true`, `asked.text` = "Rachel said OK: no afternoon bus for you today. Rachel told the bus." (the parent
  who set it), or "Your parent said OK: no afternoon bus for you today. The bus company has been told." (set by the company).
  Nothing comes otherwise (the HTML's 6-second "said OK" is a prototype timer).

| `422` code | Message | When |
| --- | --- | --- |
| `closed` | You can ask in the morning, for this afternoon's bus | not the morning of a day with an afternoon bus |
| `not_required` | Your parent already told the bus you are not riding this afternoon | the afternoon already has Bus Not Required |
| `already_asked` | You already asked your parent about this afternoon | second ask the same day |
| `invalid` | Choose a reason (`details.reason`) | unknown `reason` |

## 14. Watch Live: `GET /app/child/live`

The child's own **morning** bus on a real map (the HTML's drawn map is a mock-up), opened from Home (`watch_live.open`) or a
`near` / `at_stop` notification. Same 10-minute rule as the parents' Live Tracking.

```json
{ "data": {
  "state": "near", "label": "Morning bus | Route AM 1", "title": "Your Bus Is Coming", "text": null, "occurrence_id": 5012,
  "stop": { "name": "Blk 412 Bedok North", "lat": 1.3236, "lng": 103.93 },
  "look_for": { "route_label": "AM 1", "plate": "SBA3546K", "photo": { "url": "…", "thumb_url": "…" } },
  "eta": { "minutes": 3, "minutes_text": "3 min", "minutes_sub": "until the bus reaches your stop", "stops_before": 1,
           "arrives_at": "07:20", "stops_text": "1 stop before yours | arrives about 7:20 AM", "go_now": true },
  "position": { "lat": 1.329, "lng": 103.926, "speed_kmh": 30, "heading": 90, "recorded_at": "…" },
  "path": [ [1.329, 103.926], [1.3236, 103.93] ]
} }
```

| `state` | Show |
| --- | --- |
| `near` | the map: the bus at `position`, the line `path` (bus → the child's stop), the orange pulsing **Your stop** pin with "Your stop: {stop.name}"; panel: `eta.minutes_text` big green + `minutes_sub`, `stops_text`, **Look for** (route tile, bus photo, plate); "Go to your stop now" when `go_now` (5 min or less) |
| `closed` | `text` ("The live map opens 10 minutes before the bus reaches your stop."); also for an afternoon leg |
| `on_board` | "You are on the bus." (the map closes once the child is on board) |
| `not_required` | `text` ("No bus for you this morning.") |
| `none` | `text` ("No school bus in the next 2 weeks.") |

- At the stop: `minutes_text` "Now", `minutes_sub` "The bus is at your stop", `stops_text` "Get on when the attendant waves
  you in." `stops_before` 0 → "Your stop is next".
- **Privacy:** only the child's stop and the bus are sent: no other stop's place, no other children, no other buses.
  `position` / `path` / `eta` are null unless `state` is `near`.
- **Live:** subscribe `{ "channel": "TrackChannel", "screen": "child_live" }` on the child's socket (§ 6): `position` moves
  the bus (`run_id` = `occurrence_id`), `run_changed` → fetch again, `gone` → the child was signed out. No polling.

> **Driver name (V3 G4):** every driver `name` / `photo` here is what the company shows its customers: its Display Name and Display Photo for the driver, else the driver's first name and the photo they shared. The full name is never sent.
