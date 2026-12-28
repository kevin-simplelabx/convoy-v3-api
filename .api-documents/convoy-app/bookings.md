# Convoy App — Bookings (book a bus: school / company, or personally)

The **Bookings** list, a **booking**, **New Booking** (3 steps), **Pick a Point**, **Accept Changes / Can't Accept**,
**Cancel**, **Book Again** and **Track Buses**. Design: `Convoy App.dc.html` screens `bookings`, `bkDetail`, `bkNew`, `bkPt`,
`bkTrack` and the sheets `acc`, `cx`, `reply`, `dup`, `link`. Conventions: [README.md](README.md); how a teacher / booker gets a
school account: [organisations.md](organisations.md). Paths start with `/api/v1/app`. Times are `"HH:MM"` in the transport
company's time zone (Singapore); dates `YYYY-MM-DD`; money is a decimal string (`"123.0"`), show it as `S$123.00`.

## Contents

1. [Booking accounts](#1-booking-accounts)
2. [List: `GET /app/bookings`](#2-list-get-appbookings)
3. [A booking: `GET /app/bookings/:id`](#3-a-booking-get-appbookingsid)
4. [New Booking](#4-new-booking)
5. [Pick a Point](#5-pick-a-point)
6. [Accept Changes / Can't Accept](#6-accept-changes--cant-accept)
7. [Cancel](#7-cancel)
8. [Book Again](#8-book-again)
9. [Track Buses](#9-track-buses)
10. [Money: what is paid and when](#10-money-what-is-paid-and-when)
11. [Errors](#11-errors)
12. [Add a Booking by Booking ID](#12-add-a-booking-by-booking-id)

---

## 1. Booking accounts

`GET /app/bookings/accounts` → `{ accounts: [account], work_hint }`

```json
{ "data": {
  "accounts": [
    { "key": "personal-1", "kind": "personal", "org": "Personal", "role": "Personal", "client": null, "terms": "prepaid",
      "company": { "id": 1, "name": "SimpleDrive", "ops_phone": "+65 6123 4567" } },
    { "key": "link-10", "kind": "link", "org": "St. Stephen's School", "role": "Member", "terms": "credit",
      "client": { "id": 4, "name": "St. Stephen's School" }, "company": { "id": 1, "name": "SimpleDrive", "ops_phone": "+65 6123 4567" } } ],
  "work_hint": false } }
```

- **Personal**: one per transport company that takes personal bookings (today SimpleDrive). Everyone has it. Personal
  bookings are **paid when sent** (simulated), no approval. It also holds bookings the person **added by their Booking ID**
  (§12). A company that takes no personal bookings has a Personal account only when the person added one of its bookings:
  then **`can_book: false`** (hide New Booking on it; form / estimate / create answer `422 cannot_book`).
- Every account has **`can_book`** (true for school / company links and companies that take personal bookings).
- **link**: each school / company booking link the person accepted ([organisations.md](organisations.md)) whose role may book
  (Finance roles do not get one), while the work email is verified (a paused link is left out). Bookings are **invoiced to the
  organisation after the trip** (`terms: "credit"`), through its approval flow. There is no prepay.
- Every other call takes **`account` = `key`** (list, form, estimate, create, points). A booking id needs no account: it is
  found among the person's own bookings only.
- Header: one account → "`org` · by `company.name`"; several → the switch sheet `acc` (title `company.name` for Personal,
  sub "With SimpleDrive · pay by card or PayNow" / "`org` · `role`"). Foot: "Missing one? Your company adds you with the
  transport company, using your work email."
- `work_hint: true` (no school / company link): show **Bill to Your Company?** → the `link` sheet (Add Work Email /
  Suggest Convoy, [account.md](account.md)).

## 2. List: `GET /app/bookings`

Query: `account` (required), `tab` = `current` (default) | `pending` | `past` | `all`, `page`. Page size 20.
`meta: { page, limit, count, pages, tab, account }`.

| Tab | Statuses | Order |
| --- | --- | --- |
| Current | `confirmed`, `ongoing`, `approved` | in progress first, then first day |
| Pending | `pending`, `changed`, `cxreq` | first day |
| Past | `completed`, `not_completed`, `cancelled`, `rejected` | newest first day first |
| All | open ones (as above), then past | |

Card:

```json
{ "id": 12, "number": "SD26000012", "code": "K7MP3XQT", "view_url": "https://convoy.sg/view/V9HD4RWN", "title": "P5 Zoo Excursion",
  "first_date": "2026-11-22", "days_count": 1, "trips_count": 1, "buses_count": 1, "pax": 40, "start_time": "08:00", "return_time": "12:30", "status": "confirmed", "status_label": "Confirmed",
  "tone": "success", "tab": "current", "payer": "client", "amount": "276.0", "note": null, "warm": false }
```

- `code` = the Booking ID, `view_url` = the View-Only link (V8-B1; card and detail; [public-booking-link.md](../public-booking-link.md)).
- Date block from `first_date` (orange when `warm`, grey on Past); meta "`number` \| N days \| N trips \| N buses"; "`pax` pax \|
  `start_time` to `return_time`"; chip `status_label` / `tone`; `amount`; `note` under the card when set (orange when `warm` or
  in progress). Notes: "Under way today | 1 of 2 buses at the pick-up", "Changes from SimpleDrive waiting for your acceptance" /
  "You replied. SimpleDrive is sending another option", "With Lim Hui Ling for approval", "S$114.07 paid by Card | SimpleDrive to
  confirm", "Cancellation sent | SimpleDrive confirms it", "2 trips cancelled", "Paid personally".
- Statuses: `pending` (with the approver, or sent and waiting for the company), `approved` (approver signed off, company to
  confirm), `confirmed`, `ongoing` ("In Progress": a bus on the road today), `changed` (the company changed it: accept or
  reply), `cxreq` (a cancellation of the whole booking waits for the company), `completed` (every confirmed trip's runs were
  completed by the driver or the company), `not_completed` ("Trip Not Completed", warning, V8-A2: its days passed but a run was
  not completed), `cancelled`, `rejected`.
- Empty: "No current bookings with SimpleDrive." Foot text: Personal "Personal bookings are paid when you book. SimpleDrive
  confirms within 1 working day; if it can't, you are refunded in full."; link "School bookings are invoiced by SimpleDrive to
  St. Stephen's School after the trip. Trips you pay for yourself skip approval."
- **Pay Myself** bookings made from a school account are listed on that school account (not on Personal).

## 3. A booking: `GET /app/bookings/:id`

The card fields plus:

```json
{ "company": { "name": "SimpleDrive", "ops_phone": "+65 6123 4567" }, "account": "link-10", "short_notice": false,
  "banner": { "title": "Changes from SimpleDrive", "text": "SimpleDrive changed the booking. Wed 25 Nov: Pick-up time: 7:15 AM to 7:45 AM.",
              "icon": "edit_note", "tone": "warning", "accept_changes": true, "reply": true, "reply_label": "Can't Accept" },
  "days": [ { "id": 31, "date": "2026-11-25", "cancelled": false } ],
  "trips": [ { "id": 40, "day_id": 31, "date": "2026-11-25", "kind": "two_way", "kind_label": "Ad Hoc / Charter, Two Way", "icon": "sync_alt",
               "start_time": "08:00", "return_time": "12:30", "hours": null, "pax": 40, "adults": 3, "flight_number": null, "terminal": null,
               "airport_direction": null, "vehicles": [ { "vehicle_type_id": 2, "name": "40-seater", "seats": 40, "count": 1 } ],
               "vehicles_text": "1 × 40-seater", "note": null, "contact": { "name": "Priya Nair", "phone": "+65 9166 7720" },
               "status": "confirmed", "status_label": "Confirmed", "tone": "success",
               "points": [ { "name": "St. Stephen's School", "address": "20 Siglap View", "lat": 1.3156, "lng": 103.9262, "note": "Bus bay", "vias": [], "time": "08:00" },
                           { "name": "Singapore Zoo", "address": null, "lat": 1.4043, "lng": 103.793, "note": null, "time": null } ],
               "back_points": null, "return_text": "Return leaves Singapore Zoo at 12:30 PM", "estimate": "276.0",
               "buses": [ { "n": 1, "occurrence_id": 900, "plate": "PC7475L", "desc": "Scania | 40 seats",
                            "driver": { "name": "Eric Pang", "photo": null }, "state": "here", "state_text": "At pick-up since 7:44 AM",
                            "since": "…", "eta_at": null, "km": null } ],
               "no_bus_text": null, "track": false } ],
  "rows": [ { "key": "requested_by", "label": "Requested by", "value": "Priya Nair" },
            { "key": "contact", "label": "Contact on the day", "value": "Priya Nair | +65 9166 7720" },
            { "key": "approver", "label": "Approver", "value": "Lim Hui Ling" },
            { "key": "bill_to", "label": "Bill to", "value": "St. Stephen's School | Parents Support Group" },
            { "key": "payment", "label": "Payment", "value": "Invoiced after the trip" },
            { "key": "po", "label": "PO", "value": "SSS-P5-ZOO" }, { "key": "vehicles", "label": "Vehicles", "value": "1" } ],
  "total": { "label": "Confirmed price", "amount": "276.0" },
  "timeline": [ { "name": "Requested", "meta": "Sent Mon 16 Nov by Priya Nair", "state": "done" },
                { "name": "School approval", "meta": "Lim Hui Ling approved", "state": "done" },
                { "name": "Provider confirmation", "meta": "SimpleDrive confirmed the buses", "state": "done" },
                { "name": "On the day", "meta": "Plates and drivers shared the day before | live tracking", "state": "current" },
                { "name": "Invoiced", "meta": "After the trip, to the school's finance office", "state": "todo" } ],
  "actions": { "cancel": true, "cancel_label": "Request Cancellation", "book_again": true, "call_ops": false, "track": false },
  "payment_status": { "key": "after", "label": "Billed After Trip", "tone": "neutral", "sub": "On the month-end invoice",
                      "timing": "month", "timing_label": "After the trip, monthly", "timing_text": "After the trip, monthly, 30 days", "copied": true },
  "payments": [], "cancel_parts": [], "replies": [], "receipt": null }
```

- **Banner** (`null` = none): title, text, icon, tone. `accept_changes` / `reply` show the two buttons (§6).
- **Day pills** when `days.length > 1` (" · Cancelled" when `cancelled`); the trips of the picked day = `trips` with that `day_id`.
- **Trip card**: icon, "`kind_label` \| `start_time` to `return_time`", "date \| pax pax \| `vehicles_text`", chip `status_label`
  (`pending`, `approved`, `changed`, `confirmed`, `live` "On the way" (the driver started; V8-A2: never by the clock), `done`
  "Completed" (its runs completed), `not_completed` "Not Completed" (warning, V8-A2: its day passed, or its runs are over, with
  a run not completed), `declined`, `cancelled`,
  `cancel_requested`); points with "Note for the driver: …"; `return_text`; "Times are for the convoy; each bus shows its own
  below" when `buses.length > 1`.
- **Buses**: shown from the **day before** the trip once confirmed: avatar `driver.photo` / `driver.name`, `desc`, plate chip,
  `state_text` on the day (`here` green, `on_the_way` orange). No driver phone here (only in Track Buses, on the day). No bus:
  `no_bus_text` ("Buses are assigned once approved and confirmed." / "SimpleDrive shares the plates and drivers the day before.").
  `track: true` → **Track Buses** (§9).
- **Rows** as given (label / value). Personal: Requested by "\| personal", Payment; school: Approver, Bill to, Payment. Each
  cancellation part: "Cancelled" / "Cancel requested" · "Day … \| <fee_text>" (§7). **Total** `label` / `amount` ("Cancellation fee"
  on a cancelled school / company booking).
- **Timeline** state `done` (green), `current` (teal ring), `todo` (grey). Personal: Requested, Paid, Provider confirmation,
  On the day, Receipt.
- **Actions**: `cancel` → the Cancel sheet (§7) with `cancel_label`; `call_ops` → "A trip under way can't be cancelled in the
  app. Call the provider for changes on the day." + Call `company.ops_phone`; `book_again` → §8.
- `payments` (Personal / Pay Myself): `{ kind: payment|refund, method: card|paynow, method_label, amount, card_fee, charged,
  reference, paid_at, note }`. `replies`: your Can't Accept replies. `receipt`: the company name on the receipt (Personal).
- **Payment status row** (V3 F2): `payment_status.label` as a chip (`tone`) with `sub` under it; the same labels as Convoy OS.
  Personal / Pay Myself: **Paid**, then **Released** once every trip is cancelled or declined and refunded in full (Card Held is
  never sent: payments are simulated and taken when the booking is sent). School / company: as the organisation pays
  (Billed After Trip, Invoiced, Not Invoiced Yet, Awaiting Payment, Paid …).
- The invoice / receipt itself is not shown (text only), as in the design.

## 4. New Booking

### 4.1 Form: `GET /app/bookings/form?account=`

```json
{ "data": {
  "account": { "key": "link-10", "…": "" },
  "booker": { "name": "Priya Nair", "role": "Teacher", "phone": "+65 9166 7720", "email": "priya_nair@moe.edu.sg" },
  "payers": [
    { "key": "client", "label": "St. Stephen's School", "sub": "Invoiced after the trip | approver signs off", "prepaid": false,
      "vehicle_types": [ { "id": 2, "name": "Coach", "seats": 40, "min_seats": null, "vip": false, "short": "Coach 40 seats" } ], "funds": [ { "id": 1, "name": "Admin Fund" } ],
      "fund_required": true, "sites": [], "site_required": false, "methods": [] },
    { "key": "self", "label": "Pay Myself", "sub": "Pay now by card or PayNow | no approval", "prepaid": true,
      "vehicle_types": [ "…" ], "funds": [], "fund_required": false, "sites": [], "site_required": false,
      "methods": [ { "key": "card", "label": "Card", "icon": "credit_card", "fee_kind": "pct", "fee": "3.7", "fee_text": "+3.7% card fee" },
                   { "key": "paynow", "label": "PayNow", "icon": "qr_code_2", "fee_kind": "none", "fee": "0.0", "fee_text": "No fee" } ],
      "note": "For trips the school does not fund. You pay when you book. …" } ],
  "default_payer": "client", "receipt_allowed": false,
  "waiting": { "free_minutes": 10, "fee": "15.0", "block_minutes": 15, "text": "First 10 min free, then S$15.00 per 15 min per bus" },
  "limits": { "days": 10, "span_days": 10, "trips_a_day": 10, "vehicles_a_trip": 10, "stops": 5, "short_notice_days": 3 },
  "kinds": [ { "key": "one_way", "label": "Ad Hoc / Charter" }, "…" ], "disposal_hours": [3, 4, 5, 6, 8, 10, 12],
  "contact_phone_format": "Singapore: 8 digits starting with 8 or 9. Other countries: with the country code" } }
```

- **Who Pays**: a school account offers `client` (the organisation) and `self` (**Pay Myself**); Personal offers `self` only
  (the design's "Bill to My Company" opens the `link` sheet, not a payer). Each payer has its own `vehicle_types`; Pay
  Myself lists only the types the rate card has a price for (it is charged its estimate when sent). Each type:
  `{ id, name, seats, min_seats, vip, short }`: show `short` ("Minibus 9–11 seats", "MPV VIP 6 seats"), a VIP badge when `vip`.
- **Bill To** = `funds` (required when `fund_required`). **Approver**: no picker. The client's Approval Flow decides; the
  estimate shows who (§4.2), read only. **PO**: free text, starts empty (a client has no default PO, V8-B6).
- **Site**: only when `site_required` (the organisation has sites, as in the Client Portal): pick one of `sites` (one = preselect it).
- Pay Myself: `methods` (no saved cards: "Add card" stays Coming Soon). Personal: **Receipt in My Company's Name** when
  `receipt_allowed` (company name*, UEN ≤ 10 upper case, billing address*).
- Passengers: **Students** + **Teachers and Adults** (school), **Adults** + **Children** (Personal). Send `pax` = the total and
  `adults` = the teachers / adults among them.
- Step 1 checks in the FE as the design (date and time, every point, return time and way back, passengers, at least one
  vehicle). The server checks them again (and enough seats for the passengers).

### 4.2 Estimate: `POST /app/bookings/estimate`

Body: `{ account, payer, method (self), booking }` (the booking as in §4.3). Nothing is saved.

- Organisation: `{ trips: [ { date, kind, amount, amount_with_gst, lines, without_rate, rate, distance_note } ], total, gst_on, total_with_gst, rate_card, billed_to, approval, payer, short_notice }`.
  `approval` = `{ need, name, steps: [ { position, label, people: [ { id, name } ], need } ] }`: "Lim Hui Ling approves in the app or
  by email" → show the step people; `need: false` → "Goes straight to SimpleDrive".
- Pay Myself: same `trips` / `total` + `method`, `card_fee`, `charged` (Total = charged; rows "Estimate", "Card fee 3.7%").
- Prices come from the company's rate card, the same as Convoy OS (periods, public holidays = Weekend / PH, extra stops, distance).
  `gst_on: true` (GST on top): show `amount_with_gst` / `total_with_gst` ("incl. GST"), else `null`. `distance_note` =
  `"plus distance"` when the card charges by distance and the trip has no `distance_km` (send `distance_km` / `return_distance_km`,
  the road km of the path on the form; saved with the booking).
- `rate` = the rate period at the pick-up ("Peak", "Off Peak", "Weekend / PH"): "… rate". `short_notice: true` (first day less
  than 3 days away): "Short notice: SimpleDrive first checks it has buses and drivers free."

### 4.3 Send: `POST /app/bookings`

```json
{ "account": "link-10", "payer": "client", "agree": true, "contact": { "me": true }, "submit_token": "8c1f2b9e-4d2a-4e0b-9a51-3f1d0c7e6a10",
  "booking": { "title": "P4 Learning Journey", "client_bill_fund_id": 1, "po_number": "PO-1", "notes": "…", "client_site_id": null,
               "days": [ { "date": "2026-11-20", "trips": [
                 { "kind": "two_way", "start_time": "08:30", "return_time": "13:30", "pax": 82, "adults": 4, "note": "…",
                   "distance_km": 18.2, "return_distance_km": 18.2,
                   "points": [ { "name": "St. Stephen's School", "address": "20 Siglap View", "lat": 1.3156, "lng": 103.9262, "use": "pu", "note": "Bus bay" },
                               { "name": "Science Centre Singapore", "lat": 1.3329, "lng": 103.7356, "use": "do" } ],
                   "back_points": [],
                   "vehicles": [ { "vehicle_type_id": 2, "count": 2 } ] } ] } ] } }
```

- Trips are grouped by date (`days`), as the Client Portal. Kinds: `one_way` (Ad Hoc / Charter), `two_way` (return later the
  same day; `back_points` only when the way back was edited; V7-F1: each point also takes and returns `vias`, the waypoints of the dragged route path to the next point. `vias` = the waypoints of the dragged route path between this point and the next one of the same way: `[{ "lat": 1.31, "lng": 103.81 }]` (up to 25; `[]` or missing = Reset Path, the road the router picks; the last point has none). Send every point with its `vias` on each save: the points are rebuilt, and a point that moved (or was added, removed, reordered) drops the `vias` of its own leg and of the point before it unless the same save sends new ones for that leg. A way back without its own points (the way there reversed) has no `vias`.), `disposal` (`hours`, the first point only), `airport`
  (`airport_direction` arrival | departure, `flight_number`, `terminal`). Up to 5 stops between pick-up and drop-off.
  `distance_km` comes from the FE's road route (OSRM), as in the Portal.
- `contact`: `{ "me": true }` (the booker) or `{ "name", "phone" }` (a mobile of any country with its code; without a code, Singapore:
  8 digits starting with 8 / 9). It is written on
  every trip as the contact on the day.
- `agree: true` is required (charter terms + cancellation policy).
- Pay Myself: `"payer": "self", "method": "card" | "paynow"`; Personal may add `"receipt": { "name", "uen", "address" }`.
- Book Again: add `"copied_from_id": <booking id>` (§8).
- `submit_token`: make one (a UUID) when the New Booking form opens and send it with every Pay / Send for Approval of that
  form, retries included. The same token again → `200` with the booking already made (nothing new, nothing charged twice):
  open it as if it had just been sent. Start a new token for the next booking (Book Again included).
- Pay Myself: a vehicle with no price on the rate card → `422 no_price` "We can't price a Van online. Call SimpleDrive or
  pick another vehicle" (only happens if the form's list is out of date).
- Answer: `201` + the booking (§3). Organisation: `pending` with the approver (or straight to the company when no flow
  applies); Pay Myself / Personal: paid at once (simulated), `pending` until the company confirms.
- The submit button reads **Send for Approval** (organisation) or **Pay** (Pay Myself).

## 5. Pick a Point

Search (OneMap, ≥ 3 characters), the map with a fixed pin, and the address under the pin are **FE** (no API). The lists:

`GET /app/bookings/points?account=` →

```json
{ "data": { "org_name": "St. Stephen's School", "can_save_org": false,
  "org": [ { "id": 3, "kind": "org", "name": "School Gate (Siglap View)", "address": "20 Siglap View, Singapore 455789", "lat": 1.3156, "lng": 103.9262,
             "note": "Bus bay beside the guardhouse", "by": "Ops Manager" } ],
  "mine": [ { "id": "home", "kind": "home", "name": "Home", "address": "Blk 123 Tampines St 11, Singapore 521123", "lat": 1.35, "lng": 103.95, "note": null, "by": null } ],
  "recent": [ { "id": null, "kind": "recent", "name": "Science Centre Singapore", "address": null, "lat": 1.33, "lng": 103.74, "note": null, "by": null } ] } }
```

- **`org`** ("St. Stephen's School Points", sub "Saved by St. Stephen's School's booking admins"): school accounts only.
- **`mine`** (My Points): the person's own, on every account; Personal also has **Home** (the Family's address).
- **`recent`**: the last 5 different points of this account's bookings that are not saved already. Filter the lists by the
  search text in the FE.
- Save This Point: `POST /app/bookings/points { account, to: "me" | "org", name, address, lat, lng, note }` → `201` the point.
  `to: "org"` only when `can_save_org` (the school's booking admins), else `403`. Same name twice → `422`. Editing a saved
  point's note on the confirm screen changes **this booking only** (send it as the point's `note`).

## 6. Accept Changes / Can't Accept

Status `changed` (the company changed a trip). The banner text lists the changes.

- **Accept Changes**: `POST /app/bookings/:id/accept_changes` → the booking. Every changed trip goes back to the company
  (flash "Changes accepted. SimpleDrive is notified").
- **Can't Accept / Reply Again** (sheet `reply`): `POST /app/bookings/:id/reply { reason, message }` → the booking. `reason`
  one of "The new time does not work", "We need the buses we asked for", "The price is more than approved", "Something else".
  The booking stays as it is; the note becomes "You replied. SimpleDrive is sending another option" and the button "Reply
  Again". The company sees the reply in Convoy OS.
- No changes waiting: `422 no_changes`.

## 7. Cancel

The fee comes from the **booking's cancellation policy** (the copy kept when it was sent; older bookings: the client's
policy now), per trip by the tier that applies now, on the trip's price incl. GST (V3 F1; the fixed 24 / 48-hour rule is
gone). The word is always "cancellation fee".

`GET /app/bookings/:id/cancel` → the choices with the fee **before** sending:

```json
{ "data": { "reasons": ["Trip postponed", "Trip called off", "Booked by mistake", "Booking again with changes", "Other reason"],
  "scopes": [
    { "key": "booking", "label": "Whole Booking", "trip_ids": [40, 41], "fee": "340.0", "fee_text": "S$340.00 incl. GST", "confirmed": true,
      "policy_text": "Free if cancelled 48 hours or more before pick-up; 50% of the trip price if less than 48 hours before; the full price on the day of the trip. Fees include GST.",
      "policy_copied": true,
      "rows": [ { "trip_id": 40, "label": "Ad Hoc / Charter | Tue 17 Nov 8:00 AM", "tier": "50%, less than 48 hours before", "fee": "340.0" },
                { "trip_id": 41, "label": "Ad Hoc / Charter | Wed 25 Nov 9:00 AM", "tier": "Free, 48 hours or more before", "fee": "0.0" } ],
      "note": "SimpleDrive confirms the cancellation and the cancellation fee. The buses stay booked until then." },
    { "key": "day-31", "label": "Day 1 | Tue 17 Nov", "trip_ids": [40], "fee": "340.0", "fee_text": "S$340.00 incl. GST", "…": "…" } ] } }
```

- Scopes: **Whole Booking** ("Rest of the Booking" once part has gone), each **Day** (several days), each **Trip** (a day with
  several trips). Only trips not cancelled, declined or already asked about, not started (pick-up time not passed) and not
  under way. `scopes: []` → no Cancel button (and a trip under way: `actions.call_ops`).
- The sheet lists `rows` (each trip with its tier, "Free, not confirmed yet" for trips the company has not confirmed, and its
  fee), the total `fee_text` ("S$340.00 incl. GST"; "incl. GST" only when the company charges GST), `policy_text` under it,
  and `note`. Fee box red when `fee` > 0, green otherwise.
- Send: `POST /app/bookings/:id/cancel { scope: key, reason, note }` → the booking + `meta: { cancelled_trip_ids, request_id }`.
  - Trips not confirmed yet are **cancelled at once** (free; a Personal booking is refunded for them; flash "Booking cancelled" /
    "Day cancelled").
  - Confirmed trips become a **request** the company confirms (possibly with a lower fee) or declines in Convoy OS (flash
    "Cancellation request sent to SimpleDrive"); the booking shows Cancel Requested / `cxreq`. The fee is measured when you
    send it, not when the company confirms.
  - Button label: "Cancel Booking / Day / Trip" (nothing confirmed) or "Send Request"; second button "Keep Booking".
- `422`: "Pick a reason"; `not_cancellable` (the scope is gone: e.g. the trip started meanwhile).
- After the company confirms, the detail's `cancel_parts` (and rows) show it:
  `{ id, scope, label, status: open | done, fee, policy_fee, fee_type: none | policy | reduced | waived, fee_text, billing, refund, due, reason,
  requested_at, trips: [{ trip_id, tier, fee }] }` — `fee_text`: "S$40.88 incl. GST cancellation fee, S$34.12 refunded"
  (paid), "S$90.00 incl. GST cancellation fee, on St. Stephen's School's next invoice" (school / company), "no cancellation
  fee", or for a request "S$45.00 incl. GST cancellation fee if confirmed". The company's reason for lowering a fee is never sent.

## 8. Book Again

Sheet `dup`: `GET /app/bookings/:id/copy?first_day=YYYY-MM-DD` (call it again when the date changes; without `first_day` the
new dates are `null`).

```json
{ "data": { "from": { "id": 12, "number": "SD26000012", "title": "P5 Zoo Excursion" }, "first_day": "2026-12-24", "shift_days": 32,
  "days": [ { "was": "2026-11-22", "date": "2026-12-24", "trips_count": 1, "flag": null },
            { "was": "2026-11-23", "date": "2026-12-25", "trips_count": 1, "flag": "Christmas Day" } ],
  "payer": "client", "account": "link-10",
  "booking": { "title": "P5 Zoo Excursion", "notes": null, "client_bill_fund_id": 3, "client_site_id": null, "days": [ "… §4.3 shape" ] } } }
```

- Rows: "Was Sun 22 Nov" → `date`, `flag` (orange: "Weekend" or the public holiday's name). `first_day` before today → `422
  "Pick a date from today"`.
- Continue opens New Booking prefilled with `booking` (trips, points, driver notes, buses, passengers, notes; **not** the PO,
  flights or approval) and `payer`; the price is estimated again. Send it with `copied_from_id` → the new booking's rows show
  "Copied from SD26000012".

## 9. Track Buses

`GET /app/bookings/:id/track` (only when `actions.track`; else `404`):

```json
{ "data": { "id": 12, "number": "SD26000012", "title": "P5 Zoo Excursion", "company": { "name": "SimpleDrive", "ops_phone": "+65 6123 4567" },
  "trips": [ { "booking_trip_id": 40, "kind_label": "Ad Hoc / Charter, Two Way", "live": true,
               "depart": { "time": "08:00", "name": "St. Stephen's School" }, "arrive": { "name": "Singapore Zoo" },
               "return_text": "Return leaves Singapore Zoo at 12:30 PM", "badge": "1 of 2 here",
               "route": [ [1.3156, 103.9262], [1.4043, 103.793] ],
               "buses": [ { "n": 1, "occurrence_id": 900, "way": "there", "plate": "PC7475L", "desc": "Scania",
                            "driver": { "name": "Eric Pang", "photo": null, "phone": "+6592104100" },
                            "state": "on_the_way", "state_text": "On the way | 1.8 km | about 7:56 AM", "eta_at": "…", "km": 1.8, "since": null,
                            "position": { "lat": 1.32, "lng": 103.92, "heading": 90, "recorded_at": "…" } } ] } ] } }
```

- Header "`number` · `company.name`", badge `badge`; caption / times from `depart`, `arrive`, `return_text`. Map: `route`,
  numbered markers from `buses[].position` (only while on the road), Fit buses / Fit route are FE. Live: `TrackChannel`
  `screen: "booking_track"`, `booking_id` ([../websocket.md § 4](../websocket.md#4-convoy-app-screens-trackchannel)): `position`
  moves the marker of `buses[].occurrence_id`, `run_changed` → fetch again, `gone` → the last bus is done. No polling.
- Bus row: number, avatar, name, plate, `desc`, `state_text` (`here` green, `on_the_way` orange), **Call driver** with
  `driver.phone` (on the day only). `way: "back"` = a bus of the return. Foot: "Driver numbers show on the day of the trip only.
  For changes, call the provider." + call `company.ops_phone`.

## 10. Money: what is paid and when

- **School / company** (`payer: "client"`): nothing is paid in the app. Amount = the estimate, or the confirmed price once
  every trip left is confirmed; a cancellation fee goes on the organisation's next invoice. "Invoiced after the trip".
- **Personal / Pay Myself** (`payer: "self"`): paid **when sent** (simulated: card or PayNow is "collected" at once; card fee from
  the company's Finance Settings). Amount = what you paid less refunds. Refunds happen at once when unconfirmed trips are
  cancelled, when the company declines a trip, and when it confirms a cancellation (less the cancellation fee). These bookings
  are settled in the app; the company does not invoice them again. If the company confirms at a different price, what you paid
  does not change.

## 11. Errors

| Code / HTTP | When |
| --- | --- |
| `404` | not one of your accounts / bookings; Track Buses with nothing on the road |
| `422 terms` | "Agree to the charter terms to continue" |
| `422` | "Pick the fund to bill", "Pick who pays", "Personal bookings are paid by you", "Pick how to pay", "Enter the contact name and a valid mobile number", "Enter the company name and billing address for the receipt", "Add a mobile or email to your account first", the booking rules of §4.1 (date from today, seats, …), "Pick a date from today" |
| `422 no_price` | Pay Myself with a vehicle the rate card has no price for: "We can't price a <type> online. Call <company> or pick another vehicle" |
| `422 no_changes` | Accept / reply with nothing changed |
| `422 not_cancellable` | the scope can't be cancelled any more |
| `403` | saving an organisation point without being its booking admin |
| `422 cannot_book` | form / estimate / create on a Personal account with `can_book: false` (field `account`) |
| Add a Booking | `invalid_code`, `view_only`, `not_found`, `already_added`, `over`, `contact_company`, `last4_needed`, `last4_wrong`, `link_locked` (422, field `code` or `last4`); `429 too_many_requests` (§12) |

> **Driver name (V3 G4):** every driver `name` / `photo` here is what the company shows its customers: its Display Name and Display Photo for the driver, else the driver's first name and the photo they shared. The full name is never sent.

## 12. Add a Booking by Booking ID

Bookings › **Add a Booking** (sheet `addbk`, V8-B3). Someone else's booking (for example a request sent on the public Booking
Form, or a booking the office made by phone) is added by its **Booking ID** (`code`, 8 letters and digits) and then shows in
the person's **Personal** account of that company, where they read, track, cancel and accept changes as usual. Adding it does
not close its web link ([public-booking-link.md](../public-booking-link.md)).

**Input:** what the person typed or pasted: `K7MP3XQT`, `k7mp-3xqt`, or a full link `https://convoy.sg/booking/K7MP3XQT`
all work (the server normalises it). The email's **Get the Convoy App** link opens this sheet with `?code=` filled in (fe-updates
25/12).

### 12.1 Find: `GET /app/bookings/link/preview?code=`

```json
{ "data": { "code": "K7MP3XQT", "company": { "name": "SimpleDrive", "logo": null }, "route": "Bishan MRT Station to Gardens by the Bay",
  "first_date": "2026-11-04", "days_count": 2, "trips_count": 2, "status": "pending", "status_label": "Pending",
  "last4_needed": true, "locked": false, "locked_until": null } }
```

- The teal card: `company.name`; `route` (first trip's first point to last point, or "By the hour from …"); "`first_date` |
  `days_count` days, `trips_count` trips | `status_label`" (as the prototype `fS`). Button **Find Booking** → **Add Booking**.
- `last4_needed: false` when one of the account's mobiles is the mobile used to book (last 8 digits equal): the ID alone is
  enough. Else show **Last 4 Digits of the Mobile Number Used to Book**. `locked: true`: 5 wrong tries (here or on the booking
  link) locked it until `locked_until`.

### 12.2 Add: `POST /app/bookings/link { code, last4 }`

`last4` only when `last4_needed`. → `201` with the **booking detail** (§3; `account` = `personal-<company_id>`). Toast
"Booking added", switch to that account and the tab of the booking's `tab`.

Added bookings in the list and detail have **`linked: true`**:
- **Share View-Only Link** (`view_url`, for passengers: trips and bus, no price or cancel). No **Book Again** (`actions.book_again:
  false`).
- No approvers or approval steps; rows: Requested by, Contact on the day, Bill to, Payment, ….
- Cancel (§7) and Accept Changes (§6) work as on the person's own bookings (recorded as the person, "Convoy App"). A public
  request with no client yet: every part is cancelled at once, no fee.
- Card note "Added with Booking ID K7MP3XQT" (when nothing else is worth saying).

### 12.3 Errors

All `422`, with `fields [{ field: "code" | "last4", code, message }]` (show under the input):

| Code | Message |
| --- | --- |
| `invalid_code` | "The Booking ID has 8 letters and numbers" |
| `view_only` | "This ID is view only. Ask for the Booking ID" |
| `not_found` | "No booking with this ID. Check the Booking ID in the booking email" |
| `already_added` | "This booking is already in your list" (added before, or one of your own bookings) |
| `over` | "This booking is over (last trip …)" |
| `contact_company` | the booking has no mobile to check (another mobile can't add it) |
| `last4_needed` | "Enter the last 4 digits of the mobile number used to book" |
| `last4_wrong` | "These digits do not match the booking … N tries left" (`details.tries_left`) |
| `link_locked` | "Too many wrong tries. Adding this booking is locked until HH:MM …" (`details.locked_until`); the lock is shared with the booking link's Cancel / Accept |

`429 too_many_requests` (`Retry-After`, `details.retry_after`): 20 unknown IDs an hour per account (production).

