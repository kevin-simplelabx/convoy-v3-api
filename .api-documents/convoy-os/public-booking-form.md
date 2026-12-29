# Public Booking Form (settings)

Plan & Dispatch > Client Requests > Public Booking Form (prototype `logic/mixins/pubbk.js`). The settings of the company's
public page `convoy.sg/<slug>/booking`. The public page's own API (read by slug, estimate, send a request; V7-E2) is in
[§ Public page](#public-page-booking-form-v7-e2) below.

Auth: staff Bearer token. Every company user can read and change (like Bookings); Convoy Admin reads only (403 on change).

## GET `/api/v1/public_booking_form`

Before the first save nothing is stored: the response holds the defaults (`saved: false`).

```json
{ "data": {
  "enabled": false,
  "slug": "simpledrive",
  "url": "https://convoy.sg/simpledrive/booking",
  "old_slugs": [],
  "saved": false,
  "show_estimate": true,
  "rate_card_id": null,
  "card": { "id": 1, "name": "Standard Rates", "default": true },
  "rate_cards": [ { "id": 1, "name": "Standard Rates", "default": true, "priced_vehicle_type_ids": [2, 3] } ],
  "vehicle_type_ids": [2, 3],
  "vehicle_types": [ { "id": 2, "name": "Van", "seats": 13, "min_seats": null, "vip": false, "short": "Van 13 seats",
                       "label": "Van | 13 seats", "offered": true, "priced": true } ],
  "requests_count": 0,
  "set_by": null,
  "set_at": null,
  "can_edit": true
} }
```

| Field | Meaning |
| --- | --- |
| `enabled` | Form open. Off by default |
| `slug` | Short name in the link. Default: from the company's short name (else name), without Pte / Ltd / Co ...; numbered (`simpledrive2`) if another company has it |
| `old_slugs` | Earlier short names, newest last, at most 10 (older ones are dropped and free again); the public page redirects them |
| `rate_card_id` | The picked card; `null` = the company's default card |
| `card` | The card that prices the form now (`null` when the company has no card). An archived picked card falls back to the default |
| `rate_cards` | Active cards with the types each one prices (rate above 0), for the "No price on this card" hint and warning before saving |
| `vehicle_type_ids` / `vehicle_types[].offered` | Types offered. Until saved: the ones priced on `card`. Types the company turned off are never listed or offered |
| `vehicle_types[].priced` | Priced on `card`. An unpriced type can be offered; the form then says the company confirms the price |
| `requests_count` | Requests received through the form |

## PATCH (or PUT) `/api/v1/public_booking_form`

Send only what changes. Body: `enabled`, `slug`, `rate_card_id` (`null` = default card), `show_estimate`,
`vehicle_type_ids` (the whole list). Returns the same shape as GET. Every save sets `set_by` / `set_at`; the first save also
stores the default slug and types.

Short name: lower-cased, everything but letters and numbers removed, at most 30. A changed name is kept in `old_slugs`.
A name another company uses or used is refused. The company may go back to one of its own old names.

422 (`error.code`):

| Code | Message |
| --- | --- |
| `slug_required` | Enter the short name for the link |
| `slug_taken` | Another company uses this short name. Pick a different one |
| `vehicle_type_required` | Pick at least one vehicle type |
| `invalid` | Pick vehicle types from the list / Pick a rate card from the list |

Note: when no type has a price on the card and none is saved yet, any save (including turning the form on) answers
`vehicle_type_required` until `vehicle_type_ids` is sent.

## Seed

SimpleDrive: open, `simpledrive`, default card.

## Requests in Bookings

A request arrives as a booking with `source: "public"` and no client. How the Bookings screens handle it (`client: null`,
`client_name`, picking the client, `client_required`): [trips.md § 4](trips.md#4-bookings).

## Public page (Booking Form, V7-E2)

The page anyone opens at `convoy.sg/<slug>/booking` (prototype `Booking Form.dc.html`). **No sign-in.** Never answers
anything about the company's clients, bookings or rate card lines. All three calls take the short name in any case.

| Call | What |
| --- | --- |
| `GET /api/v1/public/booking_forms/:slug` | The page |
| `POST /api/v1/public/booking_forms/:slug/estimate` | Price the trips (nothing saved) |
| `POST /api/v1/public/booking_forms/:slug/requests` | Send Request |

Unknown short name: `404 not_found` "This booking page does not exist. Check the link".

### GET the page

An **old** short name answers only `{ "data": { "redirect_to": "simpledrivesg" } }`: send the visitor to
`/<redirect_to>/booking`. (Estimate and requests still work on an old name, so a page left open keeps working.)

Open form:

```json
{ "data": {
  "slug": "simpledrive",
  "company": { "name": "SimpleDrive", "initials": "SD", "logo": { "url": "/api/v1/downloads/…", "thumb_url": "…", "name": "logo.png", "size": 1234, "content_type": "image/png" }, "time_format": "12" },
  "enabled": true, "preview": false, "closed": null, "preview_text": null,
  "show_estimate": true,
  "vehicle_types": [ { "id": 2, "name": "13-seater", "seats": 13, "min_seats": null, "vip": false, "short": "13-seater 13 seats", "priced": true } ],
  "limits": { "max_days": 10, "max_days_after_first": 9, "max_trips_a_day": 10, "max_stops": 5, "max_vehicles_a_type": 10,
              "max_vehicles_a_trip": 10, "max_files": 5, "max_file_mb": 5, "file_types": ["pdf", "jpg", "jpeg", "png", "webp", "heic", "xlsx", "xls", "csv", "doc", "docx", "txt"] },
  "luggage_sizes": [ { "key": "luggage_cabin", "label": "Cabin", "size": "About 20 in" }, "… medium, large, extra_large, oversized" ]
} }
```

- `company.logo`: `null` → show `initials`. The logo link is signed and expires; read it fresh with the page.
- `company.time_format` (`"12"` / `"24"`): format the page's times with it (the server's texts already follow it).
- `vehicle_types`: only the types the form offers. `priced` is `null` when the estimate is hidden; `false` = the company
  confirms the price for that type.
- `luggage_sizes[].key` is the trip field to send (`luggage_cabin` … `luggage_oversized`).

Closed form (`enabled: false`): only `slug`, `company`, `enabled`, `preview`, and
`closed: { "title": "Online booking is closed", "text": "Please contact SimpleDrive directly." }`.

**Preview** (Open in New Tab / the settings frame): call with `?preview=1` **and** the staff Bearer token. A user of that
company (a Convoy Admin: the company picked at sign-in) gets the full page even while closed, `preview: true` and
`preview_text` ("Preview. Requests sent from here are not saved." + " The form is closed to the public until you turn it
on." while closed). Without a valid token `preview=1` is ignored. The preview uses the **saved** settings; the settings
frame's unsaved choices (vehicle types, show estimate) can be applied by the front end from `GET /public_booking_form`.

### POST estimate

Body (JSON): `{ "days": [ { "date": "2027-01-15", "trips": [ <trip>, … ] } ] }`, the same trip shape as Send Request.
Each trip is priced on the form's card as the Convoy OS booking form prices it (rate card amounts, as on the card).

```json
{ "data": {
  "trips": [ { "day": 0, "trip": 0, "priced": true, "amount": "150.00", "amount_with_gst": null, "distance_note": null },
             { "day": 0, "trip": 1, "priced": false, "amount": null, "amount_with_gst": null, "distance_note": null } ],
  "total": "150.00", "gst_on": false, "total_with_gst": null, "all_priced": false,
  "note": "Not every trip has a price yet. This is an estimate. SimpleDrive confirms the final price before the trip."
} }
```

`day` / `trip` are the indexes as sent. A trip is unpriced when a vehicle type has no price on the card, or no vehicle is
picked. `total` is `null` when nothing is priced (`note`: "SimpleDrive confirms the price when they reply."). Types not
offered are ignored. Send `distance_km` / `return_distance_km` from your road route to price distance (as in Convoy OS).
`gst_on` = the company charges GST on top of its prices: show `amount_with_gst` / `total_with_gst` ("S$87.20 incl. GST");
both are `null` when it does not (or prices already include GST). `distance_note` = `"plus distance"` when the form's card
charges by distance and the trip has no `distance_km` yet: show it after the price. A request saves `distance_km` /
`return_distance_km` with its trips. Call it after a change (debounced), not on every key press: it is rate limited.

422: `estimate_hidden` (the form hides the estimate), `form_closed`.

### POST requests (Send Request)

Multipart: `booking` = the JSON text below, `files[]` = up to 5 files of up to 5 MB (PDF, picture, spreadsheet, Word or
text; the server reads the bytes, so a renamed file is refused). Without files a JSON body `{ "booking": { … } }` works.

```json
{
  "coordinator_name": "Grace Koh", "coordinator_org": "Koh & Partners", "coordinator_email": "grace@example.com",
  "coordinator_phone": "+65 9111 2233", "po_number": "PO-77", "cost_centre": "CC-1", "notes": "Two child seats",
  "days": [ { "date": "2027-01-15", "trips": [ {
    "kind": "two_way", "start_time": "09:00", "return_time": "18:00", "pax": 8,
    "points": [ { "name": "One-North", "address": "…", "lat": 1.2997, "lng": 103.7873, "use": "pu", "note": "Lobby B", "vias": [ { "lat": 1.30, "lng": 103.80 } ] },
                { "name": "Gardens by the Bay", "lat": 1.2816, "lng": 103.8636, "use": "do" } ],
    "back_points": [],
    "vehicles": [ { "vehicle_type_id": 2, "count": 1 } ],
    "luggage_on": true, "luggage_cabin": 2, "luggage_medium": 0, "luggage_large": 0, "luggage_extra_large": 0, "luggage_oversized": 1,
    "contact_name": "", "contact_phone": "", "note": "Wheelchair",
    "distance_km": 18.4, "return_distance_km": 18.4
  } ] } ]
}
```

Trip fields are the Convoy OS booking trip fields ([trips.md § 4](trips.md#4-bookings)) **without** what only the office
sets: `label`, `adults`, `wait_minutes`, `standby`, `return_standby` (ignored if sent), and no `id`s.
- `kind`: `one_way` (Trip), `two_way` (Trip + return), `disposal` (Hourly: `hours`; drop-off optional), `airport`
  (`airport_direction` arrival | departure, `terminal`, `flight_number` (upper-cased), `meet_and_greet`, `signboard_name`).
- `back_points`: the way back only when changed (else the way there reversed); `vias` = road pins to the next point (V7-F1).
- `contact_name` / `contact_phone` empty = the requester.
- A typed address not picked from the list can be sent without `lat` / `lng`; the office finds it.

`201`:

```json
{ "data": { "reference": "SD26000142", "code": "K7MP3XQT", "booking_url": "https://convoy.sg/booking/K7MP3XQT",
            "view_url": "https://convoy.sg/view/V9HD4RWN", "email": "grace@example.com",
            "sent_text": "SimpleDrive will check your request and reply to grace@example.com." } }
```

Show "Request sent", the `sent_text`, the Booking ID (`code`) and **View My Booking** (`booking_url`, the booking link:
[public-booking-link.md](../public-booking-link.md); V8-B1). `reference` is the company's Booking No. Nothing else about the
booking is returned.

Preview (`?preview=1` + staff token): every check runs, nothing is saved, emailed or stored: `200 { "preview": true, "saved": false, "reference": null, "code": null }`.

422 `error.message` (the page's own wording; the trip is named "Day 2, Trip 1: …" when there are several):

| Code | Message |
| --- | --- |
| `form_closed` | Online booking is closed. Please contact SimpleDrive directly |
| `invalid` | Add at least one day · Up to 10 days · Pick a date from today · Two days have the same date. Put their trips under one day · Keep all days within 10 days. Send a second request for later dates · Up to 10 trips a day |
| `invalid` | (Day n, Trip n:) Enter how many passengers · Pick a vehicle · pick vehicle types from the list · up to 10 of each vehicle |
| `invalid` | Enter your name · Enter your mobile number (7+ digits) · Enter your email |
| `invalid` | Up to 5 files · `<name>` is over 5 MB · `<name>`: send a PDF, picture, spreadsheet, Word or text file |
| `too_long` | `<Field>`: up to N characters (name / company 120, email 254, mobile 30, PO / cost centre 60, notes 2000, trip note 1000, point name 200, address 300, point note 500, flight 12, sign 80) |
| `invalid` | The booking form's own checks, with the date: "Fri 15 Jan 2027: enter the pick-up point" (time, drop-off, stops named, up to 5 stops, return after pick-up, hours, …) |

What happens on the server: a booking with `source: "public"`, **no client** (the office picks it in Edit Booking before
it can approve: `client_required`), priced on the form's card, files on the booking; the company's coordinators get the
bell line "New booking request from Grace Koh (Koh & Partners) on the public form"; the requester gets an email copy (E16,
[emails.md](../emails.md)).

### Rate limits (production only)

`429 too_many_requests` with `Retry-After` and `details.retry_after` (seconds), per IP: page 60 a minute, estimate 120 a
minute, requests 5 per 10 minutes and 20 a day; per short name (any IP): 60 requests an hour. Show "Too many tries. Try
again in N seconds". There is no captcha or bot check (decision Q12).
