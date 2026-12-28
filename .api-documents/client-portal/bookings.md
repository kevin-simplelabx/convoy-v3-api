# Client Portal — Bookings, New Booking, Accept Changes, Cancel

Bookings the client asks the transport company for (Ad Hoc / Charter one way or two way, Disposal, Airport Transfer).
Who sees what: everyone sees the bookings they made; every role but Member also sees the bookings for the sites they
cover (a booking with no site — made by the transport company — only for Super Admin, Admin, Finance Admin). Bookings
cannot be edited or given a title in the portal (not in the design); they can be cancelled (§ 6, V3 F1).

## 1. Statuses

| Trip `status` | `status_label` | Means |
| --- | --- | --- |
| `awaiting_approval` | Awaiting Approval | Waiting for the client's own approval flow ([approvals](approval-flows.md)) |
| `sent` | Sent to Transport | With the transport company, not confirmed yet |
| `changed` | Changes to Review | The transport company changed it: Accept Changes (§ 5) |
| `confirmed` | Confirmed | In their Scheduler; `buses` once a bus is on |
| `declined` | Declined | By the transport company, or in the client's approval flow (`rejection.by_client`) |
| `cancelled` | Cancelled | |
| `cancel_requested` | Cancellation Requested | Confirmed, a cancellation request waits for the transport company (§ 6) |

Booking `status`: every trip declined / cancelled → `cancelled` (at least one cancelled) or `declined`; else any
`cancel_requested` → `cancel_requested`; else any `changed` → `changed`; else any `awaiting_approval`; else any `sent` →
`sent`; else `confirmed`. Use the same badge words (Cancellation Requested: warning).

## 2. List

`GET /portal/bookings?tab=upcoming|awaiting|past&page=&limit=` — newest first, 50 a page by default. `meta.counts { upcoming, awaiting, past }`
for the tab labels ("Awaiting Approval 2").

- **Upcoming**: a day today or later (bookings waiting for approval included). **Awaiting Approval**: a trip waiting for
  the client's approval. **Past**: every day before today.

```json
{ "id": 9, "number": "SD26000008", "code": "K7MP3XQT", "view_url": "https://convoy.sg/view/V9HD4RWN", "status": "sent", "status_label": "Sent to Transport", "service_for": null,
  "coordinator_name": "Priya Raman", "estimate_amount": "1240.0", "created_at": "2026-11-04T10:00:00+08:00",
  "site": { "id": 1, "name": "Mapletree Business City" },
  "booked_by": { "name": "Priya Raman", "in_portal": true, "me": true },
  "dates": [ "2026-11-13" ],
  "billed_to": { "name": "Google Asia Pacific Pte. Ltd.", "uen": "200817984R", "own": false },
  "trips": [ { "id": 21, "date": "2026-11-13", "kind": "two_way", "kind_name": "Ad Hoc / Charter, Two Way", "label": null,
               "start_time": "08:30", "return_time": "14:00", "hours": null, "pax": 38, "from": "St. Stephen's School",
               "to": "Sentosa, Siloso Beach", "stops": 0, "status": "sent", "status_label": "Sent to Transport",
               "estimate_amount": "1240.0", "buses": [], "changes": null } ] }
```

`code` = the Booking ID, `view_url` = the View-Only link for passengers (V8-B1, [public-booking-link.md](../public-booking-link.md)).

Card: number, site chip, "By <coordinator_name> | <first date> to <last date>", estimate (S$, 2 dp), status badge, a row
per trip ("<start>, back <return>" / "<start>, <hours> h"; "<from> to <to>" or "Disposal from <from>"; Disposal note
"Estimate charged first, extra hours or km billed after the trip"; `changes` → "Changed by <transport company>: …"),
footer "Billed to <name> | UEN …" (`own`: the site's own entity).

## 3. Booking detail

`GET /portal/bookings/:id` → the list fields plus `coordinator_org`, `coordinator_email`, `coordinator_phone`,
`po_number`, `cost_centre`, `notes`, `attachments [{ id, url, name, size, content_type }]` (signed links), and each trip
in full:

| Trip field | Shown as |
| --- | --- |
| `airport_direction`, `flight_number`, `terminal`, `wait_minutes`, `meet_and_greet`, `signboard_name` | Airport: Arrival / Departure, Flight, Terminal, Free Waiting (min after landing), Meet and Greet (+ signboard) |
| `luggage_on`, `luggage_cabin`, `luggage_medium`, `luggage_large`, `luggage_extra_large`, `luggage_oversized` | Luggage by size. **Flat**, the same names as the request and Convoy OS (no nested `luggage`) |
| `own_way_back` | Two Way: `true` when the way back has its own points, `false` when it is the way there reversed; always a boolean (`false` for other kinds) |
| `contact_name`, `contact_phone`, `note` | Contact on the Day (else "The coordinator"), Note to the Driver |
| `points`, `back_points` (`[{ name, address, lat, lng, use, note, vias }]`) | Route: Pick-up, Stop n, Drop-off (way back for Two Way). `vias` = the dragged path's waypoints (V7-F1): `vias` = the waypoints of the dragged route path between this point and the next one of the same way: `[{ "lat": 1.31, "lng": 103.81 }]` (up to 25; `[]` or missing = Reset Path, the road the router picks; the last point has none). Send every point with its `vias` on each save: the points are rebuilt, and a point that moved (or was added, removed, reordered) drops the `vias` of its own leg and of the point before it unless the same save sends new ones for that leg. A way back without its own points (the way there reversed) has no `vias`. Sent with New Booking and kept on the trip; they reach the Scheduler trip on approval |
| `vehicles [{ vehicle_type_id, name, seats, count }]`, `seats_requested` | "2 x 13-seater", "26 seats for 20 passengers" |
| `estimate_lines`, `estimate_amount` | Estimate lines and total |
| `buses` | Bus Assigned: plates; empty and `confirmed` → "Not yet. <company> assigns it after confirming" |
| `acknowledgement { at, by, how }` | "Changes accepted by <by> (<how>)" |
| `rejection { at, by, by_client, reason }` | "Declined by <by>: <reason>" (`by_client`: in your approval flow) |
| `can_accept_changes` | Show **Accept Changes** |
| `cancellation` | always `{ status, text, can_cancel }`: `status` `requested` \| `cancelled` \| `live`, or `null` with `text` `null` when there is nothing to show — the line under the trip (`text`) and **Cancel Trip** (`can_cancel`) (§ 6) |

**Payment** (V3 F2): `payment: { key, label, tone, sub, timing, timing_label, timing_text, copied }` → a badge `label` (`tone`)
beside the booking status, and a Payment line: `sub` (why: invoice number, amount, due date) and "When you pay:
`timing_text`". Labels: Not Invoiced Yet, Awaiting Payment, Due Now, Overdue, Partly Paid, Paid (paid before the trip);
Billed After Trip, Invoiced (after the trip); Refund Due, Refunded, Balance Due (after a cancellation). Worked out by
the transport company from its invoices, read only here. `sub` "Invoice being prepared" = the company makes its invoices in
its own software and has not made this one yet (V3 F3). `copied: false` = an older booking that follows your current setting.

Each booking also has `approval` (the client's own approval: progress, who it waits for, Approve / Decline):
[approvals.md § 4](approvals.md#4-the-approval-on-a-booking); `null` when the flow was off.

## 4. New Booking

| Step | Call |
| --- | --- |
| Open the form | `GET /portal/bookings/form` |
| Live estimate and approval preview (on every change, debounced) | `POST /portal/bookings/estimate { booking }` (nothing saved) |
| Service For › Add New Customer (main contractors) | `POST /portal/end_customers { name }` → `{ id, name }` (the same name, any case, is reused; it goes on the client's End Customer list, not into Managed Clients) |
| Submit for Approval / Send to <company> | `POST /portal/bookings { booking }` → `201`, the booking (§ 3) + `approval` |

Only `can.book` roles (not Finance roles). `GET /portal/bookings/form`:

```json
{ "coordinator": { "name": "Priya Raman", "email": "priya.raman@google.com" }, "site_required": true,
  "sites": [ { "id": 1, "name": "Mapletree Business City", "address": "…", "lat": 1.2747, "lng": 103.7993,
               "billed_to": { "name": "Google Asia Pacific Pte. Ltd.", "uen": "200817984R", "own": false } } ],
  "main_contractor": false, "end_customers": [],
  "vehicle_types": [ { "id": 3, "name": "Minibus", "seats": 13, "min_seats": null, "vip": false, "short": "Minibus 13 seats" },
                     { "id": 4, "name": "MPV VIP", "seats": 6, "min_seats": null, "vip": true, "short": "MPV VIP 6 seats" } ],
  "rate_card": { "id": 1, "name": "Standard Rates" }, "company": { "name": "SimpleDrive", "country": "SG" },
  "limits": { "days": 10, "span_days": 10, "trips_a_day": 10, "vehicles_a_trip": 10, "stops": 5, "files": 10, "file_mb": 5 } }
```

- Site: only `sites` (pre-pick when there is one); hint "Billed to <name> | UEN". Required when `site_required`.
- Changi terminals T1–T4 only when `company.country` is `SG`. Vehicle sizes: only `vehicle_types` (the client's
  Bookable Vehicles), shown by type name with `short` ("Minibus 9–11 seats", "Premium Coach 23 seats") and a VIP badge when
  `vip`; `min_seats` is the fewest seats of a range (null = exactly `seats`). Seat counts for "26 seats for 20 passengers"
  use `seats` (the most). `rate_card: null` → "No rate card yet. <company> prices this booking."

`booking` (same trip fields as Convoy OS, [trips § Bookings](../convoy-os/trips.md); no `client_id`, no standby):

```json
{ "client_site_id": 1, "client_end_customer_id": null, "service_for": null, "coordinator_name": "Priya Raman",
  "coordinator_email": "…", "coordinator_phone": "…", "po_number": "PO-1", "cost_centre": null, "notes": null,
  "days": [ { "date": "2026-11-13", "trips": [
    { "kind": "one_way", "label": "WEN", "start_time": "09:00", "pax": 10,
      "points": [ { "name": "Changi Airport T3", "use": "pu", "lat": 1.355, "lng": 103.987, "note": "Wait at Gate B" },
                  { "name": "Marina Bay Sands", "use": "do" } ],
      "vehicles": [ { "vehicle_type_id": 3, "count": 1 } ], "contact_name": null, "contact_phone": null, "note": null } ] } ] }
```

Trip luggage is **flat**, as in Convoy OS: `luggage_on`, `luggage_cabin`, `luggage_medium`, `luggage_large`, `luggage_extra_large`,
`luggage_oversized` (integers). A trip with a nested `luggage { cabin, … }` object is refused with `422` code `luggage_flat`
(on both `estimate` and Submit), never silently dropped.

Service For: send `client_end_customer_id` (a customer from the form's `end_customers` or `POST /portal/end_customers`). `service_for`
is optional free text; when it is blank and a customer is picked, the customer's name is stored in it.

With files: send multipart, `booking` = that JSON as a string, `files[]` = up to 10 files of 5 MB each.

Estimate answer: `{ trips: [{ date, kind, amount, amount_with_gst, lines, without_rate, distance_note }], total, gst_on, total_with_gst, rate_card, billed_to, approval }`.
Prices are before GST; when the company charges GST on top (`gst_on: true`) show `amount_with_gst` / `total_with_gst`
("S$87.20 incl. GST"), else both are `null`. `distance_note` = `"plus distance"` when the rate card charges by distance and the
trip has no `distance_km` yet: show it after the price. Send `distance_km` / `return_distance_km` (road km of the path on the
form) on each trip, they are saved with the booking. Public holidays use the Weekend and PH rate (same as Convoy OS).

`approval` is the [Try a Booking](approval-flows.md#3-try-a-booking) shape for this booking (site, the person, trip types,
total, days ahead): `need: true` → "Rule: <name>", the steps with names ("No one else is on this step, so it goes to the
Admins" when `fallback`), "Then it goes to <company>", button **Submit for Approval**; `need: false` → "Goes straight to
<company>", button **Send to <company>**.

Rules (`422`, as in Convoy OS plus the portal's): "Pick the site this booking is for", "Pick one of your sites", "The first
day can't be in the past", "Days must be no more than 10 days apart", "No more than 10 trips a day", "<date>: enter the number
of passengers", "<date>: 20 passengers but 13 seats. Add a vehicle or pick a bigger one", "<date>: pick vehicle types the
company offers", "<date>: up to 5 stops", "<date>: no more than 10 vehicles a trip", "<file> is over 5 MB".

On Submit the booking gets its number (e.g. `SD26000008`) and its `approval` ([approvals § 4](approvals.md#4-the-approval-on-a-booking)). Needs approval → its trips are `awaiting_approval` (toast
"Booking <no> submitted. <first step names> approves it first", open the Awaiting Approval tab); else `sent` (toast
"Booking <no> sent to <company>") and the transport company is told.

## 5. Accept Changes

`PATCH /portal/booking_trips/:id/accept_changes` (a `changed` trip; `can_accept_changes`) → the booking (§ 3). The trip goes
back to `sent` for the transport company to confirm; `acknowledgement` = `{ by: <you>, how: "Client Portal" }`. Toast: "Changes accepted".

## 6. Cancel (V3 F1)

The transport company's **cancellation policy** applies (a copy kept on the booking when it was sent; older bookings use the
client's policy now). The word is always "cancellation fee"; fees include GST and say "incl. GST" when the company charges GST.

**Who can cancel**: the person who booked, Super Admins, Admins, and the Site Super Admins / Site Admins of the booking's
site. Everyone else sees the policy and the status only (`can_cancel: false`; `POST` answers `403`).

Booking detail `cancellation` (the **Cancellation Policy** box):

```json
"cancellation": {
  "policy_text": "Free if cancelled 48 hours or more before pick-up; 50% of the trip price if less than 48 hours before; the full price on the day of the trip. Fees include GST.",
  "policy_copied": true, "can_cancel": true,
  "request_text": "Cancellation requested, waiting for SimpleDrive to confirm (1 trip).",
  "log": [ { "id": 13, "kind": "cancellation", "status": "done", "source": "portal", "scope": "booking", "requested_by_name": "Priya Raman",
             "requested_at": "…", "reason": "Team offsite cancelled", "cancelled_by_name": "SimpleDrive", "cancelled_at": "…",
             "items": [ { "booking_trip_id": 7, "date": "2026-12-06", "start_time": "08:30", "label": "Ad Hoc / Charter", "price": "95.92",
                          "confirmed": true, "tier": "25%, less than 48 hours before", "policy_fee": "23.98", "fee": "11.99" } ],
             "value": "191.84", "policy_fee": "47.96", "fee": "23.98", "fee_type": "reduced", "gst_on": true,
             "paid_amount": null, "billing": "next_invoice", "refund_amount": "0.0", "due_amount": "0.0", "bill_to_name": "Google Asia Pacific",
             "summary": "Cancellation fee S$23.98 incl. GST, reduced from S$47.96 incl. GST. Charged on your next invoice." } ] }
```

- Show `policy_text`, **Cancel Booking** when `can_cancel`, `request_text` (orange) when not null.
- `log`: requests waiting (`status: open`) and cancellations done (`kind: cancellation`), newest first. Show `summary`:
  the final fee, "reduced from S$X" / "fee waived by <company>", then the money: "Charged on your next invoice." (billed
  after the trip), "You paid S$110.00 for these trips: S$103.12 will be refunded." / "… refunded in full." / "… S$X is
  still due." (prepaid). `fee_type`: `none` / `policy` / `reduced` / `waived`. The transport company's internal reason is
  never sent; what the office did shows the company's name (`cancelled_by_name`).
- Trip line (`trips[].cancellation.text`): "Cancellation requested, waiting for SimpleDrive. Fee if confirmed S$43.60 incl.
  GST (50%, less than 48 hours before)", "Cancelled … Cancellation fee …", or, for a trip under way, "Under way. To cancel,
  call SimpleDrive on +65 6123 4567" (`status: live`, no Cancel Trip).

| Step | Call |
| --- | --- |
| Open the dialog | `GET /portal/bookings/:id/cancel` |
| Cancel Now / Send Cancellation Request | `POST /portal/bookings/:id/cancel` `{ "scope": "booking" \| "day-<id>" \| "trip-<id>", "reason": "optional" }` → the booking (§ 3), `meta { cancelled_trip_ids, request_id }` |

```json
{ "data": { "policy_text": "Free if cancelled 48 hours …", "gst_on": true,
  "kinds": [ { "key": "booking", "label": "Whole Booking" }, { "key": "trip", "label": "One Trip" } ],
  "choices": [ { "key": "booking", "scope": "booking", "label": "Whole Booking", "total_fee": "32.70", "fee_text": "S$32.70 incl. GST",
                 "what": "1 trip is not confirmed yet: cancelled at once, no fee. 1 confirmed trip goes to SimpleDrive as a request. It stays booked until SimpleDrive confirms; the cancellation fee if confirmed is S$32.70 incl. GST.",
                 "action": "Send Cancellation Request",
                 "rows": [ { "booking_trip_id": 7, "date": "2026-11-03", "start_time": "09:00", "label": "Ad Hoc / Charter", "tier": "50%, less than 48 hours before", "fee": "32.7" },
                           { "booking_trip_id": 8, "date": "2026-11-03", "start_time": "15:00", "label": "Ad Hoc / Charter", "tier": "Not confirmed yet: cancels now, free", "fee": "0.0" } ] },
               { "key": "trip-7", "scope": "trip", "label": "Tue 3 Nov 9:00 AM | Ad Hoc / Charter", "…": "…" } ] } }
```

- **Whole Booking / One Day / One Trip** from `kinds` (One Day only when 2+ days can be cancelled, One Trip when 2+ trips);
  then a Day or Trip picker from the `choices` of that `scope`. For the picked choice: its `rows` (tier and fee), the total
  `fee_text`, `what`, an optional reason, and the button `action` ("Cancel Now" when nothing is confirmed, else "Send
  Cancellation Request"). Empty `choices` → "Nothing here can be cancelled now".
- Trips not confirmed yet are cancelled at once, free. Confirmed trips become a request: they stay booked (status
  `cancel_requested`) until the transport company confirms in Convoy OS, possibly with a lower fee, or declines.
- 422 `code: "not_cancellable"` when the choice has gone meanwhile (a trip started, or was already asked about).
- Emails E14 / E15 are not sent yet.

