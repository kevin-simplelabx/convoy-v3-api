# Driver app — Account: profile, licences, company, vehicle

Account tab: the profile card and Career Metrics, Personal Details, Complete My Profile, Email (and password),
Driving Credentials, Transport Company, Contact Operations, Company Links, My Vehicle Today.
Conventions: [README.md](README.md). Paths start with `/api/v1`. Files are sent as `multipart/form-data`.

The profile belongs to the driver and travels with them between companies. Every company they work for (active
membership) gets a copy each time it changes (Drivers › View Details in Convoy OS); a company they left keeps the copy as
it was when they left.

## Contents

1. [Profile](#1-the-profile-get-driverprofile)
2. [Personal Details](#2-personal-details-patch-driverprofile)
3. [Email and password](#3-email-and-password-patch-driverprofileemail)
4. [Driving Credentials](#4-driving-credentials)
5. [Transport Company, Contact Operations, Company Links](#5-transport-company-get-drivercompany)
6. [My Vehicle Today](#6-my-vehicle-today)
7. [Values reference](#7-values-reference)

---

## 1. The profile: `GET /driver/profile`

The Account card, Personal Details, Complete My Profile and the Driving Credentials list in one answer:

```json
{ "data": {
  "id": 1, "phone": "+6592104100", "phone_display": "+65 9210 4100", "phone_verified": true,
  "name": "Eric Pang", "preferred_name": "Ric", "email": "eric.pang@gmail.com", "password_set": true,
  "photo": { "url": "/api/v1/downloads/...", "thumb_url": "/api/v1/downloads/...", "name": "drv-2.png", "size": 48211, "content_type": "image/png" },
  "date_of_birth": "1979-06-21", "nationality": "Singaporean", "residential_status": "Citizen",
  "id_label": "NRIC", "id_number": "S****345D",
  "address": "Blk 120 Jurong West St 52 #03-150", "postal_code": "640120",
  "full_address": "Blk 120 Jurong West St 52 #03-150, Singapore 640120",
  "singpass": { "verified": true, "verified_at": "2026-10-03T10:00:00+08:00",
                "fields": ["name", "id_number", "date_of_birth", "nationality", "residential_status", "address", "postal_code"] },
  "completeness": { "done": 7, "total": 7, "required_done": true, "items": [
    { "key": "phone", "done": true, "required": false }, { "key": "personal_details", "done": true, "required": true },
    { "key": "email_password", "done": true, "required": false }, { "key": "driving_licence", "done": true, "required": false },
    { "key": "vocational_licence", "done": true, "required": false }, { "key": "photo", "done": true, "required": false },
    { "key": "address", "done": true, "required": false } ] },
  "licences": [ { "id": 1, "kind": "dl", "name": "Driving Licence", "classes": "Class 3, 4", "...": "see § 4" } ],
  "metrics": { "this_company": { "trips": 1284, "hours": 1530.5, "km": 31250.2 },
               "all_time": { "trips": 3594, "hours": 4210.0, "km": 88010.7 } }
} }
```

- `id_number` is always masked; the full number is never sent to the app.
- `singpass.fields`: the details verified with Singpass. Show them with the lock and "Verified with Singpass on
  `verified_at`"; they cannot be changed in the app. **Update with Singpass is not available yet** (no Myinfo link): hide
  the button or show it disabled.
- Complete My Profile = the "You are in!" checklist (`completeness.items`, in this order): Verify Phone Number, Add Personal
  Details (name **and** date of birth; the only `required: true` item: tag "Required", the others "Recommended"), Add
  Email/Password, Add Driving License, Add Vocational License, Add Profile Photo, Add Residential Address (`address` filled
  in). A licence is done once it was captured ([§ 4.4](#44-capture-a-licence-post-driverlicencescapture)); classes are not
  needed (a licence saved with classes through the edit form also counts). "`done` of `total` done"; hide the tag on done
  items. `required_done: true` once Personal Details is done: show "Later, go to my trips" from then on ("Add your personal
  details to start using Convoy." until then). Tapping an item: personal details / email / photo / address open their
  forms, the licences open the capture flow.
- Career Metrics: completed trips, hours driven and distance. **This Company** = the company picked for the sign-in
  (zeros when none), **All Time** = every company the driver works or worked for. A company record counts its runs from
  the day the driver joined to the day they left. Distance adds up only the runs recorded with GPS (the app sends
  positions on the trip): a run driven without GPS counts as a trip and in the hours, not in the distance.

## 2. Personal Details: `PATCH /driver/profile`

`{ profile: { name, date_of_birth, nationality, residential_status, id_number, address, postal_code, photo, remove_photo } }`
→ the profile (§ 1). Send only the fields that changed. `photo` is a file (crop it square in the app); `remove_photo: true`
removes it.

- `residential_status`: one of the values in § 7. `postal_code`: 6 digits. `date_of_birth`: `YYYY-MM-DD`, in the past.
- `id_number` (NRIC / FIN) can be added once; after that it is verified: `422` "Your NRIC / FIN is verified, so it cannot be
  changed here". The mobile number cannot be changed here.
- A field verified with Singpass: `422` "Full Name is verified with Singpass and cannot be changed here" (`details.<field>`).
  Sending the same value again is fine.
- Other errors: `422` with `details.<field>`, e.g. `details.postal_code` "Postal code must be 6 digits".

## 3. Email and password: `PATCH /driver/profile/email`

`{ email, password, password_confirmation, current_password }` → the profile. Lets the driver log in with
[`POST /driver/session/email`](auth.md#3-log-in-with-email-and-password-post-driversessionemail) when the SMS cannot
reach them (Complete My Profile step 2 "Set up your email/password", Account › Email).

- The first time `email` and `password` are needed and no `current_password`; to change them later `current_password` is:
  `422` "Your current password is not right". Later, `password` may be left out to change only the email. To change only
  the password use Change Password ([auth § 7.1](auth.md#71-change-password-patch-driverpassword)).
- Password rules ([auth § 11](auth.md#11-values-reference)): `422` `details.password` "Password needs at least 8
  characters", "Password needs an upper case letter, a number, and a special character" (what is missing);
  `details.password_confirmation`, `details.email` (taken or not an email).
- A new password here also logs the other phones out (as Change Password).
- **A new email must be verified with a code.** When the email is new the answer has `email_code: { expires_in }` (and
  `dev_code` on staging), `email_verified: false`, and a 6-digit code was emailed. Show the email OTP step ("We have sent you
  an OTP to your email. Check your inbox and spam folder.", Skip for now):

| Button | Call | Answer |
| --- | --- | --- |
| Six digits | `POST /driver/profile/email/verify { code }` | the profile with `email_verified: true` |
| Resend OTP (also later from Account, while `email_verified` is false) | `POST /driver/profile/email/code` | `{ email_masked, expires_in }` |

- Skipping leaves the email saved but not verified: email log-in works, but a new phone does not get Extra Verification
  ([auth § 4](auth.md#4-new-device-extra-verification)) until it is verified. A correct Forgot Password code also verifies it.
- `422` "This email is already verified"; "Add an email first".

## 4. Driving Credentials

| Button | Call |
| --- | --- |
| Tap a licence → Save | `PATCH /driver/licences/:id` |
| Add a Licence → Save | `POST /driver/licences` |
| Driving / Vocational Licence → Submit | `POST /driver/licences/capture` ([§ 4.4](#44-capture-a-licence-post-driverlicencescapture)) |
| Delete (in the licence sheet) | `DELETE /driver/licences/:id` → `204` |

The list is `licences` in [`GET /driver/profile`](#1-the-profile-get-driverprofile).

### 4.1 Add a licence: `POST /driver/licences`

`{ licence: { kind, name, classes, number, issued_on, expires_on, card_front, card_back } }` (cards are image files) →
`201` the licence:

```json
{ "data": { "id": 2, "kind": "vl", "name": "Vocational Licence", "classes": "BDVL", "number": "BD107919",
            "issued_on": null, "expires_on": "2027-01-02", "days_left": 60, "expiry_status": "due_soon",
            "card_front": { "url": "...", "thumb_url": "..." }, "card_back": null } }
```

- `kind`: `dl` (driving licence), `vl` (vocational licence, e.g. BDVL) or `other` (Class 4A, Omnibus…). One `dl` and one `vl`
  each: `422` `details.kind` "Kind is already on your list". `name` defaults to "Driving Licence" / "Vocational Licence";
  `other` needs a `name`.
- Badge from `expiry_status`: `valid`; `due_soon` (90 days or less, orange "Expires … · in `days_left` days");
  `urgent` (30 days or less, red); `expired` (red "Expired …"); `missing` (no expiry date: "Add the expiry date").

### 4.2 Update a licence: `PATCH /driver/licences/:id`

Same fields, plus `remove_card_front: true` / `remove_card_back: true`. → the licence. `404` for a licence that is not the
driver's.

### 4.3 Remove a licence: `DELETE /driver/licences/:id`

→ `204`.

### 4.4 Capture a licence: `POST /driver/licences/capture`

The capture flow for **Driving Licence** and **Vocational Licence** (intro → version → camera → preview → review → View);
other licences keep Add a Licence ([§ 4.1](#41-add-a-licence-post-driverlicences)).

`multipart/form-data`: `{ licence: { kind, card_version, card_front, card_back, expires_on } }` → the licence (§ 4.1 payload
plus `card_version`, `captured`, `captured_at`):

```json
{ "data": { "id": 2, "kind": "vl", "name": "Vocational Licence", "classes": null, "number": null, "expires_on": "2031-05-01",
            "card_version": "physical", "captured": true, "captured_at": "2026-11-30T14:05:00+08:00",
            "card_front": { "url": "...", "thumb_url": "..." }, "card_back": { "url": "...", "thumb_url": "..." },
            "days_left": 1613, "expiry_status": "valid" } }
```

- `kind`: `dl` or `vl` (else `422`). Sets the licence, or **replaces the photos** of the one already on the list (classes and
  number stay): "Submit New Driver License" / "Submit New Vocational License" call it again.
- `card_version`: `physical` (default; **both** `card_front` and `card_back`, `422` `details.card_back` "can't be blank") or
  `digital` (Singpass screenshot: one image in `card_front`, no back; only when the account's region is Singapore, else `422`
  `details.card_version`). Offer the version sheet in Singapore only, as the HTML does.
- `expires_on`: optional for `dl`; **required for `vl`** (`422` `details.expires_on` "can't be blank"). A `dl` without it has
  `expiry_status: "missing"`. When not sent on a new submission, the date already stored stays.
- Show the View screen from the licence in `GET /driver/profile` (`captured`, `card_version`, `card_front`, `card_back`,
  `expires_on`). `captured: false` (and no classes) = still "Add Driving License" on the checklist.
- The companies get the new list and expiry (their copy never has the photos).

**Preferred Name** (`preferred_name`, optional, up to 20 characters, trimmed; empty = `null`): sent in `PATCH /driver/profile` with the
other fields (Complete My Profile under Full Name, Personal Details). It is **never locked** by Singpass. The Drive greeting is
`preferred_name`, else `name`. More than 20 characters: `422` with `details.preferred_name`. Convoy OS shows it beside the full name.

## 5. Transport Company: `GET /driver/company`

Account › Transport Company, Contact Operations and Company Links, for the company picked for the sign-in
(`422` "Pick a company first" without one):

```json
{ "data": {
  "membership": { "key": "driver-4", "kind": "own", "status": "active", "company": { "name": "SimpleDrive", "...": "..." },
                  "joined_at": "2026-05-03T09:00:00+08:00", "...": "as in the session" },
  "uen": "201912345K", "vehicles_count": 48, "role": "Driver",
  "operations": { "phone": "+65 6222 1100", "hours": "Mon–Sat 05:30–20:00", "whatsapp": "+65 9222 1100",
                  "email": "ops@simpledrive.sg", "depot_address": "12 Tuas Avenue 8, Singapore 639226" },
  "links": [ { "id": 1, "title": "Depot map", "url": "https://simpledrive.sg/depot", "note": "Bays and the wash bay" } ]
} }
```

- **Name Shown to Customers** (read only): `membership.shown_to_customers` = `{ set, name, photo, set_by, set_at }`. `set: false` → "Not set",
  "Customers see the name and photo you shared". `set: true` → `name` ("Mr Ahmad") and "Set by `set_by` for its customers. Ask Operations to
  change it". It is this company's own value (a driver in two companies sees each company's own); the company changes it in Convoy OS.
  The same object is on every membership (`GET /driver/companies`, `GET /driver/companies/:key`).
- Card rows: company name + "Current", "UEN `uen` · `vehicles_count` vehicles"; Your Role = `role` (a managed driver:
  "Driver, Hup Seng"), "Since" `membership.joined_at`; Operations = `operations.phone` and `hours`; Company Links = the
  count of `links`. Any value may be null (the company has not filled it in): hide that row.
- Contact Operations: hotline `operations.phone`, WhatsApp `operations.whatsapp`, email, depot.
- Switch Company and Disconnect: [auth.md § 9–10](auth.md#9-switch-company-and-log-out).
- Employment History: [`GET /driver/companies`](auth.md#101-list-companies-get-drivercompanies) (each row has
  `trips_completed` there).

## 6. My Vehicle Today

The bus now, Switch Vehicle (the handover inspection) and Vehicle History: [vehicle.md](vehicle.md).

## 7. Values reference

| Field | Values |
| --- | --- |
| `residential_status` | `Citizen` (the default shown when nothing is saved), `Permanent Resident`, `Work Pass`, `Other` |
| `id_label` | `NRIC` (Citizen, PR, Other, none), `FIN` (Work Pass) |
| `licence.kind` | `dl`, `vl`, `other` |
| `licence.expiry_status` | `valid`, `due_soon`, `urgent`, `expired`, `missing` |
| `completeness.items[].key` | `phone`, `personal_details`, `email_password`, `driving_licence`, `vocational_licence`, `photo`, `address` (each with `done`, `required`) |
| `licence.card_version` | `physical` (front + back), `digital` (Singpass screenshot, Singapore only), `null` (not captured) |
