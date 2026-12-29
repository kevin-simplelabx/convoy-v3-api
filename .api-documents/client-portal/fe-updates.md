# Client Portal — answers and changes for the front-end

Answers to the front-end's findings (API-ISSUES.md) about the Client Portal, and the changes the Portal front-end has to
make. Newest first. Each row: the claim, the class, the answer and, for a BE bug, what changed.
Class: **BE bug** (fixed), **Doc gap** (documented now), **FE answer** (works as designed), **Not valid**. **B** = breaking.

## 29/12/2026 — API-ISSUES #63: the company's `time_format` on the Portal and the public pages

| # | Endpoint / field | Class | Answer |
| --- | --- | --- | --- |
| 1 | Portal session / sign-in / `PATCH /portal/session` / shell: `company.time_format` | BE bug | Added (`"12"` / `"24"`). Format every `HH:MM` field with it ([shell](shell.md), [auth § 2](auth.md)) |
| 2 | `GET /public/booking_forms/:slug` `company.time_format` | BE bug | Added ([public-booking-form](../convoy-os/public-booking-form.md)) |
| 3 | `GET /public/bookings/:code`, `GET /public/view/:view_code` `company.time_format` | BE bug | Added, also on the view-only page ([public-booking-link](../public-booking-link.md)) |
| 4 | `GET /public/tracking/:token` `time_format` (top level, both link types) | BE bug | Added ([scheduler § 16](../convoy-os/scheduler.md#16-public-trip-tracking-page)) |

## 28/12/2026 — Times with AM / PM (V9-A1)

The transport company's `time_format` is `"12"` by default ("5:35 PM"). Texts from the server (cancel choices `label`, booking
`changes`, errors) follow it, and so do the public booking page's; show them as they are. Fields that are only a time stay `HH:MM`:
format them with the company's `time_format`.

## 26/12/2026 — A trip ends when the bus leaves the last point (V8-D4)

Run `state` (Home Today's Shuttles, Map, Bookings) turns `ended` once the bus leaves the trip's last point, even while the
driver's run stays open (e.g. a School Run that still drops the bus attendant off). Before, `ended` waited for the driver or
the office to end the run. Same values; nothing to change.

## 26/12/2026 — Estimate with GST and "plus distance" (V8-B5)

`POST /portal/bookings/estimate`: each trip + `amount_with_gst`, `distance_note`; the answer + `gst_on`, `total_with_gst`.
GST on top (`gst_on: true`): show the price with GST ("S$87.20 incl. GST"); else both are `null`. `distance_note` =
`"plus distance"` when the card charges by distance and the trip has no `distance_km`: show it after the price. Send
`distance_km` / `return_distance_km` (road km of the path) on each trip. Public holidays are priced at the Weekend and PH rate.

## 25/12/2026 — Booking emails link the booking page (V8-B4)

E9 (subject now "Booking <Booking ID> <state>", new Declined version) and E14 open the booking link page
(`convoy.sg/booking/<code>`) instead of the Portal's `/bookings/:id`; they also carry the View-Only link. No Portal API
change; the Portal's `/bookings/:id` stays for E10 (Approve / Decline).

## 25/12/2026 — Planned stop times follow the run's shift

Map / run stop times now move with the run on its date (Every Run From, calendar Changed Times / Early / Late, This Date
Only); before, a stop with its own time kept the old time while the start moved. Nothing to change.

## 24/12/2026 — Booking ID and the public booking link (V8-B1, V8-B2)

| Claim / change | Class | Answer |
| --- | --- | --- |
| Booking (list + detail) | Change | + `code` (the Booking ID) and `view_url` (View-Only link for passengers, `convoy.sg/view/<id>`). Additive. The booker can also open the booking without signing in at `convoy.sg/booking/<code>`: [public-booking-link.md](../public-booking-link.md) |
| Cancellation `source` | Change | + `link` ("on the booking link") when the booker cancelled on the public link |

## 24/12/2026 — Trip status follows the driver, not the clock (V8-A2)

| Claim / change | Class | Answer |
| --- | --- | --- |
| Run `state` (Home Today's Shuttles, Map, bookings) | Change | Only the driver moves it: `scheduled` until the driver starts (also past the start time; was `on_the_way` 30 min before and `started` at the start), `on_the_way` once started, `started` once the bus left the first stop, `ended` when the driver or the office ends it (a run on the road past its end stays on the road; was `ended` at the planned end). `missed` as before (School Bus routes too). Map row "On the map from <time>" → show the bus once the driver starts. No new values |
| Booking cancel "Under way" | Change | Unchanged for the customer: from the pick-up time (or once the driver started) a trip cannot be cancelled online and says "Under way. To cancel, call…" |

## 24/12/2026 — One table for uploaded files (V8-R7)

Booking files are kept in the server's one file table now. The JSON of `attachments` is the same (`id`, `url`, `name`,
`size`, `content_type`); their `id`s are renumbered once at the release, and links made before it stop working (they
expire after 1 hour anyway). Reload the booking before removing a file. Nothing else to change.

## 24/12/2026 — Clear errors: Portal, public form, sign-in (V8-B7, pass 7)

Texts are rewritten; do not match on them. New `fields`: Billing Details (`legal_name`, `billing_email`, `billing_address`, `uen`), approval flows (`steps[1].people_ids`, `site_ids`, `booker_ids`, `team_ids`), decline `note`, sign-in `code`, `email`, set-password `set_password_token`, Add Customer `name`. Wrong sign-in code: `code_expired` / `code_wrong` (field `code`). The 401 now reads "Email or password is incorrect. Check them and try again" (same `code`). Too many codes: `too_many_codes`.
The public booking form (`POST /public/booking_forms/:slug/requests`) names the field: `days[0].date`, `days[1].trips[0].pax`, `days[0].trips[0].vehicles`, `coordinator_name`, `coordinator_phone`, `coordinator_email`, `files`; `form_closed` text is longer.


## 24/12/2026 — Clearer booking, user and site errors (V8-B7, passes 2–3)

Texts of New Booking, cancel and Users errors are rewritten; do not match on them. New `fields` on the booking form (`days[0].trips[1].points[0].name`, `days[0].trips[1].vehicles`, `client_site_id`), Users (`email`, `role`, `site_ids`) and cancel. Past first day now reads "01/11/2026 has passed. Pick today or a later date". `POST /portal/end_customers` is unchanged (an existing name returns that customer).

## 24/12/2026 — Errors name the field (V8-B7, pass 1)

Every error body adds **`fields: [{ field, code, message }]`** (always there, `[]` when no field is to blame); `code`, `message` and `details` stay. `field` is the param you sent (`name`, `client_id`, `stops_attributes[1].name`); mark it and move to the first. A model's 422 `message` is now the first problem only, as a whole sentence (before: every problem joined in one Rails sentence); the rest are in `fields`. Codes and shape: [../README.md](../README.md) § Errors. Area wording follows in the next passes.

## 24/12/2026 — End Customers are client records (V7-R2)

No change to the Portal calls: `POST /portal/end_customers`, the booking form's `end_customers` and `client_end_customer_id` keep their shape. The ids are new (data moved): re-fetch the form instead of reusing a cached id.

## 24/12/2026 — Booking route path (V7-F1)

`POST /portal/bookings` (and estimate) take `vias: [{ lat, lng }]` on each of `days[].trips[].points[]` / `back_points[]`: the waypoints of the dragged route path to the next point; `[]` or missing = Reset Path. `GET /portal/bookings/:id` `trips[].points[]` / `back_points[]` return `vias`. Rules and what the FE sends: [bookings.md](bookings.md). They reach the Scheduler trip on approval.

## 23/12/2026 — Phone numbers (V7-G4)

Mobile fields have the country picker; `coordinator_phone` and `contact_phone` are answered formatted.

## 23/12/2026 — Wording (V7-M1)

Booking status label "Declined" (value stays `rejected`). Dates in cancellation, payment and invoice text follow the company Date Format; negative amounts are `-S$`.

## 23/12/2026 — Run state `missed` (V7-A1)

New value. Docs: [map.md](map.md), [home.md](home.md).

- `state` of Bookings / Shuttles runs on the Map and of `shuttles_today` can be `missed` (`state_label` "Missed"): the driver did not start
  the run within 2 hours of its start. Map `counts` gain `missed`. Without the Driver app a run reads `ended` at its planned end, then `missed`
  at 2 hours. Show the label with the danger tone.

## 21/12/2026 — Vehicle types by name, ranges and VIP (V6-A3)

Not breaking (new fields). Docs: [bookings.md](bookings.md).

- New Booking `vehicle_types[]` gain `min_seats` (fewest seats of a range, null = exact), `vip` and `short` ("Minibus 9–11 seats",
  "MPV VIP 6 seats", "Premium Coach 23 seats"). Show `short` and a VIP badge; seat totals still use `seats`. Double Decker is gone.

## 19/12/2026 — Notices: audiences (V5-B3)

Not breaking (new field). Docs: [notices.md](notices.md).

- `GET /portal/notices` (and Home `notices`) rows gain `audiences` (who the office sent it to: riders, parents, kids, contact, client, school). `channels` keeps its shape.

## 19/12/2026 — Stop notes for riders (V5-F1)

Not breaking (new field). Docs: [shuttles.md](shuttles.md), [map.md](map.md).

- `GET /portal/shuttles` `stops[].note` and `GET /portal/map/runs/:id` `stops[].note` (Bookings / Shuttles runs) = the stop's note for riders (`null` when none). Show it under the stop name. The driver's note is never sent.

## 09/12/2026 — API-ISSUES #45: trip `cancellation` is never `null`

Doc: [bookings § 3](bookings.md). Not breaking.

| # | Change | Class | What the front-end does |
| --- | --- | --- | --- |
| 1 | #45 `trips[].cancellation` is always an object `{ status, text, can_cancel }` (every trip needs `can_cancel` for **Cancel Trip**); with no request, no cancellation and not under way, `status` and `text` are `null`. The doc said "`null`, or …" | Doc gap | Nothing (you handle both): show the line when `text` is set, Cancel Trip when `can_cancel` |

## 09/12/2026 — Pages for email links

Doc: [emails.md](../emails.md). Not breaking (new pages).

| # | Change | Class | What the front-end does |
| --- | --- | --- | --- |
| 1 | E9 / E14 link to `/bookings/:id` | New | Serve the path: open the booking detail (after sign-in when needed) |
| 2 | E10 links to `/bookings/:id?action=approve` and `?action=decline` | New | Open the booking with the Approve / Decline dialog open (Decline asks for the reason); never decide on page load |

## 08/12/2026 — Driver name on the map (V3 G4)

Doc: [map.md](map.md). Not breaking (same field, different value).

| # | Change | Class | What the front-end does |
| --- | --- | --- | --- |
| 1 | `driver.name` on Map and Shuttles runs is the company's Display Name for the driver ("Mr Ahmad"), else the driver's first name; never the full name | Doc gap | Show as is |

## 08/12/2026 — Invoice being prepared (V3 F3)

Doc: [bookings.md § 3](bookings.md#3-booking-detail). Not breaking (a new `sub` text).

| # | Change | Class | What the front-end does |
| --- | --- | --- | --- |
| 1 | When the transport company invoices in its own software (Manual invoicing) and the booking's invoice is not made yet, `payment.sub` reads **"Invoice being prepared"** (Not Invoiced Yet / Billed After Trip). After a cancellation of a prepaid / invoiced booking the company issues a credit note and a fee invoice, so a fee still to pay shows as the invoice's status (e.g. Due Now) instead of Balance Due | Doc gap | Nothing: show `sub` as before |

## 08/12/2026 — Booking payment status (V3 F2)

Doc: [bookings.md § 3](bookings.md#3-booking-detail). Not breaking (a new field).

| # | Change | Class | What the front-end does |
| --- | --- | --- | --- |
| 1 | Booking detail **`payment`** `{ key, label, tone, sub, timing, timing_label, timing_text, copied }` | New | Payment badge beside the booking status and a Payment line (status, `sub`, "When you pay: `timing_text`") |
| 2 | New bookings keep a copy of the client's When They Pay + Payment Terms (server side) | New | Nothing |

## 08/12/2026 — Cancel a booking, a day or a trip (V3 F1)

Doc: [bookings.md § 6](bookings.md#6-cancel-v3-f1). Not breaking (new fields and endpoints; a new status value).

| # | Change | Class | What the front-end does |
| --- | --- | --- | --- |
| 1 | Booking / trip `status` can be **`cancel_requested`** ("Cancellation Requested"); a booking with every trip cancelled or declined and one cancelled is `cancelled` | New | Badge (warning) |
| 2 | Booking detail **`cancellation`** `{ policy_text, policy_copied, can_cancel, request_text, log[] }`; each trip `cancellation { status, text, can_cancel }` | New | Cancellation Policy box, Cancel Booking, confirmed box (`summary`), trip lines, Cancel Trip, "Under way. To cancel, call …" |
| 3 | `GET /portal/bookings/:id/cancel`, `POST /portal/bookings/:id/cancel { scope, reason }` | New | Cancel dialog: Whole Booking / One Day / One Trip, rows, total incl. GST, what will happen, Cancel Now / Send Cancellation Request |
| 4 | `GET /portal/bookings/form` → `cancellation_policy_text` | New | Show the policy sentence on New Booking |

## 11/11/2026 — Portal Map: Bookings runs always carry their booking (item 21)

Doc: [map.md](map.md). Not breaking.

| # | FE claim | Class | Answer / what changed |
| --- | --- | --- | --- |
| 1 | Map: Bookings run 30 (TID100036, drop-off Mapletree Business City) has `site: null` and `booking: null` | **BE bug** + data | The run was a trip made in the Convoy OS trip form for the client: no booking behind it and its stops were free text (no client site), so both fields were null. The Bookings activity listed every non-shuttle trip. Now **Bookings lists only trips made from a Portal booking**, so `booking { id, number }` is never null there (Shuttles keep `booking: null`). `site` is still the trip's site, else the first stop site in view; `null` only when no stop has a client site. A trip made in Convoy OS is not on the client's Map and `GET /portal/map/runs/:id` answers `404` for it. FE: hide nothing; if you guarded a null `booking` on Bookings rows you can drop it |

## 10/11/2026 — Portal Map, Home, Luggage, §21 (phase Q11)

Docs: [map.md](map.md), [home.md](home.md), [bookings.md](bookings.md), [approval-flows.md](approval-flows.md),
[shell.md](shell.md), [settings.md](settings.md). 18 findings (rows 4–21): 9 BE bugs, 5 doc gaps, 3 FE answers, 1 not valid; 2 of the fixes are breaking (rows 1–3).

### What the front-end must change (breaking)

| # | Where | Before → after | Front-end |
| --- | --- | --- | --- |
| 1 **B** | `GET /portal/map/runs/:id` (School Bus run) | `stops[].riders` → `stops[].students` | Read `students` (the list in the doc). Convoy OS Live Ops keeps `riders` |
| 2 **B** | `GET /portal/bookings/:id` trips | `luggage { cabin, medium, large, extra_large, oversized }` → flat `luggage_cabin`, `luggage_medium`, `luggage_large`, `luggage_extra_large`, `luggage_oversized` | Read the flat fields, the same names as the request |
| 3 | `POST /portal/bookings`, `POST /portal/bookings/estimate` | a nested `luggage` object was dropped silently → `422` code `luggage_flat` | Send the flat fields (the booking form of Convoy OS); never a `luggage` object |

### §21 Client Portal (2026-11-04), item by item

| # | FE claim | Class | Answer / what changed |
| --- | --- | --- | --- |
| 4 | Booking detail `own_way_back` is null (trips doc: boolean) | **BE bug** | Not null in Convoy OS (always a boolean), but the Portal detail never sent the field: the trips doc is the Convoy OS one. Now sent on every trip: `true` when the way back has its own points, else `false` (`false` for non-Two-Way trips) |
| 5 | Map: Bookings / Shuttles runs are `ad_hoc` and have no kind label (map.md lists only `corporate_shuttle`) | **BE bug** | Every run has `kind_label` in the prototype's words: "Ad Hoc / Charter", "Ad Hoc / Charter, Two Way", "Two Way, return", "Airport Transfer", "Disposal", "Shuttle, morning", "Shuttle, evening", "School bus, morning / afternoon / CCA". `kind` is any trip kind; map.md updated |
| 6 | Map: Google's runs have `site: null` though the client has 2 sites | **BE bug** | `site` was only the trip's own site. Now the trip's site, else the first stop site the person covers (the site picked wins) |
| 7 | Map: PM activity `on_road: 3` while all 3 runs `scheduled`, `counts.on_the_way` 0, `position` null | **BE bug** | The pill was counted from a clock state (On the way from 30 min before) and the rows from the bus status. Both now come from the same rows. School Bus runs are `scheduled` → `started` → `ended` (no On the way); documented |
| 8 | Map: a run went started → ended with no `arrived_at` / `departed_at` on any stop | **FE answer** | By design: with no Driver app events a run is `started` at its start and `ended` at its planned end by the clock. Stop times are filled only from the Driver app. Documented |
| 9 | Map: Bookings runs are `ended` with `bus: null` | **FE answer** | A run nobody has assigned a bus to still ends by the clock; `bus: null` = "No bus assigned yet. Ask <company>". Same for School Bus runs (`bus: null` without a plate) |
| 10 | School Bus `GET /map/runs/:id` has no `id`, `kind`, `title`, `state`, `state_label` | **BE bug** | Now merged from the list row: `id`, `kind`, `kind_label`, `title`, `school`, `bus`, `state`, `state_label` |
| 11 **B** | Students sit under `stops[].riders` (doc: `students`) | **BE bug** | Renamed to `students` in the Portal answer (row 1) |
| 12 | `position` is sent while the bus is not on the road | **BE bug** | School Bus detail sent the last ping whatever the state. Now only when `state` is `started` (trip runs already did this: `on_the_way` or `started`) |
| 13 | Home: Shuttle Runs Today says "N active routes" but the tile has no count | **BE bug** | The tile is `{ count, on_road, active_routes }`. `active_routes` = shuttle routes on the person's sites that have started and not ended today |
| 14 | Bookings: detail answers nested `luggage`, the request is flat; which does POST take? | **BE bug** | Flat both ways (rows 2, 3) |
| 15 | Bookings: Service For: `client_end_customer_id` only, or `service_for` too? | **Doc gap** | Send `client_end_customer_id`. `service_for` is optional free text; blank with a customer picked → the customer's name is stored. Documented |
| 16 | Bookings: no toast text for Accept Changes | **Doc gap** | The prototype says "Changes accepted". Documented |
| 17 | Flows: `DELETE .../rules/:id`: 200 + flow or 204? | **Doc gap** | `200` + the whole flow (never 204). Documented |
| 18 | Flows: a never-saved Otherwise has `when: null`, `position: 0`, `approved_automatically: true` | **Doc gap** | Correct: it has no rule yet (`id: null`, `steps: []`, nothing to approve). The full shape is in approval-flows.md |
| 19 | Users: `signed_in: true` with `last_sign_in_at: null` | **Not valid** | `signed_in` means "a password is set" (invitation, reset or seed), `last_sign_in_at` is the last real sign-in. Both can hold. Documented; show "Last sign-in" only when set |
| 20 | shell.md `/portal/me` example has no `client.brand` | **Doc gap** | The API sends `client.brand { logo, logo_ratio, color }`; the example now shows it |
| 21 | Billing: required `billing_email` / `attention` come as null on staging | **FE answer** | Required applies on save (PATCH 422). Data from Convoy OS or an import can still have none; show the fields empty. Attention is optional anyway. Documented |
