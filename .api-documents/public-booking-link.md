# Public booking link (Booking Status page)

V8-B1 / V8-B2 (prototype `Booking Status.dc.html`, rules in `logic/bk-link.js`, note `changes/2026-12-23-all-booking-link-page.md`).

Every booking has two IDs, both 8 characters from `23456789ABCDEFGHJKLMNPQRSTUVWXYZ` (no 0, O, 1 or I), random, unique
across all companies, and never changed:

| ID | Field | Web page (FE) | For |
| --- | --- | --- | --- |
| Booking ID | `code` | `https://convoy.sg/booking/<code>` (`booking_url`) | The booker: see, cancel, accept changes; adds the booking to the Convoy App |
| View-only ID | `view_code` (only inside `view_url`) | `https://convoy.sg/view/<view_code>` (`view_url`) | Passengers: status, trips, buses. Nothing else, nothing to change |

The host comes from the server's `BOOKING_WEB_URL` (default `https://convoy.sg`). The company's own `number` (`SD26000141`)
stays the Booking No.

Where the IDs are returned:

| Screen | Fields |
| --- | --- |
| Convoy OS bookings (list row + detail) | `code`, `booking_url` (Edit link), `view_url` (View Only link). Bookings search (`q`) also finds a booking by either ID or a pasted link |
| Client Portal bookings (list + detail) | `code`, `view_url` |
| Convoy App bookings (card + detail) | `code`, `view_url` |
| Public Booking Form `POST …/requests` reply | `reference` (= number, as before), `code`, `booking_url`, `view_url` (Booking ID + View My Booking) |

## The page's API

Public: no sign-in, no token. Base `/api/v1/public`. The ID in the path is read like `bk-link.js` `norm`: small letters and
dashes are fine (`k7mp-3xqt`); the FE should take the ID out of a pasted link before calling.

| Call | What |
| --- | --- |
| `GET /bookings/:code` | The booker's page |
| `GET /view/:view_code` | The view-only page |
| `POST /bookings/:code/cancel` `{ scope, why, last4 }` | Cancel all trips, one day or one trip |
| `POST /bookings/:code/accept` `{ last4 }` | Accept Changes (every trip the company changed) |
| `POST /view/:view_code/cancel` / `accept` | Always `403 view_only` |

Every answer carries `X-Robots-Tag: noindex, nofollow`, `Referrer-Policy: no-referrer` and `Cache-Control: no-store`. The
web page should also set `<meta name="robots" content="noindex, nofollow">` and `<meta name="referrer" content="no-referrer">`
(the ID must not go to other sites), and not load third-party scripts on it. The page's origin must be in the server's
`CORS_ORIGINS`.

### GET `/bookings/:code` (booker)

```json
{ "data": {
  "view_only": false,
  "state": "confirmed",
  "step": 3,
  "last_day": "2026-11-04",
  "company": { "name": "SimpleDrive", "initials": "SD", "logo": { "url": "…", "thumb_url": "…" }, "time_format": "12", "phone": "+65 6123 4567", "email": "ops@simpledrive.sg" },
  "days": [ { "date": "2026-11-04", "today": false, "tomorrow": true, "trips": [ {
    "id": 41, "kind": "one_way", "kind_label": "Ad Hoc / Charter", "start_time": "10:00", "return_time": null, "hours": null,
    "pax": 10, "vehicles_text": "1 × 13-seater", "flight_number": null, "terminal": null, "airport_direction": null,
    "contact_name": "Ben Lim",
    "status": "confirmed", "live": false,
    "points": [ { "name": "Bishan MRT", "address": null, "lat": 1.351, "lng": 103.8485, "note": "Exit A" },
                { "name": "Gardens by the Bay", "address": null, "lat": 1.2816, "lng": 103.8636, "note": null } ],
    "back_points": null,
    "bus_open_at": "2026-11-03T10:00:00.000+08:00",
    "buses": [ { "plate": "PC4821K", "seats": 13, "driver_first_name": "Ahmad" } ],
    "new_time": null,
    "tracking_token": "u8X…",
    "price": "152.60", "rejection_reason": null, "cancellation": null, "note": null
  } ] } ],
  "code": "K7MP3XQT", "booking_url": "https://convoy.sg/booking/K7MP3XQT", "view_url": "https://convoy.sg/view/V9HD4RWN",
  "number": "SD26000231", "po_number": null,
  "booker": { "name": "Rachel Tan", "organisation": "Bishan Hikers", "email": "r***@example.com" },
  "price": { "amount": "152.60", "estimated": false, "gst_on": true, "distance_note": null },
  "cancellation_fee": null,
  "payment": { "key": "not_invoiced", "label": "Not Invoiced Yet" },
  "changes": [], "can_accept": false,
  "policy": { "text": "Free if cancelled 48 hours or more before pick-up; …", "tiers": [ { "when": "hours", "hours": 48, "fee": "pct", "value": 50, "text": "50%, less than 48 hours before" } ] },
  "cancellations": [],
  "cancel": { "can_cancel": true, "kinds": [ { "key": "booking", "label": "All Trips" } ], "reasons": [ "Trip postponed", "…" ],
              "choices": [ { "key": "booking", "scope": "booking", "label": "All Trips", "total_fee": "0.0", "request": true,
                             "action": "Send Cancellation Request",
                             "rows": [ { "booking_trip_id": 41, "date": "2026-11-04", "start_time": "10:00", "label": "Ad Hoc / Charter", "tier": "Free, 48 hours or more before", "fee": "0.0" } ] } ] },
  "check": { "last4_needed": true, "contact_company": false, "locked": false, "locked_until": null, "tries_left": 5 }
} }
```

| Field | Meaning |
| --- | --- |
| `state` | `received` (nothing confirmed), `part` (some trips confirmed), `confirmed`, `changed` (Accept Changes), `cxreq` (a cancellation request waits), `cancelled`, `declined`, `done` (every trip's day has passed). Heading, badge and next-step line as the prototype |
| `step` | How many of Requested, Confirmed, Bus Details, Completed are done (1–4). The steps are hidden for `cancelled`, `declined`, `cxreq` |
| `last_day` | The last trip's day. The link works until it ends (company time) and follows a day moved in Edit Booking. "Both work until …" |
| `company` | Name, logo, the company's phone and email (Call, Email, WhatsApp) |
| `booker` | Who booked: name, organisation, **masked** email (`j***@domain`). Never a mobile number |
| `days[].trips[].status` | `checking` (waiting for the company or the client's approver), `confirmed`, `changed`, `declined`, `cancelled`, `cancel_requested` |
| `live` | The bus is on the road (the driver pressed Start). Line "Under way. To cancel, call <company phone>" |
| `buses` | Plate, seats and the driver's **first name** only, and only from `bus_open_at` (24 hours before the pick-up), also when assigned earlier. Empty before that: "Bus details come 24 hours before the trip" (`step` 2), or "Bus details are coming soon" after `bus_open_at` with no bus yet |
| `new_time` | The run's pick-up time for this day when the office moved it ("New pick-up time: 09:30") |
| `tracking_token` | A shared tracking link of the run (Trip Tracking page `?trk=<token>`, Follow the Bus), only when buses show |
| `price` (trip) / `price` (booking) | Incl. GST when `gst_on`. The estimate until confirmed (`estimated: true`: "Estimated Price"), then the confirmed price. `price.distance_note` = `"plus distance"` while the price is an estimate, the rate card charges by distance and a trip waiting has no km: show it after the price. `null` when the price is 0, or on a public-form request when the form hides its estimate |
| `cancellation_fee` | The fees of the cancellations done |
| `payment` | Payment status of a booking with a client (`null` on a public request) |
| `changes` | Trips the company changed: date, time and the change lines ("Return: 5:00 PM to 4:30 PM"). Show with Accept Changes / Contact |
| `cancellations` | Requests waiting and cancellations done: `summary` is the customer's line (never the office's internal reason) |
| `cancel` | The cancel dialog, as the Client Portal: `kinds` (All Trips, One Day when there are 2+ days to pick, One Trip when 2+ trips), each choice's trips with tier and fee, `total_fee` (confirmed trips), `request` (true: "Send Cancellation Request" and "<company> will confirm by email"; false: "Cancel Now", free). `can_cancel` false: no Cancel Booking button |
| `check` | The last-4 step: `contact_company` true = the booking has no mobile, cancel / accept will answer `contact_company` (show the company phone instead of the 4-digit field); `locked` / `locked_until` after 5 wrong tries |

Never on the page: any phone number but the company's, the client's approval steps, the office's notes.

### GET `/view/:view_code` (view only)

Only `view_only: true`, `state`, `step`, `last_day`, `company` (`name`, `initials`, `logo`, `time_format`), `days` (the trips as above
without `price`, `rejection_reason`, `cancellation`, `note`) and `view_url`. No Booking ID, booker, price, policy, cancel,
changes or company contact. Show the View Only label.

### POST `/bookings/:code/cancel`

Body `{ "scope": "booking" | "day-<id>" | "trip-<id>", "why": "Trip postponed", "last4": "8842" }` (`scope` = a choice `key`;
`why` optional, one of `cancel.reasons` or free text). Rules as the Client Portal / Convoy App (`logic/cancel.js`): trips not
confirmed yet are cancelled at once with no fee; confirmed trips become a request with the fee worked out now, and the
company confirms it (email). A public-form request that has no client yet can be cancelled here (free; the office cannot
cancel it, only decline). In Convoy OS the cancellation shows `source: "link"`, label "booking link" ("… asked to cancel … on
the booking link").

`200 { data: <booker page>, meta: { cancelled_trip_ids: [41], request_id: null } }`.

### POST `/bookings/:code/accept`

Body `{ "last4": "8842" }`. Every trip the company changed goes back to the company, recorded as "Booking Link" by the booker.
`200 { data: <booker page> }`. `422 no_changes` when nothing waits.

### The last 4 digits

Cancel and accept check the last 4 digits of the mobile number used to book (the booking's contact mobile, else the mobile of
the Convoy App account that booked). 5 wrong answers in a row lock both for 1 hour; a right answer resets the count. The page
itself is never locked. The same count and lock cover the Convoy App's Add a Booking (V8-B3, [convoy-app/bookings.md §12](convoy-app/bookings.md#12-add-a-booking-by-booking-id)): wrong digits there count here too.

## Errors

| Status | `error.code` | When | Page |
| --- | --- | --- | --- |
| 404 | `not_found` | No booking with this ID (or not 8 valid characters) | "No booking with this ID. Check the link in your email." |
| 410 | `over` | The day after the last trip. `details: { last_day, company: { name, phone, email } }` (view only: `{ last_day }`) | "This booking is over. Last trip: … Questions? Contact …" |
| 403 | `view_only` | Cancel / accept with a view-only ID | — |
| 422 | `last4_needed` | No 4 digits sent (`fields: [{ field: "last4", code: "required" }]`) | "Enter the last 4 digits" under the field |
| 422 | `last4_wrong` | Wrong digits; `details.tries_left`; `fields` on `last4` | "These digits do not match the booking. … N tries left" |
| 422 | `link_locked` | 5 wrong tries; `details.locked_until` | Lock message with the company phone |
| 422 | `contact_company` | The booking has no mobile number to check | Show Call / Email |
| 422 | `not_cancellable` | The choice can no longer be cancelled (gone, under way, already asked) | Reload the page |
| 422 | `no_changes` | Accept with nothing to accept | Reload |
| 429 | `too_many_requests` | Limits per IP (production): pages 60 / min, cancel + accept 10 / min, **20 unknown IDs an hour** (the rest of the hour); `details.retry_after`, header `Retry-After` | "Too many tries. Try again later" |
