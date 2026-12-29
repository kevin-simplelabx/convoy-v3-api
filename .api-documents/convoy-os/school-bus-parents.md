# School Bus › Families, Registration, Bus Requests & CCA Rides — API Guide

This guide covers the parent side of School Bus in Convoy OS: Families & Riders, Bus Service Registration (Year Setup),
Bus Service Requests (New Service, Change of Address, Change of Service, Stop Service), the bell / strip / 08:00 email,
and CCA Rides. Conventions are in [README.md](../README.md). Paths start with `/api/v1`.

**Permissions**

| What | Who |
| --- | --- |
| Read families, requests, alerts | `plans`, `schools` or `finance` (only the schools the user may open) |
| Change families; review requests (open, acknowledge, accept, decide, confirm, end rider) | `plans` or `schools` |
| Read registration and CCA Rides | Every company user who may open the school |
| Change registration and CCA Rides settings, Bus Not Running | `plans` or `schools` |

A Convoy Admin can read but change nothing.

**What the Convoy App does (not here yet).** Parents send requests, withdraw them, pay first invoices, agree to a higher
fare, and book and pay for CCA rides in the Convoy App. Those endpoints come with the app. Until then, seeds hold sample
data, and Convoy OS can add an application on a parent's behalf.

## Contents

1. [Families & Riders](#1-families--riders)
2. [Bus Service Registration](#2-bus-service-registration)
3. [Bus Service Requests: list and detail](#3-bus-service-requests-list-and-detail)
4. [New Service: review, accept, first invoice](#4-new-service-review-accept-first-invoice)
5. [Change of Address, Change of Service, Stop Service](#5-change-of-address-change-of-service-stop-service)
6. [Alerts and the 08:00 email](#6-alerts-and-the-0800-email)
7. [CCA Rides](#7-cca-rides)
8. [Front-end only and not built yet](#8-front-end-only-and-not-built-yet)

---

## 1. Families & Riders

| Call | What it does |
| --- | --- |
| `GET /schools/:school_id/families?q=&page=&limit=` | The list (50 a page), with search and the count of riders not in a family (`meta.unlinked_riders`); `meta.counts` = `{ families, riders }` of the whole school (the search does not change them) |
| `POST /schools/:school_id/families` | Add a family: `{ family: { code, name, name_mode }, guardian: { first_name, last_name, relationship, phone, email } }` |
| `GET /families/:id` | One family, with its guardians and its riders (sessions, dates, the routes they ride) |
| `PATCH /families/:id` | Change the family: `{ family: { code, name, name_mode } }` |
| `DELETE /families/:id` | Delete the family (`204`) |
| `POST /families/:id/guardians` | Add a guardian: `{ guardian: { first_name, last_name, name_order: first\|last, relationship, phone, email } }` (→ the family) |
| `PATCH /families/:id/guardians/:guardian_id` | Change a guardian |
| `DELETE /families/:id/guardians/:guardian_id` | Remove a guardian |
| `POST /families/:id/riders` | Link riders: `{ school_id, rids: [] }` (a rider leaves any other family at the school) |
| `DELETE /families/:id/riders/:rid?school_id=` | Unlink a rider |
| `GET /families/:id/candidates?school_id=&q=` | Link Existing Rider: only riders of the school who are in **no** family, parent matches first (`match: parent`), then by name; at most 200. `match: last_name` flags a rider sharing a guardian's last name but does not rank it |
| `POST /schools/:school_id/families/import` | CSV import (`file`, or `text`): counts and up to 30 `warnings` (see below). `422` "The file has no family_id, family_name or phone column" |
| `GET /schools/:school_id/families/export` | CSV export |

**CSV import** (columns `family_id, family_name, guardian_name, relationship, phone, email, student_id, student_name`):

- A row with a `family_id` joins that family (an unknown code makes one). A row without one joins the family this **file**
  made for the same `family_name` (a row with no name: for the same phone). It never matches a family already in the company by name or phone.
  A row with none of them is skipped with a warning.
- A different `family_name` renames the family (warned once: "Line 4: FAM-0007 renamed from X to Y. Check the family_id is right"). A family with no name is named after its first guardian, else its code.
- A guardian is matched by name in the family and updated. A new guardian's `relationship` is `Guardian` unless the column
  names a known one. A wrong phone or email is **dropped with a warning** (`Line 2: 12 doesn't look like a phone number, left out`);
  the rest of the row is imported.
- A student is linked and leaves any other family at the school. An unknown student ID is linked with a warning ("Line 4: student S-9 is not on the rider list"), as in the prototype.
- Answer: `{ families_added, families_renamed, guardians_added, guardians_updated, riders_linked, skipped, families_deleted, warnings }`.
  Only a family that lost riders to this file and is left with no rider and no guardian is deleted (`families_deleted`). One
  left with guardians only is kept, with the first warning `N families lost all their riders but still have guardians. Review or delete them`.

- `DELETE /families/:id/riders/:rid` (unlink) answers `200` with the family. `DELETE /families/:id` answers `204`.
- `payer_key` (school bills and documents) groups bills by payer: `school` for the school's own bills, or `family:<family_id>`.
  `family:` with no id is a payer whose child is not in a family yet, so it is grouped by the child's bill only.
- Bulk accept: `POST /schools/:id/bus_requests/accept { ids: [...] }` answers `200 { data: { updated: n } }`, the number of requests accepted.

**List row** (`GET /schools/:school_id/families`, paged, `meta { page, limit, count, pages, unlinked_riders }`):

```json
{ "id": 7, "code": "FAM-0007", "name": "TAN Family", "name_mode": "auto", "source": "app", "sample": true, "guardians": 2,
  "first_guardian": { "name": "Tan Wei Ming", "relationship": "Father", "phone": "+65 9123 4567" },
  "children": [ { "rid": "S-1001", "name": "Tan Jia Hui" } ] }
```

**One family** (`GET /families/:id`):

```json
{ "id": 7, "code": "FAM-0007", "name": "TAN Family", "name_mode": "auto", "source": "app", "sample": true,
  "address": "Blk 101 Bedok North Ave 4 #05-12", "postal": "460101", "registered_at": "2026-10-20T19:42:00+08:00", "school_id": 1,
  "guardians": [ { "id": 15, "first_name": "Wei Ming", "last_name": "Tan", "name_order": "last", "name": "Tan Wei Ming",
                   "relationship": "Father", "phone": "+65 9123 4567", "email": "weiming.tan@example.com",
                   "app_joined_at": "2026-10-20T19:42:00+08:00", "app_joined_how": "signup" } ],
  "riders": [ { "school_id": 1, "rid": "S-1001", "name": "Tan Jia Hui", "grade": "P3", "am": true, "pm": true, "cca_days": [2],
                "starts_on": "2026-11-02", "ends_on": null, "on_list": true, "applied_at": "2026-10-20T19:50:00+08:00",
                "accepted_at": "2026-10-22T10:05:00+08:00",
                "rides": [ { "session": "am", "route": "AM 1", "stop": "Blk 101 Bedok North", "time": "06:35" } ],
                "unpaid": { "request_id": 31, "bill_number": "INV-2026-000041", "overdue": false },
                "leave": null } ] }
```

What the prototype's lines come from:

| Line in the prototype | Fields |
| --- | --- |
| "Sample" badge | `sample: true` |
| "Registered in the Convoy App by <name> on <date>" | `source: "app"`, `registered_at`; `<name>` = the guardian with `app_joined_how: "signup"` |
| Guardian "Signed up in the app" / "Joined by invite" | `app_joined_how`: `signup` / `invite` (`null` = not in the app), `app_joined_at` |
| Guardian "Name Shown As" (First Last / Last First) | `name_order`: `first` → "Wei Ming Tan", `last` → "Tan Wei Ming"; `name` = the result |
| Family home address | `address`, `postal` |
| Rider "Applied in the Convoy App …, accepted …" | `applied_at`, `accepted_at` |
| Rider route / stop / time | `rides[]` (plans in use today) |
| Rider "Unpaid: first invoice INV-… not paid yet" / "… is overdue. Remove the rider if the family is not going ahead" | `unpaid { request_id, bill_number, overdue }` (`null` when paid or none) |
| Rider leave line + End Rider / Remove from Rider List | `leave { request_id, button, label, text, ends_on }` (`null` = nothing to do) → "`label`. `text`", button `button` calls `POST /bus_requests/:request_id/end_rider` |
| `relationship` | `Parent`, `Mother`, `Father`, `Guardian`, `Grandparent`, `Relative`, `Helper`, `Other` |

"Reported Issues" (Reply) on the React family page is not in the prototype and has no API: leave it out.

How families work:

- **Codes.** Codes run `FAM-0001`, `FAM-0002` and so on, numbered per school: each school starts at `FAM-0001`. A code is unique within its school.
- **Automatic names.** With `name_mode: auto`, the name comes from a guardian's last name: Father first, then Mother, then
  the first guardian: the surname in upper case, then " Family". For example, `TAN Family`. A guardian with no surname gives the guardian's name.
- **Custom names.** With `name_mode: custom` a name must be typed: `422` "Family name is required".
- **Add Rider.** `POST /schools/:id/riders` accepts `family_id` to put the new rider in that family.

## 2. Bus Service Registration

There is one registration per school academic year.

| Call | What it does |
| --- | --- |
| `GET /academic_years/:id/registration` | The settings. Before a save, these are the defaults (`saved: false`) |
| `PATCH /academic_years/:id/registration` | Save Draft, or Save Changes once scheduled |
| `POST /academic_years/:id/registration/schedule` | Save and schedule. Takes the same body |
| `POST /academic_years/:id/registration/unschedule` | Back to draft: messages stop and the form closes to parents. `422` "Registration is already a draft" when it is not scheduled (show the button only when `status` is `scheduled`) |
| `POST /academic_years/:id/registration/release` | Release Now for a message sent by hand: `{ key: "wel" }`. `422` when the registration is not scheduled ("Schedule the registration before releasing a message"), the message is not a manual one ("… goes out by itself"), is off, is sent automatically by date (`scheduled: true`: "… is sent automatically by date") or was already released (`released_at` set) |

**Body fields (all optional).**

- **Dates.** `renew_from`, `renew_to` (renewals only), `general_from`, `general_to` (everyone), `service_starts_on`.
- **Timings.** `confirm_hours` (to pay after acceptance), `ack_days`, `plan_weeks` (mid-year reply times).
- **Who can apply.** `levels[]` (School Levels names; empty means all), `sessions[]` (`AM`, `PM`, `CCA`).
- **Graduating message.** `grad_on`, `grad_message`, `grad_link`.
- **Auto-accept rules.**
  - Renewals: `auto_renew`, with the checks `renew_check_address`, `renew_check_session`, `renew_check_debt`.
  - New families nearby: `auto_near`, `near_km`, `near_needs_cover`.
  - Siblings: `auto_siblings`, `siblings_need_cover`.
  - When to run: `run_mode` (`arrive` or `daily`), `run_at` (`"HH:MM"`).
  - Seats and waitlist: `seats_buffer`, `waitlist_auto`.
- **Fees.** `show_fare`, `extra_terms`.
- **Form questions.** `asks[]`, from `cls sidn dob med photo emerg cca`.
- **Messages.** `messages[]`: `{ key, enabled, email, whatsapp, app, offset_days, offset_hours, subject, body, whatsapp_body, scheduled }`, `released_at` }`.

**Defaults.** These count from the year's first school day S:

- Renewals: S−122 to S−79.
- Everyone: S−78 to S+242.
- Confirm hours: 48. Mid-year reply times: 3 and 3. Sessions: AM, PM, CCA.

**Errors (422).**

- The Convoy OS checks: `Enter every date in Schedule`, `The early window must end after it starts`,
  `The general window must open after the early window closes`, `Pick at least one session`, and so on.
- Schedule also needs Terms & Semesters, Bus Sessions and Bus Fares locked, and a Payment & Refund Policy in use.
  Otherwise it returns `code: "not_ready"`, `details.missing`, and the message `Finish Bus Fares, … before scheduling`.

**Response.** It includes:

- `status` (`draft` or `scheduled`) and `state`: `draft`, `upcoming`, `renewals_open`, `general_upcoming`, `open` or `closed`.
- `ready[]`: the steps Schedule needs, `[{ "id": "calendar", "label": "Terms & Semesters", "ok": true }, { "id": "sessions", "label": "Bus Sessions", "ok": true },
  { "id": "fares", "label": "Bus Fares", "ok": false }, { "id": "policy", "label": "Payment & Refund Policy", "ok": true }]`.
- `final_levels`: names of the school's graduating levels (e.g. `["P6"]`), `school_levels`: every level name in order
  (`levels[]` in the body takes these names).
- `policy`: the version, the registration fee, the deposit and the agreement text.
- `messages[]`, with these fields per message:
  - `name`, `audience`.
  - `anchor`: one of `eF`, `eT`, `gF` or `start`.
  - `event`.
  - `adjustable`, `manual`.
  - `sends_on`: the date it goes at 09:00. It is null for messages that follow an event, or that wait for Release Now.
  - `released_at`: when a message kept for Release Now was released (`null` until then). The screen shows "Released by you"
    and no time; the time is for the record.
- The registration answer also has `saved` (a draft or a saved version exists), `saved_at` (the time of the last save) and
  `saved_by` (the name of who saved it).

**Messages.** There are 12, in this order: `inv`, `grad`, `rem`, `last`, `open`, `recv`, `offer`, `crem`, `wl`, `lapse`,
`rej`, `wel`. Their texts start from `config/presets/registration_messages.yml`. Timing rules:

- Only `adjustable` timings can change.
- Days keep the preset's side: before or after its anchor.
- `wel` waits for Release Now unless `scheduled: true`.
- Messages are recorded only. Nothing is sent yet.

## 3. Bus Service Requests: list and detail

| Call | What it does |
| --- | --- |
| `GET /schools/:school_id/bus_requests` | The Requests page (filters below) |
| `GET /bus_requests/:id` | One request with its history |
| `POST /bus_requests/:id/open` | Opening it the first time: Requested → Under Review. A mid-year request waits for Acknowledge |

**From the Convoy App** (`source: "app"`, 16/11/2026): the detail also has `dropoff { address, postal, lat, lng }` (null =
the same point as the pick-up; Route Fit checks the PM session there), `cca_from`, `app_family: true` and
`registration_bill { id, number, paid }` (the registration fee bill, kind `registration`; `fee_paid` turns true when it is
paid). Accepting such a request makes the app Family the school's family (named like it, every adult a guardian, linked by
app ids) instead of matching guardians by phone.

**Filters.**

- `kind`: `new` (default), `adr`, `svc` or `stop`.
- `academic_year_id`: New Service only. The default is the year after this one.
- `status`: a status, or `Accepted+` for Accepted and Active.
- `tag`, `level`, `session` (`AM` or `PM`).
- `deadline`: `over`, `soon` or `ok`.
- `check`: `covered` (at a stop that is there already, on the current route, or with a seat held), one answer (`bus_found`, `same_bus`, `other_bus`, `no_bus`,
  `seat_freed`, `not_on_route`, `no_plan`, `no_location`, `no_change`), or `none` (nothing to check).
- `q`: child, parent, code, postal, email or address. Three or more digits also match the phone.
- `page`, `limit` (default 150, max 500).

**Order.**

- New Service: overdue mid-year first, then due soon, then other mid-year requests, then the rest. Renewals come first
  within each group, then the oldest.
- The other tabs: newest first. `New Service` `open` is always `0`.
- The fare of a change of service or address row (`amount`) is per term.

**Statuses** use the app's words:

- `Requested`, `Under Review`, `Accepted`, `Active`, `Waitlisted`, `Declined`, `Withdrawn`, `Not Agreed`, `Stopping` and
  `Stopped` are stored.
- `Lapsed` is read, never stored: an accepted request not paid by `offer_by`.
- A `Stopping` request past its last day reads `Stopped`.
- `status_label` shows `Waiting for Parent` while a higher fare waits for the parent to agree.
- `tone` is one of `info`, `success`, `warning`, `danger` or `neutral`.

**Tags.**

- Stored on the request: `Renewing` and `Final Level`.
- Worked out on the server:
  - `New`: no current rider, or not a renewal.
  - `Mid-Year`: sent after the year's service started.
  - `Fixed Start`.
  - `From the App` or `Sample`.

**Row fields.**

- What the parent asked for: `code`, `kind`, `source` (`app`, `console` or `sample`), `child_name`, `level`, `am`, `pm`,
  `cca`, the parent fields, `submitted_at`, `start_text` (for example "From 16/11/2026 at the earliest (moving house)").
- Where it stands: `status`, `status_label`, `tone`, `tags`, `reason`, `last_event`.
- `deadline` (mid-year only): `{ stage: ack | answer, by, left (working days), tone: ok | soon | over }`.
- `check`: the bus Convoy found (section 4).
- The offer: `offer_by`, `hours_left`, `quote_amount`.
- Links: `rider` (`{ id, rid }`) and `family` (`{ id, code, name }`).
- Changes: `change` (section 5) and `end_action`.

The parent fields are `parent_name`, `parent_phone`, `parent_email`, `postal`. Also `renew`, `start_when`, `start_on`.
`last_event` = the latest history line `{ at, by, text }` (or `null`). A row:

```json
{ "id": 88, "code": "REQ-0088", "kind": "new", "source": "app", "status": "Under Review", "status_label": "Under Review", "tone": "info",
  "child_name": "Tan Jia Hui", "level": "P3", "am": true, "pm": true, "cca": false, "parent_name": "Tan Wei Ming",
  "parent_phone": "+65 9123 4567", "parent_email": "weiming.tan@example.com", "postal": "460101", "lat": "1.3305", "lng": "103.9373", "located": true,
  "submitted_at": "2026-10-20T19:50:00+08:00",
  "tags": ["New", "From the App"], "renew": false, "start_when": "date", "start_on": "2026-11-16",
  "start_text": "From 16/11/2026 at the earliest (moving house)", "reason": null,
  "deadline": { "stage": "answer", "by": "2026-11-06", "left": 2, "tone": "soon" },
  "check": { "code": "bus_found", "label": "Bus Found", "tone": "success", "covered": true, "current": false, "reason": null, "free": 3,
             "summary": "AM 1, same stop as a neighbour | PM 2, new stop", "travel_times": "road", "straight_line_legs": 0,
             "checked_at": "2026-10-21T09:00:04+08:00", "checking": false, "answers": [ "one per session, section 4" ] }, "offer_by": null, "quote_amount": null, "hours_left": null,
  "end_action": null, "change": null, "rider": null, "family": { "id": 7, "code": "FAM-0007", "name": "TAN Family" },
  "last_event": { "at": "2026-10-21T09:00:00+08:00", "by": "Ops Admin", "text": "Opened" } }
```

Add Application takes only what the prototype's form has (child, parent, phone, email, level, address, postal, AM / PM,
start, fee). CCA, the fixed-start reason and the form answers come only from the Convoy App.

**Meta.**

- The tiles `[{ label, count, filter }]`. `filter` is the query to send when the tile is clicked, e.g.
  `{ "status": "Requested" }`, `{ "tag": "Mid-Year" }`, `{ "deadline": "over" }`; `null` = not clickable ("Not Yet Renewed").
  Mid-Year and Overdue appear only when some requests are mid-year (Overdue then shows its count, even 0).
- `tabs` (`open` counts), `windows` (early and general window state; `null` when the school has no academic year), `years` and `levels`.
  `windows.registration` is the registration's state, the same value as `years[].registration`: `draft` until a registration is scheduled, then `upcoming`, `renewals_open`, `general_upcoming`, `open` or `closed`.
- `service_check`: `{ none: false, plan: "Term 4 AM (current)" }` → "Service check uses <plan>"; `{ none: true, plan: null }` →
  "No AM route plan with routes yet".
- Rows carry `lat`, `lng`, `located` (the applicant's home, for the map of applicant homes; `null` until placed). Home
  locations of children: show them only on that map, never in an export.
- `years`: `[{ "id": 2, "key": "2027", "tag": "Next Year", "starts_on": "2027-01-04", "ends_on": "2027-11-19", "to_review": 12, "requests": 40, "registration": "open" }]`;
  `tag` = `This Year`, `Next Year`, `Later` or `Past`; `registration` = the registration `state` (section 2) or `not_set_up`.
- `mid`: `ack_days`, `plan_weeks`, `service_starts_on`.
- `auto_accept` and `cover` (section 4).

**The detail** adds the following:

- The address and the form answers.
- `ack`: `{ at, by, answer_by, note, moves[] }`.
- `route_fit` per session, `quote`, `quote_default`, `places[]`, `first_bill` and `planned`:
  - `quote`: the company's latest offer (or `null` before Accept / Confirm): `{ id, source: "office", amount, base, unit, reason, note, from_on, by,
    at, answer_by, accepted_amount, accepted_at, declined_at, different_stops }`. `reason` = why the fare differs and `note` = a note, both shown to
    the parent; `different_stops` = the rule used for two places (`null` with one place).
  - `fare_offers[]`: every fare of the request, oldest first, in the same shape. `source: "app"` = the fare the parent accepted when
    sending the request (`by` is `null`); `office` = an offer of the company.
  - `fare_check` (new service, change of address and change of service while a fare can still be decided, else `null`): what Bus Fares gives now
    ([below](#fare-check)).
  - `places[]`: the seats kept for the child `[{ session, route_id, route, kind: fits | new, stop, delta_minutes }]`.
  - `first_bill`: `{ id, number, period, subtotal, gst, total, status: open | paid, issued_on, due_at, paid_at, method }` (or `null`).
- Also `academic_year`, `address`, `km`, `estimate`, `fix_why`, `fix_note`, `class_name`,
  `student_no`, `birth_date`, `medical`, `cca_days`, `fee_paid`, `policy_version`, `answer_default`.
- `events[]`, newest first.
- `can`: `{ acknowledge, move_answer, waitlist, decline, accept, reoffer, record_payment, confirm_change, confirm_stop, not_agreed, end_rider }`. The same object is on every list row.
- `meta.methods` (here and in the `record_payment` answer): the payment methods to pick from (`PayNow`, `Bank Transfer`, `GIRO`, `Cheque`, `Cash`, `Card`).

## 4. New Service: review, accept, first invoice

| Call | What it does |
| --- | --- |
| `POST /schools/:school_id/bus_requests` | Add Application on a parent's behalf |
| `POST /bus_requests/:id/acknowledge` | Mid-year: `{ answer_by, note }`. Under Review; the parent sees the date and the note |
| `POST /bus_requests/:id/move_answer` | `{ answer_by, reason }`. The reason is required (`422` "Add the reason. The parent sees it"); every move is kept |
| `POST /schools/:school_id/bus_requests/decide` | Waitlist or Decline one or many: `{ ids: [], to: Waitlisted \| Declined, reason, note }`. New Service: both. Change of Address / Service / Stop Service: **Decline only**, while Requested or Under Review. Follow the detail's `can.waitlist` / `can.decline`. A request that cannot take it → `422` "<child names> cannot be waitlisted now" (or "declined"), with `details.ids`; a reason not in the list → "Pick a reason from the list" |
| `POST /schools/:school_id/bus_requests/message` | `{ ids: [], text }`. Logged on each request (parent accounts are not live) |
| `POST /bus_requests/:id/accept` | **Accept** in Review on Map: `{ amount, start_on, reason, note, stop, pick, tell }` ([pick and tell](#pick-tell)). A renewal: `{ amount, start_on, note }` |
| `POST /schools/:school_id/bus_requests/accept` | Accept many at their Bus Fares quotes, each on the best bus: `{ ids: [] }` → `{ updated, no_bus: [{ id, child_name, sessions }] }` (accepted without a bus on these sessions: say so). Also used by the auto-accept and "can now be covered" banners |
| `POST /bus_requests/:id/reoffer` | A lapsed offer again: the same quote and invoice number, new hours to pay |
| `POST /bus_requests/:id/record_payment` | Record First Invoice Paid: `{ method }`, required (`422` "Pick how it was paid" when empty or not one of `meta.methods`). The request becomes Active |

Accept (one or many) of a Convoy App request whose Family was deleted in the app → `422` "<child>'s Family was deleted in
the Convoy App. This request can't be accepted" (deleting the Family also withdraws its open applications, logged
"Withdrawn: the Family was deleted in the Convoy App").

**Add Application.**

- Body: `{ academic_year_id, child_name, parent_name, parent_phone, parent_email, level, address, postal, am, pm, start_on, fee_paid }`.
- Errors: `Enter the child's name`, `Enter the parent's name`, `Enter a 6-digit postal code`, `Pick AM, PM or both`.
- The postal code is placed on the map with OneMap. `located: false` when OneMap does not know it.

**Reasons.**

- Waitlist: `Route full`, `New area`, `Awaiting bus`.
- Decline: `Outside service area`, `Not eligible`, `Duplicate application`, `Other`.
- An empty reason is allowed.

**The bus (`check`, `route_fit`, V9-R4 / R7).** Every open request of every kind says which bus Convoy found on the route
plan in use from its date. The list reads stored answers (it never waits for the road service); the drawer works them out
live and stores them, so both always say the same.

| `check.code` | `label` (`tone`) | Meaning |
| --- | --- | --- |
| `bus_found` | Bus Found (success) | A bus can take a child new to the session (new service, an added session) |
| `same_bus` | Same Bus (success) | Change of address: the child's own bus fits best |
| `other_bus` | Different Bus (warning) | Change of address: another bus fits better, or the own one cannot |
| `no_bus` | No Bus (danger) | No bus can take the child. `reason`: `full` (at least one could but for its seats) or `long` (over the longest ride) |
| `seat_freed` | Seat Freed (neutral) | Stop Service, or a session dropped: the child comes off |
| `not_on_route` | No Route (neutral) | Leaving, but not on a route |
| `no_plan` | No Plan Yet (neutral) | No route plan is in use on that date. The request can still be confirmed |
| `no_location` | Not Checked (neutral) | The address is not on the map |
| `no_change` | No Change (neutral) | Only the CCA bus changes: the bus stays the same |
| `checking` | Not Checked (neutral) | Being worked out for the first time |
| `covered` | Covered (success) | A renewal whose child already rides (`current: true`) |
| `seat_held` | Seat held (success) | Accepted, or a change waiting for the parent: the seat is kept on the bus of each session (`places`) |
| `on_routes` | On the Route Plans (neutral) | Confirmed and written into the route plans: `summary` "AM AM 2, Blk 9 \| PM off PM 1" |

- **Two sessions.** The label is the one that needs the office most: No Bus, Not Checked, No Plan Yet, Different Bus, then the
  rest. `summary` has a part for each session ("AM 2 instead of AM 1 | PM 1").
- **`covered`** = every session with a plan joins a stop that is there already. Used by the `check=covered` filter, `meta.cover`
  and the auto-accept rules that need a free seat.
- **`checking: true`** = the request or the plan changed and a job is working it out: the answer shown is the last one. Load the
  list again after a few seconds.
- **`answers[]`**, one per session: `{ session, operation: join | move | leave, answer, label, reason, route_id, route, current_route,
  joins_stop, stop, tm, seats_left, delta, cost, riders_changed, largest_change, straight_line_legs }`. `seats_left` is after the
  child sits down; `check.free` (the lowest of the sessions) before.
- Waitlist reason to offer: `reason: full` → "Route full", `long` → "New area".

`route_fit` (the drawer) has one entry per session with the same `operation` and `answer`, and:

| `kind` | Meaning |
| --- | --- |
| `fits` | Joins the stop of a child at the same block |
| `new` | A new stop. `delta` is minutes the bus drives more; `impact[]` is what changes for the others; `alts[]` are the next best buses |
| `full` / `area` | No bus: `full` lists the `routes` that only miss a seat; `area` = none can reach the child in time, or no map location |
| `off` | The child comes off `label`; `impact[]` ("One more seat free", "<stop> is no longer a stop") |
| `none` | No route plan on that date, or not on a route |

How the best bus is found:

- **Best = lowest `cost`**: extra minutes driven + 1 for every 10 student-minutes that change (3 students by 5 minutes = 1.5). The
  child's own bus stays while no other is more than 3 minutes better.
- **A bus cannot do it** with no free seat, or when the trip goes over the longest ride. A trip already over it may not get longer.
- **Free seats.** Seats, less the riders, less the seats held for accepted requests not yet in the plan, plus riders
  who have left by then.
- **Times.** AM: the bus reaches school when it does now, or later inside the arrival window when that changes fewer students.
  PM: it leaves school when it does now. Changes under a minute are left out. A stop left with nobody goes.
- **Limits.** The arrival window and longest ride come from the year's Bus Sessions. Without them, the plan's own settings apply.
- **Travel times.** Road minutes (cached 30 days) × the route's own pace (its timetable time ÷ its road time, kept between 0.8 and
  3; 1.25 when unknown). A leg with no road answer uses the straight line and is counted: `travel_times` `"road"` / `"estimate"`,
  `straight_line_legs`; `summary` then ends with `| straight-line estimate`, and it is tried again after an hour.
- The route plan change written on confirming puts the child on the same bus, at the same place and times (section 5).

**Quote (`quote_default`).** This is the Bus Fares tier for the distance from the school, or the zone of the home. It is the same fare as in the Convoy
App and on Family Bills: straight line + 0.05 km, rounded up to 0.1 km.

- **Which table.** The year's locked table, or else the latest locked table before it.
- **Which amount.** The amount of the bill the start date falls in. Both sessions are charged two ways; AM only or PM
  only is charged one way.
- **CCA bus.** When the school charges it per billing period (`cca.per: "period"` in Bus Fares), the amount includes it for a child who asked for it; `text` says "S$150.00 + CCA bus S$60.00".
  Charged per ride it is never part of a fare.
- **Unit.** `month`, `term` or `semester`.
- **Different drop-off.** A 2-way rider with another drop-off point is charged by the school's
  [`different_stops`](school-bus-money.md) rule; `text` says how it adds up.
- **No fare.** Without a table, with a home not on the map or outside every zone, or when the school pays by bus (the start of `text` says which), the quote is the estimate the parent saw. With no estimate either, `amount` is `null`: staff type the fare, and Accept needs one (`422` "has no fare from Bus Fares. Accept it on its own with a fare"). Operator Pay is not used for a parent quote.
- **Start (`quote_default.start_on`).** The family's start, or the registration's service start (the first school day of the year by default) when the family gave none. It is used when still ahead; otherwise the next working day (a start the family asked for that has passed does not fall back to the service start).
- **Text.** `text` has the bus found (`check.summary`) and how the fare was found.

<a id="fare-check"></a>
**Fare check (`fare_check`).** How the fare is worked out, for the Fare part of a request:

```json
{ "suggested": "195.0", "amount": "195.0", "fare": "195.0", "cca": null, "unit": "month", "different_stops": "half_each", "parts": ["75.0", "120.0"],
  "rule_text": "Half of each fare: S$75.00 + S$120.00",
  "places": [ { "session": "AM", "address": "Blk 101", "postal": "460101", "km": 0.8, "tier": 1, "label": "0 to 2 km", "fares": { "two": "150.0", "one": "95.0" } },
              { "session": "PM", "address": "Blk 300", "postal": "520300", "km": 5.2, "tier": 2, "label": "Above 2 km", "fares": { "two": "240.0", "one": "155.0" } } ],
  "text": "Bus Fares AY 2027: 0.8 km from school, 0 to 2 km and Above 2 km, Half of each fare: S$75.00 + S$120.00, S$195.00 a month" }
```

- Two `places` only for a 2-way rider with different places (another drop-off, or a move of one session); else one, with
  `different_stops`, `parts` and `rule_text` `null`. `parts` is `null` when the higher fare applies.
- `suggested`: the amount to start the form with. It is `amount`, except for a change of service that only adds or drops the CCA bus of a child with an agreed fare: the
  agreed fare stays (S$190.00 + CCA bus S$60.00), and `text` says so. No `reason` is needed for it.
- `amount` = `fare` + `cca`: the CCA bus a bill (`null` = none, `0` = it starts after the first bill).
- `amount: null` and `places: []`: staff enter the fare; `text` says why.

**Accept checks.**

- `Enter the monthly fare` and `Pick the start date`.
- A fixed start cannot be earlier than the family asked: "The family needs the bus from …".
- The parent is told why: a `reason` (or a `note`) when the fare differs from Bus Fares, a `note` when the start is later than asked:
  `422` on `note`, `Add a note for the parent: …`.
- No bus can take the child on a session with a route plan: `422` on `pick.AM` / `pick.PM`, code `no_bus`. Not for renewals.

**On accept.**

- The request becomes Accepted, with `offer_by` = now + the registration's confirm hours (48 by default).
- The seat is held on the bus of each session (`places[]`): the one picked, else the best. Accepting many counts each seat before the next
  request. **Nothing changes on the route plans until the first invoice is paid**; then the child goes on that bus, at that place (the best bus when it
  can no longer take them), and the people on it are told (`tell`).
- **The school pays** (Bus Fares: who pays = the school, per student or per bus): no first invoice and no hours to pay. The request is `Active` at once and on
  the route plans; `amount` may be left out.
- **First invoice (`first_bill`).** A real School Bus bill:
  - Numbered from Finance Settings (`INV-2026-000123`).
  - GST as in Finance Settings.
  - Covers the start's billing period, and is due at `offer_by`. A start between two periods (the June holidays) is on the next one, and that period is
    not billed again on Family Bills.
  - Has one line (`lines[]`): the child's first month, `"<child> | First month, <period>"`. `bill_to_code` is the family code; `family_id` the family (also for a renewing child, who is already in one).
- **A new child** joins the rider list from the start date as Unpaid, and joins a family. The family is the school's
  family with a guardian of the same phone (last 8 digits) or email. Otherwise a new family `<LAST NAME> Family` is
  created, with the parent as guardian.

**After the offer.**

- Not paid by `offer_by`: the request reads `Lapsed`. Use Re-offer, or End Rider (section 5).
- Paid: Active, and the child joins the route plans from the start date (section 5, plan versions).

**Banners.**

- `meta.auto_accept` (`{ count, ids }`) lists the requests the scheduled registration's rules would take. These are
  renewals unchanged, renewing riders at the same address and sessions, siblings, and families nearby, with a seat
  beyond `seats_buffer` when the rule asks for one.
- `meta.cover` lists waitlisted requests that can now be covered.
- Both are accepted with the bulk call.

<a id="move-check"></a>
### Review on Map: `GET /bus_requests/:id/move_check`

Every bus of one session on a date, with its stops and times, for the Route Plans
panel. For all four kinds. Worked out live with the same rules as `check`; nothing is saved. Who may read a request may read it.

| Param | |
| --- | --- |
| `session` | Required, `AM` or `PM`. One call per tab; the sessions of a request are the `session` of `check.answers[]` |
| `date` | Optional, `2026-11-16`: the date in the panel (**Starts**, or **Last Day** for Stop Service). Default: the request's own date |
| `at[<id>]` | Optional, `<id>` = a `route_id`, e.g. `at[32]=0`: the place of the new stop on that route, `0` = first (the arrows). Send it again with every call. Drop it when the date changes: another plan has other route ids (an unknown id is ignored) |

```json
{ "data": {
  "date": "2026-11-16", "changes_on": "2026-11-16", "session": "AM", "operation": "move", "answer": "other_bus", "reason": null,
  "no_plan": false, "plan": { "id": 12, "name": "Term 4 AM" }, "plan_digest": "66092b474eec7ba5db767d1f969f0f9a",
  "home": { "lat": 1.36, "lng": 103.935, "postal": "560215" },
  "current": { "route_id": 31, "route_label": "AM 1", "stop_id": 204, "stop_name": "East A", "time": "07:00", "alone": false },
  "best": 32, "straight_line_legs": 0,
  "list": [
    { "route_id": 32, "route_label": "AM 2", "own": false, "ok": true, "why": [], "seats_left": 0, "joins_stop": false, "stop_name": null,
      "place": 1, "places": 2, "time": "07:03", "start": "06:54", "start_was": "06:55", "end": "07:30", "end_was": "07:30",
      "span": 36, "net": 0.9, "cost": 1.0, "riders_changed": 1, "largest_change": 1,
      "rows": [
        { "stop_id": 210, "name": "North A", "lat": 1.36, "lng": 103.95, "was": "06:55", "now": "06:54", "change": -1, "riders": 1, "tag": null },
        { "stop_id": null, "name": "Blk 9 New Road", "lat": 1.36, "lng": 103.935, "was": null, "now": "07:03", "change": 0, "riders": 1, "tag": "new" },
        { "stop_id": 211, "name": "North B", "lat": 1.36, "lng": 103.92, "was": "07:12", "now": "07:12", "change": 0, "riders": 1, "tag": null } ] },
    { "route_id": 31, "route_label": "AM 1", "own": true, "ok": false, "why": [ { "code": "long", "max": 60, "by": 12, "minutes": 72 } ], "...": "same fields" } ] } }
```

- **`operation`**: `join` (new to the session), `move` (new address), `leave` (comes off). **`answer`** and `reason`: the codes of `check` (section 4),
  for this session and date. Pick another bus than `best` → work out Same Bus / Different Bus from its `own`.
- **`changes_on`**: the first day the routes differ, the day the plan is read for: the day after `date` for Stop Service, today when the date has
  passed.
- **`list`**: every bus, best first. `best` = the `route_id` to select, `null` when none can (Confirm off). `leave` has one bus, the one the child comes
  off, with `time` and `place` `null`; the list is empty when the child is not on a route.
- **A bus.** `own` = the child's bus now. `ok: false` → `why[]`: `full` = "No free seat"; `long` = "The trip takes 72 min. The limit is 60" (`minutes`,
  `max`, `by` = over by). `seats_left` is after the child sits down: `0` = takes the last seat, below 0 = full. `riders_changed` children change by up to
  `largest_change` minutes. `net` = minutes the bus drives more or less; `cost` as above.
- **Places.** `place` = where the new stop is (`0` = first), `places` = the last place it can take: arrows off at `0` and at `places`. `joins_stop: true` →
  `stop_name` is the stop of the same block, `place` is `null`: no arrows, `at` is ignored.
- **Times** are `"HH:MM"` (24-hour, as everywhere). `time` = the child's; `start` / `end` = the first pick-up and the arrival at school (AM), leaving
  school and the last drop-off (PM); `…_was` = today's.
- **`rows`**: the stops in the order they become. `now` = the new time, `was` = today's (`null` for a new stop), `change` in minutes (minus =
  earlier), `riders` = children there afterwards, with this child. `tag`: `new` | `join` (this child gets on here) | `gone` (nobody left:
  `now` is `null`) | `left` (this child comes off, others stay) | `null`.
- **Before**, the old route and the bus the child leaves: `current` + the route in `GET /plans/:id` (`plan.id`). The bus that loses the child keeps its
  times; `current.alone: true` = its stop goes. The old home is the rider's `lat` / `lng`.
- **`no_plan: true`**: no route plan is in use that day: `list` is empty, and the request can still be confirmed. `answer: "no_location"`: the address is not on
  the map (`home.lat` is `null`).
- **`tell_driver_at`**: when the drivers hear about it by default, the last working day before at 9:00 AM (weekends and public holidays skipped); `null` = that
  has passed: Now.
- **`straight_line_legs`** above 0 → "Times are straight line estimates".
- **`plan_digest`** changes when the routes, riders, seats or limits of that day change: the figures shown are then old.
- **Errors (`422`).** `session` missing or not AM / PM; "This request does not change the morning bus"; a wrong `date` or `at`. Code `not_open`: the request is
  decided already (Active, Declined, Accepted and waiting for the first invoice…). Code `covered`: a renewal whose child stays on the bus: no Review on Map, just
  Accept.

<a id="pick-tell"></a>
### Confirm from Review on Map: `pick`, `tell`

The same two objects on `accept`, `confirm_change` and (only `tell`) `confirm_stop`. Both are optional.

```json
{ "amount": 240, "stop": "Blk 9 New Road", "reason": "The new stop is on a longer route", "note": "", "from": "2026-11-16",
  "pick": { "AM": { "route_id": 32, "place": 1 }, "PM": { "route_id": 41 } },
  "tell": { "driver_mode": "at", "driver_at": "2026-11-13T18:00:00+08:00", "others_mode": "now" } }
```

- **`pick`**, per session: `route_id` from `list` of the move check, `place` as sent in `at` (leave it out for Convoy's own place, or when the child joins a
  stop). Without a session, or without `pick`: the best bus. `stop_name` per session is optional: a new child with another drop-off point; else `stop` names
  the new stop at the request's address, and without it the address does.
- **`tell`** is the same object as on Edit Trip ([scheduler § 7.2](scheduler.md#when-to-tell)): `driver_mode` `now` \| `at` + `driver_at`; `others_mode` `now` \| `at` \| `none` +
  `others_at`. Without it: drivers on the last working day before at 9:00 AM (now when that has passed: the move check gives the time as
  `tell_driver_at`), other parents now. Show When to Tell Them for other parents only when `riders_changed` > 0. When the parent has to agree or pay first, the
  times count from then: a time that has passed means at once.
- The request, the route plan and who is told when are saved together, or not at all.

| `422` on | Code | Message |
| --- | --- | --- |
| `pick.AM` / `pick.PM` | `no_bus` | No bus can take the morning trip. Pick another date, change the route, or decline |
| `pick.AM` | `invalid` | This request does not change the morning bus |
| `pick.AM.route_id` | `full` \| `long` | AM 2 cannot take the child: no free seat. Pick another bus |
| `pick.AM.route_id` | `not_in_list` | The bus is not on the route plan of that date (the date was changed): ask the move check again |
| `reason` | `required` | Enter the reason for the different fare. The parent sees it (another amount than Bus Fares, and no `note` either) |
| `tell.driver_at` / `tell.others_at` | `invalid` | Pick a time to tell them between now and the day before the change |
| no field, `code: "changed"` | | "<child>'s request was changed a moment ago. Open it again": someone else answered it |

No route plan on the date (`no_plan`): confirming is allowed; the child is added when the routes are planned.

**On every request, in the list and the detail:**

| Field | |
| --- | --- |
| `fare` | `{ current, new, difference, unit, accepted }`: "Up S$90.00", "S$150.00 to S$240.00 a month". A new child: `current` = what the app showed. `new` = the offer, else what Bus Fares says. `accepted` = what the parent accepted ("Accepted by the parent"). Amounts can be `null` |
| `places[]` | The bus of each session once accepted or confirmed: `{ session, operation, route_id, route, kind, stop, place, delta_minutes }`. `kind`: `fits` (joins a stop) \| `new` (a new stop) \| `off` (comes off this bus) |
| `on_plan` | **See on Route Plans**: `{ session, date, plan_id, route_id }`, `null` until it is on the plans |
| `tell` | Who has been told, `null` when nobody has to be. `after`: `pay` \| `agree` = it waits for the parent first. `driver` and `others`: `{ state, at, count }`, `state` `waiting` (at = when) \| `told` \| `not_told` (Do Not Tell) \| `no_driver`; `others` is `null` when no other child's time or stop changes (`families` = how many families). `can_tell_now` |

**Tell Now**: `POST /bus_requests/:id/tell_now` (when `can.tell_now`) tells the drivers and parents still waiting. `422` code `not_waiting` when nobody is.
Two requests that change the same route from the same date are one change: telling one tells both.

## 5. Change of Address, Change of Service, Stop Service

| Call | What it does |
| --- | --- |
| `POST /bus_requests/:id/confirm_change` | Change of Address: `{ amount, stop, note }` (the new pick-up point is required). Change of Service: `{ amount, note }`. Optional: `reason` (why the fare differs; the parent sees it), `from` (another start date, today or later), [`pick`, `tell`](#pick-tell). From Not Agreed, this is Change the Fare |
| `POST /bus_requests/:id/confirm_stop` | `{ last_on, note, tell }`. Stopping. The route changes the day after the last day. A last day before the notice ends stops the bus earlier, but fees run to `pay_to` (the earliest last day) |
| `POST /bus_requests/:id/not_agreed` | `{ choice: keep \| stop }`. Keep the old pick-up (Declined), or stop the service from the move date (Stopped) |
| `POST /bus_requests/:id/end_rider` | End Rider / Remove from Rider List, on the day in `end_action.end` |

**Fare changes.** The request is Accepted and waits for the parent to agree in the app (`change.waiting_for_parent`) when:

- the fare is above what they pay now (`current_fare`) **and** above the last fare they accepted for this request; or
- a change of address starts on another date (`from`) than the one they asked for or accepted.

When the **school pays**, a higher fare is not asked: the change is Active at once (another date still is).

The Convoy App sends a change of address with the fare the parent accepted, so confirming at that fare (or less) and date is Active at once.
While it waits nothing changes on the route plans, and the seat is held on the bus picked.

Otherwise it is Active from its date. While waiting, `change.effective_on` stays the date asked for; the new date is `quote.from_on`, applied once the
parent agrees. The answer is on the offer (`quote.accepted_at` / `declined_at`).

**`change` on the row.**

- When: `effective_on`.
- Fares: `current_fare`, `agree`, `waiting_for_parent`.
- Address: `old_address`, `new_address`, `new_stop`.
- Service: `from_service`, `to_service` (for example "Two ways", "Morning only + CCA bus"), `adds`.
- Stop: `last_on`, `stop_reason`, `notice`, `earliest_on`, `early`, `pay_to`.
- Confirmation: `confirmed_at`, `confirm_note`, `ended_on`.

**Plan versions (`planned`).** A confirmed request goes into the route plans of its session from its date, once:

| Request | What changes |
| --- | --- |
| New child paid | joins |
| Address Active | moves |
| Address Stopped | leaves |
| Service | joins or drops each session that changed |
| Stop | leaves from the day after the last day |

How it works:

- **Split.** The plan in use that day is split. The old version ends the day before; a copy with the change runs from the date.
- **What is booked on the routes goes on.** Cover buses, covers of one run, Route Charges and the runs themselves (their ids, and what was changed by hand on them) go
  to the new version from the date. A cover bus from the 10th to the 30th with a split on the 16th shows as 10–15 on the old version and 16–30 on the new one.
- **Later plans.** Every later adopted plan of the session gets the change too.
- **Name.** The new version is named `<plan> | from dd/mm/yyyy | N changes`.
- **Placing the child.** On the bus picked, at its place, while it can still take them, else the best bus. The child joins the same block's stop, or gets a new stop (named after `stop`, else the address) with the
  times around it moved. Only the sessions the request asks about change.
- **No bus any more** (the plan changed while the parent decided or paid): nothing changes on the plan. The line says why.
- **Result.** `planned: { at, ok, lines[] }`. The Scheduler runs follow.
- **One session moves** (`change` with `am` or `pm` false): the other session keeps its stop. The rider record keeps the morning's address.

**The fare on Family Bills.** An amount that is not what Bus Fares said (`quote.amount` ≠ `quote.base`) is billed on every Family Bill from its date until the next offer:
a new child, a change of address or of service. Extra Charges still apply; the CCA bus charged per billing period is added on top when it was not part of what was agreed
(`quote.cca_amount` `0`): agreed S$190.00, the child starts the CCA bus at S$60.00 → S$250.00 from the bill of its start date. `cca_amount` above 0: it is in the amount already.
`null` (offers before 29/12/2026): not known, so not added, and the draft's `skipped` asks the office to check. An offer at the Bus Fares amount puts the child back on the table.
`quote.base` is `null` when Bus Fares had no fare for the child.

**`end_action`.** It is `{ end, why, button, label, text }`, and set when the child should come off the rider list:

| `why` | When |
| --- | --- |
| `lapsed` | The offer lapsed |
| `withdrawn` | Withdrawn before paying |
| `stop` | The last day has passed |
| `adr` | The service stopped from the move date |
| `declined` | A renewal was declined and the new year has started |

Nothing leaves the list by itself.

**Daily job (12:30am).**

- Confirmed changes of service and address reach the rider record on their date.
- Renewed riders move to their new level when the new year starts.

## 6. Alerts and the 08:00 email

| Call | What it does |
| --- | --- |
| `GET /bus_requests/alerts` | The bell and the strip (Ops Control, School Live Ops): requests that need someone, across the user's schools, most urgent first |
| `GET /bus_requests/digest` | The 08:00 email as it would go today: `{ to: [names], subject, groups: [{ school, rows: [{ who, text, tone }] }] }` |

**Alert items.** Each item has:

- `request_id`, `academic_year_id` (the year the request belongs to; `null` when none covers its dates), `code`, `child_name`, `level`, `school` (`{ id, name }`).
- `tab`: the Requests tab to open.
- `kind`: `new`, `adr`, `svc`, `stop` or `end`.
- `what`: for example "New bus request", "Answer due", "Renewal", "Change of address", "Leaving", "Offer lapsed", "Withdrawn", "Not renewed", "Change of service" or "Stop service".
- `text`: for example "Acknowledge was due Fri 23/10", or "Moves Mon 16/11. Not opened yet".
- `tone`: `over`, `soon` or `ok`.
- `rank`, `by` and `deadline`.

**Meta.**

- The counts: `count`, `overdue`, `to_acknowledge`, `answers_due`, `changes`, `to_end`.
- `parts[]`, and `text` (the strip subtitle).

**The email** goes to the owner, Admins, and users with the Schools permission who open those schools. It goes at 08:00
only on days with requests waiting. It is recorded in notification emails and not sent until email sending exists.
`GET /bus_requests/digest` is a preview with no sent time: show the prototype's fixed "Sent · Today 08:00" text.

## 7. CCA Rides

| Call | What it does |
| --- | --- |
| `GET /schools/:school_id/cca_rides?week_of=YYYY-MM-DD` | Settings and one week. Any day picks its Monday; the default is the next week with rides |
| `PUT /schools/:school_id/cca_rides?week_of=YYYY-MM-DD` (PATCH works too) | `{ enabled, price, days: [1..5], seats }`. Answers the week being viewed (`week_of`; the default week when left out) |
| `POST /schools/:school_id/cca_rides/not_running` | `{ date, reason: school \| weather \| bus \| other \| no_school, note }`. Every ride booked that day becomes credit for its family, once per day. `meta.credited` = rides credited. `422`: "Pick the day", "No rides are booked on …", "The CCA bus is already marked as not running on …", "Pick why the bus is not running" |

**Settings.**

- Errors when on: `Enter the price per ride`, `Pick the days the CCA bus runs`, `Enter the seats per day`.
- `fares_price` is set when this year's Bus Fares has the CCA / ASA bus per trip at a fixed price. That price is then
  used, and the front end locks the field.

**Each day of the week** has:

- `date`, `label`, `phase` (`past`, `today`, `late` or `open`) and `status`, for example "Open until Sat 7 Nov, 11:59 PM",
  "Closed · late adds while seats last", "Bus Not Running", "No School", "Today" or "Done".
- Seats: `riders`, `taken`, `seats`, `full`.
- Calendar: `off` (`{ reason, by, at, credit }`), `no_school` (the bus cannot run: `{ run: false, kind, label, sub }`, as the prototype's `yearDay` — `kind` `public_holiday`, `no_service` (not an operating day), `school_holiday` (a holiday or between terms) or `no_cca` (outside the CCA / ASA periods); `label` is the holiday name (a public holiday is checked first) or "No Service" / "School Holidays" / "No CCA", `sub` the reason) and `calendar`
  (a special day: `{ run: true, kind: "special_day", label, sub }`, check the bus time).
- Actions: `can_not_running` → Bus Not Running (`POST …/cca_rides/not_running` with the reason picked), and `can_no_school_credit` → "No School credit" (give credit for rides booked before the calendar changed): the same call with `{ date, reason: "no_school" }`.
- `rows[]`: `id`, `child_name`, `class_name`, `family` (the family's name), `paid_on`, `method`, `bill_id`, `bill_number`, `late`, `not_riding`.

**Week figures (`kpis`).** `rides`, `collected`, `late`, `not_riding`, `credit_given`. Money is always a decimal string (`"0.0"` for an empty week).

**Booking rules (Convoy App).**

- Parents book next week by Saturday 23:59 and pay to confirm. After that, a ride can be added only while seats are left.
- Paid rides cannot be removed. Not Riding frees the seat; the ride is still charged.
- Credit is used first at the family's next payment.
- Each payment is a School Bus bill (`kind: cca`), with lines per child and a credit line.

## 8. Front-end only and not built yet

- **Front end only.** These are screen state: map pins, the dialogs, and the words around deadlines. The server gives
  `deadline` and `text`.
- **Convoy App endpoints** ([../convoy-app/school.md](../convoy-app/school.md)): sending, withdrawing and renewing
  requests, Change of Address / Service / Stop and Agree to a higher fare are built (Phase 4a). Not built yet: paying
  first invoices and registration fees in the app, CCA booking, Not Riding, Same Days Every Week (Phase 5), and
  auto-accept as requests arrive.
- **Sending.** Parent messages and the 08:00 email are recorded, not sent.
- **Family fees.** These come with School Finance.
