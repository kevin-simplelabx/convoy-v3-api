# Convoy Admin — API Guide

The Convoy Admin menus (only for Convoy staff, role `convoy_admin`): **Transport Companies**, **Message Terms**,
**Discover**, **Company Leads**, **App Releases**, **Regions**, **Sign-ups**, **MOE School Calendar**. Company users get `403`. Conventions are in [README.md](../README.md); paths start with `/api/v1`.
These are Convoy's own records, so no company needs to be picked first.
Vehicle Types (Add Type with Fewest seats and VIP layout, tyre layouts, Requests From Companies) are documented in
[fleet.md § 5](fleet.md#5-vehicle-types).

## Contents

1. [Transport Companies](#1-transport-companies) (1.1 Staff Access Requests)
2. [Message Terms](#2-message-terms)
3. [Discover](#3-discover)
4. [Company Leads](#4-company-leads)
5. [Changes to existing endpoints (02/11/2026)](#5-changes-to-existing-endpoints-02112026)
6. [Schools to Check](#6-schools-to-check)
7. [App Releases](#7-app-releases)
8. [Partner Apps](#8-partner-apps)
9. [Regions](#9-regions)
10. [Sign-ups](#10-sign-ups)
11. [MOE School Calendar](#11-moe-school-calendar)

---

## 1. Transport Companies

| Action | Call |
| --- | --- |
| List | `GET /companies` (`q[name_i_cont]`, or a plain `?q=text` over name, code, UEN, ops email and the Super Admin's name / email; `?sort=newest` = newest sign-up first, else by name) |
| New Company → Create Company | `POST /companies { company: { name, code? }, admin: { name, email, password } }` |
| External Vehicles limit, School Run / Corporate Shuttle / Route List Import switches, Personal Bookings | `PATCH /companies/:id { company: { external_vehicle_cap, school_run_enabled, corporate_shuttle_enabled, route_list_import_enabled, accepts_personal_bookings } }` |
| Bus attendant NRIC files (V8-D1, Q14; off for every company) | `PATCH /companies/:id { company: { attendant_nric_files_enabled: true \| false } }` (Convoy Admin only; the change is in the company's audit log) |
| Verified badge (Driver app) | `PATCH /companies/:id { company: { verified: true \| false } }` (Convoy Admin only; ignored from a company's own user) |
| Open (work inside a company) | `PATCH /session { company_id }` |

Row (Convoy Admin view): the company fields plus `admin { name, email, mobile }` (the Super Admin = the contact),
`uen`, `usage`, `activated_at`, `fleet_size`, `drivers_connected` (§ 10.2), `schools_count`, `users_count`, `created_at`,
`external_vehicle_cap`, `school_run_enabled`, `corporate_shuttle_enabled`, `route_list_import_enabled`, `attendant_nric_files_enabled`, `verified` + `verified_at`
(Convoy checked the business registration: drivers see **Verified**, else **Unverified** on the connection request and the
Company Profile; SimpleDrive in the seed, the other companies are not), `accepts_personal_bookings` (the company takes
Convoy App Personal bookings from anyone; SimpleDrive in the seed), `is_current` (the company opened for this
sign-in: badge Open). The new company's admin is its Super Admin with every permission ("<name> created. Its admin can sign in
with <email>"). `code` is made from the name when left out. `422`: "Password needs at least 8 characters", "Enter the admin's
name", `details.email` "is already used by another user".

`POST /companies` → **201** and `PATCH /companies/:id` → **200** return the same row as the list:

```json
{ "data": { "id": 4, "name": "Lion City Coaches Pte Ltd", "short_name": null, "display_name": "Lion City Coaches Pte Ltd", "code": "LCC",
            "country": "SG", "timezone": "Asia/Singapore", "theme_color": "#0B6E6E", "date_format": "dmy", "time_format": "24",
            "observed_holidays": "off", "business_units_enabled": false, "status": "active", "logo": null,
            "country_set_at": null, "ops_phone": null, "ops_hours": null, "ops_whatsapp": null, "ops_email": null, "website": null, "depot_address": null,
            "country_locked": false, "country_set_by": null, "country_request": null, "can_edit": true,
            "school_run_enabled": false, "corporate_shuttle_enabled": true, "route_list_import_enabled": false, "external_vehicle_cap": null,
            "verified": false, "verified_at": null, "created_at": "2026-11-04T10:12:00+08:00", "admin": { "name": "Daniel Ong", "email": "daniel@lioncity.sg" },
            "schools_count": 0, "users_count": 1, "is_current": false } }
```

A Convoy Admin may change **every** field of any company with `PATCH /companies/:id`: the Company Settings fields
(`name`, `short_name`, `theme_color`, `logo` / `remove_logo`, `timezone`, `date_format`, `time_format`, `observed_holidays`,
`business_units_enabled`, `ops_*`, `depot_address`) and the platform fields (`code`, `country`, `status`,
`school_run_enabled`, `corporate_shuttle_enabled`, `route_list_import_enabled`, `external_vehicle_cap`). `can_edit` is therefore `true` for a Convoy Admin.

**Corporate Shuttle add-on** (`corporate_shuttle_enabled`, default `true`, third switch beside School Run and Route List
Import). When off the company cannot **create** a Corporate Shuttle trip (`POST /trips` with `kind: "corporate_shuttle"`,
or `PATCH` that changes a trip to that kind → `422` "Corporate Shuttle is not enabled for this company"); editing a shuttle
that already exists stays allowed. The Staff Access card is the only other reader: its list answers
`meta.available: false, reason: "corporate_shuttle_off"` and Add / Resend answer `422` "Corporate Shuttle is not enabled
for this company". Nothing else reads the flag: existing shuttles, Shuttle Report, Live Map, the Driver app
and Convoy App links keep working. The company's own users read it as `company.addons.corporate_shuttle`: hide the Corporate
Shuttle trip type in the trip form (unless editing an existing shuttle) and the Staff Access card on Managed Clients.

### 1.1 Staff Access Requests

Card under the company list: every work email domain a transport company asked for on a client's Staff Access card
([clients § 3.2](clients.md#32-staff-access-convoy-app-staff-shuttle-domains)). Header "Staff Access Requests" with
"Waiting: <meta.waiting>" (rows waiting for Convoy).

| Action | Call |
| --- | --- |
| List (waiting for Convoy first, then newest sent; paged) | `GET /staff_access_requests` (`?status=sent\|confirmed\|live\|declined` optional) |
| **Approve** (only `can_decide`) | `PATCH /staff_access_requests/:id/approve` → `{ data: row }`; flash "@<domain> is Live for <company.name>" |
| **Decline** (only `can_decide`) | `PATCH /staff_access_requests/:id/decline` → `{ data: row }` (reason is fixed: "Not confirmed as the client’s domain"); flash "@<domain> declined" |

Row = the client card row plus:

```json
{ "company": { "id": 1, "name": "SimpleDrive" }, "client": { "id": 12, "name": "DBS Bank" }, "can_decide": true,
  "also_live_for": [ "Island Coaches" ] }
```

- Lines: "<company.name> for <client.name>" · "Confirmed by <contact_name> (<contact_email>) on <confirmed_at>" (no date
  part while `confirmed_at` is null) · status badge as on the client card · when `also_live_for` is not empty: "Also Live
  for <names, comma> (staff see both, each labelled)".
- Approve / Decline only on `confirmed` rows (`422` "Only a domain the client confirmed can be approved" / "… declined");
  no Decline after Live (the transport company removes it instead). `meta`: page fields + `waiting` + `statuses` (labels).
- Approving does not message anyone: staff with a verified work email at the domain get the Convoy App invitation the next
  time the app matches (opening Home / Organisations, or verifying the email).

## 2. Message Terms

| Action | Call |
| --- | --- |
| List (sorted by kind, then term) | `GET /message_terms` → `meta { kinds, count }` |
| Add | `POST /message_terms { message_term: { term, means, kind } }` |
| Edit | `PATCH /message_terms/:id` |
| Delete | `DELETE /message_terms/:id` |

`POST` → **201**, `PATCH` → **200**, both `{ data: <term> }`. Term:

```json
{ "id": 12, "term": "Alphard, Vellfire", "means": "Toyota Alphard / Vellfire (6–7 seat MPV)", "kind": "veh", "kind_label": "Vehicle",
  "created_by": "Convoy Support", "created_at": "2026-11-02T09:30:00+08:00" }
```

 `kind`: `veh` Vehicle, `svc` Service, `place` Place, `oth` Other.
Several spellings can share a term ("Alphard, Vellfire"). `422` `details.term`: "is already on the list".

## 3. Discover

Convoy's own space in the Convoy App (Home banners and the Discover tab). Views, taps and sales are counted by the app.

| Action | Call |
| --- | --- |
| Advertisers card | `GET /discover/advertisers` |
| Add / Edit Advertiser | `POST /discover/advertisers` (**201**), `PATCH /discover/advertisers/:id` `{ advertiser: { name, kind, premier, country, listing_fee, commission_pct, email } }` |
| Remove Advertiser | `DELETE /discover/advertisers/:id` → `204`; `422` "<name> has placements. End or delete them first" while any placement is not ended (drafts and scheduled count too) |
| Tabs Live / Scheduled / Draft / Ended, search, KPIs | `GET /discover/placements?tab=live&q=` |
| New Placement / Edit (multipart with a picture) | `POST /discover/placements`, `PATCH /discover/placements/:id` `{ placement: {...} }` |
| Open | `GET /discover/placements/:id` |
| Pause / Resume / End now / Duplicate | `POST /discover/placements/:id/pause` · `/resume` · `/end` · `/duplicate` |
| Delete draft | `DELETE /discover/placements/:id` |

Advertiser: `{ id, name, kind (tc Transport Partner, attr Attraction, prog Programme Provider, brand Brand), kind_label, premier,
country, listing_fee (S$ a month), commission_pct, email, live_count }` (`live_count` = placements live or paused).
`GET /discover/advertisers` also returns `meta { kinds: { "tc": "Transport Partner", "attr": "Attraction", "prog": "Programme Provider", "brand": "Brand" } }`. `listing_fee` / `commission_pct` empty: 0 on a new
advertiser, unchanged on edit. `422` "Listing fee must be 0 or more", "Commission must be between 0 and 100%" (also on placements). Premier Partner: shown as "From <partner>", not Sponsored.

Placement (body = response):

| Group | Fields |
| --- | --- |
| What it is | `kind`: `trip` Bookable Trip, `prog` Programme or Event, `ad` Advert or Offer, `news` From Convoy (no advertiser); `discover_advertiser_id` |
| Banner | `kicker`, `title`, `subtitle`, `background` (#hex), `image` (file; `remove_image`), `cta` (button label) |
| What people get | trip: `price` (adult), `child_price`, `seats`, `event_on`, `pickup_points`; prog: `price`, `event_on`, `bus_included`; ad: `link`, `promo_code`; `run_by_company_id` (runs the bus), `sold_to_public` |
| Where and who | `show_home`, `show_discover`, `push_once`, `slot` (`std` / `feat` Featured), `audiences[]` (`parents`, `staff`, `bookers`, `public`), `area` (`all`, `east`, `west`, `north`, `ne`, `central`), `school_level` (`any`, `pre`, `primary`, `secondary`) |
| When | `starts_on`, `ends_on`; `status` `draft` (save as draft) or `live` (publish), `paused` |
| Money | `listing_fee`, `commission_pct` (always a number, never `null`), `commission` (price × sold × %), `views`, `taps`, `sold` |

Empty fields (multipart sends `""`):
- `listing_fee`, `commission_pct` left out or empty: on a new placement, or when `discover_advertiser_id` changes, they come
  from the advertiser (0 for `news`); otherwise they stay as they are. Send a number (e.g. `0`) to set them.
- `price`, `child_price`, `seats`, `event_on`, `link`, `promo_code` and the banner texts empty → cleared (`null`).
- `cta` empty → "Book Now". `starts_on` / `ends_on` empty → `422` "Pick the start and end dates".

`state` (response) = `draft`, `scheduled` (published, not started), `live`, `paused` or `ended` (ended now or past `ends_on`).
Tabs: `live` holds `live` **and `paused`**; `scheduled`, `draft`, `ended` hold their own state. `meta.counts` = one count per tab.
The response also has `advertiser { id, name, premier }` (or `null` for `news`), `run_by_company { id, name }` (or `null`),
`image { url }` (or `null`), `kind_label`, `ended_at`, `created_at`. `POST` and `/duplicate` → **201**.

```json
{ "id": 9, "kind": "trip", "kind_label": "Bookable Trip", "discover_advertiser_id": 3,
  "advertiser": { "id": 3, "name": "Sentosa Leisure", "premier": false }, "run_by_company_id": 1, "run_by_company": { "id": 1, "name": "SimpleDrive" },
  "kicker": "School holidays", "title": "Sentosa Day Out", "subtitle": "Return coach from 6 pick-up points", "background": "#0B6E6E", "cta": "Book Now",
  "image": { "url": "/api/v1/downloads/eyJ..." }, "price": "38.0", "child_price": "28.0", "seats": 40, "event_on": "2026-12-05",
  "pickup_points": "Tampines, Jurong East, Woodlands", "bus_included": false, "sold_to_public": true, "link": null, "promo_code": null,
  "show_home": true, "show_discover": true, "push_once": false, "slot": "feat", "audiences": ["parents", "public"], "area": "all", "school_level": "any",
  "starts_on": "2026-11-10", "ends_on": "2026-12-04", "status": "live", "state": "live", "listing_fee": "0.0", "commission_pct": "10.0",
  "commission": "114.0", "views": 1240, "taps": 96, "sold": 30, "ended_at": null, "created_at": "2026-11-02T11:00:00+08:00" }
```
`meta { tab, counts, kpis { live, scheduled, views, taps, tap_rate, sold, revenue, listing_fees, commission }, kinds, audiences, areas, levels }`.
`422` (`message`): "Pick the advertiser", "Enter the title", "Pick the start and end dates", "Check the dates: the end is before the start", "Show it on Home, the
Discover tab or both", "Pick who sees it"; when publishing also "Enter the price", "Pick the transport company that runs the bus",
"Add a link or a promo code". Delete: "Only drafts can be deleted. End it instead". Duplicate → a draft "<title> (copy)".

### Pause, Resume, End now, Duplicate

`POST /discover/placements/:id/pause | resume | end | duplicate`, no body. Convoy Admin only (`403` for anyone else), `404` for an unknown id.
All answer `{ data: <placement> }` (the placement above, state after the call).

| Call | What it does | Status |
| --- | --- | --- |
| `/pause` | `status` → `paused` | 200 |
| `/resume` | `status` → `live` | 200 |
| `/end` (End now) | `ended_at` = now → `state: "ended"` for good (moves to the Ended tab) | 200 |
| `/duplicate` | A new **draft** copy: `title` "<title> (copy)", `views`, `taps`, `sold` = 0, `ended_at` null, `created_by` = you. Everything else is copied (advertiser, texts, prices, dates, audiences, area, listing fee, commission); the **picture is not copied** (`image: null`) | **201** |

- `state` follows from the dates too: a paused placement is `paused` only between `starts_on` and `ends_on`; before the start it still shows `scheduled`, and it is `ended` once `ends_on` has passed or after End now.
- Pause / Resume / End now do not check the current state. The placement is saved with the same checks as an edit, so a `422` can come
  with the publish messages above (for example "Enter the price"). Resume on an ended placement leaves it `ended`: End now cannot be undone.
- Duplicate keeps the dates of the original; edit them before publishing (a draft is not checked for the publish messages).

## 4. Company Leads

| Action | Call |
| --- | --- |
| Tabs Open / Signed Up / Not Interested | `GET /leads?tab=open\|signed\|lost` |
| Status, Note | `PATCH /leads/:domain { status, note }` (e.g. `/leads/acme.com.sg`) |

Row (one per work email domain, most asks first): `{ domain, company (the name most typed), status, status_label, note, updated_by,
updated_at, last_asked_at, contacts_given, named, asks [{ asked_at, company, contact, who { name, via } | null, source, message }] }`.
Asks from the Convoy App **Request Access** card (a Work-tab account whose domain no transport company holds) have
`source: "Convoy app, Request Access"`, `who` filled (the person agreed by sending) and the person's `message` (or null).
`status`: `new` New, `contacted` Contacted, `demo` Demo Booked, `signed` Signed Up, `lost` Not Interested. Sub line
"N people asked", "Last asked <date>", "N contacts given · N agreed to be named"; "Updated by <name> on <date>" / "Not worked on yet".
Asks come from the Convoy App (Organisations > Suggest Convoy).

`meta`: `{ tab, counts: { open, signed, lost }, statuses: { new: "New", contacted: "Contacted", demo: "Demo Booked", signed: "Signed Up", lost: "Not Interested" } }`.
`PATCH /leads/:domain` → **200** `{ data: <row> }` (the domain's row after the change); `404` when nobody asked from that domain.

```json
{ "domain": "acme.com.sg", "company": "Acme Pte Ltd", "status": "contacted", "status_label": "Contacted", "note": "Call back after 15 Nov",
  "updated_by": "Convoy Support", "updated_at": "2026-11-04T10:20:00+08:00", "last_asked_at": "2026-11-01T08:12:00+08:00",
  "contacts_given": 1, "named": 1,
  "asks": [ { "asked_at": "2026-11-01T08:12:00+08:00", "company": "Acme Pte Ltd", "contact": "Facilities: Jason Lim, jason.lim@acme.com.sg",
              "who": { "name": "Mei Ling", "via": "Convoy app" }, "source": "Convoy app" } ] }
```

Discover reach estimate ("About N people in the app"): no API yet (the Convoy App users are not in this backend); hide the line.

## 5. Changes to existing endpoints (02/11/2026)

| Endpoint | Before | Now |
| --- | --- | --- |
| `POST /companies` | Company only | Needs `admin { name, email, password }` (the company's first admin) |
| `GET /companies` (Convoy Admin) | Company fields | Also `admin`, `schools_count`, `users_count`, `is_current` |

## 6. Schools to Check

Convoy Admin only (`403` for anyone else; no company needs to be open). A page in the rail and the Convoy Admin menu
(school icon). Parents in the Convoy App can add a child's school that is not on Convoy's school list (child form › School
› Add "…"); each such name lands here. Convoy Admin keeps the list clean.

| Action | Call |
| --- | --- |
| Tabs To Check / Done, menu count | `GET /school_checks?tab=to_check\|done` (paged: `page`, `limit`) |
| Decision, Listed School, Note | `PATCH /school_checks/:id { school_check: { status, directory_school_id, note } }` |
| Listed School picker | `GET /directory_schools?q=` (paged, by name; `q` optional, same matching as the app search) |

**Rows.** One row per name: names that differ only by case, dots, apostrophes, extra spaces or a final "School" are one
row (`key`), so "Greenridge Primary" and "Greenridge Primary School" share a row. Most parents first, then the newest.

```json
{ "id": 1, "key": "greenridge primary", "name": "Greenridge Primary", "status": "to_check", "status_label": "To Check",
  "asks_count": 2, "last_asked_at": "2026-11-26T09:10:00+08:00", "also_typed_as": ["Greenridge Primary School"],
  "listed_school": null, "looks_like": { "id": 3, "name": "Anchor Green Primary School" },
  "note": null, "updated_by": null, "decided_at": null,
  "asks": [ { "id": 2, "name": "Greenridge Primary", "by": "Daniel Lim", "source": "Convoy app", "added_at": "2026-11-26T09:10:00+08:00" },
            { "id": 1, "name": "Greenridge Primary School", "by": "Mei Lin Ong", "source": "Convoy app", "added_at": "2026-11-21T18:40:00+08:00" } ] }
```

- Row: `name` (the spelling typed most; newest on a tie), "Also typed as: {also_typed_as}" when not empty, "{asks_count}
  parent(s) added it", "Last added {last_asked_at}", tag `status_label` (+ ": {listed_school.name}" for `same`).
- Opened: **Added By** = `asks` (date, name as typed, `by`; "A parent" when the account is gone). **Looks like:
  {looks_like.name}** with **Use This School** (= PATCH `status: "same"`, `directory_school_id: looks_like.id`) when
  `looks_like` is not null (To Check rows only; the listed school sharing the longest word starts with the name, as the
  prototype). **Decision** select from `meta.statuses`; **Listed School** select only for `same`. **Note** (optional).
  "Updated by {updated_by} on {decided_at}" (`updated_by` "Convoy" when the system closed it), else "Not checked yet".
- `listed_school { id, name, listed }`: the school chosen for `same`, or the row Added as New made (`listed: false` once
  the decision was taken back).
- Empty To Check tab: "Nothing to check. New names from parents show here."; empty Done tab: "No checked schools yet".

`meta`: `{ page, limit, count, pages, tab, counts: { to_check, done }, statuses: { to_check: "To Check", added: "Added as New School",
same: "Same as a Listed School", not_school: "Not a School" } }`. Tabs "To Check {counts.to_check}" / "Done {counts.done}"; the
menu shows "Schools to Check ({counts.to_check})".

**Decisions** (`PATCH` → **200** `{ data: <row> }`; send any of the fields, each save stamps Updated by / on):

| `status` | Effect |
| --- | --- |
| `added` | The name joins Convoy's school list: every parent finds it in the search. Children saved with this name are put on it. Text: "Added to the school list as "{name}". Parents now find it in the search." |
| `same` | Needs `directory_school_id` (a listed school; `422` "Choose the listed school"). **The children who carry this name move to that school at once** (name and school); parents who type the name again get the listed school. Text: "Parents who typed this see {school} instead. Their children move to that school." |
| `not_school` | Status only. The name stays with the child; no bus company can serve it |
| `to_check` | Back to To Check |

- Changing a decision later applies from then on: taking back `added` removes that school from the search (children
  already on it keep it); a new `same` moves the name's children again.
- `422` "Choose a decision" for an unknown `status`. `note` alone keeps the decision.
- A name that becomes a listed school another way (a transport company adds that school in School Bus › Schools) closes by
  itself: `added`, note "Already on the school list", `updated_by` "Convoy".

`GET /directory_schools` row: `{ id, name, other_names [], source }` (`source`: `seed`, `company`, `school_check`, `admin`).

## 7. App Releases

Page **App Releases** (rail icon `new_releases`, side menu after Message Terms): the "What's new" notes of each version of the
Driver App and the Convoy App, written once by Convoy. Convoy Admin only (`403` for company users). The apps read the live ones
through a public call: [driver/whats-new.md](../driver/whats-new.md), [convoy-app/whats-new.md](../convoy-app/whats-new.md).
Not tied to a company.

| Action | Call |
| --- | --- |
| List one app, newest version first | `GET /app_releases?app=driver\|consumer` (default `driver`) |
| Add | `POST /app_releases { app_release: { app, version, build, release_date, status, items: [...] } }` → **201** |
| Edit | `PATCH /app_releases/:id` (same body; `app` is ignored, it cannot change) → **200** |
| Delete (the page asks first) | `DELETE /app_releases/:id` → **204** |

The app switch **Driver App | Convoy App** sends `app=driver` / `app=consumer`.

**List** `{ data: [<release>], meta }`. `meta`: `{ app, count, in_app_now, apps, statuses, icons, languages, max_items }`.
`in_app_now` = the newest **live** release `{ version, release_date }` or `null` → "In the app now: 1.0.1 · released
07/12/2026" / "Nothing live yet". `statuses` `{ draft: "Draft (not in the app)", live: "Live (in the stores)" }` fills the Status
select; `icons` `{ auto_awesome: "New", volume_up: "Sound", photo_camera: "Photo", schedule: "Time", help: "Help", face: "Profile",
map: "Map", notifications: "Alerts", qr_code_scanner: "Scan", lock: "Security", speed: "Faster", build: "Fix" }` fills the Icon
picker (the key is the Material Symbols name); `languages` `{ en: "English", zh-Hans: "简体", zh-Hant: "繁體" }`; `max_items` 5.

**Release**

```json
{ "id": 3, "app": "driver", "app_label": "Driver App", "version": "1.0.1", "build": 2, "release_date": "2026-12-07",
  "status": "live", "live": true, "created_by": "Convoy Admin", "updated_by": "Convoy Admin",
  "highlights_count": 2, "summary": "Sounds for each step · Start a trip early",
  "languages": ["en", "zh-Hans", "zh-Hant"], "languages_label": "English, 简体, 繁體",
  "items": [ { "position": 1, "icon": "volume_up", "icon_label": "Sound",
               "title_en": "Sounds for each step", "title_zh_hans": "每一步都有提示音", "title_zh_hant": "每一步都有提示音",
               "line_en": "A sound and a buzz when you start, arrive, leave and finish.", "line_zh_hans": "…", "line_zh_hant": "…" } ],
  "created_at": "2026-12-07T09:00:00+08:00", "updated_at": "2026-12-07T09:00:00+08:00" }
```

- List columns: Version (`version` + " (build)" when `build`), Released (`release_date`), Status (`live` → Live / Draft), Highlights
  (`summary`, `highlights_count`, "By {updated_by}"), Languages (`languages_label`: all three written for every highlight →
  "English, 简体, 繁體", otherwise "English only in places"; `languages` lists the complete ones).
- A language counts as written for a highlight when both its title and its line are filled.
- **Save body.** `version` three numbers (`1.0.2`; `422` "Version must be three numbers, e.g. 1.0.2" / "Version is already on the
  list" for that app; the same version may exist in the other app), `build` optional whole number, `release_date`, `status` `draft` |
  `live`. `items` is the **whole list of highlights in the order shown** (1 to 5; the server numbers them, send no `position`). Each:
  `icon` (a key of `meta.icons`), `title_en` + `line_en` **required**, and `title_zh_hans`, `line_zh_hans`, `title_zh_hant`,
  `line_zh_hant` optional (empty = the apps show the English; the page says so after saving). A save replaces all highlights.
- Errors `422`: "Add at least one highlight", "A release has up to 5 highlights", "Add an English title" / "Add an English line"
  (`details` keyed `items.title_en` …), unknown `icon`. Nothing is saved when a save fails.
- **Preview in the App** is built by the page from the form (title and line of the language tab, English where empty).
- Saving or deleting a live release shows in the apps within seconds (the public list is cached and cleared on every save).

## 8. Partner Apps

Page **Partner Apps** (Convoy Admin > Content): the apps main contractors ask our drivers to use. Not tied to a company. Every signed-in
OS user can read the list (the trip form's **Which App**); only Convoy Admin adds, edits and deletes (`403` otherwise).

| Action | Call |
| --- | --- |
| List (by name) | `GET /partner_apps` (`?active=true` for the trip form's pick list) |
| Add | `POST /partner_apps { partner_app: { name, android_package, ios_app_id, ios_url_scheme, active } }` → **201** |
| Edit | `PATCH /partner_apps/:id` → **200** |
| Delete | `DELETE /partner_apps/:id` → **204**; `422` "1 trip still uses this app. Switch it off instead, or change those trips first" while a trip that is not deleted uses it. Deleted trips never block it |

Partner app: `{ id, name, android_package ("sg.eastern.driver"), ios_app_id ("1590012345", a leading "id" is dropped), ios_url_scheme ("easterndriver://" or null), active }`.
Optional: `android_package` / `ios_app_id` (one of the two is needed), `ios_url_scheme` (empty or `null` = none).
Prototype `{id, name, android, ios}` = `{ id, name, android_package, ios_app_id }`.
`422`: "Name is already on the list" (any case); "Enter the Android package id or the Apple App Store id" (one of the two is needed);
package id "looks wrong, e.g. com.grab.driver"; App Store id is the number in the store link. An app with `active: false` stays on trips
that already use it but cannot be picked for a trip (`422` "Partner app is switched off").

## 9. Regions

Convoy Admin only (Platform > Regions). Singapore, Taiwan, Malaysia, Thailand and Hong Kong, each with the **Open** switch and
the count of driver accounts and companies in it. An open region can be picked on the Driver app's Select Your Region screen;
a closed one shows "Coming soon" and refuses log-in and sign-up codes. Singapore is open by default; at least one stays open.
`GET /countries` (Company Settings) is the same table: its `live` is the region's `open`.

| Screen | Call | Result |
| --- | --- | --- |
| Page opens | `GET /regions` | `{ data: [ { code, name, open, currency, phone_prefix, drivers, companies, changed_by, changed_at } ], meta: { count, last_change } }`, fixed order SG, TW, MY, TH, HK. `drivers` = every driver account in the region, `companies` = every company. `meta.last_change` = `{ region, by, at }` of the latest switch, or `null` before any ("Singapore only (default)") |
| Open switch | `PATCH /regions/:code { open: true \| false }` (code any case) | `{ data: region, meta: { last_change } }`; the page shows "{Region} is open for sign-ups" / "{Region} shows as Coming Soon" |

`422` `code: "last_open"`, message "Keep at least one region open" (closing the only open region). `404` unknown code, `403` for
anyone but Convoy Admin. Switching to the state it already has changes nothing (no new "last change").

## 10. Sign-ups

Convoy Admin only (Platform > Sign-ups, V5-A4): two tabs, **Drivers** and **Transport Companies**, one search box each.
Tab labels: `meta.counts { drivers, companies }` of `GET /driver_accounts` (totals, not filtered).

### 10.1 Drivers

| Screen | Call | Result |
| --- | --- | --- |
| Tab opens / search | `GET /driver_accounts?q=&page=` | Newest sign-up first. `q` matches name, mobile (digits; spaces and `+` ignored, 3+ digits), email, or the name of a connected company. `{ data: [account], meta: { page, limit, count, pages, counts: { drivers, companies } } }` |
| Edit details → Save Changes | `PATCH /driver_accounts/:id { driver_account: { name, phone, email, country } }` | `{ data: account }`, flash "Driver details saved" |
| Suspend → Suspend | `POST /driver_accounts/:id/suspend { reason }` | `{ data: account }`, flash "{name} is suspended" |
| Lift Suspension | `POST /driver_accounts/:id/lift` | `{ data: account }`, flash "{name} can log in again" (no confirm, as the prototype) |
| Delete account → Delete Account | `DELETE /driver_accounts/:id` | **204**, flash "Driver account deleted" |
| One account | `GET /driver_accounts/:id` | `{ data: account }` |

Account:

```json
{ "id": 12, "name": "Kelvin Ong", "preferred_name": null, "phone": "+6593775502", "phone_display": "+65 9377 5502",
  "email": "kelvin.ong88@gmail.com", "country": "SG", "region": { "code": "SG", "name": "Singapore" },
  "signed_up_at": "2026-11-08T10:02:00+08:00", "last_sign_in_at": "2026-12-18T07:41:00+08:00",
  "status": "active", "suspension": null, "deletion_on": null, "connected_count": 2,
  "connections": [
    { "key": "driver-41", "company": { "id": 1, "name": "SimpleDrive" }, "operator": null, "status": "active", "since": "2026-11-09T09:00:00+08:00" },
    { "key": "operator_driver-7", "company": { "id": 1, "name": "SimpleDrive" }, "operator": "Hup Seng", "status": "pending", "since": "2026-12-17T10:00:00+08:00" } ] }
```

- `status`: `active` | `suspended`; `suspension`: `{ reason, at, by }` while suspended (row "Suspended: {reason}", opacity .75), else `null`.
- `connections`: every company record of the person that is a connection: `active` (since = joined), `pending` (an
  invitation; since = invited), `ended` (left the company; since = left). Declined and deleted records are left out. Sorted
  Active, Pending, Ended, then company name. `operator` = the managed operator's name for an operator driver, else `null`.
  Chip tooltip "{Status} since {date}".
- `connected_count`: connections not ended ("N companies"; 0 = "Not connected").
- `deletion_on`: the date the driver's own Delete Account (30-day grace) removes it, else `null` (no badge in the prototype).

**Edit details**: `name` and `phone` required (`422` "Enter the driver's name" / "Enter a valid mobile number", phone with
`+` and the dial code; spaces are fine). `email` optional (`""` clears). `country` = any region code, open or not (`GET /regions`).
A new mobile must be free: `422` "That number is already used for another Driver account" / "{Company} already has another
driver with that number. Ask them to change it first". The companies' pending and active records take the new number (as when
the driver changes it in the app; past companies keep the old one). A new mobile or email shows as **not verified** until the
driver uses it. Only send what changed, or all four.

**Suspend**: `reason` required (`422 reason_required` "Give a reason", `fields` names `reason`; ≤ 300). `422 already_suspended` / `not_suspended` on a
second Suspend / Lift. While suspended the driver is signed out everywhere, cannot sign in (`403 suspended` in the app), and
cannot be **given** new work by any company (`422`, below); companies see `account_suspended: true` on the driver
(Drivers and Operator Drivers rows, Driver Details: show **Suspended by Convoy**). Work given before the suspension stays.

**Delete account**: at once (no 30-day grace). The person leaves every company first (active → Past Drivers, pending
invitations → declined), is signed out everywhere, then the account, profile, licences, photos and their audit rows are
removed. Each company keeps its own driver record and trip history under the driver's name. Cannot be undone.

New work refused for a suspended driver (`422`, the message names the driver or the field): default driver of a bus
(`details.driver` "Driver is suspended by Convoy and cannot be given trips"), Replacement driver (own or operator driver),
putting an operator driver on a bus, Plan draft **Change driver**.

### 10.2 Transport Companies

`GET /companies?sort=newest&q=` (the § 1 list; `q` = name, code, UEN, ops email, Super Admin name / email). Per row:

| Field | Shown |
| --- | --- |
| `uen` | "UEN 201912345K", `null` → "No UEN yet" |
| `country` | Region name (`GET /regions`) |
| `admin { name, email, mobile }` | Contact line "name · email · mobile" (the Super Admin) |
| `created_at` | "Signed up {date}" |
| `usage` | `new` → **New**, `using` → **Using Convoy** (`activated_at` = when its first run ended; set once), `suspended` → **Suspended** (`status`) |
| `fleet_size` | "N vehicles": own vehicles, not deleted (operator buses left out) |
| `drivers_connected` | "N drivers connected": Driver accounts with a pending or active record (own or operator driver), each person once |

A row opens Transport Companies (§ 1).

## 11. MOE School Calendar

Convoy Admin only (V8-C4). The built-in MOE School Calendar every company sees first in Settings > Calendars
([settings.md § 4.1](settings.md#41-tabs-get-calendars)): its School Terms and its holidays. Add a new year when MOE
announces it (its four terms + its holidays); every company's trips (and Set Up School Bus, and new copies) use the
change at once. The runs of each company whose trips or schools follow it re-sync in the background.

| Screen | Call | Result |
| --- | --- | --- |
| Page opens / year picked | `GET /admin/calendars/moe/days?year=2028` | `{ data: <calendar> }`, the same shape as `GET /calendars/:id`: `terms` (every year), `years_known`, `days` touching the year (no `year` = every day) |
| Add a term | `POST /admin/calendars/moe/days { calendar_day: { kind: "term", label: "Term 1", starts_on, ends_on } }` | `201 { data: <day> }` |
| Add a holiday / no school day | `POST /admin/calendars/moe/days { calendar_day: { kind: "hol" \| "ns", label, starts_on, ends_on } }` (`ends_on` empty = one day) | `201 { data: <day> }` |
| Early Dismissal / Late Arrival | `kind: "early" \| "late"` + `usual_time`, `new_time` ("HH:MM") | `201 { data: <day> }` |
| Edit | `PATCH /admin/calendars/moe/days/:id { calendar_day: { ... } }` | `{ data: <day> }` |
| Remove | `DELETE /admin/calendars/moe/days/:id` | `204` |

Day: `{ id, calendar_id, kind, kind_name ("School Term", "School Holiday"...), starts_on, ends_on, label, usual_time, new_time, time_change, ... }`.
`422`: a term without a name ("Enter the term's name, for example Term 1"); a term over another term ("Term 1 already covers
these dates. Change the dates"); `ends_on` before `starts_on`. Set Up School Bus offers a year only when it has four terms.
`403` for anyone but Convoy Admin.
