# Clients — API Guide

The Clients menu (rail icon `corporate_fare`): **Managed Clients** (list and the client record page) and **Connected
Clients** (Coming Soon). This file also covers the **Client Portal sign-in** (§ 5), since client users are added here.
What is not built yet is listed in [§ 7](#7-not-built-yet).

Conventions (sign-in, errors, paging, files, background reads) are in [README.md](../README.md).
All paths below start with `/api/v1`. Any company user can add and change clients (the trip form adds them too);
a Convoy Admin can only read.

## Contents

1. [Managed Clients](#1-managed-clients)
2. [Sites, customers, vehicles and pick-up points](#2-sites-customers-vehicles-and-pick-up-points)
3. [Client Users](#3-client-users) (3.1 Staff Riders, 3.2 Staff Access)
4. [Values reference](#4-values-reference)
5. [Client Portal sign-in](#5-client-portal-sign-in)
6. [Changes to existing endpoints (02/11/2026)](#6-changes-to-existing-endpoints-02112026)
7. [Not built yet](#7-not-built-yet)

---

## 1. Managed Clients

### 1.1 List: `GET /clients`

| Param | Description |
| --- | --- |
| `q[name_i_cont]` | Search by name (also `q[code_eq]`, `q[kind_eq]`, `q[email_i_cont]`, `q[uen_i_cont]`) |
| `page`, `limit` | Paging |

Row: `id, code, kind, name, uen, contact_name, phone, email, billing_address, on_time_allowance`.
Badges: `kind` `individual` → "Individual", `transport_company` → "Main Contractor".

### 1.2 Add / Edit Details

Add: `POST /clients`. Edit: `PATCH /clients/:id`.

```json
{ "client": { "kind": "company", "name": "St. Stephen's School", "uen": "T08GB0047K", "contact_name": "Mrs Lee",
              "billing_address": "20 Siglap View", "phone": "+65 6241 1243", "email": "transport@ststephens.edu.sg",
              "school_id": 3, "school_calendar_id": 7 } }
```

- `kind`: `company`, `individual` (name label "Full Name"; no UEN / contact), `transport_company` (Main Contractor).
- `uen` is upper-cased; `422` "UEN looks wrong. Examples: 53012345A, 201912345K, T09LL1234A".
- **Name already used** (company and transport company; capitals and spaces at the ends ignored): `422` code
  `client_exists`, field `name`, `details.client { id, code, name }` = the client that is there. Create: "Bright Steps
  (CL00006) is already one of your clients, so it was not added again. Use this client, or enter a different name." (offer
  **Use This Client** and keep the form). Rename: "… so the name was not changed. Enter a different name."
- An individual needs a phone or an email (field `phone`). Individuals may share a name (the name stays unique among the other kinds). The
  Convoy App makes one **Individual** per person who books personally (named after them, their mobile / email); its bookings
  are paid in the app (`payer: "self"`).
- **This Client Is a School** (only `company`, shown when School Bus has schools): `school_id` links the school to this client
  (`null` / empty unlinks it). `422` "<school> is already linked to <client>. Pick another school" (field `school_id`).
- **School Calendar** (only with a school): `school_calendar_id`, a calendar with `kind: school` (`422` "Pick a school calendar from the list", field `school_calendar_id`).
  It is the school's calendar: its holidays stop the school's buses (they re-sync in the background).
- Changing `kind` away from `company` unlinks the school.
- **Managed Operator** (V7-G1, only `transport_company`): `operator_id` = our Managed Operator record of this company
  (`GET /operators`), which receives the commission we pay it when its End Customer is billed and holds its payment
  details (Operator Payments). `null` unlinks. `422` [`operator`] "is only for a transport company client (it receives
  the commission)" / "must be a named operator on file". The record page and the list answer `operator_id`; the record
  page also `operator { id, name }`.
- Work email domains are **not** client fields any more: the **Staff Access** card holds them (§ 3.2). An `email_domains`
  sent here is ignored.
- Response: the record (§ 1.3), `201` when added.

### 1.3 Record page: `GET /clients/:id`

The row fields plus `school { id, name }`, `school_calendar { id, name }`, `sites`, `end_customers`, `pickup_points`
(§ 2). Details card: Client Is, Client Code (`code`), UEN, Contact Person, Phone, Email, Billing Address, School, School Calendar
(show only those with a value).

**On-Time Allowance** (−1 / +1, 0–15 minutes): `PATCH /clients/:id { client: { on_time_allowance: 4 } }`. Text: "Within 4 min".

<a id="cancellation-policy"></a>**Cancellation Policy card** (V3 F1): `cancellation_policy: { own, text }` on the record → badge
Company Policy (`own: false`) / Own Policy, the sentence, **Edit**. The dialog has Company Policy / Own Policy at the top and
the same tiers as the company policy ([trips § Cancellations](trips.md#cancellations-v3-f1)):

| Action | Call |
| --- | --- |
| Open | `GET /clients/:id/cancellation_policy` → `{ own, source, text, tiers, company_text, gst_on, gst_note }` (`own: false`: `tiers` are the company's, read only; `company_text` = the company sentence) |
| Own Policy | `PATCH /clients/:id/cancellation_policy` `{ "own": true, "tiers": [{ "when": "hours", "hours": 24, "fee": "pct", "value": 25 }, { "when": "day", "fee": "pct", "value": 50 }] }` |
| Company Policy | `PATCH /clients/:id/cancellation_policy` `{ "own": false }` (its own tiers are removed) |

Same 422 messages as the company policy. Existing bookings keep the policy they were made under.

<a id="payment-card"></a>**Payment card** (V3 F2): `payment: { timing, timing_label, terms_days, text, pay_day, pay_day_text }` on the record →
"When They Pay: `timing_label`", the sentence `text` and a **Billing Details** button (Finance › Client Invoices › Billing
Details, `GET /finance/billing/:client_id`, [finance § 2.3](finance.md#23-billing-details)). `pay_day_text` ("Usually pays on the 15th
of the following month", V8-B6) goes under it when set. When They Pay always has one of three choices (no Default).

### 1.4 Delete Client: `DELETE /clients/:id`

`204`, the client is removed from the list and pickers; past trips keep its name. Refused (`422`) while the client
has trips still running (not deleted, last date not passed) or open bookings (waiting or approved):
"Google has 2 trips still running and 1 open booking. End or delete them first".

## 2. Sites, customers, vehicles and pick-up points

### 2.1 Sites

| Action | Call |
| --- | --- |
| List (also in the record) | `GET /clients/:client_id/sites` |
| Add Site | `POST /clients/:client_id/sites { client_site: { name, address, lat, lng } }` |
| Edit Site (dialog) | `PATCH /clients/:client_id/sites/:id` |
| Remove | `DELETE /clients/:client_id/sites/:id` |

The address and pin come from OneMap on the front end (search the typed address or postal code, send `address`, `lat`, `lng`;
no pin found → send the typed text only: "No pin found; stops are matched by name").

Site: `{ id, client_id, client_end_customer_id, name, address, lat, lng, school { id, name }, own_billing, billing_name, billing_uen, billing_address,
billing_contacts [{ id, name, email, send_as, attention }], shuttle_trips_count, created_at }`.
Row text: "Billed to <billing_name> | UEN <billing_uen>" when `own_billing`, else "Billed to <client name>";
sub line "On 2 shuttle trips" (`shuttle_trips_count`), else "Pin set" / "No pin".

Edit Site body:

```json
{ "client_site": { "school_id": 4, "own_billing": true, "billing_name": "Bright Steps (Punggol) Pte Ltd",
                   "billing_uen": "201912345K", "billing_address": "1 Punggol Field",
                   "billing_contacts": [ { "name": "Accounts", "email": "ap@bs.sg", "send_as": "to", "attention": false },
                                         { "name": "Mr Lim", "email": "", "send_as": "to", "attention": true } ] } }
```

- **This Site Is a School**: `school_id` (or `null`). One school per client or site: `422` "<school> is already linked to <client>. Pick another school, or unlink it there first" (field `school_id`).
- **Billed as its own legal entity**: `own_billing: true` needs `billing_name`. `own_billing: false` clears the billing fields and people.
- **Send Invoices To**: send the whole list (up to 6, empty rows are dropped). Each person needs an email unless ticked under
  Attention; an Attention person needs a name; when anyone has an email, at least one must be `to`
  (`422` "Set at least one person to To, not only CC, so the invoice has someone to go to", field `billing_contacts`).
- Remove is refused while a trip (not deleted) is for the site or has a stop marked as the site:
  "HQ is on 2 shuttle trips, so it cannot be deleted. Unmark it in Stop Details first".
- `422` "<name> is already a site of this client. Enter a different site name" (any case, field `name`).

**Customer sites (V4-B3).** A site can belong to a main contractor's customer: send `client_end_customer_id` (one of this client's
customers, else `422`) on Add / Edit Site; the trip form's "Add as a Site of [customer]" sends it. `GET /clients/:client_id/sites`
filters with `end_customer_id=<customer id>` (that customer's sites) or `end_customer_id=none` (the client's own sites); without it
every site comes back. Trip form: when we are the sub-contractor and the Service For customer is picked, list
`?end_customer_id=<customer>` (label **Customer Site**), else `?end_customer_id=none`.

### 2.2 Their Customers (Main Contractor)

End Customers (V7-R2): each one is a client record of ours with a main contractor (`managed: false` until **Add as Client**). Only a **Transport Company** client has End Customers (`422` `main_contractor` "must be a transport company client" otherwise).

`GET /clients/:client_id/end_customers` → `{ data: [{ id, client_id, name, managed, created_at }] }` by name. `client_id` = the main contractor; `managed: true` = it is also in Managed Clients (it can be billed, V7-G1). `id` is what `PATCH` / `DELETE` / `add_as_client`, `client_end_customer_id` on trips / bookings / contacts / sites and `?end_customer_id=` take.
`POST /clients/:client_id/end_customers { client_end_customer: { name } }` (**201**), `PATCH /clients/:client_id/end_customers/:id { client_end_customer: { name } }` (**200**, renames; the same name check). Same name on this list (capitals and spaces at the ends ignored; two transport companies may both serve "NUS", and an End Customer may share a Managed Client's name): `422` code `end_customer_exists`, field `name`, `details.end_customer { id, name }` + `details.client { id, name }`, "NUS is already one of ABC Transport's End Customers. Nothing was added." (rename: "… The name was not changed.").

`DELETE /clients/:client_id/end_customers/:id` → **204**: deleted when nothing uses it (its contacts go, its sites lose the tag); hidden from the list but kept when trips or bookings use it (they keep showing it). `422` `managed` "<name> is a Managed Client. Delete it in Managed Clients instead".

**Add as Client:** `POST /clients/:client_id/end_customers/:id/add_as_client` → **200** `{ data: <End Customer row> }` with `managed: true`.
- No Managed Client has that name: the row itself becomes a Managed Client (same `id`; it now shows in `GET /clients` too and stays on this list).
- A Managed Client of that name exists with no main contractor: **merged** into it. The returned `id` is that client's: replace the old id in the form. Its trips, bookings, contacts and sites move to it.
- That Managed Client is already another transport company's End Customer: `422` `end_customer_elsewhere` "<name> is already a Managed Client as an End Customer of <company>. Rename one of them first".
- Already managed: `422` "<name> is already a Managed Client. Reload the list".

`GET /clients` (and every client picker: rate cards, Live Ops clients) lists Managed Clients only; an End Customer that is not managed answers `404` on `/clients/:id` and its nested pages. A trip or booking can't use one as its client (`422` `client` "<name> is not in Managed Clients. Add it as a client first").

### 2.3 Bookable Vehicles: `PUT /clients/:id/bookable_vehicle_types`

`{ "vehicle_type_ids": [3, 5] }`; `[]` = **All Vehicle Types**. Only types the company offers (`422` "Pick vehicle types you offer").
Response: the record; `bookable_vehicle_type_ids` (`[]` = all). Pills: "All Vehicle Types" + one per offered type (`GET /vehicle_types`).
Text: none picked → "The client sees every vehicle type you offer…", some → "The client books only these in the Client Portal…".

### 2.4 Saved Pick-up Points

`POST /clients/:client_id/pickup_points { client_pickup_point: { name, address, postal_code, lat, lng, note } }`,
`PATCH /clients/:client_id/pickup_points/:id` (same body, **200** with the point; `422` when the name is used by another point of the client, or `lat` / `lng` are out of range), `DELETE /clients/:client_id/pickup_points/:id`. Each point has `created_by { id, name }` and `created_at`:
"Added by Rachel Tan on 2 Nov 2026"; `note` → "Note for the driver: …".
`created_by` is `null` for a point a booking admin saved in the Convoy App (the client user is not shown yet): show
"Added on <date>".

### 2.5 Contacts (V4-B3)

The **Contacts** card of a Managed Client (before Saved Pick-up Points): the client's people and, for a main contractor, the
contacts of each of their customers. The trip form's Main Contractor Contact / Requestor / Point of Contact pickers read the same list.

| Action | Call |
| --- | --- |
| List | `GET /clients/:client_id/contacts` (all), `?end_customer_id=<customer id>` (that customer's), `?end_customer_id=none` (the client's own) |
| Add | `POST /clients/:client_id/contacts { client_contact: { name, role, phone, email, client_end_customer_id } }` → **201** |
| Edit | `PATCH /clients/:client_id/contacts/:id` → **200** |
| Delete | `DELETE /clients/:client_id/contacts/:id` → **204** (kept for history, gone from the list) |

Contact: `{ id, client_id, client_end_customer_id (null = a person of the client), name, role, phone (E.164, "+6563456789"), phone_display ("+65 6345 6789"), email, created_at }`
by name. `phone` is read as a Singapore number unless it starts with `+` and another country code; show the flag and dialling code from it.
`422`: name needed, "Phone +12 is not a valid mobile number", email "looks wrong", "Client end customer is not a customer of this client".
Same company only (`404` for another company's client). Convoy Admin can read, not change (`403`). Any company user may add and edit.

The trip form copies the picked contact into the trip's own text fields (changing a contact later does not rewrite old trips). To save a
typed contact, see [trips.md § Contacts and partner app on the trip](trips.md#contacts-and-partner-app-on-the-trip-v4-b3).

## 3. Client Users

People at the client who sign in to the Client Portal. The same email can be a user of several clients (one Portal
account, an account picker at sign-in).

| Action | Call |
| --- | --- |
| List | `GET /clients/:client_id/users` |
| Add User | `POST /clients/:client_id/users { client_user: { name, title, email, role, site_ids: [] } }` |
| Edit (dialog: title, role, site access) | `PATCH /clients/:client_id/users/:id { client_user: { title, role, site_ids: [] } }` |
| Remove | `DELETE /clients/:client_id/users/:id` (confirm "Remove <name>?") |
| Role select, Role Permissions window | `GET /client_users/roles` |

User: `{ id, client_id, name, title, email, role, role_label, wide, sites [{ id, name }], team { id, name }, manager { id, name },
created_by { id, name, in_portal }, created_at, portal { password_set, last_sign_in_at } }`. Sub line: "Added <created_at> by
<created_by.name>" (`in_portal: true`: added by a client user in the Client Portal → "… in the Client Portal"); sites text:
`wide` or no sites → "All sites", else the site names. `team` / `manager` (or `null`) are set by the client in the Client
Portal (Settings › Users), shown read-only here. The list's Users column: `users_count` on `GET /clients`.

- **Site Access**: `wide` roles (Super Admin, Admin, Finance Admin) cover every site: hide the pills, `site_ids` is ignored.
  Site roles need at least one site when the client has sites (`422` "Pick at least one site for a Site Admin").
  Hint: no sites → "This client has no sites, so access covers everything".
- On edit, leave `site_ids` out to keep the sites. Name and email are not changed after adding.
- `422` (each with `fields`): "<email> is already a user of this client. Edit that user, or enter a different email",
  "<email> belongs to a Convoy OS user of your company. Enter a different email", "<client> needs at least one Super Admin…" /
  "<name> is the only Super Admin of <client>…" (changing / removing the last one), "Some sites are not sites of <client>. Pick the sites again".
- After adding: "They sign in to the Client Portal with this email, get a one-time code the first time and set their own password."

### 3.1 Staff Riders (Convoy App): `GET /clients/:client_id/riders`

People the Convoy App matched to the client's **Live** Staff Access domains (§ 3.2; a verified work email on one of them).
A row is an invitation: the person taps Accept / Not Me in the app; nobody is linked without it. **No HTML screen exists
yet** (see § 7); these two calls are ready for one.

| Action | Call |
| --- | --- |
| List (newest first, paged like other lists) | `GET /clients/:client_id/riders` |
| Remove (ends the link in the app at once; confirm "Remove <name> from <client>'s staff shuttle?") | `DELETE /clients/:client_id/riders/:id` → `204` |

Rider: `{ id, client_id, name, matched_email, status, responded_at, created_at }`; `status` is `invited` (not answered),
`accepted`, `declined` (Not Me), `removed` or `ended` (the domain stopped being Live: hidden in the app at once, invited
again if the domain is Live again). A rider who also has a verified work email on another Live domain of the client
keeps the link; `matched_email` changes to it. A removed rider stays in the list as history and is **not invited again** by the
same domain. `422` "This rider is already removed". Removing a **client user** (§ 3) also ends that person's booking link
in the app (a teacher found by their work email); no extra call.

### 3.1a Access requests from the Convoy App: `GET /access_requests`

People who made a Convoy App account with a work email that links nothing yet and tapped **Request Access**. The request
reaches **every** transport company with a client holding that domain on Staff Access (any status except declined).
**No HTML screen exists yet**; the list is ready for one (read only, paged, newest first; `?client_id=` filters).

```json
{ "id": 7, "name": "Jason Lee", "email": "jason.lee@marinabaysands.com", "domain": "marinabaysands.com",
  "company_name": "Marina Bay Sands", "message": "I take the evening shuttle.", "created_at": "2026-11-28T09:00:00+08:00",
  "client": { "id": 14, "name": "Marina Bay Sands" } }
```

### 3.2 Staff Access (Convoy App staff shuttle domains)

Card on a client record, after On-Time Allowance. **Show it only for `company` clients when the company has the Corporate
Shuttle add-on** (`company.addons.corporate_shuttle`; `meta.available` / `meta.reason` of the list say the same). Staff with
an email at a **Live** domain see this client's shuttles in the Convoy App (after a code to that email). Three gates: Convoy
switches Corporate Shuttle on, the client's contact confirms from an email sent to their address at that domain, then
Convoy Admin approves ([convoy-admin § 1.1](convoy-admin.md#11-staff-access-requests)).

| Action | Call |
| --- | --- |
| List (newest first) | `GET /clients/:client_id/email_domains` → `{ data: [row], meta: { available, reason } }`; `reason`: `null`, `corporate_shuttle_off`, `not_company_client` |
| Add Domain › **Send Confirmation** | `POST /clients/:client_id/email_domains { email_domain: { domain, contact_name, contact_email } }` → `201 { data: row }`; flash "Confirmation sent to <contact_email>" |
| **Resend** (only `can_resend`) | `POST /clients/:client_id/email_domains/:id/resend` → `{ data: row }`; flash "Confirmation sent again to <contact_email>". A new link goes out; the old link stops working |
| **Remove** (bin, any status) | `DELETE /clients/:client_id/email_domains/:id` → `204`. Confirm first: "Stop showing <client>’s shuttles to @<domain>? Staff who linked by this domain lose the shuttles in the Convoy App." Flash "@<domain> removed" |

Row:

```json
{ "id": 4, "client_id": 12, "domain": "google.com", "status": "sent", "status_label": "Waiting for the client to confirm",
  "contact_name": "Grace Lim", "contact_email": "grace.lim@google.com", "sent_at": "2026-11-30T09:00:00+08:00", "sent_by": "SimpleDrive Ops",
  "confirmed_at": null, "decided_at": null, "decided_by": null, "reason": null, "can_resend": true }
```

| `status` | Badge (`status_label`) | Line under the domain |
| --- | --- | --- |
| `sent` | Waiting for the client to confirm (orange) | "Email sent to <contact_email> on <sent_at>" + Resend |
| `confirmed` | Waiting for Convoy to approve (blue) | "Confirmed by <contact_name> on <confirmed_at>" |
| `live` | Live (green) | "Live since <decided_at>" |
| `declined` | Declined (red) | "Declined by Convoy: <reason>"; when the client's contact said no, `decided_by` = the contact and `reason` = "Client said this is not right" |

- **Who Can See the Shuttles**: "Anyone With These Email Domains" is the only choice; "Only People on a Staff List" is shown
  disabled ("A staff list comes later"). Nothing to send.
- `422` (one message at a time, as the HTML): "Enter the email domain, for example google.com" · "Personal email providers
  cannot be a company domain" · "Enter the contact person at the client who confirms it" · "The contact must have an email at
  <domain>, so only someone inside the company can confirm" · "<domain> is already on a client of yours" (any client of the
  company, unless declined; other transport companies may hold the same domain) · "Corporate Shuttle is not enabled for this
  company" · "Staff Access is only for company clients" · "Only a domain waiting for the client to confirm can be sent again".
  `domain` may start with `@` and any case: it is saved as `google.com`.
- Convoy Admin: list only (`403` on changes). Remove works even with Corporate Shuttle off.
- **Staging only**: Send Confirmation and Resend also return `dev_confirm_url` (the link in the email; staging mail only
  reaches test domains). Open it to try the client's side.

**The email and the confirmation page** (no FE work): the contact gets "<company> wants to show its shuttles to everyone with
an email at <domain> in the Convoy App. Confirm?" with a link to a small page the **API renders**
(`GET /domain_confirmations/:token`, on the API host). The page has **Confirm** (→ `confirmed`) and **This Is Not Right**
(→ `declined`). The link works once, for 7 days; an expired link asks the contact to have the company resend it.
Opening the page changes nothing.

## 4. Values reference

Client Portal roles (`GET /client_users/roles`):

| `role` | Label | Line | Sites |
| --- | --- | --- | --- |
| `super` | Super Admin | Everything, every site | Every site |
| `adm` | Admin | Everything except removing a Super Admin | Every site |
| `fin` | Finance Admin | Bookings, invoices and billing, every site | Every site |
| `ssa` | Site Super Admin | Runs their sites: people, bookings, approvals | Picked sites |
| `sa` | Site Admin | Like Site Super Admin, cannot remove one | Picked sites |
| `sfin` | Site Finance | Bookings, invoices and billing for their sites | Picked sites |
| `member` | Member | Books trips for their sites | Picked sites |

The feature rows of the Role Permissions window (what each role may do in the Portal) are fixed text on the front end
(`ROLE_FEAT` in the prototype's `logic/app-feed.js`). Client `kind`: `company`, `individual`, `transport_company`.

## 5. Client Portal sign-in

Moved to the Client Portal documents: [client-portal/auth.md](../client-portal/auth.md) (sign-in, account picker, session).
Client users added here (§ 3) sign in there.

## 6. Changes to existing endpoints (02/11/2026)

| Endpoint | Before | Now |
| --- | --- | --- |
| `POST` / `PATCH /clients` | Saved any UEN | UEN checked (`422`); new fields `school_id`, `school_calendar_id` |
| `GET /clients/:id` | Sites, customers, points | Also `school`, `school_calendar`, `bookable_vehicle_type_ids`; sites have school / billing fields; points have `created_by` |
| `POST` / `PATCH /clients/:client_id/sites` | name, address, pin | Also school and billing (§ 2.1); `DELETE` refused while trips use the site |
| `POST /clients/:client_id/end_customers` | Case-sensitive duplicate check | Any case: `end_customer_exists` |
| `GET /clients` | Client fields | Also `users_count` |
| `DELETE /clients/:id` | Always deleted | Refused while trips run or bookings are open |

## 7. Not built yet

- Connected Clients (Coming Soon in the prototype).
- A Staff Riders screen in the OS HTML (the API of § 3.1 is ready; the prototype has none).
- Everything inside the Client Portal after sign-in (bookings, approvals, invoices, live map) and managing users from the Portal.
- Real email sending (the sign-in code is only shown on dev / staging, see § 5).
- Portal API after sign-in (no Portal data endpoints yet besides the session).
