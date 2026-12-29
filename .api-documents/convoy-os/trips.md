# Trips — API Guide

The Trips menu (rail icon `assignment`): **Trips**, **Trip History**, **Notices**, **Bookings** and **Rate Cards**.
Every screen of the menu and what opens from it is covered below; what is not built yet is listed in
[§ 6](#6-not-built-yet).

Conventions (sign-in, errors, paging, files, background reads, runs) are in [README.md](../README.md).
All paths below start with `/api/v1`. Screens shared with the Scheduler (trip form, trip drawer, Notice form) are in
[scheduler.md](scheduler.md).

## Contents

1. [Trips page](#1-trips-page)
2. [Notices page](#2-notices-page)
3. [Rate Cards](#3-rate-cards)
4. [Bookings](#4-bookings)
5. [Trip History](#5-trip-history)
6. [Not built yet](#6-not-built-yet)

---

## 1. Trips page

Every run between two dates (one row per run, as on the Scheduler), with search, filters, status chips and paging.

### `GET /occurrences/list`

| Param | Required | Description |
| --- | --- | --- |
| `from` | yes | First date, `YYYY-MM-DD` |
| `to` | yes | Last date. Fewer than 183 days after `from` (else 422 `"Trips show up to 6 months at a time"`) |
| `q` | no | Search: Trip ID, trip name, Service For, client, stop names, plate, driver, operator, school / route label |
| `kind` | no | Trip type (`corporate_shuttle` needs the Corporate Shuttle add-on to create: `422` when off, see `company.addons.corporate_shuttle`): `ad_hoc`, `corporate_shuttle`, `airport_transfer`, `disposal`, `school_run`, `school_route` (School Bus route runs) |
| `operator` | no | `own` (own fleet), `none` (no vehicle) or an operator `id` |
| `status_group` | no | Status chip: `unassigned`, `assigned`, `not_started`, `live`, `completed`, `missed`, `after`, `cancelled` (omit for All) |
| `sort` | no | `date` (oldest first, default) or `date_desc` |
| `page`, `limit` | no | Paging (the page uses 50) |

Presets are dates the FE works out: Today (`from = to = today`), Next 7 Days (today … +6), Next 30 Days (today … +29, the default),
Past 30 Days (−30 … −1).

```json
{
  "data": [
    { "id": 812, "key": "t21|2026-11-02|0|1|1", "date": "2026-11-02", "start_time": "09:00", "end_time": "10:00",
      "ends_next_day": false, "trip_id": 21, "trip_label": "TID104210", "kind": "ad_hoc", "title": "Live run",
      "route_text": "Changi to Marina", "client_id": 3, "client_name": "Google", "customer": "Google",
      "vehicle_id": 7, "plate": "PM2B", "vehicle_seats": 45, "required_vehicle_type": "13-seater",
      "operator": { "id": 2, "name": "Hup Seng", "kind": "managed" },
      "driver": { "kind": "operator", "id": 4, "name": "Rajesh Kumar", "phone": "+6593775502" },
      "pax": 10, "price": "380.0", "status": "scheduled", "grid_status": "live", "status_group": "live",
      "school_route_id": null, "school_name": null, "lock_version": 0 }
  ],
  "meta": {
    "page": 1, "limit": 50, "count": 5, "pages": 1,
    "counts": { "all": 5, "unassigned": 1, "assigned": 2, "not_started": 0, "live": 1, "completed": 1, "missed": 0, "after": 0, "cancelled": 0 },
    "kinds": ["ad_hoc", "corporate_shuttle"],
    "operators": [ { "id": 2, "name": "Hup Seng", "kind": "managed" } ]
  }
}
```

Each row also carries every field of a Scheduler run (see [scheduler.md § Load the grid](scheduler.md#1-load-the-grid)).

| Column | Field |
| --- | --- |
| Date | `date` + `start_time`–`end_time` (`ends_next_day` = ends after midnight) |
| Trip | `trip_label` (Trip ID), `title`, `route_text` (second line) |
| Type | `kind` (labels in [§ Values](scheduler.md#17-values-reference)) |
| Vehicle | `plate` or "No vehicle"; second line `required_vehicle_type` when there is no vehicle, else `vehicle_seats` seats |
| Driver | `driver.name`, else "N/A" |
| Operator | `operator.name`; a vehicle with no operator is "Own fleet"; no vehicle is "N/A" |
| Pax / Price | `pax`, `price` (0 → "N/A") |
| Status | `status_group` (V8-A2: follows the driver, never the clock) — `unassigned` No Vehicle (danger; also in the past), `assigned` Assigned (info; `grid_status = replacement` → "Replacement"), `not_started` Not Started (warning, orange: has a bus, start time passed, the driver has not pressed Start; Missed 2 hours after the start), `live` On the Road (warning; the driver pressed Start, also past the planned end), `completed` Completed (success; ended by the driver, or marked Completed / Force Ended by the office, [scheduler § 5.2](scheduler.md)), `missed` Missed (danger; shown as Missed, not Assigned; the driver did not start it within 2 hours of its start, [scheduler § 5.1](scheduler.md)), `after` Assigned After Start (neutral; got its bus after the start and nobody started or completed it, [scheduler § 5.1](scheduler.md)), `cancelled` Cancelled (neutral) |

- `meta.counts` are the chip numbers: every filter applied except `status_group`.
- `meta.kinds` / `meta.operators`: what the Type and Operator menus offer for these dates (add "All" and "No vehicle" yourself).
- Clicking a row opens the Scheduler on `date` (Day view) with the run `key` selected; New Trip opens the trip form.

---

## 2. Notices page

The list of every notice with tabs, search and the templates card. The New Notice / Edit form is the same Notice form as the
Scheduler drawer ([scheduler.md § Notice form](scheduler.md#12-notice-form)); from this page it starts without a trip picked.

### `GET /notices/:id`

One notice, the same row as the list below (`404` for an unknown id).

### `GET /notices`

| Param | Required | Description |
| --- | --- | --- |
| `state` | no | Tab: `active`, `scheduled`, `ended` (the page opens on `active`). Omit for every notice |
| `q` | no | Search the message and the audience (trip name, client, Service For, school) |
| `trip_id` | no | One trip's notices |
| `page`, `limit` | no | Paging |

Order: Active and Scheduled, soonest start first; Ended, latest end first.

```json
{
  "data": [
    { "id": 4, "state": "scheduled", "audience": "trip", "trip_id": 8, "trip_title": "MBC Campus Shuttle", "client_name": "MBC",
      "service_for": null, "school_id": null, "school_name": null, "all_runs": false, "run_keys": ["d1r0", "d1r1"],
      "run_times": ["07:30", "08:00"], "route_ids": null, "audiences": ["riders"], "audience_names": ["Riders"],
      "channels": ["banner", "push"], "starts_at": "2026-11-09T07:00:00.000+08:00", "ends_at": "2026-11-09T09:00:00.000+08:00",
      "notice_template_id": 3, "message": "The bus will take a different route today because of a road closure.",
      "ended_at": null, "ended_by": null, "created_at": "2026-10-30T10:12:00.000+08:00", "created_by": "Ops Admin",
      "sent": [ { "channel": "push", "audience": "riders", "delivered": true, "recipients": 42, "at": "2026-11-09T07:00:00.000+08:00" } ] }
  ],
  "meta": { "page": 1, "limit": 50, "count": 1, "pages": 1, "counts": { "active": 1, "scheduled": 1, "ended": 1 } }
}
```

| On the card | From |
| --- | --- |
| Message | `message` |
| Audience | trip: `client_name` (or `service_for`) \| `trip_title` \| `run_times` joined (empty = "All timings"); school: `school_name` \| "All routes" or N routes (`route_ids`) |
| To | `audience_names` joined ("Parents, Students"); keys in `audiences` (riders parents kids contact client school) |
| Channel icons | `channels` (`banner`, `push`, `sms`) |
| Window | `starts_at` to `ends_at` |
| By | `created_by`, `created_at` |
| Sent | each `sent[]`: "`recipients` push / SMS sent `at`" (per audience; `delivered: false` = recorded only) |
| Status badge | `state`: `active` Active (success), `scheduled` Scheduled (info), `ended` Ended (neutral) |

`meta.counts` are the tab numbers (the search applies, the tab does not). `meta.total` = every notice of the company with no
filter, search or tab: `0` → "No notices yet", `total > 0` and no rows → "No notices match".

| Button | Shown when | Call |
| --- | --- | --- |
| End Now | `active` | `PATCH /notices/:id/end_now` (422 otherwise) |
| Edit | `scheduled` | open the Notice form, save with `PATCH /notices/:id` |
| Duplicate | always | `POST /notices/:id/duplicate` (starts now, same length) — or open the form prefilled and `POST /notices` |
| Delete | not `active` | `DELETE /notices/:id` → 204 (active: 422 `"An active notice can't be deleted. End it first"`) |

### Templates card

| Action | Call |
| --- | --- |
| List | `GET /notice_templates` → `[{ id, name, message }]` |
| Add Template | `POST /notice_templates` (body optional) → `201` a template named "New Template" (then "New Template 2"...) with an empty message |
| Edit name / message | `PATCH /notice_templates/:id` `{ "notice_template": { "name": "Delay", "message": "About {min} minutes late" } }` (save on blur) |
| Remove | `DELETE /notice_templates/:id` → 204 |

- `name` is required, at most 60 characters and unique in the company (422 otherwise). `message` may be empty, at most 300 characters.
- The last template can't be removed: 422 `"Keep at least one template"`.
- Removing a template keeps the notices made from it (their `notice_template_id` becomes `null`, the message stays).
- `{min}` and `{time}` in a message are filled in on the Notice form.

---

## 3. Rate Cards

A rate card prices client bookings: **periods** (days + time ranges) each with a **trip rate** and an **hourly rate** per
vehicle type, plus waiting time, distance, extra stop, disposal and Meet and Greet rules. A client is priced by the card
assigned to it, else by the **default** card. Price From Rate Card in the trip form uses the same cards
(`POST /rate_cards/quote`, see [scheduler.md](scheduler.md)).

### List — `GET /rate_cards`

Every card (no paging): default first, then active, then archived, by name.

```json
{ "data": [
  { "id": 1, "name": "Standard Rates", "description": "Default pricing for client bookings", "default_card": true,
    "archived": false, "archived_at": null, "lock_version": 0, "periods_count": 4, "clients_count": 12,
    "vehicle_types": [ { "id": 3, "name": "Minibus", "seats": 13, "min_seats": null, "vip": false, "short": "Minibus 13 seats" }, { "id": 5, "name": "Coach", "seats": 45, "min_seats": null, "vip": false, "short": "Coach 45 seats" } ] }
] }
```

`clients_count` = clients priced by the card (the default card counts every client with no card). Row text:
"Default, 12 clients" / "3 clients"; `periods_count` periods; `vehicle_types` as chips.

| Row button | Shown when | Call |
| --- | --- | --- |
| View | always | `GET /rate_cards/:id` |
| Edit | always | `GET /rate_cards/:id`, then `PATCH /rate_cards/:id` |
| Duplicate | always | `GET /rate_cards/:id`, rename to "<name> (Copy)", `POST /rate_cards` with the same body |
| Make Default | active, not default | `PATCH /rate_cards/:id/make_default` |
| Archive | not default (and not the last active card) | `PATCH /rate_cards/:id/archive` |
| Unarchive | archived | `PATCH /rate_cards/:id/unarchive` |

Archive is refused (422) for the default card (`"Make another card the default before archiving this one"`), a card clients
are assigned to (`"<name> is assigned to clients. Assign them another card first"`) and the last active card
(`"Keep at least one active card"`). An archived card can't be made the default. Cards are never deleted.

### View / edit — `GET /rate_cards/:id`

The card in the **same shape the create / update body uses**, plus `clients` and `priority`:

```json
{ "data": {
  "id": 1, "name": "Standard Rates", "description": "Default pricing for client bookings", "default_card": true, "archived": false,
  "lock_version": 3, "vehicle_type_ids": [3, 5],
  "vehicle_types": [ { "id": 3, "name": "Minibus", "seats": 13, "min_seats": null, "vip": false, "short": "Minibus 13 seats" }, { "id": 5, "name": "Coach", "seats": 45, "min_seats": null, "vip": false, "short": "Coach 45 seats" } ],
  "wait_free_minutes": 10, "wait_fee": "15.0", "wait_block_minutes": 15,
  "meet_and_greet": true, "meet_and_greet_fee": "25.0",
  "distance_pricing": true,
  "distance_bands": [
    { "up_to_km": "20.0", "per_km": false, "amounts": [ { "vehicle_type_id": 3, "amount": "0.0" }, { "vehicle_type_id": 5, "amount": "0.0" } ] },
    { "up_to_km": "40.0", "per_km": false, "amounts": [ { "vehicle_type_id": 3, "amount": "25.0" }, { "vehicle_type_id": 5, "amount": "57.0" } ] },
    { "up_to_km": null, "per_km": false, "amounts": [ { "vehicle_type_id": 3, "amount": "50.0" }, { "vehicle_type_id": 5, "amount": "98.0" } ] }
  ],
  "stop_fees": true, "stop_fee_amounts": [ { "vehicle_type_id": 3, "amount": "10.0" }, { "vehicle_type_id": 5, "amount": "23.0" } ],
  "disposal_mode": "hourly", "disposal_free_km": "0.0",
  "disposal_km_amounts": [ { "vehicle_type_id": 3, "amount": "1.0" }, { "vehicle_type_id": 5, "amount": "2.28" } ],
  "periods": [
    { "id": 14, "name": "Weekend and PH", "days": ["sat", "sun", "ph"], "position": 0, "col": 3,
      "ranges": [ { "starts_at": "00:00", "ends_at": "23:59" } ], "rates": [ "..." ] },
    { "id": 11, "name": "Off Peak", "days": ["mon", "tue", "wed", "thu", "fri"], "position": 1, "col": 0,
      "ranges": [ { "starts_at": "07:00", "ends_at": "19:00" } ],
      "rates": [ { "vehicle_type_id": 3, "trip_rate": "55.0", "hourly_rate": "45.0" }, { "vehicle_type_id": 5, "trip_rate": "135.0", "hourly_rate": "93.0" } ] }
  ],
  "clients": [ { "id": 4, "name": "Ann Tan" } ],
  "clients_count": 12, "periods_count": 4,
  "priority": { "order": [], "coverage": [], "gaps": [], "overlaps": [], "unchecked_overlaps": 0 }
} }
```

| Field | Meaning |
| --- | --- |
| `vehicle_type_ids` | The card's columns, in order (company vehicle types switched on) |
| `periods[].days` | `mon` … `sun`, `ph` (public holidays) |
| `periods[].ranges` | `HH:MM`; an end at or before the start runs past midnight ("Runs past midnight") |
| `periods` | In order of priority: where two cover the same time, the higher one is used. `position` 0 = first |
| `periods[].col` | Colour number (0, 1, 2 …), kept when the period moves |
| `wait_*` | First `wait_free_minutes` free, then `wait_fee` per `wait_block_minutes` per vehicle (`wait_fee` 0 = "Waiting is not charged") |
| `distance_bands` | On the route km, each one-way leg: band 1 up to `up_to_km`, the next from there... The last band has `up_to_km: null` ("and above"); with `per_km: true` its amounts are S$ per km beyond the band before |
| `stop_fee_amounts` | Per stop between the first pick-up and the final drop-off, when `stop_fees` |
| `disposal_mode` | `hourly` (Hourly Only) or `hourly_distance` (Hourly + Distance: `disposal_km_amounts` per km after `disposal_free_km`) |
| `meet_and_greet_fee` | Added once to an airport arrival with Meet and Greet, when `meet_and_greet` |

View page text the FE builds: days "Mon to Fri, PH" (consecutive days joined with "to"); times "07:00 to 19:00 & ...";
`clients` names or "No clients yet".

**`priority`** is the **Priority and Coverage** card, the same shape and rules as Rate Plans
([hr § 1.2](hr.md#12-priority-and-coverage)): order, coverage, gaps ("Bookings at these times have no price"), overlaps. It never
blocks a save. One rule differs, **public holidays**: weekday periods still count, so a card with no PH period prices a holiday as a
normal day. A PH period must be above them to be used; below, it shows as an overlap and `never_used: true`. No overlap is shown when it is above.

**Use <other> / Keep <used>** on a saved card: `POST /rate_cards/:id/overlaps/check`
`{ "used_id": 11, "other_id": 14, "keep": "other", "lock_version": 3 }` → the card (`409` when someone saved first, `422`
`not_overlapping` when the pair is no longer in that order).

### New Rate Card — `GET /rate_cards/new`

The starting card, not saved: Weekend and PH, Off Peak, Peak and Night (Mon to Fri + Sun night) in that order for every vehicle
type the company offers, named "New Rate Card", with default bands, stop fees and disposal per km (all switched off).
Same fields as above without `id`, `clients`, counts, plus `checked_overlaps` (send it back with the save).

### Save — `POST /rate_cards` · `PATCH /rate_cards/:id`

The whole card every time (bands and amounts are replaced; a period sent with its `id` stays the same one, without it is new, left out it is deleted). Send `lock_version` on update (409 if someone saved first).

```json
{ "rate_card": {
    "name": "Standard Rates", "description": "", "vehicle_type_ids": [3, 5],
    "wait_free_minutes": 10, "wait_fee": 15, "wait_block_minutes": 15, "meet_and_greet": false, "meet_and_greet_fee": 0,
    "distance_pricing": false, "distance_bands": [ { "up_to_km": 20, "per_km": false, "amounts": [ { "vehicle_type_id": 3, "amount": 0 } ] } ],
    "stop_fees": false, "stop_fee_amounts": [ { "vehicle_type_id": 3, "amount": 10 } ],
    "disposal_mode": "hourly", "disposal_free_km": 0, "disposal_km_amounts": [ { "vehicle_type_id": 3, "amount": 1 } ],
    "periods": [ { "id": 11, "name": "Off Peak", "days": ["mon"], "col": 0, "ranges": [ { "starts_at": "07:00", "ends_at": "19:00" } ],
                   "rates": [ { "vehicle_type_id": 3, "trip_rate": 55, "hourly_rate": 45 } ] } ],
    "checked_overlaps": [ { "used_position": 0, "other_position": 3 } ] },
  "lock_version": 3 }
```

`checked_overlaps`: pairs the user pressed Use or Keep on while editing (places in `periods`, the higher one first). Duplicate: the copy's
periods are new, so send the `overlaps` that are `checked` as `checked_overlaps`.

Response: the card as in `GET /rate_cards/:id` (`201` on create), `meta.message` "<name> saved", with ". Check the overlaps shown" when one is not checked. The first active card becomes the default; otherwise a new
card is not the default (use Make Default). A rate or amount left out for a card vehicle type is saved as 0; types not on
the card are ignored.

422 messages (first broken rule): `"Enter the card name"`, `"Another card has this name"` (case-insensitive),
`"Keep at least one vehicle type"`, `"Pick vehicle types the company offers"`, `"Add at least one period"`, `"Name every period"`,
`"Every period needs at least one day"`, `"Every period needs at least one time range"`, `"Enter every time as HH:MM"`,
`"A time range can't start and end at the same time"`, `"Add the distance bands"` (distance pricing on, fewer than 2 bands),
`"Enter the km of every band but the last"`, `"Distance bands must go up in km"`, `"The last distance band has no upper limit"`,
`"Only the last distance band can charge per km"`.

### Live warnings while editing — `POST /rate_cards/check`

Same body as save, plus `id` (top level) when editing an existing card: `{ "id": 2, "rate_card": {...} }`. Leave `id` out
for a new card. Without `id` the card's own name counts as "Another card has this name". Nothing is saved. Returns
`{ "data": { "priority": { … }, "errors": [...] } }` (`errors` = the save rules broken so far, in order).
Call it after edits (debounced) to redraw Priority and Coverage; new periods have `period_id: null`, so match them by `position`.

### Client Rate Cards — `GET /rate_card_assignments`

Which card prices each client.

| Param | Description |
| --- | --- |
| `q` | Search name, client ID (`code`), email, UEN |
| `kind` | `company`, `individual`, `transport_company` |
| `rate_card_id` | Only clients on this card (the default card includes clients with no card) — the card summary chips |
| `page`, `limit` | Paging |

```json
{ "data": [ { "id": 4, "name": "Google", "code": "CL00004", "kind": "company", "email": "ops@google.com",
              "rate_card_id": 2, "rate_card_name": "Corporate Contract Rates", "on_default": false } ],
  "meta": { "page": 1, "limit": 50, "count": 1, "pages": 1,
            "cards": [ { "id": 1, "name": "Standard Rates", "default_card": true, "clients_count": 11 },
                       { "id": 2, "name": "Corporate Contract Rates", "default_card": false, "clients_count": 1 } ] } }
```

`meta.cards` = active cards for the summary chips and the card select (label the default "(default)"). `on_default` = the
client follows the default card.

**Change a client's card** — `PATCH /rate_card_assignments/:client_id` `{ "rate_card_id": 2 }` → the row. Picking the default
card clears the assignment (the client follows whichever card is default later). Archived cards can't be picked (404).

---

## 4. Bookings

A booking is a client's request for trips: up to **10 days** (no more than 10 days apart), up to **10 trips a day**, up to
**10 vehicles a trip**. Recorded here for a client who asked (later also from the Client Portal and the Convoy App).
Each trip is approved, edited or rejected **on its own** (see [Approve, reject and the client's steps](#approve-reject-and-the-clients-steps)).

### List — `GET /bookings`

| Param | Description |
| --- | --- |
| `tab` | `all` (first tab, V3 F4), `pending` (default), `approved`, `rejected`, `cancelled`, `completed`. With a `payment` filter and no `tab`, `all` |
| `payment` | V3 F4: `not_paid`, `overdue`, `follow_up_due`, `paid` (omit for All). Filtered in SQL; picking one switches the screen to the **All** tab |
| `q` | Search Booking No. (`number`), coordinator name / email / phone / organisation, client name; a Booking ID / view-only ID (or a pasted booking link) matches exactly (V8-B1) |
| `page`, `limit` | Paging. Newest first |

```json
{ "data": [
  { "id": 1, "number": "SD26000001", "code": "K7MP3XQT", "booking_url": "https://convoy.sg/booking/K7MP3XQT",
    "view_url": "https://convoy.sg/view/V9HD4RWN", "source": "console", "created_at": "2026-10-30T09:12:00.000+08:00",
    "client": { "id": 1, "name": "Google Asia Pacific", "code": "CL00001", "kind": "company" }, "client_site": null,
    "coordinator_name": "Jason Lee", "coordinator_org": "Google Asia Pacific", "coordinator_email": "jason.lee@google.example",
    "coordinator_phone": "+65 8789 1011", "tab": "pending", "status_label": "Ready for Approval",
    "kinds": ["Ad Hoc / Charter, Two Way", "Ad Hoc / Charter", "Disposal", "Airport Transfer"],
    "dates": ["2026-11-05", "2026-11-06", "2026-11-07"], "trips_count": 4, "estimate_amount": "766.0" }
],
  "meta": { "page": 1, "limit": 50, "count": 1, "pages": 1, "tab": "pending", "payment": null,
            "counts": { "all": 4, "pending": 3, "approved": 0, "rejected": 1, "cancelled": 0, "completed": 0 },
            "payment_counts": { "not_paid": 2, "overdue": 1, "follow_up_due": 1, "paid": 1 } } }
```

`code` = the **Booking ID**, `booking_url` = the Edit link (change / cancel with the last 4 digits; for clients who book by
phone: Copy Link, Open), `view_url` = the View Only link for passengers (V8-B1, list row and detail). See
[public-booking-link.md](../public-booking-link.md). `number` stays the Booking No. A cancellation asked on the link has
`source: "link"`, `source_label: "booking link"` ("on the booking link").

- `client` is **`null`** on a Public Booking Form request (`source: "public"`) until the office picks its client;
  `client_name` is always filled: the client's name, else `"<organisation or coordinator name> (public form)"`. Show
  `client_name` in the Client column. On such a booking `payment` is `not_invoiced` ("Pick the client first"), `timing`,
  `timing_label`, `timing_text` and `terms_days` are `null`, and nothing can be cancelled.
- Tab labels: "All 4", "Pending 3", "Approved 0"... from `meta.counts` (counts ignore `q` but **follow the Payment filter**, V3 F4). Tabs in order:
  All, Pending, Approved, Declined, Cancelled, Completed.
- **Payment** filter row under the tabs (V3 F4): All, **Not Paid (n)**, **Overdue (n)**, **Follow-up Due (n)** (show it only when
  `follow_up_due > 0`), **Paid (n)**; counts from `meta.payment_counts` (whole company, ignore the tab and `q`). Picking one sends
  `payment=` with `tab=all`. Not Paid = invoiced and not fully paid (Awaiting Payment, Due Now, Overdue, Partly Paid, Invoiced not
  paid) or money left after a cancellation (Refund Due, Balance Due); Overdue = Overdue, Balance Due or an after-the-trip invoice
  past its due date (a pay-before invoice already part paid reads Partly Paid, so it is not Overdue; Due Now is not Overdue);
  Paid = Paid, Refunded or an after-the-trip invoice paid; Follow-up Due = the follow-up date has come and the booking is not
  settled (Not Paid and Overdue rules above).
- `follow_up` (V3 F4, every booking): `{ next_on, due, text, due_text }`. Under the payment badge show `text` in orange when
  `due` ("Follow up today" / "Follow up since 05/12"); `next_on` is the latest follow-up's "follow up again on" date.
- Columns: Booking ID `number`, Type `kinds`, Dates `dates`, Client `client.name` (+ `client_site.name`), Requested By
  `coordinator_name` / phone / email, Status `status_label`, Est. Total `estimate_amount`.
- `tab` rules: **cancelled** — nothing left but cancelled / declined trips, at least one cancelled; **pending** — a trip
  waits (ready for approval, waiting for the client) or a customer's cancellation request waits; **rejected** — no trip
  approved; **completed** — every approved trip's date has passed; **approved** — the rest. Tabs in order: Pending,
  Approved, Declined, Cancelled, Completed.
- A **Cancellation Policy** button before New Booking opens the company policy ([§ Cancellations](#cancellations-v3-f1)).
- `payment` (V3 F2): the payment badge under the status, `{ key, label, tone, sub }`, worked out from the booking's
  invoices ([§ Payment](#payment-v3-f2)); tone → colour as the other badges, `sub` as the tooltip.
- `status_label` → badge tone: Cancellation Requested (warning), Ready for Approval (info), Pending Client Acknowledgement (warning), Awaiting Client Approval
  (neutral), Unassigned (neutral: an approved trip's Scheduler run has no vehicle yet), Assigned (success), Declined (danger),
  Cancelled (neutral), Completed (success).
- `client_approval` (list and details; `null` unless booked in the Client Portal with the client's approval flow on):
  `{ status, name, current_step, steps_count, waiting_for [{ id, name }], waiting_text, decided_at }`. `status`: `wait`
  (show "<waiting_text>. <client> approves it in the Client Portal first" under the trips), `ok`, `no`, `none` (no step needed).
  Read only: the client decides it in the Client Portal.
- `can_edit`: `false` while the client's approval waits → hide Edit Booking (saving answers `422` "Waiting for <client>'s own
  approval in the Client Portal. It can't be changed until then").

### Booking details — `GET /bookings/:id`

`created_by` / `created_by_kind`: who recorded the booking — a Convoy OS user (`user`), the client user who booked it in
the Client Portal or the Convoy App (`client_user`, `source: "portal"` / `"app"`), or a person booking personally in the
Convoy App (`app_account`, `source: "app"`).

Convoy App fields (also on the list row: `title`, `payer`):

| Field | Meaning |
| --- | --- |
| `title` | the booker's name for it ("P4 Learning Journey"); `null` for OS / Portal bookings. Show it beside the number when set |
| `payer` | `client` (billed to the client after the trip, as before) or `self` (**paid in the Convoy App** when sent: a Personal booking, or "Pay Myself" from a school account; the client is the person's Individual client). `self` bookings are **never** on a Client Invoice |
| `bill_fund` | `{ id, name }` the school / company fund it is billed to ("Bill to: CCA Fund"), or `null` |
| `payments` | `self` only: `[{ id, kind: payment\|refund, method: card\|paynow, method_label, amount, card_fee, charged, reference, paid_at, note }]` (simulated). Refunds are made by the system: unconfirmed trips cancelled in the app, a trip you reject, a cancellation you confirm (less the cancellation fee). A refund is what the trip **paid** when the booking was sent, not its estimate now |
| `change_replies` | Can't Accept replies to your changes: `[{ id, reason, message, replied_by_name, created_at }]`. The trip stays `awaiting_ack`; send another option (edit the trip) |
| `copied_from` | `{ id, number }` when made with Book Again |
| `terms_accepted_at`, `receipt_name`, `receipt_uen`, `receipt_address` | charter terms accepted in the app; the company name a Personal booking's receipt is made out to |

Trips have `adults` (of `pax`, the teachers / adults).

The list fields plus:

```json
{ "data": {
  "id": 1, "number": "SD26000001", "lock_version": 0, "client_end_customer_id": null, "service_for": null,
  "po_number": "PO-GA-2026-131", "cost_centre": null, "notes": null, "created_by": "Ops Admin", "created_by_kind": "user",
  "attachments": [ { "id": 3, "url": "/api/v1/downloads/...", "name": "passengers.xlsx", "size": 10240, "content_type": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" } ],
  "days": [
    { "id": 1, "date": "2026-11-05", "trips": [
      { "id": 1, "date": "2026-11-05", "position": 0, "kind": "two_way", "kind_name": "Ad Hoc / Charter, Two Way", "status": "pending", "locked": false,
        "label": null, "start_time": "08:00", "return_time": "19:00", "hours": null,
        "airport_direction": null, "flight_number": null, "terminal": null, "wait_minutes": null, "meet_and_greet": false, "signboard_name": null,
        "pax": 30, "luggage_on": false, "luggage_cabin": 0, "luggage_medium": 0, "luggage_large": 0, "luggage_extra_large": 0, "luggage_oversized": 0,
        "contact_name": "Benjamin Loo", "contact_phone": "+65 8789 2212", "note": null, "distance_km": "9.8", "return_distance_km": null,
        "points": [ { "name": "Boon Lay Shopping Centre", "address": null, "lat": "1.3483", "lng": "103.7059", "use": "pu", "note": null, "vias": [ { "lat": 1.3412, "lng": 103.7241 } ] },
                    { "name": "Jurong East", "address": null, "lat": "1.3331", "lng": "103.7422", "use": "both", "note": null },
                    { "name": "Jurong West", "address": null, "lat": "1.3404", "lng": "103.709", "use": "do", "note": null } ],
        "back_points": [ { "name": "Jurong West", "use": "pu", "...": "..." }, { "name": "Jurong East", "use": "both" }, { "name": "Boon Lay Shopping Centre", "use": "do" } ],
        "own_way_back": false,
        "standby": { "same": false, "location": "Boon Lay Bus Interchange", "minutes": 15, "lat": null, "lng": null, "note": null },
        "return_standby": { "same": true, "location": null, "minutes": 10, "lat": null, "lng": null, "note": null },
        "vehicles": [ { "vehicle_type_id": 3, "name": "13-seater", "seats": 13, "count": 1 }, { "vehicle_type_id": 4, "name": "23-seater", "seats": 23, "count": 1 } ],
        "seats_requested": 36, "seats_warning": null,
        "estimate_amount": "318.0",
        "estimate_lines": [
          { "kind": "vehicles", "text": "1 x 13-seater", "vehicle_type_id": 3, "count": 1, "amount": "130.0",
            "lines": [ { "text": "Out, Off Peak", "amount": "55.0" }, { "text": "Return, Off Peak", "amount": "55.0" },
                       { "text": "1 extra stop, both ways", "amount": "20.0" } ] }
        ] } ] }
  ]
} }
```

| Field | Meaning |
| --- | --- |
| `kind` | `one_way`, `two_way` (a return later the same day; the form shows it as the Two-Way switch on Ad Hoc / Charter), `disposal` (`hours`), `airport` (`airport_direction` `arrival` / `departure`, `flight_number`, `terminal`; arrival: `wait_minutes`, `meet_and_greet`, `signboard_name`) |
| `status` | `pending` (Ready for Approval), `awaiting_ack` (we changed it, waiting for the client to acknowledge), `awaiting_client` (the client's own approval), `approved`, `rejected`, `cancelled` (at the client's request). `status_label` is the badge: "Approved, Unassigned" / "Approved, Assigned" for approved trips. `locked` = approved, rejected or cancelled: shown read-only ("Approved and in the Scheduler. Change it there" / "Declined") |
| `points` | The way there in order: first = pick-up, last = drop-off (Disposal: drop-off if known), the ones between are stops (max 5). `use`: `pu`, `do`, `both` |
| `back_points` | Two Way: the way back as it runs, starting where the way there ends. `own_way_back: false` = the way there reversed (pick-up and drop-off swapped) |
| `standby` / `return_standby` | Standby area of each way: report `minutes` before the pick-up. `same: true` = At the First Pick-up Point (no place; FE text "Report at <first point> by HH:MM, N min before the 08:00 pick-up. The driver goes straight there"); else the place ("Report at X by HH:MM, N min before the 08:00 pick-up") |
| `seats_warning` | Passengers do not fit the seats requested |
| `estimate_*` | As at the last save, from the client's rate card (else the default). One `vehicles` line per vehicle type (amount × count, its `lines` are the breakdown for one vehicle), plus `meet_and_greet` once for an airport arrival. FE text: "1 x 13-seater: S$128.00" and "Out, Off Peak S$55.00, ... \| Standard Rates" |

### Record Booking / Save Changes — `POST /bookings` · `PATCH /bookings/:id`

The whole booking each time. On update send `lock_version` (409 if someone saved first) and the `id` of every day and
trip that already exists; days and trips left out are removed. Approved and rejected trips keep their values (send them
with their `id`; their fields are ignored) and can't be removed.

```json
{ "booking": {
    "client_id": 1, "client_site_id": null, "client_end_customer_id": null, "service_for": null,
    "coordinator_name": "Jason Lee", "coordinator_org": "Google Asia Pacific", "coordinator_email": "jason.lee@google.example",
    "coordinator_phone": "+65 8789 1011", "po_number": "PO-GA-2026-131", "cost_centre": "", "notes": "",
    "days": [
      { "id": 1, "date": "2026-11-05", "trips": [
        { "id": 1, "kind": "two_way", "label": "", "start_time": "08:00", "return_time": "19:00", "pax": 30,
          "contact_name": "Benjamin Loo", "contact_phone": "+65 8789 2212", "note": "", "distance_km": 9.8, "return_distance_km": null,
          "luggage_on": false, "luggage_cabin": 0, "luggage_medium": 0, "luggage_large": 0, "luggage_extra_large": 0, "luggage_oversized": 0,
          "points": [ { "name": "Boon Lay Shopping Centre", "lat": 1.3483, "lng": 103.7059, "use": "pu", "note": "" },
                      { "name": "Jurong West", "lat": 1.3404, "lng": 103.709, "use": "do" } ],
          "back_points": [],
          "standby": { "same": false, "location": "Boon Lay Bus Interchange", "minutes": 15, "lat": null, "lng": null, "note": "" },
          "return_standby": { "same": true, "minutes": 10 },
          "vehicles": [ { "vehicle_type_id": 3, "count": 1 } ] }
      ] }
    ] },
  "lock_version": 0 }
```

- New booking: `number` is given by the server (company code, 2-digit year, 6 digits: `SD26000001`); every trip starts `pending`.
- **Public request** (`source: "public"`, `client: null`): before approving, open Edit Booking (start the Client select
  empty, "Pick the client", and prefill the coordinator from the booking) and save with `client_id`. That first pick
  copies the client's cancellation policy, When They Pay and Payment Terms, and prices the open trips on the client's rate
  card (the estimate may change). `source` stays `public`; the client can't be removed again.
  It arrives from the public page (V7-E2, [public-booking-form.md § Public page](public-booking-form.md#public-page-booking-form-v7-e2))
  priced on the form's rate card, with `coordinator_*`, `po_number`, `cost_centre`, `notes`, `attachments` (up to 5) and a
  bell line "New booking request from … on the public form" (kind `new_booking`).
- The client can't be changed once any trip has been approved (`422`, code `client_locked`).
- `payer: "self"` (paid in the Convoy App): what was paid stays as paid. Times, stops, contact and notes may change (the client
  accepts the changes in the app), but a trip can't be removed (decline it: the client is refunded what it paid) and no trip or
  vehicle can be added or switched to another vehicle type (422, see below). Hide Add Trip / Add Day / Remove and lock the
  vehicle rows on such a booking.
- `back_points`: send only when the way back was changed (at least 2 points; the first is replaced by the last point of the way there). Empty = the way there reversed.
- Waypoints (V7-F1): `points[]` and `back_points[]` take and return `vias` on each point. `vias` = the waypoints of the dragged route path between this point and the next one of the same way: `[{ "lat": 1.31, "lng": 103.81 }]` (up to 25; `[]` or missing = Reset Path, the road the router picks; the last point has none). Send every point with its `vias` on each save: the points are rebuilt, and a point that moved (or was added, removed, reordered) drops the `vias` of its own leg and of the point before it unless the same save sends new ones for that leg. A way back without its own points (the way there reversed) has no `vias`. Approving the trip copies them to the Scheduler trip's stops (`stops[].vias`; a Two Way's way back to the return trip) and so to the Driver app route. Note under the map: "The path may change with actual traffic on the day. Drag the path to add a waypoint if you require the driver to follow a specific path."
- Place fields (V8-R3 / C1), as on Scheduler stops ([scheduler.md § 7.3](scheduler.md#73-trip-fields-trip)): each point and standby area takes and returns `place { name, lat, lng, address }` (the place picked, for Reset Pin; `null` = none) and `address_by_hand`; `lat` / `lng` are the exact spot. Standby areas now also keep `address`. A point's `note` is the driver's only (approval copies it as the stop's driver note, split from riders). A form that sends only names (Client Portal, Convoy App, the public form) keeps the spot the office set on a point that keeps its name at the same place in the list. Approval copies the spot, place, address and `address_by_hand` to the Scheduler stops and standby (never looked up again by name); the trip starts with `end_source: guess`.
- `standby` / `return_standby`: `null` when the switch is off. Where Does the Bus Wait?: `same: true` = At the First Pick-up
  Point (send only `minutes`; place fields are cleared), `same: false` (default) = Somewhere Else (`location` required).
  The same rule on the way back (the HTML's way-back check asked for a place even when `same`: a prototype bug, R20).
  Approve copies `same` to the Scheduler trips (the return trip gets `return_standby`). Never sent by or shown to the Client Portal / Convoy App.
- `distance_km` / `return_distance_km`: road km from the map (OSRM), each way; used for distance pricing. Leave empty when not known.
- Picking a client: prefill the coordinator from the client (contact, email, phone; individual: the client's name), and the site when the client has only one.
- New trip defaults (FE): One Way, 09:00, return 18:00, 4 hours, terminal T3, wait 60 min, one vehicle of the first type.

422 messages (first broken rule; trip rules start with the day's date `DD/MM/YYYY: `): `"The client can't be changed once a trip of this booking is approved"` (`client_locked`), `"Pick the client"`,
`"Enter the booking coordinator"`, `"Pick a site of this client"`, `"Add at least one day"`, `"No more than 10 days in a booking"`,
`"Pick the date of each day"`, `"Two days have the same date"`, `"Days must be no more than 10 days apart"`,
`"No more than 10 trips a day"`, `"An approved or declined trip can't be removed"`,
`"This booking was paid in the Convoy App. Decline the trip instead of removing it: the client is refunded"`,
`"This booking was paid in the Convoy App. Trips can't be added: make a new booking"`,
`"This booking was paid in the Convoy App. Vehicles can't be added or changed to another type: make a new booking"`, and per trip: `add at least one trip`,
`enter the pick-up time`, `enter the pick-up point`, `enter the drop-off point`, `name every stop, or remove it`,
`up to 5 stops`, `each point needs a pick-up, a drop-off or both`, `the return time must be after the pick-up time`,
`enter the drop-off on the way back`, `enter the standby area, or turn it off`,
`enter the standby area for the return, or turn it off`, `enter the disposal hours`, `pick vehicle types the company offers`,
`pick each vehicle type once`, `request at least one vehicle`, `no more than 10 vehicles a trip`.

### Estimate while editing — `POST /bookings/estimate`

`{ "client_id": 1, "date": "2026-11-05", "trip": { ...one trip as in the save body } }` →
`{ "data": { "amount": "318.0", "lines": [...], "without_rate": 0, "distance_note": null, "card": { "id": 1, "name": "Standard Rates" } } }`.
Nothing is saved. `without_rate` = vehicles with no rate (show "N without a rate"). `distance_note` = `"plus distance"` when
the card charges by distance and the trip has no `distance_km` yet (show it after the price). The booking total in the form is the sum
of the trips' amounts.

Pricing rules: One Way / Airport = the period's trip rate at the pick-up time; Two Way = out (pick-up time) + back
(return time); Disposal = hourly rate × hours (+ per km after the free km on an Hourly + Distance card). Distance and
extra stops are charged on each one-way leg; a Two Way whose way back goes more than 200 m from every point of the way
there is priced as two one-way trips (`"Return, priced as a one-way trip"`, each way its own km and stops).
A public holiday (Company Settings > Calendars) uses the Weekend and PH period. The Client Portal, the Convoy App, the
public Booking Form and the booking link give the same price as this call for the same trip (V8-B5).

### Approve, reject and the client's steps

Every call below returns the whole booking (as `GET /bookings/:id`). Trip fields for the buttons and texts:

| Field | Use |
| --- | --- |
| `can_approve` | Show the approve button: "Approve & Convert to Trip" (`pending`) or "Approve Without Waiting" (`awaiting_ack`) |
| `can_reject` | Show Decline (`pending`, `awaiting_ack`; not `awaiting_client`: no buttons while the client's own approval waits) |
| `approval` | `{ at, by, how, note }` → "Approved by X on DD/MM/YYYY. Client approval: Phone, Spoke to Alex" |
| `acknowledgement` | `{ at, by, by_kind, how }` → "Client acknowledged DD/MM/YYYY (Email)". `by_kind`: `client_user` (the client in the Client Portal, `how` "Client Portal") or `user` (recorded by us; `by` is the client's person) |
| `rejection` | `{ at, by, by_kind, by_client, reason }` → "Declined by X: reason" or "Declined by X in the client's approval flow: reason" (`by_client`) |
| `changes` | Newest first `[{ at, by, items: ["Pick-up time: 8:00 AM to 10:30 AM", ...] }]` — the "What changed" toggle |
| `scheduler_trips` | `[{ id, title, is_return }]`: Open in Scheduler goes to the trip's `date`, Day view |
| `cancelled_at` | When it was cancelled at the client's request |

| Action | Call |
| --- | --- |
| Approve & Convert to Trip | `POST /booking_trips/:id/approve` `{ "trip_value": 1, "return_trip_value": 1 }` (`return_trip_value` for Two Way) |
| Approve Without Waiting (`awaiting_ack`) | same, plus `"how": "Phone"` (`Phone`, `Email`, `WhatsApp`, `In person`) and optional `"note"` |
| Reject | `PATCH /booking_trips/:id/reject` `{ "reason": "No bus that day" }` (the client sees it) |
| Client Acknowledged (stands in for the Client Portal) | `PATCH /booking_trips/:id/acknowledge` `{ "how": "Email", "by_name": "Alex" }` → back to `pending` |

**No client yet** (public request): Approve, the cancel preview and Cancel for the client answer `422`
`client_required` ("Pick or add the client of this booking first (Edit Booking)" / "This request has no client yet:
decline it, or pick the client first"). Decline works: use it instead of Cancel. Keep the Approve button (`can_approve`
is unchanged) and show the message.

Approving creates the Scheduler trip(s) with **no vehicle** (their runs are in the Unassigned tray):
- Type: One Way / Two Way → Ad Hoc / Charter (Two Way: an outbound and its "(Return)" linked as a pair; return stops = the way back),
  Disposal → Disposal, Airport → Airport Transfer. Date, times (end = start + 1 h; Disposal: + hours), pax, luggage, stops with
  notes and pins, standby, vehicles required, requestor = coordinator, guest = trip contact, `booking_ref` = Booking ID.
- Title: "<org> to <drop-off>", "Changi Arrival SQ321", "Disposal 4 h".
- Price from the estimate (per route): Two Way half each; Meet and Greet as the trip's M&G fee. Trip value as entered.
- Notes: the driver note, "Vehicles requested: 1 x 13-seater", "Trip contact: ...", "PO ...", "Booking SD26000001".

Saving the booking form with changes to a trip that is not locked moves it to `awaiting_ack` and adds a `changes` entry
(date, type, times, hours, pick-up, drop-off, stops, flight, passengers, luggage, vehicles). Saving with no change keeps the status.

422 messages: `"Enter the trip value"`, `"Say how the client agreed to the changes"`, `"Enter the reason, the client sees it"`,
`"This trip is <status> already"`, `"This trip is <status>, so it can't be changed here"`.

### Cancellations (V3 F1)

One rule set with the Client Portal and the Convoy App. The word is always **cancellation fee**.

**Cancellation Policy** (Bookings page button; Managed Clients › a client, [clients.md](clients.md#cancellation-policy)):

| Action | Call |
| --- | --- |
| Company policy | `GET /cancellation_policy` |
| Save it | `PATCH /cancellation_policy` `{ "tiers": [{ "when": "hours", "hours": 48, "fee": "pct", "value": 50 }, { "when": "day", "fee": "pct", "value": 100 }] }` |

```json
{ "data": { "source": "default", "copied": false, "gst_on": true,
  "text": "Free if cancelled 48 hours or more before pick-up; 50% of the trip price if less than 48 hours before; the full price on the day of the trip. Fees include GST.",
  "tiers": [ { "when": "hours", "hours": 48, "fee": "pct", "value": 50, "text": "50%, less than 48 hours before" },
             { "when": "day", "hours": null, "fee": "pct", "value": 100, "text": "Full, on the day" } ],
  "gst_note": "GST is on in Finance Settings: % tiers apply to the price incl. GST, a fixed fee is entered incl. GST, and customers see \"incl. GST\"." } }
```

- Dialog rows: When (`hours` = "Under X hours" / `day` = "On the day"), Hours, Fee (`pct` = "% of price" / `amount` =
  "Fixed S$", incl. GST), value; Add Tier (up to 6), delete (at least 1); preview "What customers see" = `text` (send the
  rows to `PATCH` to see the saved sentence; or build it as in [§ policy sentence](#policy-sentence)). `source`: `default`
  (nothing saved: the default above), `company`.
- 422: "Enter the hours for each tier", "A percentage is 0 to 100", "Enter a fixed fee of S$0 or more", "Only one On the Day
  tier", "Two tiers have the same hours", "Add at least one tier", "No more than 6 tiers".
- Rules: the matching tier with the **smallest window** wins ("on the day" counts from midnight; "under X hours" = less than
  X hours before pick-up); earlier than every tier is free. Exactly X hours before is free for that tier. % tiers apply to
  the trip price incl. GST (the estimate incl. GST when GST is on in Finance Settings).
- Every new booking (Convoy OS, Client Portal, Convoy App) keeps a **copy** of its client's policy as it is then: a change
  only affects new bookings.

<a id="policy-sentence"></a>Policy sentence: "Free if cancelled H hours or more before pick-up" (the widest hours tier; only a day tier: "Free if
cancelled before the day of the trip"), then each hours tier widest first "<what> if less than H hours before", then "<what>
on the day of the trip"; <what> = "50% of the trip price", "the full price" (100%), "a S$50.00 admin fee" (fixed). "Fees
include GST." when GST is on.

**On the booking** (`GET /bookings/:id`, `cancellation`; each trip in `days[].trips[]` has `cancellation`):

```json
"cancellation": {
  "policy": { "text": "Free if cancelled 48 hours …", "copied": true, "source": "booking", "note": "Policy taken when the booking was made" },
  "request_waiting": { "ids": [ 12 ], "requested_by_name": "Priya Raman", "requested_at": "…", "source": "portal", "trips_count": 1, "policy_fee": "45.33",
                       "text": "Priya Raman asked to cancel 1 trip on 8 Dec 2026 in the Client Portal. Policy fee S$45.33 incl. GST. The trips stay booked until SimpleDrive confirms." },
  "can_cancel_booking": true, "cancel_day_ids": [ 31, 32 ], "cancel_trip_ids": [ 7, 8 ],
  "log": [ { "id": 13, "kind": "cancellation", "status": "done", "source": "portal", "source_label": "Client Portal", "scope": "booking",
             "booking_day_id": null, "booking_trip_id": null, "requested_by_name": "Priya Raman", "requested_by_kind": "client_user",
             "requested_at": "…", "reason": "Team offsite cancelled", "note": null, "how": null, "how_label": null,
             "cancelled_by_name": "Ops Amy", "cancelled_at": "…",
             "items": [ { "booking_trip_id": 7, "date": "2026-12-06", "start_time": "08:30", "label": "Ad Hoc / Charter", "pickup": "Mapletree Business City",
                          "dropoff": "Sentosa Cove", "price": "95.92", "confirmed": true, "tier": "25%, less than 48 hours before", "policy_fee": "23.98", "fee": "11.99" } ],
             "value": "191.84", "policy_fee": "47.96", "fee": "23.98", "fee_type": "reduced", "gst_on": true,
             "paid_amount": null, "billing": "next_invoice", "refund_amount": "0.0", "due_amount": "0.0", "bill_to_name": "Google Asia Pacific",
             "request_id": 12, "answered_at": null, "answered_by": null, "resolution_note": null,
             "override": { "kind": "reduce", "reason": "Contract client, first cancellation this year", "by": "Ops Amy", "at": "…" },
             "accounting": true, "summary": "Cancellation fee S$23.98 incl. GST, reduced from S$47.96 incl. GST. Charged on your next invoice." } ] }
```

- **Cancellations** section under the coordinator: `policy.text`, and `policy.note` in small print (`copied` false = an older
  booking with no copy: "No copy on this older booking: the client’s own / the company’s policy now").
- Buttons: **Cancel Booking** when `can_cancel_booking`; **Cancel Day** per day in `cancel_day_ids` (only on bookings of more
  than one day); **Cancel Trip** on each trip in `cancel_trip_ids`. Read-only users (Convoy Admin): no buttons.
- `request_waiting` (`null` when nothing waits): orange banner with `text` and **Confirm Cancellation** (and Decline).
- `log` (newest first): one card per entry. `kind` `request` (`status` open / accepted / declined) or `cancellation` (`done`).
  Header: "Requested" / "Cancelled" + date + who (`requested_by_name` or `cancelled_by_name`), "(Client Portal / Convoy App,
  asked by …)" from `source_label`, or "for <requested_by_name> (<how_label>)" when the office did it. Badge: Waiting
  (warning), Confirmed, Declined, Fee Waived, Fee Reduced, Policy Fee, No Fee (from `fee_type`: `none` / `policy` /
  `reduced` / `waived`). Items: date time | label, `tier`, `fee` (final; `policy_fee` on requests). Sum: "Policy fee | Final
  fee" incl. GST when `gst_on`; prepaid (`paid_amount` not null): refund / due; `billing` `next_invoice`: "On the next
  invoice". "Customer’s reason: `reason`". `override` (orange, office only): "Internal: waived / reduced by `by`. `reason`".
  **Accounting Steps** button when `accounting`.
- Trip line `days[].trips[].cancellation` (null when none): `{ status: requested | cancelled, policy_fee, fee, tier, text }`
  — show `text` (e.g. "Cancelled 8 Dec 2026 by Ops Amy. Cancellation fee S$11.99 incl. GST (25%, less than 48 hours
  before), policy fee S$23.98"). The trip `status` is `cancelled` once done.

**Cancel / Confirm Cancellation dialog**

| Action | Call |
| --- | --- |
| Values for the dialog | `GET /bookings/:booking_id/cancellations/preview?scope=booking \| day-<id> \| trip-<id>` or `?request_id=12`, plus `&fee_kind=reduce&amount=20` / `&fee_kind=waive` as typed |
| Cancel for the client | `POST /bookings/:booking_id/cancellations` `{ "scope": "day-31", "requested_by_name": "Alex", "how": "phone", "reason": "Event moved", "fee_kind": "policy" }` → 201, the booking |
| Confirm a request | `POST /bookings/:booking_id/cancellations/:id/confirm` `{ "fee_kind": "reduce", "amount": 20, "internal_reason": "Goodwill" }` → the booking |
| Decline a request | `POST /bookings/:booking_id/cancellations/:id/decline` `{ "note": "Buses already on the way" }` → the booking |
| Accounting Steps | `GET /bookings/:booking_id/cancellations/:id/accounting` |

```json
{ "data": { "title": "Cancel Booking", "request_id": null, "policy": "Free if cancelled …", "gst_on": true,
  "items": [ { "booking_trip_id": 7, "date": "2026-12-09", "start_time": "09:00", "label": "Ad Hoc / Charter", "price": "120.0",
               "confirmed": true, "tier": "50%, less than 48 hours before", "fee": "60.0" } ],
  "free_text": null, "value": "120.0", "policy_fee": "60.0", "can_lower": true, "fee": "60.0", "paid": null,
  "billing": "next_invoice", "refund": "0.0", "due": "0.0",
  "billing_text": "Billed after the trip: the fee goes on Google’s next invoice; the cancelled trips come off.",
  "customer_text": "The customer sees the policy fee S$60.00 and the final fee S$60.00 incl. GST. The reason stays internal.",
  "action": "Cancel for the Client" } }
```

- Rows: date time, label, price, `tier` ("Not confirmed yet: cancels free" for trips not confirmed), fee; total "Policy fee
  `policy_fee`" (+ " incl. GST" when `gst_on`). `free_text` when some trips are not confirmed yet.
- Office cancelling for the client (not a request): **Asked By** (`requested_by_name`, prefill the coordinator), **How**
  (`how`: `phone` | `email` | `whatsapp` | `in_person`), **Their Reason** (`reason`, optional).
- When `can_lower`: **Policy Fee / Reduce Fee / Waive Fee** (`fee_kind` `policy` | `reduce` | `waive`); Reduce: `amount`
  (below the policy fee); Reduce and Waive: **Why** (`internal_reason`, never shown to the customer). Call `preview` again as
  they type to refresh `fee`, `billing`, `billing_text`.
- Button = `action` ("Cancel Now" when nothing is confirmed; "Cancel for the Client"; "Confirm Cancellation").
- After a cancellation with confirmed trips, open Accounting Steps (`meta.cancellation_ids` on the response).
- 422: "Enter who asked to cancel", "Pick how they asked: Phone, Email, WhatsApp or In person", "Enter the reason for the
  lower fee (internal, never shown to the customer)", "Enter a fee below the policy fee of S$60.00", "This request is
  accepted already"; `code: "not_cancellable"` "This can't be cancelled any more: it has gone, is under way or a cancellation
  is already waiting" / "Nothing here can be cancelled now".
- What happens: trips not confirmed yet cancel at once, free. Confirmed trips are cancelled with the final fee (split over the
  trips by their policy fees); their Scheduler runs not started yet are cancelled as **cancelled by the client** (or the
  Scheduler trip is removed when it has no runs yet). Billed after the trip: the fee goes on the next Client Invoice
  (Finance › Client Invoices bills it from the cancellation, [finance.md](finance.md)). Prepaid (Convoy App Personal / Pay
  Myself): `refund` (fee below what was paid: the balance is refunded), `refund_full` (no fee), `due` (fee above what was paid).
- A trip under way, done or already cancelled cannot be cancelled; a trip in an open request cannot be cancelled again until
  the request is answered. Fees of a request are as **when the customer asked**.

**Accounting Steps** (was "What to Enter in Xero"; by hand, Xero stays manual):

```json
{ "data": { "cancellation_id": 13, "title": "Accounting Steps | SD26000101", "sub": "Prepaid S$75.00 | Cancellation fee S$40.88 incl. GST",
  "steps": [ { "n": 1, "text": "Credit note to Rachel Tan for the full value of the cancelled trips: S$81.75 incl. GST." },
             { "n": 2, "text": "Invoice for the cancellation fee: S$37.50 + GST S$3.38 (standard-rated), total S$40.88. Line: Cancellation fee, 9 Dec 9:00 PM trip, 50%, less than 48 hours before" },
             { "n": 3, "text": "Apply the credit note to the fee invoice (S$40.88)." },
             { "n": 4, "text": "Refund what is left of the credit: S$34.12." } ],
  "billing": "refund", "fee_lines": [ "Cancellation fee, 9 Dec 9:00 PM trip, 50%, less than 48 hours before" ],
  "documents": [ { "id": 51, "kind": "credit_note", "number": "CN-2026-000004", "total": "81.75", "status": "issued", "in_log": false, "paid": null,
                   "text": "Credit note CN-2026-000004: S$81.75" },
                 { "id": 52, "kind": "fee_invoice", "number": "INV-2026-000031", "total": "40.88", "status": "issued", "in_log": false, "paid": "40.88",
                   "text": "Fee invoice INV-2026-000031: S$40.88" } ],
  "log_items": [],
  "note": "Convoy Invoices: Convoy made the credit note and the fee invoice below. The refund is paid outside Convoy; mark it on the booking once done. Linking an accounting software comes later (Integrations)." } }
```

V3 F3 (How You Invoice, [finance § 10](finance.md#10-how-you-invoice-and-the-invoice-log-v3-f3)): after a cancellation of trips
already invoiced, or of a booking paid before the trip, `documents` lists the credit note (full value) and the cancellation
fee invoice paid from it. **Convoy Invoices**: numbered, issued. **Manual**: `status: "todo"`, `number: null`, `in_log: true`
("Fee invoice (in the Invoice Log): S$40.88, waiting in the Invoice Log"), and `log_items [{ id, kind, kind_label, title, status,
reference }]` = what finance does in the Invoice Log (credit note, fee invoice, refund, fee still to collect). `note` says which:
Manual "Manual invoicing: these steps are in the Invoice Log …", Convoy as above, none (billed after the trip, not invoiced: the fee
goes on the next invoice) "Enter these in your accounting software by hand …". Show the documents (or the note) above the steps.
Convoy App personal bookings never get documents.
Emails E14 / E15 are not sent yet (on hold for the templates); everything they need is on the log entries.

### Payment (V3 F2)

<a id="payment-v3-f2"></a>Staff, clients and riders see one payment status, worked out from the booking's invoices and their
payments (nobody sets it by hand). Draft and Void invoices do not count; credit notes reduce the balance.

**When They Pay** is set per Managed Client in Finance › Client Invoices › Billing Details ([finance § 2.3](finance.md#23-billing-details))
and copied onto each new booking (Convoy OS, Client Portal, Convoy App) with the Payment Terms; a change only affects new
bookings, there is no per-booking override. Older bookings (made before 08/12/2026) use the client's setting now (`copied: false`).

| `timing` | Label | What happens |
| --- | --- | --- |
| `month` | After the trip, monthly | The month's runs go on the month-end Client Invoice, due by the Payment Terms (default for companies) |
| `booking` | After the trip, per booking | **Invoice Booking** once the trips are done: a draft from the booking's runs; left off the month-end |
| `before` | Before the trip | Invoiced once every trip is decided (or **Issue Invoice**), due 7 days after the invoice and no later than 3 days before the first trip; booked less than 3 days ahead = due at once. Never on the month-end (default for individuals) |

**On the booking** (`GET /bookings/:id`, `payment`; every booking response of the Bookings page has it):

```json
"payment": {
  "key": "part", "label": "Partly Paid", "tone": "warning", "sub": "S$87.20 left on invoice INV-2026-000020, due 15 Dec 2026",
  "timing": "before", "timing_label": "Before the trip", "copied": true, "terms_days": 30,
  "timing_text": "Before the trip: due 7 days after the invoice, no later than 3 days before the first trip",
  "invoices": [ { "id": 20, "number": "INV-2026-000020", "total": "174.4", "paid": "87.2", "credited": "0.0", "balance": "87.2", "due_on": "2026-12-15" } ],
  "invoice_text": "Invoice INV-2026-000020: S$174.40, paid S$87.20, S$87.20 to pay",
  "invoice_id": 20, "record_payment_open": true, "draft_invoice_id": null,
  "can_issue_invoice": false, "issue_label": null, "trips_to_invoice": 0, "can_invoice_booking": false,
  "cancellation_money": [], "in_invoice_log": false }
```

Payment section: status badge (`label`, `tone`) and the line `sub`; When They Pay `timing_text` with a **Billing Details**
link (`GET /finance/billing/:client_id`); `invoice_text` when there is an invoice and `sub` does not already name it.

| `key` | `label` | `tone` | When |
| --- | --- | --- | --- |
| `not_invoiced` | Not Invoiced Yet | neutral | Before the trip, no issued invoice ("Invoiced when the booking is confirmed"; Manual invoicing with the invoice waiting: "In the Invoice Log for finance to make", `in_invoice_log: true`) |
| `awaiting` | Awaiting Payment | info | Issued, nothing paid, not due yet |
| `due_now` | Due Now | danger | Due today |
| `overdue` | Overdue | danger | Due date passed, nothing paid |
| `part` | Partly Paid | warning | Something paid, a balance left |
| `paid` | Paid | success | Balance 0 (also Convoy App personal bookings) |
| `after` | Billed After Trip | neutral | After the trip, not invoiced yet ("On the month-end invoice" / "Invoiced once the trips are done" / "In the Invoice Log for finance to make") |
| `invoiced` | Invoiced | info / success / danger | After the trip, on an issued invoice; `sub` "Invoice INV-…: Issued \| Partly Paid \| Paid \| Overdue" |
| `refund_due` | Refund Due | warning | Prepaid cancellation: money to give back |
| `refunded` | Refunded | neutral | Everything cancelled, the refund marked paid back |
| `balance_due` | Balance Due | danger | Prepaid cancellation: fee above what was paid, not received yet, and not on an issued cancellation fee invoice (V3 F3: once Convoy / Mark Done issues the fee invoice, the amount is on the invoices: the status follows them and Record Payment settles it) |
| `released` | Released | neutral | Convoy App personal: everything cancelled and refunded in full |

`held` (Card Held) is in the list of the design but never sent: Convoy App payments are simulated and charged when the booking
is sent. Several invoices (extra trips) add up: "Invoices INV-7, INV-8 …", `due_on` = the earliest still open.

Actions (hide them for Convoy Admin, view only):

| Button | Shown when | Call |
| --- | --- | --- |
| **Issue Invoice** / **Invoice Extra Trips** (`issue_label`) | `can_issue_invoice` (before the trip; `trips_to_invoice` confirmed trips are on no invoice yet) | `POST /bookings/:id/issue_invoice` → the booking (`data`) + `meta: { invoice_id, invoice_number, due_on }`. Toast "Invoice INV-… issued for booking SD…, due 15 Dec 2026". 422 "Every confirmed trip is already invoiced", "This booking is paid after the trip" |
| **Invoice Booking** | `can_invoice_booking` (per booking: every trip decided, the confirmed ones' days gone, no issued invoice) | `POST /bookings/:id/invoice_booking` → the invoice as `GET /finance/invoices/:id` (a draft, `booking_id` set): open the invoice dialog. An open draft is returned again (`draft_invoice_id`). 422 "Nothing to invoice yet: the trips are not done" |
| **Record Payment** / **View Invoice** | `invoice_id` set: **Record Payment** for finance users when `record_payment_open`, else **View Invoice** | Opens the invoice dialog (`GET /finance/invoices/:invoice_id`; Record Payment stays finance only) |
| **Mark Refunded** / **Mark Received** | each `cancellation_money[]` row with `action` | `POST /bookings/:id/cancellations/:cancellation_id/mark_refunded` · `…/mark_received` `{ "reference": "DBS FAST 88123" }` (optional) → the booking. 422 "There is no refund on this cancellation", "Nothing is due on this cancellation", `code: "already_marked"`, `code: "on_invoice"` ("The fee is on invoice INV-…: record the payment there"). Mark Refunded also ticks off the cancellation's open Refund item in the Invoice Log |

```json
"cancellation_money": [ { "cancellation_id": 13, "kind": "refund", "amount": "54.5", "cancelled_at": "…", "done": false, "action": "Mark Refunded",
                          "text": "Refund S$54.50 after the cancellation on 9 Dec 2026", "marked_at": null, "marked_by": null, "reference": null } ]
```

Rules:
- Before the trip, the invoice is made **by itself** once no trip is waiting (approve, decline, the client's approval
  declining, a cancellation); issued at once with the next number, one line per confirmed trip at its estimate
  ("Ad Hoc / Charter, 20 Nov 2026 09:00", "Changi to Marina"), `booking_id` set. Trips confirmed later go on a
  **separate** invoice (an issued invoice is never changed); Void frees its trips for Issue Invoice again.
- A prepaid cancellation (before the trip) takes what was paid on the booking's invoices, shared by price over its trips;
  nothing paid yet = S$0 (never the month-end invoice). V3 F3: the credit note and the fee invoice are made at once (Convoy
  Invoices) or listed in the Invoice Log (Manual). `refund_due` stays until Mark Refunded (or the Refund item is ticked off);
  a fee not covered by what was paid is on the invoices once the fee invoice is issued (no `balance_due`, no Mark Received).
- Manual invoicing: the booking's invoice waits in the Invoice Log (`in_invoice_log: true`, Not Invoiced Yet / Billed After
  Trip "In the Invoice Log for finance to make") until finance ticks it off with its number; it never counts as invoiced or
  paid before that. Issue Invoice then returns `meta.in_invoice_log: true` and `invoice_number: null`: toast "Added to the Invoice Log: <title>".
- The fee invoice made for a cancellation (`booking_cancellation_id`) is on `invoices[]` and adds up with the others; it does
  not make later trips "extra" (Issue Invoice label) nor block Invoice Booking.
- Convoy App personal bookings: refunds are made at once in the app, so their cancellations are marked refunded by themselves.

### Payment follow-up and timeline (V3 F4)

Companies without an accounts receivable team follow a booking until it is paid. Ops and finance both log who chased the client.
`GET /bookings/:id` → `payment` has two more parts: `follow_up` and `timeline`.

```json
"follow_up": { "next_on": "2026-12-05", "due": true, "text": "Follow up since 05/12", "due_text": "Follow-up due since 5 Dec 2026" },
"timeline": [
  { "at": "2026-12-01T10:12:00.000+08:00", "icon": "receipt_long", "tone": "info", "title": "Invoice INV-2026-000020 issued: S$174.40, due 8 Dec 2026",
    "sub": null, "by": "Ops Amy", "open": false, "end": false, "view": { "id": 20, "kind": "invoice" } },
  { "at": "2026-12-01T10:15:00.000+08:00", "icon": "outgoing_mail", "tone": "info", "title": "Invoice INV-2026-000020 sent to ap@google.com, CC boss@google.com", "sub": null, "by": "Fin Fay", "open": false, "end": false, "view": null },
  { "at": "2026-12-03T14:30:00.000+08:00", "icon": "call", "tone": "neutral", "title": "Called: No answer", "sub": "Follow up again on 5 Dec 2026", "by": "Ops Amy", "open": false, "end": false, "view": null },
  { "at": "2026-12-09T00:00:00.000+08:00", "icon": "schedule", "tone": "danger", "title": "Invoice INV-2026-000020 overdue: S$174.40 not paid by 8 Dec 2026", "sub": null, "by": null, "open": false, "end": false, "view": null },
  { "at": "2026-12-05T00:00:00.000+08:00", "icon": "support_agent", "tone": "warning", "title": "Follow-up due on 5 Dec 2026", "sub": null, "by": null, "open": true, "end": false, "view": null },
  { "at": null, "icon": "payments", "tone": "neutral", "title": "Paid", "sub": null, "by": null, "open": true, "end": false, "view": null } ]
```

**Payment section.** Above the badge: an orange line `follow_up.due_text` when `follow_up.due`. Then the **Payment timeline**, oldest first,
worked out on every read (nothing is typed into it but follow-ups): a dot per item (`open: true` = hollow dot, a step still to come; colour from
`tone`: neutral grey / info teal / success green / warning orange / danger red), `icon`, `title`, `sub` (grey line), "by `by`", the date from `at`
(the open steps have `at` null or a future date). Items: invoice issued (number, amount, due date; `sub` = the period of a month-end invoice) or
waiting in the Invoice Log (Manual), made in the accounting software; invoice sent (To and CC); each payment received (method, reference), credit
notes and credit applied; due date passed with the amount unpaid (red); voided; refund due / paid back, amount due / received after a cancellation;
every follow-up (Called, Emailed, WhatsApp, Met: what happened; `sub` = follow up again on). Then the next steps as hollow dots (**Follow up on / Follow-up
due on `date`**, **Paid** or **Refunded**), or one **Closed: paid in full** / **Closed: refunded** (`end: true`) once settled. A month-end-billed
booking shows that invoice's steps (the whole month's invoice).

**View** (`view` not null, on each invoice and credit note): finance users (permission Fares & Billing) open the invoice dialog with
`GET /finance/invoices/:id`; everyone else gets the read-only printable invoice from `GET /bookings/:booking_id/invoices/:id` (same payload as the
finance call; 404 for a document the timeline does not show). Record Payment stays finance only; others see View Invoice.

#### Add Follow-up — `POST /bookings/:booking_id/follow_ups`

Anyone who can edit bookings (ops and finance; Convoy Admin views only: 403). Button **Add Follow-up** (hide for Convoy Admin; it is
available whatever the payment status). Dialog "Add Follow-up | SD26000141": **How** (Called, Emailed, WhatsApp, Met), **What Happened** (required),
**Follow Up Again On** (optional; quick picks Tomorrow, In 3 days, In a week).

```json
{ "how": "call", "note": "Spoke to accounts, payment goes out Friday", "next_on": "2026-12-12" }
```

`how`: `call` | `email` | `wa` | `meet`. `next_on`: `YYYY-MM-DD`, today or later, optional. → `201` `{ data: the booking as GET /bookings/:id, meta: { follow_up_id } }`
(refresh the section from it). Toast "Follow-up saved" (+ ". Follow up again on 12 Dec 2026" when `next_on`). 422: `"Write what happened"`,
`"Pick today or a later date to follow up again"`, unknown `how`. A new follow-up **replaces** the earlier date (a follow-up without a date clears it);
follow-ups cannot be edited or deleted. A follow-up stops being due once the booking is paid or refunded. It does not change `lock_version`.

### Notifications (the bell)

For coordinators (users who work on trips). Events of the last 14 days, newest first (max 20), only the kinds the user keeps on.

`GET /booking_notifications`

```json
{ "data": [ { "id": 9, "kind": "cancel_request", "message": "Alex asks to cancel the trip on Wed 4/11: Event moved", "actor_name": "Alex",
              "occurred_at": "...", "unseen": true, "booking_id": 5, "booking_trip_id": 7, "booking_number": "SD26000005",
              "client_name": "Google Asia Pacific", "tab": "approved" } ],
  "meta": { "unseen_count": 1, "follow_up_count": 0, "seen_at": null } }
```

| `kind` | Icon idea | When |
| --- | --- | --- |
| `new_booking` | book_online | A booking from the Client Portal or the Convoy App |
| `client_approved` | how_to_reg | The client's own approval done |
| `client_declined` | block | Declined in the client's approval |
| `acknowledged` | task_alt | The client accepted our changes |
| `cancel_request` | event_busy | A cancellation request |
| `change_reply` | feedback | The client can't accept your changes (Convoy App "Can't Accept": reason + message) |
| `client_cancelled` | event_busy | The client cancelled trips you had not confirmed yet (Client Portal or Convoy App) |
| `follow_up` (V3 F4) | support_agent (orange) | A payment follow-up is due, see below |

**Follow up (V3 F4).** Every company user (ops and finance; not Convoy Admin) gets one item per booking whose follow-up date has come and that is
not settled, **first in `data`** (most overdue first, max 20; `meta.follow_up_count` = all of them, included in `unseen_count`). It is always
`unseen: true`: opening the bell does not clear it; it goes when a new follow-up with a later date is logged or the booking is paid / refunded.
No preference switch. Shape: `{ "id": "follow_up-5" (string), "kind": "follow_up", "message": "Follow up: SD26000005 | Google Asia Pacific",
"detail": "Overdue: Invoice INV-… was due 8 Dec 2026. Last: No answer", "status": "Overdue", "last_note": "No answer", "due_on": "2026-12-05",
"since": true, "booking_id": 5, "booking_number": "SD26000005", "client_name": "Google Asia Pacific", "tab": "approved", "actor_name": null, "occurred_at": null,
"unseen": true, "booking_trip_id": null }` → show `message` as the title, `detail` as the line, and "Since 5 Dec" (made from `due_on`) when
`since` is `true` (a boolean: the follow-up date is before today), else "Today"; opens Bookings on the All tab
with booking `booking_id`. (`id` is a string here: do not use it as a number.)

- Badge = `meta.unseen_count` (events not seen + follow-ups due). Opening the bell: `PATCH /booking_notifications/seen`.
- Clicking an item: open Bookings on `tab`, booking `booking_id`.
- Settings dialog: `GET /booking_notifications/preferences` →
  `{ "data": { "email": true, "user": "Ops Admin", "kinds": [ { "kind": "new_booking", "label": "New booking", "description": "...", "on": true } ] } }`;
  change with `PATCH /booking_notifications/preferences` `{ "cancel_request": false, "email": false }`.
- Email: when on, each event is **recorded** as an email to the user (not sent yet).

#### Trips section (Start Trip Early, V3 G3)

`GET /trip_notifications` — the **Trips** section above Bookings: runs a driver started more than 60 min before Point 1 (Start
Trip Early) in the last 14 days, newest first (20). Same permission as Ops Control (vehicles or plans; `403` otherwise). Information
only.

```json
{ "data": [ { "id": "trip_early-112", "kind": "trip_started_early", "message": "SBA7754E | Field Trip",
              "detail": "Ong Chee Keong. Started 1h 15m early. First pick-up 8:05 AM. No action needed", "client_name": "Nanyang Primary School",
              "driver_name": "Ong Chee Keong", "early_min": 75, "first_pickup_at": "2026-11-03T08:05:00+08:00",
              "occurred_at": "2026-11-03T06:50:00+08:00", "unseen": true, "occurrence_id": 112, "date": "2026-11-03" } ],
  "meta": { "unseen_count": 1, "seen_at": null } }
```

- Show `message` as the title, `detail` as the line and `client_name` after a `|`, with the time ago from `occurred_at`. `id` is a string.
- Add `meta.unseen_count` to the bell number. Opening the bell: `PATCH /trip_notifications/seen` (as well as `/booking_notifications/seen`;
  seen is stored per user). Click opens Ops Control.
- **Left without the bus attendant** (V8-D4): `kind: "attendant_not_boarded"`, `message` "Left without the bus attendant |
  Red Swastika AM 13", `detail` "Kumar. PD3318K. Mdm Siti was not on the bus at 06:58. Call the driver or the attendant", plus
  `driver_name`, `plate`, `attendant_name`, `occurrence_id`, `date`, `occurred_at` (the driver's answer). It shows as soon as
  the driver answers Not Here and goes when the answer changes to On Board. No Ops Control alert, no email.
- **Route change not seen** (V9-D2): `kind: "route_change_not_seen"`, only for the user who made the change (everybody when that user is gone), `message` "St. Stephen's PM changes
  tomorrow", `detail` "Ahmad bin Rahman has not seen the changes. Call the driver | St. Stephen's School", plus `route_change_id`, `from`, `drivers [{ kind, id, name, phone }]`,
  `driver_name`, `plate`, `client_name`, `occurrence_id`, `date`, `occurred_at` (when the chase began: "Since 5:00 PM"). Listed from 5:00 PM the day before until Got It, Mark as Told or the
  start. Click opens [Route Changes](scheduler.md#route-changes-dialog).
- Convoy OS has no WebSocket: poll it with the bell (the same interval as `GET /booking_notifications`).
- **Dry run results (V4-D3):** the same list also has items with `kind: "dry_run_results"` (a driver sent a dry run to the office, or
  added a note / photo after sending). They are not tied to a run: no `occurrence_id`, but `dry_run_id` and `trip_id`; click opens
  Dry Runs on that record. Same `unseen` / `meta.unseen_count` rules. Shape: [dry-runs.md § 5](dry-runs.md#5-the-bell).
- **Bus changes (V4-E1):** items `kind: "bus_change_pending"` ("Bus Changes to Tell": every pending Bus Change Notice, with Send
  and the time left) and `kind: "bus_change_auto"` ("Sent automatically", last 14 days), with `bus_change_notice_id`; `meta.bus_changes_pending`. `meta.plan_requests_waiting` = Plan changes waiting for this user's
  approval (V4-F3, Plan (n) in the Trips menu; [plan.md § 10](plan.md#10-approvals)).
  Send = `POST /bus_change_notices/send { ids: [id] }`; click opens Bus Change Notices. Shape: [bus-change-notices.md § 5](bus-change-notices.md#5-the-bell).

### Files — `POST /bookings/:booking_id/attachments` · `DELETE /bookings/:booking_id/attachments/:id`

Multipart `file` (PDF, images, Excel, Word, CSV). Up to 10 a booking. Upload after Record Booking (the form keeps picked
files and sends them once the booking has an id).

---

## 5. Trip History

Every run that has **run, was missed, was cancelled, was skipped by the calendar, or did not run for want of a bus** (V8-A2: a past run with no bus stays unassigned, listed once its planned end passed, outcome `not_run`), up to today (one row per run, as on the Scheduler,
School Bus route runs included). Opens on the past 30 days.

### List — `GET /trip_history`

| Param | Description |
| --- | --- |
| `from`, `to` | Dates (`to` is capped at today). Default: today − 30 … today. At most a year (422 `"Trip History shows up to a year at a time"`) |
| `q` | Search Trip ID, trip, client, plate, driver, operator, school / route |
| `client_id[]`, `vehicle_id[]` | Ids (any picked matches). A corrected vehicle that is not in the fleet is listed by its plate (`value` = the plate) |
| `driver[]` | Driver names as listed in the facets |
| `operator[]` | `own`, `none` (no vehicle) or operator ids |
| `kind[]` | `ad_hoc`, `corporate_shuttle`, `airport_transfer`, `disposal`, `school_run`, `school_route` |
| `outcome[]` | `completed`, `missed` (V7-A1: the driver never started it), `after` (V7-A2 Assigned After Start, instead of `missed`), `not_run` (V8-A2: no bus; label "Not Run (No Vehicle)", tone `danger`), `incomplete`, `cancelled_by_client`, `cancelled_by_us`, `skipped`, `skipped_by_driver` (Skip Trip in the Convoy Driver app) |
| `on_time[]` | `on_time`, `late`, `na` |
| `needs_look` | `true` = Needs a Look: a note, a correction, a replacement, an issue, an Incomplete run, or time above the speed limit |
| `sort` | `new` (date, newest first; default), `old`, `id` (Trip ID), `client` |
| `page`, `limit` | Paging |

```json
{ "data": [
  { "id": 812, "key": "t8|2026-10-27|0|1|1", "date": "2026-10-27", "start_time": "08:00", "end_time": "09:00",
    "trip_label": "TID103716", "title": "Office Shuttle", "kind": "ad_hoc", "trip_id": 8, "school_route_id": null, "status": "completed",
    "client": { "id": 1, "name": "Google" },
    "vehicle": { "id": 14, "plate": "PD1A", "make": "Toyota", "model": "Hiace", "seats": 13 },
    "driver_name": "Eric Tan", "operator": "Own fleet",
    "outcome": "completed", "outcome_label": "Completed", "tone": "success", "on_time": "on_time",
    "distance_km": "13.42", "pax": 12, "needs_look": false, "corrected": false, "skip_reason": null }
],
  "meta": { "page": 1, "limit": 50, "count": 7, "pages": 1, "from": "2026-10-03", "to": "2026-11-02", "on_time_minutes": 5, "speed_limit_kmh": 80,
            "facets": {
              "client_id": [ { "value": "1", "label": "Google", "count": 6 } ],
              "vehicle_id": [ { "value": "14", "label": "PD1A", "count": 5 } ],
              "driver": [ { "value": "Eric Tan", "label": "Eric Tan", "count": 5 } ],
              "operator": [ { "value": "own", "label": "Own fleet", "count": 6 }, { "value": "none", "label": "No vehicle", "count": 1 } ],
              "kind": [ { "value": "ad_hoc", "label": "Ad Hoc / Charter", "count": 7 } ],
              "outcome": [ { "value": "completed", "label": "Completed", "count": 4 }, { "value": "skipped", "label": "Skipped by Calendar", "count": 1 } ],
              "on_time": [ { "value": "na", "label": "N/A", "count": 7 } ] } } }
```

- Filter chips: one per facet; a chip's popover lists its `facets[key]` values with counts. Counts apply every **other**
  filter (a chip's own picks do not shrink its list). Date chip presets (FE): Past 7 Days, Past 30 Days, This Month, Last Month.
- Header: "<company> | Every trip that has run, was cancelled or skipped | `meta.count` trips in this range".
- Table columns: Trip ID, Date, First Pick-up (`start_time`), Trip, Client, Vehicle, Driver, Outcome (`outcome_label`, `tone`),
  On Time, Distance (`distance_km`, "N/A" when null), Pax ("N/A" when null).
- `corrected: true` → "Corrected" badge. Outcome, vehicle, driver and pax show the corrected values (pax = boarded at the
  corrected stops when set), and filters / search use them.
- `on_time`: `late` = a stop was reached more than `meta.on_time_minutes` after its planned time (corrected arrival times
  count); `na` when the run did not run to the end (cancelled, skipped, Incomplete) or no arrival time is known.
  `distance_km` = from the GPS pings, null when there are none. Pax = boarded at the stops when known, else planned pax.

### Record — `GET /trip_history/:id`

`:id` = the run's `id` from the list.

```json
{ "data": {
  "id": 812, "key": "t8|2026-10-27|0|1|1", "date": "2026-10-27", "trip_label": "TID103716", "title": "Office Shuttle",
  "kind": "ad_hoc", "kind_name": "Ad Hoc / Charter", "trip_id": 8, "school_route_id": null, "client": { "id": 1, "name": "Google" },
  "start_time": "08:00", "end_time": "09:00", "outcome": "completed", "outcome_label": "Completed", "tone": "success",
  "on_time": "on_time", "on_time_minutes": 5, "needs_look": false,
  "not_run": null, "corrected": false, "can_correct": true, "correction_lock_version": null, "was": {},
  "vehicle": { "id": 14, "plate": "PD1A", "make": "Toyota", "model": "Hiace", "seats": 13, "ownership": "own",
               "photo": null, "default_picture": "hiace" },
  "original_vehicle": null, "operator": null,
  "crew": { "driver": { "kind": "own", "id": 10, "name": "Eric Tan", "phone": "+6590034455" }, "attendant": null },
  "stops": [ { "position": 0, "name": "Jurong East", "use": "pu", "planned_time": "08:00", "lat": "1.333", "lng": "103.742", "note": null,
               "planned_minute": 480, "arrived_at": "08:03", "departed_at": "08:06", "boarded": 9, "alighted": null,
               "served": true, "skipped": false, "delay_minutes": 3, "late": false, "on_board": 9,
               "was": { "arrived_at": "08:02" } },
             { "position": 1, "name": "MBC", "use": "do", "planned_time": null, "planned_minute": null, "lat": null, "lng": null, "note": null,
               "arrived_at": "08:40", "departed_at": "08:41", "boarded": null, "alighted": 9,
               "served": true, "skipped": false, "delay_minutes": null, "late": false, "on_board": 0, "was": {},
               "skip_reason": null, "left_early_missing": null } ],
  "stop_summary": { "distance_km": "13.42", "duration_minutes": 40, "started_at": "...", "ended_at": "...", "stops_total": 2,
                    "stops_served": 2, "stops_skipped": 0, "late_stops": [], "boarded": 9 },
  "has_track": true,
  "speed": { "max_kmh": "90.0", "avg_moving_kmh": "41.2", "limit_kmh": 80, "overspeed_seconds": 60 },
  "driving_summary": { "distance_km": "13.42", "duration_minutes": 40, "planned_minutes": 60, "vs_plan_minutes": -20,
                       "odometer_start_km": 48210, "odometer_end_km": 48223, "idle_minutes": 0, "harsh_events": 4,
                       "ping_count": 241, "ping_interval_seconds": 10, "fuel_used": "1.88", "fuel_unit": "L", "fuel_estimated": true },
  "trip_info": { "kind_name": "Ad Hoc / Charter", "label": null, "recurrence": "Mon to Fri", "run": null, "price": "120.0",
                 "trip_value": "1.0", "operator_cost": null, "business_unit": null, "project": null, "booking_ref": null,
                 "notes": null, "pax": 12 },
  "standby": { "same": true, "at_first_point": true, "minutes": 15, "report_time": "05:57", "pickup_time": "06:12", "note": null,
               "location": "Kallang MRT", "arrived_at": "06:01", "reporting": { "status": "late", "minutes": 4 },
               "pickup": { "status": "on_time", "minutes": 11 } },
  "point_of_contact": { "requestor": { "name": "Alex", "email": "alex@google.com", "phone": null }, "guest": null },
  "passengers": null,
  "driver_report": { "driver_name": "Eric Tan", "note": "Smooth run", "submitted_at": "...",
                     "photos": [ { "id": 1, "caption": "Drop-off", "url": "/api/v1/downloads/...", "name": "photo.png", "size": 1024, "content_type": "image/png" } ] },
  "issue": null, "replacement": null,
  "changes": [ { "at": "...", "by": "Ops Admin", "changes": { "shift_minutes": [0, 15] } } ],
  "corrections": [ { "at": "...", "by": "Ops Admin", "reason": "Driver app lost signal, times from the log sheet",
                     "items": [ "Outcome: Completed to Incomplete", "Stop 1 arrival: N/A to 08:03" ] } ],
  "notes": [ { "id": 3, "body": "Driver reminded about the 60 km/h limit", "by": "Ops Admin", "at": "..." } ],
  "log": [ { "at": "...", "text": "Note added", "by": "Ops Admin" }, { "at": "...", "text": "Run completed", "by": null },
           { "at": "...", "text": "PD997M reported at Kallang MRT, 4 min after the reporting time", "by": null } ]
} }
```

| Section | Field |
| --- | --- |
| Summary strip | `trip_label`, `date`, `start_time` (first pick-up), `outcome_label`, `on_time` |
| Why the trip did not run | `not_run`: `{ kind: "skipped", reason }` (e.g. "Public holiday: Deepavali", a calendar day off) `{ kind: "missed", at }` ("The driver did not start the run within 2 hours"), `{ kind: "after", at }` (Assigned After Start: when the run got its bus), `{ kind: "no_vehicle", at }` (V8-A2 `not_run`: no bus; `at` = the planned start) or `{ kind: "cancelled", by_client, by, at }`. A missed run has no Correct Record (`can_correct: false`) |
| Vehicle and crew | `vehicle` (`photo` = `{ url, name, size, content_type, thumb_url }`, else the `default_picture` illustration; `id: null` when a corrected plate is not in the fleet), `original_vehicle` (the bus a replacement took over from), `operator`, `crew.driver`, `crew.attendant` (School Bus) |
| On Time | `on_time` also for runs driven in the Convoy Driver app (from the arrivals the driver recorded) |
| Stop record | `stop_summary` (header: Distance, Duration `started_at`–`ended_at`, Stops "`stops_served` of `stops_total` served, `stops_skipped` skipped", Late Stops "stop 2, stop 4", Passengers boarded) and `stops` in travel order (`position` from 0): `planned_time` (the run's timetable; ad hoc trips: the first pick-up only), what happened — `arrived_at`, `departed_at`, `boarded`, `alighted` (corrected first, else recorded; null = N/A), `served` (false → "Not served", or "Not served, trip ended before this stop" when Incomplete), `skipped` ("Passed at `arrived_at`, no passenger to pick up"), `delay_minutes` ("+3 min"), `late` (Late badge), `on_board`; from the Convoy Driver app also `skip_reason` (why the driver skipped it, "Trip force ended", "Skipped by the driver before the trip") and `left_early_missing` (left the pick-up with that many children not there) |
| Disposal actuals | `disposal`: null, or the Convoy Driver app's record — start / end odometer and photos, `km`, block `clock` (`used_minutes`, `booked_minutes`, `overtime_minutes` billed in 15-minute blocks, `standing_by_minutes`), `runs` (roads, pax), `extensions` (who signed), `released_by` ([driver/disposal.md](../driver/disposal.md#1-the-disposal-block-in-trip-details)) |
| Started without GPS | `gps_off_at`: null, or when the driver chose Continue Without GPS at Start (a flag next to the start time); the Log has "Started without GPS at 7:48 AM" |
| How the driver ended it | `driver_end`: null, or `{ kind: "completed" \| "forced" \| "skipped", reason, on_board }` from the Convoy Driver app — Force End Trip ("Force ended: Vehicle breakdown · 3 still on board") or Skip Trip (outcome `skipped_by_driver`) |
| Main contractor's app | `contractor_app`: null, or (a sub-contracted trip with Require Main Contractor App) `{ name, choice, chosen_at }`: `choice` null (not picked), `stay` ("Stayed on Convoy Driver App") or `contractor` ("Completed on {name}'s app": stops, counts and GPS were recorded there, so the stop list has no times) |
| Speed history | `speed` (Max, Average while moving, time above `limit_kmh`; null without GPS). The chart and replay use `GET /trip_history/:id/track` when `has_track` |
| Driving summary | `driving_summary` (null without GPS): Distance, Actual Duration (`vs_plan_minutes` "+5 vs plan"), Odometer, Idling Away From Stops, Harsh Braking or Acceleration, GPS Pings ("241 every 10 s"), Fuel or Charge Used ("(est.)" when `fuel_estimated`) |
| Corrected badges | `was` holds the recorded value of each corrected field (record: `outcome_label`, `plate`, `driver_name`; each stop: its fields) — show "Corrected" with `was` as the tooltip |
| Trip information | `trip_info` (`run` = "Direction 1, run 2" for shuttles; `recurrence` "Mon to Fri" / "One-off") |
| Standby Area and Reporting Time | `standby`: null = no standby for this run (none on the trip, a shuttle run not ticked, School Bus; School Runs have standby since V8-D3). `report_time` = this run's first planned pick-up (`pickup_time`) − `minutes`. **At the first pick-up point** (`at_first_point`: `same`, or the standby pin within 20 m of Point 1): Standby Area "At the first pick-up point, `location`" (= Point 1), Reporting Time "05:57 (15 min before the pick-up)", Arrived At `arrived_at` (Point 1, corrected first; null = "N/A"), Reporting `reporting` ("Late by 4 min" orange / "On time, n min early" green), Pick-up Time `pickup_time`, Pick-up `pickup` ("On time, 11 min before" green / "Late by n min" red; late = the stop's Late, the company's on-time minutes). On Time still follows the pick-up. **Separate standby**: `location`, `address`, `note`, `arrived_at` / `left_at` / `skipped_at` (ISO times from the Driver app), Reported At = `arrived_at`, Status `reporting`: `on_time` ("On time, n min early"), `late` ("Late by n min"), `skipped` ("Skipped", not late), null = no record |
| Bus Attendant (V8-D4, School Run) | `bus_attendant`: null = no attendant on the trip (or a dry run). `pickup` / `dropoff` = `{ name, phone, at: stop \| else, place, address, planned_time, time_estimated (drop-off "about"), arrived_at, left_at, skipped_at }` (planned vs actual); `pickup.boarded` true = On board (`boarded_at`), false = Not on board (then `dropoff.not_needed: true`), null = Not answered; `dropoff.skipped_at` = They Got Off Here (at the last point). `last_point_left_at` = when the client's trip ended (Q17) |
| Point of contact | `point_of_contact.requestor`, `.guest` (null when the guest is the requestor) |
| Passenger list | `passengers`: School Run and School Bus runs, the shape of `GET /occurrences/:id/passengers` (`{ list, stops: [{ name, time, students }] }`; null for other runs). School Bus: `list` = the route plan, each child under their own stop (pick-up in the morning, drop-off in the afternoon), `status` adds `bus_not_required` (the parent, with `reason`), and `board_method` / `alight_method` (`tick`, `qr`, `card`, `palm`), `by` = who marked (the driver in the Convoy Driver app), `off_point` = `{ board: { at, usual }, alight: { at, usual } }` (only the off ones; null when none) when the child got on / off at a point that is not their own, e.g. `{ "board": { "at": "Point 1 · Blk 11 Chai Chee", "usual": "Point 3 · Blk 412 Bedok North" } }` → flag the row ("Boarded at Point 1, usually Point 3") |
| Driver's report | `driver_report` (note, photos) or null ("No photos taken on this trip") |
| Replacements, changes and corrections | `replacement`, `issue`, `changes` (edits to this run), `corrections` (each Correct Record save: who, when, reason, change lines) |
| Notes / Trip log | `notes` oldest first; `log` newest first (standby lines: "PD997M reported at Kallang MRT, 4 min after the reporting time", "… reported at the standby area, <place>", "… skipped the standby area"; bus attendant lines: "PD997M arrived at the bus attendant's pick-up, <place>", "<name> got on the bus", "PD997M left without the bus attendant, <name>", "PD997M dropped off <name> at <place>", "<name> got off at the last point") |

Not built: Conditions During the Trip (weather / traffic), and in the driving summary Ops on Duty, Linked Incident Report,
Client Feedback.

### GPS track — `GET /trip_history/:id/track`

For the map trail (coloured by speed), the replay bar and the speed chart. Rows, oldest first:

```json
{ "data": { "columns": ["at", "lat", "lng", "speed_kmh", "heading"],
            "points": [ ["2026-10-27T08:00:00+08:00", 1.333, 103.742, 0.0, 90], ["2026-10-27T08:00:10+08:00", 1.333, 103.7425, 40.0, 90] ],
            "interval_seconds": 10, "speed_limit_kmh": 80,
            "stops": [ { "position": 0, "name": "Jurong East", "lat": "1.333", "lng": "103.742", "served": true, "skipped": false, "late": false } ] } }
```

Replay (FE): position at a time = between the two pings around it; On Board = sum of `boarded − alighted` of stops departed
by then (record `stops`). Road names are not stored.

### Add Note — `POST /trip_history/:id/notes`

`{ "body": "..." }` (up to 1000 characters) → 201 with the whole record. Kept with the author and time; the run then counts
as Needs a Look.

### Correct Record — `POST /trip_history/:id/correction`

Only when `can_correct` (the run ran). The dialog opens with the record's current values (outcome, `vehicle.plate`,
`crew.driver.name`, each stop's `arrived_at` / `departed_at` / `boarded` / `alighted`).

```json
{ "lock_version": 0,
  "correction": { "outcome": "incomplete", "vehicle_plate": "PD2B", "driver_name": "Ali Hassan",
                  "stops": [ { "position": 0, "arrived_at": "08:03", "departed_at": "08:06", "boarded": 9, "alighted": "" } ],
                  "reason": "Driver app lost signal, times taken from the driver's log sheet" } }
```

- `outcome`: `completed` | `incomplete`. Vehicle: `vehicle_id` (fleet) or `vehicle_plate` (any plate; matched to the fleet
  when it is one). Driver: `driver_id` or `driver_name` (matched to a driver by name when there is one).
- Send only what the dialog shows; a field left out or blank stays as it is. Times "HH:MM", counts whole numbers ≥ 0.
- `lock_version` = the record's `correction_lock_version` (null / left out the first time); stale → 409.
- → 200 with the whole record. GPS trail, speed and the log stay as recorded; the run itself is not changed. Setting a value
  back to what was recorded removes its badge; the history in `corrections` stays (the run stays Needs a Look).
- 422 messages: "Nothing has changed", "Give the reason for the correction", "Only a run that ran can be corrected",
  "Outcome must be Completed or Incomplete", "Stop 2: departure is before arrival", "Stop 2: boarded must be a whole number",
  "Stop 2: arrival must be a time like 08:05", "Stop 7 isn't on this run".

### Cancelled by Client / by Us

Cancel in the Scheduler drawer takes `by_client` (`PATCH /occurrences/:id/cancel { lock_version, by_client: true }`); a booking
cancellation accepted on the Bookings page cancels its runs as by the client.

---

## 6. Not built yet

| Where | What | For now |
| --- | --- | --- |
| Bookings | Client Portal / Convoy App endpoints (the client records, acknowledges, approves, cancels) | Admin records the client's steps (`acknowledge`, `client_approve`, `client_decline`, cancel requests) |
| Bookings | Multi-step client approval (several approvers) | One client approval step |
| Bookings bell | Sending the emails | Emails are recorded only |
| Trip History | GPS tracker (hardware) ingest | The Convoy Driver app sends GPS, stop events, attendance and the driver's report |
| Trip History | Conditions During the Trip (weather / traffic), road names in the replay, Ops on Duty, Linked Incident Report, Client Feedback | Not in the response |
| Trip History | Correct Record feeding driver pay and invoices | Corrections show in Trip History only |
| Settings | Editing `on_time_minutes` and `speed_limit_kmh` | Defaults 5 min and 80 km/h (shown in `meta`) |

## Contacts and partner app on the trip (V4-B3)

Trip form (New Trip / Edit Trip, `POST /trips`, `PATCH /trips/:id`).

**Contact pickers.** Main Contractor Contact, Requestor and Point of Contact each offer the client's contacts (and, when Service For names a
customer, the customer's): `GET /clients/:client_id/contacts` ([clients.md § 2.5](clients.md#25-contacts-v4-b3)). Picking one copies its name / phone
(requestor: also email) into the trip's own fields (`contractor_contact_name` / `_phone`, `requestor_name` / `_phone` / `_email`, `guest_name` / `guest_phone`);
the trip keeps that text, so changing the contact later does not rewrite old trips. A contact typed and not saved is for this trip only.

**Save to Contacts.** Send `save_contact: { kind }` beside `trip` (same level as `return_trip`) to also save the typed contact:

| `kind` | Saved from | Saved on |
| --- | --- | --- |
| `contractor` | `contractor_contact_name` / `_phone`, role "Main contractor contact" | the client |
| `requestor` | `requestor_name` / `_phone` / `_email` | the customer when `client_end_customer_id` is set, else the client |
| `contact` | `guest_name` / `guest_phone` | the customer when `client_end_customer_id` is set, else the client |

The answer has `meta.contact` (the contact, shape of [clients.md § 2.5](clients.md#25-contacts-v4-b3)) on both `POST` and `PATCH`; a contact already saved
with the same name and phone is returned, not added twice. `422` "Enter the contact's name first" / "Pick which contact to save: contractor, requestor or contact" /
the contact's own errors (bad phone, bad email). The trip is saved in the same transaction: a `422` here saves nothing.

**Which App (Require Main Contractor App).** `partner_app_id` (from `GET /partner_apps?active=true`, [convoy-admin.md § 8](convoy-admin.md#8-partner-apps)) is kept only while
`require_contractor_app` is true: with the switch off the server saves it as `null`. An app that is switched off cannot be picked (`422` "Partner app is switched off").
The trip has `partner_app_id`, and the full view has `partner_app: { id, name, android_package, ios_app_id, ios_url_scheme, active }` or `null`. The Driver app gets it:
[driver/runs.md](../driver/runs.md#1-drive-the-days-runs-get-driverruns).

**The contractor's own app (V5-F2).** Instead of a listed app the form can send `contractor_app_name` (≤ 80), `contractor_app_android` (package `a.b.c`) and
`contractor_app_ios` (App Store id, 6+ digits; a leading `id` is dropped). All three are optional and nothing is required; blank = `null`. The server keeps them only
with `require_contractor_app: true` **and** `subcontracted: true`, else it saves `null`. When any is set `partner_app_id` is saved as `null` (typed values win), and
`partner_app` in the full view is `null`. Wrong formats = `422` on `contractor_app_android` / `contractor_app_ios`. The FE pulls the ids out of a pasted store link
(Android `?id=`, iOS `id\d{6,}`).

**Customer site.** "Add as a Site of [customer]": `POST /clients/:client_id/sites { client_site: { name, address, lat, lng, client_end_customer_id } }`
([clients.md § 2.1](clients.md#21-sites)).

## Main Contractor + Customer on the trip form (V6-D2)

New Trip / Edit Trip (`POST /trips`, `PATCH /trips/:id`). The two fields use existing keys, nothing new is stored:

| Main Contractor field | Customer field | Keys sent |
| --- | --- | --- |
| "[Your company] (us)" | one of your clients (Add New Client at the end) | `client_id` = the customer, `subcontracted: false` |
| a Transport Company client | that company's customer (Not Known, Add New Customer) | `client_id` = the transport company, `subcontracted: true`, `client_end_customer_id` (a saved customer) or `service_for` (typed text; `client_end_customer_id` null) |

- Lists: Main Contractor = `GET /clients?q[kind_eq]=transport_company`; Customer when it is us = `GET /clients?q[kind_not_eq]=transport_company`; when it is another company = `GET /clients/:id/end_customers`.
- "You bill …" line: who is billed is the trip's `parties[]` row with `billed: true` (the `client_id` row, or the End Customer with Bill To, [§ Bill To and commission](#bill-to-and-commission-v7-g1)); the FE writes the text.
- **Rule (422 on `subcontracted`):** `subcontracted: true` needs a client that is a transport company. Corporate Shuttle and Dry Run always save `subcontracted: false` (single Client field). Checked only when `subcontracted` or `client_id` changes, so a saved trip with a transport company and `false` stays editable (no migration).
- **Not sub-contracted** (us): the server saves `contractor_contact_name` / `_phone` as `null` and `require_contractor_app` as `false`, and `service_for` / `client_end_customer_id` as `null` unless the client is a Transport Company (V7-G1: Add End Customer, see below) (and then the app fields as before). When a saved trip turns from a transport company back to us the `client_site_id` is cleared too, unless the same request sends a site (the site belongs to the main contractor's customer). The FE should send the cleared values itself when the user switches, so the form matches the answer.
- **Trip Label:** no server default. The FE fills it with the customer's name on a new trip until typed in; a blank label stays blank (null cannot tell "Leave Blank" from "not typed"). `title` (Trip Name) still defaults on the server as before.

## Trip parties (V7-R1)

The full trip (`GET /trips/:id` and every answer with `view: full`, also `occurrence.trip` in the drawer) has `parties[]`:
who the trip is for and who is billed. Read-only: the server keeps the rows from `client_id` and `client_end_customer_id`
(send those as before; nothing new to send yet).

```json
"client_end_customer_id": 57,
"parties": [
  { "id": 12, "client_id": 9, "name": "ABC Transport", "role": "client", "billed": true },
  { "id": 13, "client_id": 57, "name": "F&N Foods", "role": "end_customer", "billed": false }
]
```

| `role` | Row |
| --- | --- |
| `client` | the trip's client (`client_id`): the customer when we are the main contractor, else the main contractor |
| `end_customer` | the End Customer (`client_end_customer_id`, still in the JSON, read from this row) |
| `school` | a school of a School Run (V7-G2: one row per school, in order). Under us the first school is the trip's client; under a main contractor each school is one of its End Customers ([§ School Run with several schools](#school-run-with-several-schools-v7-g2)) |

- `billed`: the party Client Invoices bill: the `client` / `school` row, or the End Customer row with Bill To End Customer
  (V7-G1, next section), or every party ticked under Who Do You Bill? (V7-G2).
- V7-G2 adds `position`, `share_value` (only with 2+ billed rows), `calendar_id` and `charge_no_school_days` (a school of a
  School Run with 2+ schools) to each row.
- A Dry Run with no client has no rows. Row `id`s stay the same when the client changes.

## Bill To and commission (V7-G1)

Trip form, every kind except School Run and Dry Run. Keys on `POST /trips` / `PATCH /trips/:id` (and in the full trip JSON):

| Key | Values | Meaning |
| --- | --- | --- |
| `client_end_customer_id` | End Customer id or `null` | Kept when the trip is sub-contracted, **and now also when we are the main contractor and the client is a Transport Company** (Add End Customer). Pick from `GET /clients/:client_id/end_customers` only (never our Managed Clients) |
| `bill_to` | `client` (default) \| `end_customer` | Who gets the invoice. Shown only with an End Customer. Read back from `parties[]` (the billed row) |
| `commission_kind` | `null` (None) \| `amount` (S$) \| `percent` (%) | Our commission to the transport company, only while the End Customer is billed |
| `commission_value` | decimal > 0 | S$ per trip / day / month (the same basis as the Client Price; "a run" on a shuttle priced per trip), or a percent ≤ 100 of the price **before GST** |

```json
{ "trip": { "client_id": 9, "subcontracted": true, "client_end_customer_id": 57, "bill_to": "end_customer",
            "commission_kind": "percent", "commission_value": 10 } }
```

Rules (422 field in brackets):
- `bill_to: "end_customer"` needs an End Customer [`bill_to`] "needs an End Customer: pick one first"; not on a School Run / Dry Run [`bill_to`] "can't be the End Customer on a School Run".
- The End Customer must be a Managed Client to be billed [`client_end_customer`] "F&N Foods is not in Managed Clients, so it cannot be invoiced. Add it as a client first" → offer **Add as Client** (`POST /clients/:client_id/end_customers/:id/add_as_client`, [clients.md § 2.2](clients.md#22-their-customers-main-contractor)), then save again.
- `bill_to: "client"`, or removing the End Customer, bills the client and **clears the commission** (`commission_kind` / `commission_value` come back `null`).
- [`commission_value`] "Enter the commission" (kind set, no value / 0); "Commission cannot be over 100%".
- Commission is **GST included**: S$10 is S$10 paid, nothing added. The summary line is FE text, e.g. "You bill F&N Foods and pay ABC Transport 10% commission (S$20.00 a trip)" (percent of the Client Price before GST).
- Invoices: Client Invoices bill the End Customer for the runs from then on; runs already on an invoice stay with the party they were billed to.
- The return trip of a two-way trip copies Bill To and the commission.
- Commission is paid in Finance > Operator Payments (source `commission`, [finance.md § 4.1](finance.md#41-requests)) to the Managed Operator linked to the transport company (`operator_id` on the client, [clients.md § 1.2](clients.md#12-add--edit-details)).

## School Run with several schools (V7-G2)

Trip form, School Run only (prototype `party.js`, `parties.js`). One bus can serve several schools; each school has its own
calendar; **Who Do You Bill?** ticks the main contractor (when sub-contracted) and / or schools, each with a share of the
Client Price. Keys on `POST /trips` / `PATCH /trips/:id`:

| Key | Values | Meaning |
| --- | --- | --- |
| `schools` | `[{ client_id, calendar_id, charge_no_school_days }]` in order | The schools. Under us (`subcontracted: false`) the first one becomes the trip's `client_id` (pick from our Managed Clients); under a main contractor each one must be on its list (`GET /clients/:id/end_customers`) and the first one is `client_end_customer_id`. With **2+ schools** each has its own `calendar_id` (School Calendar per school) and `charge_no_school_days` (Charge for No School Days, shown only on a recurring month-basis trip with a calendar; default `true`), and the trip's own `calendar_id` is saved `null`. With one school its `calendar_id` / `charge_no_school_days` are ignored: the trip's `calendar_id` / `charge_no_school_days` apply as before (a lone school's `calendar_id` fills the trip's when that is empty). Not sent = kept |
| `payers` | `[{ client_id, share_value }]` | Who Do You Bill?: the ticked parties (the main contractor's `client_id` and / or schools). One payer = the full price (`share_value` ignored). Not sent = kept; nobody ticked = the main contractor, else the first school |
| `payer_split_by` | `amount` (S$, default) \| `percent` (%) | With 2+ payers: `share_value` amounts must add up to the Client Price (the whole route: each vehicle's own price added up, or the price × vehicles when priced per vehicle), percents to 100. Saved `null` with fewer than 2 payers |
| `stops_attributes[].school_client_id` | a school's `client_id` or `null` | Which school a stop is for (an unknown id is saved as `null`) |
| `stops_attributes[].students_attributes[].school_client_id` | a school's `client_id` | The student's school; `null` = the first school |

```json
{ "trip": { "kind": "school_run", "price": 2000, "price_basis": "month",
            "schools": [ { "client_id": 7, "calendar_id": 1 }, { "client_id": 15, "calendar_id": 3, "charge_no_school_days": false } ],
            "payer_split_by": "amount", "payers": [ { "client_id": 7, "share_value": 1200 }, { "client_id": 15, "share_value": 800 } ] } }
```

Read back on the full trip: `schools [{ client_id, name, calendar_id, charge_no_school_days }]`, `payers [{ client_id, name,
role, share_value }]`, `payer_split_by`, `parties[]` (§ Trip parties), `stops[].school_client_id`,
`stops[].students[].school_client_id`. School row ids stay the same while a school stays on the trip (reordering keeps them).
The summary line is FE text ("You bill School A S$1,200.00 and School B S$800.00 a month. Total S$2,000.00, on 2 separate invoices").

Rules (422 field in brackets):
- [`schools`] "Pick every school, or remove the empty one"; "The same school is on the list twice"; "<name> is not one of this main contractor's schools" (sub-contracted); [`client`] / [`schools`] "<name> is not in Managed Clients. Add it as a client first" (under us).
- [`schools`] a billed school under a main contractor must be a Managed Client: "<name> is not in Managed Clients, so it cannot be invoiced. Add it as a client first" → Add as Client, then save again.
- [`payers`] "can only be the main contractor or a school of this trip"; "Enter the Client Price before sharing it between 2 bills"; "The amounts under Who Do You Bill? must add up to S$2,000.00, with an amount for each" (or "100%").
- **Runs:** the bus runs on every day **at least one school is open**, each by its own calendar (public holidays too); a day every school is off is skipped with each school's reason ("Term Break", or "June Holidays | Founders' Day"). With 2+ schools bus times **do not move** for one school's Early Dismissal / Late Arrival / Changed Times: move that date in the Scheduler. End After N occurrences counts those union days.
- **Money per run** (Client Invoices, `school_run_bill`): each payer pays its share of the run's price (share_value ÷ the sum, rounded to the cent; the last payer takes the rounding cent). A school **closed** that day by its own calendar pays nothing when priced per trip / day, or per month with its Charge for No School Days off; the others still pay only their own share. Per month with Charge for No School Days on it keeps paying its share on its closed days. The main contractor is never closed.
- Each payer gets **its own invoice** (one line per trip per payer, Client Invoices); see [finance.md § 2.1](finance.md#21-which-runs-are-billed).
- Next 12 Months (`GET /trips/:trip_id/school_run_bill`) with 2+ payers: each month adds `payers [{ client_id, name, amount }]` and `amount` is their total for the month's runs.
- Settings > Calendars: `trips_count` and Trips Using This Calendar include School Runs whose schools follow the calendar; such a calendar can't be deleted.

## Road time and road line from the server (V8-C3)

`POST /api/v1/roads/estimate` gives the line on the map and the drive time of the same stops in one call, so the form never shows a
line with a rough guess. Any signed-in user. Send it again when a stop, the date or the start time changes (after typing stops);
the road legs are cached on the server (30 days), so the same stops are not paid for twice. Limit: 30 calls a minute per user (`429`).

```json
{ "points": [ { "lat": 1.3521, "lng": 103.8198 }, null, { "lat": 1.3644, "lng": 103.9915 } ], "depart_at": "2026-12-30T08:00:00+08:00" }
```

- `points`: the stops in order. **`null`** (or `{ "lat": null, "lng": null }`) = a stop with no pin yet. Max 50 (`422` `too_many_points`).
  Send the body as JSON: a `null` in a form-encoded array is lost. `depart_at` (ISO 8601) is optional; clear-road time does not use it yet.

```json
{ "data": { "polyline": "_p~iF~ps|U_ulLnnqC", "minutes": 41, "minutes_road": 26, "extra_minutes": 15, "missing": [ 1 ],
            "legs": [ { "from": 0, "to": 2, "minutes": 26.0, "km": 18.4 } ], "source": "osrm", "traffic": false } }
```

| Field | Meaning |
| --- | --- |
| `polyline` | Encoded road line (precision 5) through the pinned stops, `null` when there is none to draw (under 2 pins, no road service) |
| `minutes_road` | Drive time of the legs between pinned stops, whole minutes (rounded up) |
| `extra_minutes`, `missing` | 15 minutes for each stop without a pin; `missing` = their indexes in `points`. Text: "+ 15 min for stop 2, not on the map yet" for `missing: [1]` (index + 1) |
| `minutes` | `minutes_road + extra_minutes`: the number to show and use for the end time |
| `legs` | One per pair of consecutive pinned stops: `from` / `to` are indexes in `points` |
| `source` | `osrm` = road time; `straight_line` = at least one leg is the straight line at 30 km/h (road service down or no road): show it as a rough time, no `polyline` |
| `traffic` | Always `false` for now (clear roads). **Show "usual traffic" text only when `true`**; a traffic provider will also send `minutes_clear` and the same fields, so no FE change is needed then |

A time typed by the user always wins over this one.

## Trip form fixes (V4-B4)

Trip form (`POST /trips`, `PATCH /trips/:id`); field details in [scheduler.md § 7.3](scheduler.md#73-trip-fields-trip).

- **Corporate Shuttle has one label.** `route_label` is required (`422` "Enter the Route Label"); it is the sign on the bus and the trip
  name when Trip Name is empty. No Trip Label and no Passengers field (`pax` saved as `0`). Trips search (`q`) also finds a shuttle by its Route Label.
- **Two notes per stop (V5-F1).** `stops_attributes[].driver_note` ("Add a note for the driver": where to park, a gate code; Driver app and
  Convoy OS only) and `rider_note` ("Add a note for riders": where to wait; trimmed, max 500, `422` over that). Riders and parents get
  only `rider_note` (Convoy App route page `stops[].note`, public tracking link, Client Portal Shuttles and Map). Every trip kind. No backfill.
- **Ad Hoc / Charter: Set times at each stop.** `stops_attributes[].scheduled_time` on the outbound stops: the pick-up's time is the start,
  the drop-off's time (optional) the end (else `end_time` as sent), and times must not go back (plain-word `422`s listed in scheduler.md).
- **Cost card.** "If Your Own Bus Runs It: Driver Pay" = `trip_value*`; "If You Subcontract It: Operator Budget" = `operator_cost` +
  `operator_cost_basis` (shuttle `run` / `day` / `month`; other recurring trips `trip` / `day` / `month`; one-off `trip`; Disposal
  with hourly rate `hour`) + `operator_cost_way` (`one` / `both`, two-way trips). The budget is never paid by itself; how it
  becomes a run's `operator_cost` on an operator's bus or pre-fills Agreed Pay: scheduler.md, Operator Budget.
- **One route colour.** The trip `color` field is gone; Scheduler runs' `color` is the shuttle's `route_color`.
- Trip History records keep the run's `operator_cost` as before (a run of a per day / per month budget shuttle with no agreed pay has `null`).

## Dry runs (V4-D1)

A Dry Run is a trip of kind `dry_run` (Create Dry Run in the Scheduler drawer, or New Trip > Dry Run): details, fields and
the `dry_run` block in [scheduler.md § 5.8](scheduler.md#58-create-dry-run-v4-d1).

- **Trips page** (`GET /occurrences/list`): dry runs are listed like any run; `meta.kinds` includes `dry_run` only when one is
  in the range, so offer "Dry Run" in the type filter then. `customer` is `null` unless a client was set for reference.
- **Trips list** (`GET /trips?kind=dry_run`) and `GET /trips/:id`: `client_id` / `client_name` may be `null` on a dry run (never
  on another kind); the full trip has `dry_run` (null on other kinds).
- **Trip History** keeps dry runs (`kind_name` "Dry Run", `client` null).
- **Bookings, Client Invoices, Invoice Log, Operator Payments, HR pay, Reports, Vehicle Financials, Dashboard revenue /
  on-time**: dry runs never appear (not paid, no client price).


## Trip form drafts (V5-F3)

New Trip saves what the user has typed on the server (per user and company), so a draft follows them to another browser. Editing a saved trip makes no draft. Prototype: `logic/mixins/trip-form.js` (`nfDrafts`, `nfDraftTick`, `nfDraftVals`).

**When to save:** 0.7 s after each change, once the form has something worth keeping (a stop name, title, customer, notes or price above 0). The client makes the draft id (a uuid, e.g. `crypto.randomUUID()`) the first time and keeps it for the whole form. After that every change is a `PUT` with the same id, even if the form is emptied again (the draft stays until deleted or its trip is created).

### Save — `PUT /trip_drafts/:id`

```json
{ "draft": { "form": { "kind": "Ad Hoc / Charter", "title": "Airport run", "customer": "Google", "date": "2026-12-24", "pts": ["Changi T3", "", "Sentosa"], "price": 0 } } }
```

`form` is the form snapshot: **any JSON up to 200 KB**; the server only reads these keys to fill the strip: `pts` (stop names), `title`, `customer`, `kind`, `date` (`YYYY-MM-DD`), plus `notes` / `price` for "worth keeping". Send the rest as the form needs it back (without `review`).

`201` the first time, `200` after: `{ data: { id, title, client_name, kind, stops_count, first_stops, trip_date, first_saved_at, updated_at, form } }`. `first_stops` = the first two non-empty stop names; `stops_count` counts non-empty stops; `first_saved_at` never changes (the "draft for N days" age; orange from 7 days), `updated_at` = last save ("Saved 5 min ago").

| Status | `error.code` | When |
| --- | --- | --- |
| 422 | `empty_draft` | A new draft with nothing worth keeping |
| 422 | `form_too_big` | `form` over 200 KB |
| 422 | `too_many_drafts` | 50 drafts already (delete one first) |
| 422 | `id_taken` | The id belongs to someone else's draft |
| 404 | | The id is not a uuid |
| 403 | | Convoy Admin (view only, has no drafts) |

### List — `GET /trip_drafts`

Own drafts, newest saved first, **without `form`** (strip rows only): `{ data: [ { id, title, client_name, kind, stops_count, first_stops, trip_date, first_saved_at, updated_at } ], meta }`. Row title = `title || client_name || kind || "New trip"`; sub line = `kind · N stops: first_stops[0] > first_stops[1] ... · trip_date`.

### Continue — `GET /trip_drafts/:id`

Same row **with `form`**. 404 for another user's draft.

### Delete — `DELETE /trip_drafts/:id`

`204`. Ask the user first (the prototype does). **Start Fresh** only hides the strip on the screen; it deletes nothing.

### Create the trip — `POST /trips`

Send `trip_draft_id` beside `trip`: `{ "trip": {...}, "trip_draft_id": "<uuid>" }`. The draft is deleted in the same transaction as the trip, so a refused trip (422) keeps it. A draft that is not the user's, or is already gone, is ignored. The FE should stop autosaving once the create was sent.

**Convert to Trip from Plan (V5-C2):** the form comes from `GET /fleet_plan/unconfirmed_trips/:id/trip_form` ([plan.md § 15](plan.md#15-unconfirmed-trips-v5-c2)); send `fleet_plan_unconfirmed_trip_id` beside `trip` and the Plan unconfirmed trip is deleted in the same transaction (a refused trip keeps it; already gone is fine).
