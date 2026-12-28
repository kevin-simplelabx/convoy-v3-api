# Convoy API — Front-end Guide

One API serves every Convoy app. This file and [integration.md](integration.md) are shared; each app has its own
folder with one document per menu, listing the screen actions and the API call behind each one.

| App | Folder |
| --- | --- |
| Convoy OS (operator web app) | [`convoy-os/`](convoy-os/) — menus below, screen map in [convoy-os/screen-map.md](convoy-os/screen-map.md); changes the OS front-end must make: [convoy-os/fe-updates.md](convoy-os/fe-updates.md) |
| Convoy Driver (drivers' phone app) | [`driver/`](driver/) — start with [driver/README.md](driver/README.md) |
| Client Portal (people at Managed Clients, web) | [`client-portal/`](client-portal/) — start with [client-portal/README.md](client-portal/README.md); answers and changes for the front-end: [client-portal/fe-updates.md](client-portal/fe-updates.md) |
| Convoy App (parents, shuttle staff, people who book buses; phone) | [`convoy-app/`](convoy-app/) — start with [convoy-app/README.md](convoy-app/README.md) (Phase 1: account, sign-in, Mobile and Emails) |

Live updates for the Driver app and the Convoy App come over a WebSocket (no polling): [websocket.md](websocket.md).
Emails the API sends, and the front-end pages their links open: [emails.md](emails.md).
The public booking link (Booking ID, the booker's page and the passengers' view-only page; no sign-in): [public-booking-link.md](public-booking-link.md).

## Convoy OS

| Menu | Document |
| --- | --- |
| Scheduler (rail icon `calendar_view_week`) and everything it opens | [scheduler.md](convoy-os/scheduler.md) |
| Trips (rail icon `assignment`): Trips, Trip History, Notices, Bookings, Rate Cards | [trips.md](convoy-os/trips.md) |
| Fleet (rail icon `directions_bus`): Vehicles, Drivers, Bus Attendants, External Vehicles, Fuel & Energy, Maintenance, Vehicle Types, and Transport Operators (Managed Operators, Operator Vehicles, Operator Drivers) | [fleet.md](convoy-os/fleet.md) |
| Settings (rail footer icon `settings`): Company Settings, Users, Calendars, and the Profile dialog | [settings.md](convoy-os/settings.md) |
| Clients (rail icon `corporate_fare`): Managed Clients, Client Users, and the Client Portal sign-in | [clients.md](convoy-os/clients.md) |
| HR (rail icon `badge`): Drivers, Earnings, Pay Schemes, Rate Plans, Bonuses, Points, Rewards, Salary Simulator, Audit Log | [hr.md](convoy-os/hr.md) |
| Convoy Admin (Convoy staff only): Transport Companies, Message Terms, Discover, Company Leads, App Releases, Regions, Sign-ups (driver accounts, transport companies) | [convoy-admin.md](convoy-os/convoy-admin.md) |
| Dashboard (rail icon `dashboard`): the Company Dashboard (cards by role, layout per user, View As a role) | [dashboard.md](convoy-os/dashboard.md) |
| Onboarding (new company: menu tour + Get Started checklist on the Dashboard, sample pay) | [onboarding.md](convoy-os/onboarding.md) |
| Reports (rail icon `insert_chart`): the Shuttle Report for clients | [reports.md](convoy-os/reports.md) |
| School Bus › Schools & Year Setup (rail icon `school`): schools, riders, academic years, holidays, levels, sessions, bus attendants | [school-bus-setup.md](convoy-os/school-bus-setup.md) |
| School Bus › Fares, Policy, Payment Methods, Operator Pay (Year Setup money steps) | [school-bus-money.md](convoy-os/school-bus-money.md) |
| School Bus › Stop Library & Stop Assignment | [school-bus-stops.md](convoy-os/school-bus-stops.md) |
| School Bus › Route Plans & Feasibility Studies | [school-bus-routes.md](convoy-os/school-bus-routes.md) |
| School Bus › Families & Riders, Bus Service Registration, Bus Service Requests, CCA Rides | [school-bus-parents.md](convoy-os/school-bus-parents.md) |
| School Bus › School Finance: Collections (Family Bills), Documents, Operator Payments (school pay runs) | [school-bus-finance.md](convoy-os/school-bus-finance.md) |
| School Bus › School Dashboard and Live Ops | [school-bus-live.md](convoy-os/school-bus-live.md) |
| Plan (Trips › Plan): Goals and Costs settings, goals of a bus, where a bus parks (driver parking, bus depot, company depot), the cost rules | [plan.md](convoy-os/plan.md) |
| Dry Runs (Plan & Dispatch › Records): every dry run, what the driver collected, Use on the original trip, CSV / photos zip | [dry-runs.md](convoy-os/dry-runs.md) |
| Bus Change Notices (Plan & Dispatch › Dispatch): notices about bus changes on fixed trips, Send / Don't Send, sent by Convoy 1 hour before | [bus-change-notices.md](convoy-os/bus-change-notices.md) |
| Ops Overview (was Ops Control; rail icon `desktop_windows`): runs in the next 2 hours checked against rules, trip status / device, trip details + Locate, alerts, Acknowledge, Alert Log | [ops-control.md](convoy-os/ops-control.md) |
| Live Ops (Today › Right Now): views per client as tabs, filters, KPIs, map, run drawer | [live-ops.md](convoy-os/live-ops.md) |
| Live Map (rail icon `map`): every bus now, its device, the run it is on, Trace and Replay | [live-map.md](convoy-os/live-map.md) |
| Finance (rail icon `account_balance`): Client Invoices, Documents, Operator Payments, Vehicle Financials, Finance Settings | [finance.md](convoy-os/finance.md) |

**Integrating the API (or asking an AI assistant to)?** Start with [integration.md](integration.md): it is the one
file to read first, and it points to everything else.

**Building a screen?** [screen-map.md](convoy-os/screen-map.md) maps every screen and button of the Convoy OS prototype to its
API call and the section that explains it.

Read the conventions below first; the menu documents do not repeat them.

**Apidog / OpenAPI:** [`convoy-v3-api.openapi.json`](convoy-v3-api.openapi.json) lists every endpoint (OpenAPI 3.0), one
folder per resource inside its menu, with the description of the section here that names it and request / response
examples recorded from the specs and the seed data. Import it in Apidog (Import → OpenAPI). It is generated, do not edit
it by hand: after an API change run `bin/rails api_docs:all` (specs + seed probe + build), or
`bin/rails "api_docs:record[spec/requests/api/v1/<file>_spec.rb]" api_docs:openapi` to re-record only the specs you
changed, or `bin/rails api_docs:openapi` to rebuild from the last recorded examples (docs-only change).

---

## Base URL and format

- All endpoints live under `/api/v1`, for example `GET /api/v1/scheduler`.
- Request and response bodies are JSON (`Content-Type: application/json`), except file uploads (multipart, see below).
- Keys are **snake_case**: `start_time`, `vehicle_id`, `trip_label`.
- **PATCH vs PUT**: updates are documented as `PATCH` (Rails also accepts `PUT` on the same path). A call documented as
  `PUT` (whole-list saves such as `PUT /academic_years/:id/calendar`, `PUT /vehicle_teams/bulk`) takes **only** `PUT`.
- **Time Format (V9-A1).** A field that is only a time stays `"HH:MM"`: format it on the screen. A time **inside a sentence** the
  server writes (messages, labels, bell lines, warnings, errors) is already in the reader's Time Format: "Not started. Due at
  5:35 PM", "8:00–8:45 AM", "1:00 AM +1". Show it as is; never read a time back out of a text. The space before AM / PM is a
  non-breaking one (U+00A0). Whose format: Convoy OS, Client Portal, booking pages, emails = the company's `time_format`;
  Driver app = the driver account's; Convoy App = the app account's; child mode = the company's. CSV / Excel files keep `17:35`.
- Dates are ISO `YYYY-MM-DD`. Times of day are `"HH:MM"` (24-hour) in requests and responses. A trip that ends after
  midnight still returns its end as `"HH:MM"` and sets `ends_next_day: true`.
- Timestamps (`starts_at`, `created_at`...) are ISO 8601 with the company's offset, for example `2026-11-02T07:45:00+08:00`.
- **Money, decimals and coordinates come back as strings**: `"price": "76.19"`, `"lat": "1.2722"`. Send them as numbers or strings.
  Exception: live GPS (Live Map, Trace / Replay, the Driver app's positions, Ops Control `gps`) returns `lat` / `lng` /
  `speed_kmh` as **numbers** (`"lat": 1.2801`). Treat both forms as numbers on the front end (`Number(x)`).
  School Bus rider homes (`lat` / `lng` of a rider) are also **numbers** (`"lat": 1.32`).
- Display formats (company Date Format / Time Format) are the front end's job. The only server-formatted text is human
  sentences such as warnings and summaries, which already follow the company's formats.

## Signing in (Bearer token)

`POST /session` returns a token (JWT). Send it on **every** other request:

```
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9...
```

- The token lasts **30 days** (`expires_at`); after that, or after sign-out, calls answer `401` and the app signs in again.
- Each sign-in is its own token (one per device or browser). Signing out ends only that token.
- No cookies are used. Web apps keep the token in memory or `localStorage` (never put user-typed HTML in the page);
  mobile apps keep it in the Keychain / Keystore.
- Cross-origin web front ends must be allowed by the server (`CORS_ORIGINS`; staging accepts any `localhost` port).

| Action | Call |
| --- | --- |
| Sign in | `POST /session` `{ "email": "...", "password": "...", "device_name": "iPhone 16" }` (`device_name` optional) |
| Who am I (on page load) | `GET /session` |
| Sign out (this token) | `DELETE /session` → `204` |
| Convoy Admin picks the company to view (for this token) | `PATCH /session` `{ "company_id": 1 }` |
| Forgot Password (no token) | `POST /password/forgot` `{ "email": "..." }` → `204` always (the same answer for an unknown email); emails the link `<OS>/reset-password?token=…` (E8, works once, for 60 minutes) |
| Set a New Password (the page that link opens, no token) | `POST /password/reset` `{ "token": "<from the link>", "password": "...", "password_confirmation": "..." }` → `204`, then send them to sign in (every device is signed out). `422` "This link has expired or was already used. Ask for a new one"; a weak password → `422` with `details.password` (8 to 128 characters) |

`POST /session` response = the `GET /session` response below plus the token:

```json
{ "data": { "token": "eyJhbGciOiJIUzI1NiJ9...", "token_type": "Bearer", "expires_at": "2026-12-02T09:00:00+08:00",
            "user": { "...": "..." }, "company": { "...": "..." } } }
```

`GET /session` response:

```json
{
  "data": {
    "user": { "id": 2, "name": "SimpleDrive Ops", "display_name": null, "shown_name": "SimpleDrive Ops", "email": "ops@simpledrive.sg",
              "mobile": null, "mobile_display": null, "role": "admin", "role_label": "Super Admin", "owner": true,
              "permissions": ["users", "vehicles", "finance", "..."], "initials": "SO", "avatar": null, "status": "active", "company_id": 1 },
    "company": { "id": 1, "name": "SimpleDrive", "display_name": "SimpleDrive", "code": "SD", "country": "SG", "timezone": "Asia/Singapore",
                 "date_format": "dmy", "time_format": "12", "theme_color": "#0B6E6E", "logo": null, "observed_holidays": "off",
                 "business_units_enabled": false, "status": "active" }
  }
}
```

- `role`: `convoy_admin` (Convoy staff, see below), `admin` (every permission), `member` (only `permissions`).
  `owner` = Super Admin. Show `shown_name` (display name or name) in the top bar. Users and the Profile: [settings.md](convoy-os/settings.md).
- `company` is `null` for a Convoy Admin until `PATCH /session` picks one (per token: a new sign-in starts with none);
  company data then answers `422 "Pick a company first"`.
- **What a Convoy Admin may change.** Company operational data (trips, runs, vehicles, drivers, finance, school bus...) is
  **view only**: every write returns `403 "View only. Convoy Admin cannot change company data"` (saving a Dashboard
  layout returns `422` with the same message). A Convoy Admin **can** write:
  - the Convoy Admin pages: Transport Companies (`POST /companies`, `PATCH /companies/:id` for any company, including the
    Company Settings fields and the platform fields), Message Terms, Discover, Company Leads, App Releases (company users get `403` there);
  - Vehicle Types (add / edit / remove; turning a type on or off stays with the company Admin);
  - approve / decline Vehicle Type Requests and Country Requests;
  - `PATCH /session` (pick a company), their own Profile and notification preferences.
- Sample accounts (seed): `ops@simpledrive.sg` / `Simple123!` (Admin), `dispatch@simpledrive.sg` / `Simple123!` (Member, vehicles),
  `admin@convoy.sg` / `Convoy123!` (Convoy Admin).

## Responses

Success:

```json
{ "data": { "...": "..." } }
```

Lists are paged:

```json
{ "data": [ "..." ], "meta": { "page": 1, "limit": 50, "count": 132, "pages": 3 } }
```

- Paging: `?page=2&limit=100` (default limit 50, max 500).
- Some lists add more to `meta` (counts for filter chips and so on); each endpoint says so.
- Small lists (vehicle types, teams, holidays...) return every row without paging: `{ "data": [...], "meta": {} }`.
- Text filters on lists use ransack keys: `?q[name_i_cont]=goo` (case-insensitive "contains"). Each endpoint lists its filters.

## Errors

```json
{ "error": { "code": "invalid", "message": "PD3318K is already used for another vehicle. Enter a different plate",
             "details": { "plate": ["Plate has already been taken"] },
             "fields": [ { "field": "plate", "code": "exists", "message": "PD3318K is already used for another vehicle. Enter a different plate" } ] } }
```

Every error has the same four keys:

| Key | What it is |
| --- | --- |
| `code` | What went wrong, for code (table below). `invalid` for most 422s; a named code where the screen reacts to it (`client_exists`, `reason_required`...) |
| `message` | One sentence to show the user as is: what is wrong (with the real name / time / number), where, and what to do. With several problems it is the **first** one, in the order of the form from the top |
| `fields` | **New 24/12/2026 (V8-B7).** The params to mark red: `[{ field, code, message }]`, first problem first. `[]` when no field is to blame (a rule on the whole record, 401, 404...) |
| `details` | As before (`{ field: [full messages] }`, or what a screen needs, e.g. `retry_after`). Kept so nothing breaks; prefer `fields` |

**`field`** is the path of the param you sent, without the wrapper key: `name`, `client_id` (a picker is named by its key),
`stops_attributes[1].scheduled_time` (index = position in the list you sent, multipart `"1"` keys too),
`return_trip.start_time` (a second object in the same request). Mark that input red, scroll to the first one, keep the rest
of the form. Show `message` in the toast (or under the input); each `fields[].message` is a whole sentence too.

**Field codes** (`fields[].code`):

| `code` | Meaning |
| --- | --- |
| `required` | Empty, or nothing picked ("Enter the stop name", "Pick the client") |
| `exists` | Already used by another record ("PD3318K is already used for another vehicle. Enter a different plate") |
| `invalid` | Not in the right form, or a rule of ours with no own code |
| `too_long` / `too_short` / `wrong_length` | Text length |
| `not_a_number` / `not_an_integer` | Not a number / not a whole number |
| `greater_than` / `greater_than_or_equal_to` / `less_than` / `less_than_or_equal_to` / `equal_to` / `other_than` / `odd` / `even` / `out_of_range` | Number limits (the message has the limit) |
| `not_in_list` | Not one of the choices |
| `reserved` | A value that cannot be used |
| `must_be_empty` | Must be left empty |
| `does_not_match` | Confirmation does not match |
| `must_accept` | A box that must be ticked |
| `code` of a field row vs the top | A rule with one field to blame answers top-level `code` `invalid` (or its named code) and the field row's own code (`required`, `exists`, `not_in_list`...), so check `fields[].code` for those |
| any other | A named rule of ours; the endpoint's document lists it (e.g. `reason_required`, `client_exists`, `end_customer_exists`, later `stop_time_order`) |

**Status codes** (`code` at the top):

| Status | `code` | When |
| --- | --- | --- |
| 400 | `bad_request` | A required parameter is missing (`message` names it) |
| 401 | `unauthorized` | No / bad / expired / signed-out token (`"Sign in to continue"`), or wrong email / password |
| 403 | `forbidden` | Not allowed. Convoy Admin writing company data gets `"View only. Convoy Admin cannot change company data"` |
| 404 | `not_found` | The record does not exist or belongs to another company |
| 409 | `conflict` / `held` | Someone else changed the record (see `lock_version`), or is moving this trip right now |
| 410 | `gone` | A public tracking link has closed |
| 410 | `over` | A public booking link after the last trip's day ([public-booking-link.md](public-booking-link.md)) |
| 422 | `invalid` or a named code | Validation failed or a business rule was broken; see `fields` |
| 429 | `too_many_requests` | Too many requests from one IP (or for one email on sign-in). See Rate limits below |
| 503 | `routing_unavailable` / `geo_unavailable` | The routing service / map search cannot be reached |

The messages are written for end users and match the wording of the Convoy OS prototype. Never show a server text with
your own words around it.

### How the server builds errors (for API developers)

One body for the whole API, built in one place: `ApiError.body` (`app/lib/api_error.rb`), used by `ErrorHandling`,
rack-attack and service errors. Model errors become `fields` in `ErrorFields` (`app/lib/error_fields.rb`, pure functions;
templates in `config/locales/en.yml` `errors.fields.*`, field names in `activerecord.attributes`). How to write a new error,
or convert an old one (V8-B7 passes 2–7):

1. **A model validation** that names a field: `errors.add(:start_time, :stop_time_order, message: "Stop 2 is at 7:50 AM, not after stop 1 at 8:00 AM. Change one of the times")`.
   A named symbol = the field code; a message starting with a capital is used as it is (otherwise Rails puts the field name in front).
   A plain `validates :x, presence: true` needs nothing: the template writes "Enter the x" (add a better name to `activerecord.attributes` when the column name reads badly).
   Move `errors.add(:base, ...)` to the field the user must change when there is one; keep `:base` only for a rule on the whole record.
2. **Nested rows**: give the `has_many` `index_errors: :nested_attributes_order` (done for every `accepts_nested_attributes_for` list) so `field` is `stops_attributes[1].name`.
3. **A service rule**: `raise Error.new("Give a reason", code: "reason_required", field: :reason)`; several fields: `fields: [{ field:, code:, message: }]`.
   A record the service built itself and that failed: `raise Error.for(record, prefix: "return_trip")` (message, fields and details from the record).
   Keep `details` only when a screen reads it (`details.client { id, code, name }` for Use This Client); do not add new `details: { x: [..] }` lists.
4. **Words**: what is wrong (with the real value), where, what to do. No raw Rails text ("has already been taken", "is invalid").
5. **Specs**: `expect(json).to have_error_field("stops_attributes[1].name", code: "required")` (`spec/support/error_matchers.rb`;
   `message:` takes a string or regexp, `.first` checks it is the top `message`); `expect(error_fields).to eq([])`.
   Unit-test a model's own rule with `ErrorFields.from(record)` (`spec/lib/error_fields_spec.rb`).
6. Add a new named code to the endpoint's FE document and, if it is general, to the table above.

### Rate limits

A refused request answers `429` with a `Retry-After` header (seconds) and the usual error object:

```json
{ "error": { "code": "too_many_requests", "message": "Too many tries. Try again in 42 seconds", "details": { "retry_after": 42 }, "fields": [] } }
```

Show the message, and keep the button disabled for `retry_after` seconds (counting down if you like).

| What | Limit |
| --- | --- |
| Staff sign-in `POST /session` | 10 a minute per IP, 5 a minute per email |
| Staff Forgot Password `POST /password/forgot`, `POST /password/reset` | 10 a minute per IP; `forgot` also 3 per 10 minutes per email |
| Client Portal email step: `POST /portal/session/lookup`, `POST /portal/session/code` | 30 a minute per IP (and 5 codes an hour per account, a `422`) |
| Client Portal password step: `POST /portal/session`, `POST /portal/session/verify`, `POST /portal/password` | 10 a minute per IP, 5 a minute per email (not for `/portal/password`) |
| Driver app code / challenge steps: `POST /driver/session/code`, `…/new_device/code`, `…/challenge`, `POST /driver/password/code` | 30 a minute per IP (and 5 codes an hour per mobile / email, a `422`) |
| Driver app credential checks: `POST /driver/session`, `…/email`, `…/new_device`, `…/biometric`, `POST /driver/password/verify`, `…/reset` | 10 a minute per IP, 5 a minute per mobile or email |
| Share Form answers `POST /public/share_forms/:token` | 10 an hour per IP |
| Public Booking Form page `/public/booking_forms/:slug` (production only) | page 60 a minute, estimate 120 a minute, requests 5 per 10 minutes and 20 a day per IP; requests 60 an hour per short name |
| Public booking link `/public/bookings/:code`, `/public/view/:view_code` (production only) | pages 60 a minute, cancel + accept 10 a minute, 20 unknown IDs an hour per IP; cancel / accept also lock per booking for 1 hour after 5 wrong last-4 answers |
| What's new `GET /apps/:app/releases` (public) | 60 a minute per IP |
| Everything else under `/api` | 300 a minute per IP |

The limits count fixed one-minute (or one-hour) windows, so the wait is at most the length of the window.

## Optimistic locking (`lock_version`)

Trips and runs carry `lock_version`. Send back the value you loaded when saving (`PATCH /trips/:id`, run actions);
if someone else saved in between, the API answers `409` and the screen should reload. Leaving it out skips the check.

## Files (uploads and downloads)

- Upload with `multipart/form-data`. Nested fields use bracket names, for example `vehicle[photo]`,
  `trip[stops_attributes][0][photos_attributes][0][photo]`.
- Multipart has no `null`: send an empty value (`""`) for an empty field, and the API reads it as `null` (cleared).
  A field that is never `null` in the response treats empty as "not given" (its default, or unchanged on edit; the menu
  document says which). An empty required field answers `422` with the field in `details`, never `500`.
- Files are private. Any file in a response looks like:

```json
{ "url": "/api/v1/downloads/eyJfcmFpbHMi...", "thumb_url": "/api/v1/downloads/...", "name": "hiace.png", "size": 9273, "content_type": "image/png" }
```

- `url` / `thumb_url` are signed links valid for **1 hour** that open the file on their own (no `Authorization` header,
  like a pre-signed URL); use them directly in `<img src>` or open them in a new tab. They are paths: put the API host
  in front (`https://convoy-api-staging.convoy.sg` + `url`). Reload the record to get fresh links. Do not share them.
- Images are resized to 1280 px; `thumb_url` is a 320 px square. Documents accept PDF, images, xlsx / xls, csv, doc / docx, txt (10 MB max).
- Only PDF and images (png, jpeg, gif, webp, heic) open in the browser tab (`Content-Disposition: inline`); every other
  type (xlsx, csv, docx, txt, svg, ...) downloads (`attachment`) with its name. `<img src>` works the same either way.

## Reading documents with Claude (background reads)

Log cards, insurance papers, workshop invoices, route lists and pasted trip messages are read by Claude in the background:

1. `POST /document_reads` with `kind` and a `file` (multipart) and / or `input_text` → **202** `{ "data": { "id": 7, "status": "pending", ... } }`.
2. Poll `GET /document_reads/:id` every 2–3 s until `status` is `done` (use `result`), `failed` (show `error`) or `cancelled`.
   While it is `pending`, `progress` says what Convoy AI has found so far (below).
3. When saving the form, send `document_read_id` so the server attaches the same file; there is no second upload.

**Thinking panel, Stop and the time limit (V8-E2, every kind).** The answer is streamed on the server, and the poll shows its
parts as they arrive:

```json
{ "status": "pending", "started_at": "...",
  "progress": { "stage": "answering", "found": { "kind": "trip_request", "trips": 1,
                                                 "route": { "from": "Marina Bay Sands", "to": "Changi Airport T3" }, "client": "Apex Events" } } }
```

- `progress` is `null` until the job starts; `stage` = `reading` (Claude is reading, nothing written yet), `answering` (parts
  found), `done`. `found` holds only parts that are complete; show a line per key and never invent one. Keys:
  `trip_message` / `trip_fill` trip requests: `trips`, `route { from, to }` (first trip), `client` (as written);
  `route_list` / `trip_fill` lists: `label`, `session` (`am` / `pm`), `school`, `students`; `trip_fill` also `kind`
  (say "It is a school bus route list" / "a trip request" as soon as it is there); other kinds (log card, insurance,
  rental agreement, …): the filled text fields as Claude wrote them (e.g. `plate`, `coe_expires_on`) and a count per list.
  These are raw values for the panel: fill the form from `result` only.
- **Stop:** `POST /document_reads/:id/cancel` → **200** the read with `status: "cancelled"` (only the user who started it; another
  user gets 404). The server closes the Claude stream within about a second, so no more AI credit is used, and never writes a
  result afterwards. A read that already ended is returned as it is (check `status`: an answer that comes after Stop is ignored
  by the FE anyway). Cancelled reads still count towards the daily limit.
- **Time limit:** 150 s from `POST` (queue time included). Then the read ends `failed` with `error`
  "It took too long. Try again, or fill in the details yourself". A read whose job died is failed the same way by the next poll
  (after 3 minutes) or a sweeper that runs every minute. Keep the FE's own 150 s limit as well.
- A file Claude cannot read answers **422** at once, before any paid call, on field `file`: code `old_excel` ("The file AM13.xls is an
  old Excel file. Save it as .xlsx or CSV, then try again") or `file_type` ("The file list.docx is not a PDF, Excel, photo or CSV
  file. Add one of those, or paste the text"). Readable: PDF, photos (jpeg, png, gif, webp, heic), .xlsx, .csv, .txt.

Limits (each read is a paid Claude call). Show the `error.message` as it comes:

| Limit | Answer |
| --- | --- |
| 10 reads a minute and 100 an hour per user | `POST` → **429** `too_many_requests` with `details.retry_after` (seconds), like the sign-in limits |
| 200 reads a day per company (its own day, failed reads included; **15 on staging**) | `POST` → **422** "Your company has used today's 200 reads with Claude. Try again tomorrow" |
| Pasted text up to 20,000 characters | `POST` → **422**, `details.input_text` "is too long to read (20000 characters at most)" |
| One read up to about 30–60 PDF pages (100,000 input tokens) | The read ends `failed` with `error` "This file is too long to read in one go. Send only the pages you need" |

| `kind` | Used by |
| --- | --- |
| `log_card` | Edit Vehicle > Log Card |
| `insurance` | Edit Vehicle > Insurance |
| `maintenance_invoice` | Maintenance > Record the Work |
| `trip_fill` | **New 25/12/2026 (V8-E1).** Fill with Convoy AI: New Trip, New Booking, a saved School Run's Update From a New Route List (text and / or file, works out trip request vs route list; [scheduler § 7.8](convoy-os/scheduler.md#78-fill-with-convoy-ai)) |
| `route_list` | Trip form (School Run) > Import Route List (kept; **403** `route_list_import_off` when the company does not have Route List Import) |
| `trip_message` | Trip form > Fill from Message (`input_text`; kept, `trip_fill` replaces it in the new forms) |
| `school_calendar` | Set Up School Bus > Calendar > Upload a Calendar ([school-bus-setup § 11](convoy-os/school-bus-setup.md#11-set-up-school-bus)) |
| `fuel_receipt` | Fuel > Drop a Receipt ([fleet § 8.3](convoy-os/fleet.md#83-reading-a-receipt)) |
| `vehicle_loan_schedule` | Vehicle Financials > Upload the lender's schedule ([finance § 6](convoy-os/finance.md#6-vehicle-financials-purchase-and-loan)) |

```json
{ "data": { "id": 7, "kind": "log_card", "status": "done", "error": null, "result": { "plate": "PD3318K", "make": "Toyota" },
            "progress": { "stage": "done", "found": { "plate": "PD3318K", "make": "Toyota" } }, "prefer": null, "context": null,
            "source_name": "card.pdf", "file": { "url": "...", "name": "card.pdf" },
            "created_at": "...", "started_at": "...", "finished_at": "...", "cancelled_at": null } }
```

Only the user who started a read can see it. Without an Anthropic key on the server, reads end `failed` with
`"Reading with Claude is not set up (API key missing or not allowed)"`.

## Runs ("occurrences")

The Scheduler works on **runs**: one row per trip (or School Bus route) per date, per shuttle timing, per vehicle slot.
They are already resolved (times, bus, driver, price), so the screens only display them.

- Runs exist up to **`meta.horizon` = today + 120 days**. Later dates have no runs yet: the server adds one date each night.
  Do not let users browse or act past the horizon (grey out those days, stop the › button there).
- Changes made for the future are rules, not runs, so they reach later dates on their own as the horizon moves:
  an assignment From This Date On, Driver Away / Vehicle Down on a date range, Every Run From Today, Change a Day,
  public holidays, default driver changes, trip edits. Their date pickers may go past the horizon.
- `id` identifies a run; `key` is a stable name for the same run across re-syncs:
  `t<trip_id>|<date>|<trip_run_id or 0>|<slot_no>|<part>` or `r<school_route_id>|<date>|0|1|1`.
