# Convoy App — Household

Household (the Family): Set Up Your Family, the Household screen (Adults, Children), Add a Child and edit one, Add Family
Members (Quick Invite and Manual Invite), Asked to Join, Accept / Not Me, adult photos, Authorised Guardians, Delete Family,
Child Login (parent side; the child's phone: [child.md](child.md)).
Conventions: [README.md](README.md); sign-in: [auth.md](auth.md). Paths start with `/api/v1/app`. Every call needs the
Bearer token and a finished Create Your Account ([auth § 12](auth.md#12-profile_required)).

## Contents

1. [How a Family works](#1-how-a-family-works)
2. [Set Up Your Family](#2-set-up-your-family): [postal search](#21-postal-code-get-apphouseholdpostalpostal460412), [lists](#22-form-lists-get-apphouseholdoptions), [create](#23-create-post-apphousehold), [school search](#24-school-search-get-appschoolsqbedok-gr)
3. [The Household screen: `GET /app/household`](#3-the-household-screen-get-apphousehold)
4. [Children](#4-children): [add](#41-add-a-child-post-apphouseholddependants), [edit](#42-edit-a-child-patch-apphouseholddependantsid)
5. [Add Family Members](#5-add-family-members): [Quick Invite](#51-quick-invite-post-apphouseholdinvite_link), [the person opens the link](#52-the-person-opens-the-link), [Asked to Join](#53-asked-to-join-admin), [Manual Invite](#54-manual-invite), [Accept / Not Me](#55-accept--not-me)
6. [Adult photo](#6-adult-photo-patch-apphouseholdmembersid)
7. [Authorised Guardians](#7-authorised-guardians)
8. [Delete Family](#8-delete-family-delete-apphousehold)
9. [Values reference](#9-values-reference)
10. [Child Login](#10-child-login)

---

## 1. How a Family works

- A Family belongs to **people, not to a transport company**. Companies only see a child once a bus request is accepted
  (a later phase).
- **One Family per person.** The person who sets it up is its **Admin** (and the **Billing Contact** unless they switch
  that off). Adults are otherwise equal: any adult can add and edit children, invite, add photos and switch guardians.
  **Only the Admin** approves *Asked to Join* and deletes the Family (`403 admin_only` for others).
- Changing the Admin or Billing Contact, removing an adult, leaving a Family and removing a child are **not designed, so
  not built**.
- Until the person has a Family, `GET /app/household` answers `{ "data": null }` (Home: "Set Up Your Family") and every
  other call of this document except [§ 2](#2-set-up-your-family), [§ 5.2](#52-the-person-opens-the-link) and
  [§ 5.5](#55-accept--not-me) answers `404` with `code: "no_household"`.
- Join My Family (shows the person's mobile and emails so an adult can invite them) has no call of its own: show
  `GET /app/identities` ([account § 4.1](account.md#41-the-list-get-appidentities)). Invites are found by **mobile**.

## 2. Set Up Your Family

### 2.1 Postal code: `GET /app/household/postal?postal=460412`

The search button next to Postal Code. Fills Block / House No. and Street.

```json
{ "data": { "postal": "460412", "found": true, "block": "412", "street": "Bedok North Avenue 2",
            "address": "412 BEDOK NORTH AVENUE 2", "lat": 1.3236, "lng": 103.93 } }
```

- Not found, or the map service is down: `200` with `{ "found": false, "message": "Postal code not found, type the block and street" }`.
  Show the message and let the person type Block and Street.
- `422` "Enter a 6-digit postal code" when it is not 6 digits.

### 2.2 Form lists: `GET /app/household/options`

```json
{ "data": {
  "relationships": ["Mother", "Father", "Grandparent", "Relative", "Domestic Helper", "Family Friend"],
  "medical_tags": ["Asthma", "Food allergy", "Eczema", "Epilepsy", "Diabetes", "ADHD", "Autism", "Motion sickness", "Heart condition"],
  "genders": ["girl", "boy"],
  "level_year": 2027,
  "default_levels": ["Primary 1", "Primary 2", "Primary 3", "Primary 4", "Primary 5", "Primary 6"]
} }
```

- The school list is no longer here: the School field is a search ([§ 2.4](#24-school-search-get-appschoolsqbedok-gr)).
  `default_levels` is the Level list for a school typed by hand. `level_year` is the year in the label "Level in 2027"
  (next year).
- `genders` are values; show them as Girl / Boy.

### 2.3 Create: `POST /app/household`

Step 1 of 2 (Family). Step 2 is [Add a Child](#41-add-a-child-post-apphouseholddependants), once per child.

```json
{ "household": { "name": "Tan Family", "postal": "460412", "block": "412", "street": "Bedok North Ave 2", "floor": "08",
                 "unit": "123", "line2": "", "billing_same": true, "billing_address": "", "billing_contact": true,
                 "relationship": "Mother" } }
```

| Field | Rule |
| --- | --- |
| `name` | required (Family Name) |
| `postal` | 6 digits |
| `block`, `street` | required. Landed homes: the house number as `block`, no `floor` / `unit` |
| `floor`, `unit`, `line2` | optional |
| `billing_same` | default `true`; `false` needs `billing_address` |
| `billing_contact` | "I am the Billing Contact", default `true` |
| `relationship` | optional: how the person is related to the children (a value of § 9). A Mother or Father can always receive the children ([§ 7](#7-authorised-guardians)) |

→ `201` the Household ([§ 3](#3-the-household-screen-get-apphousehold)). `422` messages follow the screen's order: "Enter the family
name", "Enter a 6-digit postal code", "Enter the block or house number and the street", "Enter the billing address";
"You are already in a Family". `details.<field>` names the field.

The home's map position is looked up from the postal code and kept for fares; it is never shown.

### 2.4 School search: `GET /app/schools?q=bedok gr`

The School field of the child form (Set Up Your Family step 2 and Household › Add a Child / edit), placeholder "Type to
search, e.g. Bedok". Searches **Convoy's school directory**: every school parents can pick, whether or not a transport
company runs its buses (the list, the schools companies add in Convoy OS, and names Convoy Admin added from Schools to
Check). Call it as the person types.

```json
{ "data": [ { "id": 8, "name": "Bedok Green Primary School", "levels": ["Primary 1", "Primary 2", "Primary 3", "Primary 4", "Primary 5", "Primary 6"] } ],
  "meta": { "count": 1,
            "typed": { "name": "bedok gr", "listed": false, "same_as": null,
                       "note": "This school is not on our list yet. We will check the name and add it. You can still add your child; bus service shows once a bus company runs it on Convoy." } } }
```

- **From 2 letters** (`q` shorter → `data: []`, `count: 0`, `typed: null`: show nothing under the field).
- **Every typed word must match the start of a word** of the school's name (or of another name, e.g. "SSS"): "bedok gr"
  finds Bedok Green Primary School. Dots and apostrophes are ignored ("st stephens" finds St. Stephen's School); words in
  brackets or after a hyphen count ("chinese jun" finds Anglo-Chinese School (Junior)).
- `data` = the first **6** by name; `meta.count` = all matches. More than 6: "Showing 6 of {count}. Keep typing to narrow
  it down." None: "No school matches "{q}"."
- Always show the last row **Add "{q}"** with "Not in the list? Add it as you typed it." Tapping it saves the child with
  `school_name` = the text (spaces tidied); after picking, the field shows the name with **Change**.
- `levels` = the Level list for that school (its own levels when a transport company set them, else `default_levels`).
- `meta.typed` = what Add "{q}" would save: `listed: true` → it is a listed school (saved as `name`, the listed spelling);
  `same_as` → Convoy Admin checked this name and matched it to a listed school (saved as that school; show `note`
  "Convoy checked this name: it is {school}. We will save it as that."); otherwise the name is not on the list (show
  "Added by you · not on our list yet" under it and `note`). The bus-service notes of a listed school (requests open,
  closed, not on Convoy yet) come from the School page ([school.md](school.md)), not from here.

## 3. The household screen: `GET /app/household`

```json
{ "data": {
  "id": 1, "name": "Tan Family", "postal": "460412", "block": "412", "street": "Bedok North Ave 2", "floor": "08",
  "unit": "123", "line2": null, "address": "Blk 412 Bedok North Ave 2, #08-123", "billing_same": true, "billing_address": null,
  "you": { "member_id": 1, "admin": true, "billing_contact": true },
  "can_delete": true,
  "adults": [
    { "id": 1, "name": "Rachel Tan", "first_name": "Rachel", "phone": "+65 9188 2045", "relationship": "Mother", "admin": true,
      "billing_contact": true, "status": "active", "photo": null, "you": true, "needs_photo": false, "can_add_photo": true },
    { "id": 3, "name": "Tan Mei Ling", "first_name": "Mei Ling", "phone": "+65 9650 1187", "relationship": "Grandparent",
      "admin": false, "billing_contact": false, "status": "invited", "photo": null, "you": false, "needs_photo": false, "can_add_photo": false }
  ],
  "asked_to_join": [ { "id": 4, "name": "Maria Santos", "first_name": "Maria", "phone": "+65 8123 4410", "requested_at": "2026-11-16T10:15:00+08:00" } ],
  "children": [
    { "id": 1, "name": "Ethan Tan", "first_name": "Ethan", "birth_date": "2016-03-14", "level": "Primary 4", "gender": "boy",
      "student_id": "S4-0412", "medical_tags": [], "medical_note": null, "photo": null,
      "school": { "id": 40, "name": "St. Stephen's School", "listed": true }, "school_note": null,
      "child_login": { "state": "signed_in", "device": "iPhone 13", "since": "2026-11-30T07:12:03+08:00" },
      "status": { "code": "no_bus", "label": "No Bus Yet", "tone": "neutral" } }
  ]
} }
```

- **Adults** row: avatar (`photo`, else initials), `name`, badges **You** (`you`) and **Invited** (`status: "invited"`);
  meta line = `relationship · phone`, then " · Admin" and " · Billing Contact". `needs_photo` = the orange line "Add a
  photo before they can receive the children"; `can_add_photo` = the add-photo button ([§ 6](#6-adult-photo-patch-apphouseholdmembersid)).
  `phone` is the person's mobile (`null` if they have none).
- **asked_to_join**: people who opened the Quick Invite link. **Only the Admin gets rows** (everyone else `[]`). Show the
  Relationship select with Decline / Approve ([§ 5.3](#53-asked-to-join-admin)).
- **Children** row: name, "`level` · `school.name`", the badge `status.label` (tone `neutral` / `success` / ...). Today
  every child is "No Bus Yet"; the bus statuses (Active, Requested, ...) arrive with the School Bus phase.
- `school.id` = the directory school ([§ 2.4](#24-school-search-get-appschoolsqbedok-gr)), `null` with `listed: false`
  for a name typed by hand that is not on the list. `school_note` = the line under the school when not `null`: "This
  school is not on our list yet. We will check the name and add it. You can still add your child; bus service shows once
  a bus company runs it on Convoy." (waiting for Convoy, or Convoy said it is not a school), or "Convoy checked this
  name: it is {school}." (Convoy matched the typed name; the child was moved to that school and `school.name` is already
  the listed name).
- `child_login`: the child row's Child Login line: `signed_in` → "Signed in on {device}" (green), `waiting` → "Child Login ·
  waiting for the scan" (orange), `off` → "Child Login off" (grey). `device` is "their phone" when the phone sent no name.
  Tap → Child Login ([§ 10](#10-child-login)). Also in the add / edit child answers.
- **can_delete**: show Delete Family only when `true` (the Admin).
- `address` is the line the screens print: flats "Blk 412 Bedok North Ave 2, #08-123", landed "20 Siglap View".

## 4. Children

Both calls need any adult of the Family. Fields (`dependant`):

| Field | Rule |
| --- | --- |
| `name` | required, as on the birth certificate |
| `birth_date` | required, `YYYY-MM-DD`, in the past |
| `school_id` | a school picked from the search: `data[].id` of [§ 2.4](#24-school-search-get-appschoolsqbedok-gr) |
| `school_name` | Add "{q}": the name as typed (ignored when `school_id` is sent). One of the two is required |
| `level` | required; the level next year (text, from the school's `levels` / `default_levels`) |
| `gender` | optional: `girl` / `boy` |
| `student_id` | optional ("From the school") |
| `photo` | optional image file (`multipart/form-data`, `dependant[photo]`) |
| `medical_tags` | optional list from `medical_tags` of § 2.2 (`dependant[medical_tags][]`) |
| `medical_note` | optional free text (details) |

### 4.1 Add a Child: `POST /app/household/dependants`

→ `201` `{ "data": child }` (the same object as a Household `children` row). `422` messages: "Enter the full name",
"Enter the date of birth", "Choose the school", "Choose the level"; an unknown medical tag, a future birth date, a gender
that is not `girl` / `boy`.

Bus service is applied for separately, when the school opens its application window. Saving a child never starts a
request.

**A typed school (`school_name`):** a name that matches a listed school (dots, apostrophes, spaces, case and a final
"School" ignored, or another name such as "SSS") is saved as that school. A name Convoy Admin matched to a listed school is
saved as that school. A name Convoy Admin marked Not a School stays as typed. Any other name is saved as typed **and sent
to Convoy Admin's Schools to Check** (name as typed, who, when; once per child). When Convoy Admin later adds it as a new
school or matches it to a listed school, the child moves onto that school by itself (`school`, `school_note` change).

### 4.2 Edit a child: `PATCH /app/household/dependants/:id`

Send only what changed. `remove_photo: true` clears the photo. `medical_tags: []` clears the tags. → `200` the child.
`404` for a child of another Family.

## 5. Add Family Members

Household › Adults › Add Family Members opens Quick Invite or Manual Invite. Any adult can do either.

### 5.1 Quick Invite: `POST /app/household/invite_link`

```json
{ "data": { "token": "TAN-7KQ2XM", "url": "https://convoy.sg/j/TAN-7KQ2XM", "expires_at": "2026-11-23T10:15:00+08:00",
            "message": "Rachel Tan has invited you to join their Convoy for Family account to manage the family travel needs. Join here: https://convoy.sg/j/TAN-7KQ2XM" } }
```

Show `message`; Copy Link / Messages / WhatsApp / Telegram / More share it from the phone. The link works **7 days**; the same live
link is returned while it lasts, a new one after it ends. Nobody joins without the Admin approving.
The token is the family name's first letters + 6 characters (links made before 17/11/2026 have 4 and still work); never
validate its length in the app.

### 5.2 The person opens the link

The link opens the app (deep link `convoy.sg/j/<token>`): the person signs in (or signs up), then:

- `GET /app/household/links/:token` → `{ "data": { "family": "Tan Family", "invited_by": "Rachel Tan", "expires_at": "..." } }`
  (show "<invited_by> invited you to join <family>").
- `POST /app/household/links/:token/join` → `201` `{ "data": { "status": "requested", "family": "Tan Family" } }`. Show
  "Waiting for the Admin to approve". Sending it again changes nothing.

Errors: `429` after 20 link calls a minute from one IP (the usual `too_many_requests` body); `404` no such link; `422` with `code: "link_expired"` ("This invite link has expired. Ask for a new one"; also when the Family
was deleted); `422` "You are already in a Family". These calls work for a person without a Family.

### 5.3 Asked to Join (Admin)

The Admin sees the person under `asked_to_join` ([§ 3](#3-the-household-screen-get-apphousehold)), sets the Relationship and taps:

- **Approve**: `POST /app/household/members/:id/approve { "relationship": "Father" }` → `200` the Household. The person is now an
  adult. Toast "<first_name> joined the <Family name>". `422` "Choose how <first> is related" when `relationship` is missing.
- **Decline**: `POST /app/household/members/:id/decline` → `200` the Household. Toast "Request declined".

`:id` is the `id` of the `asked_to_join` row. `403` `admin_only` for any other adult; `422` "This request was already answered";
`422` "<first> joined another Family in the meantime".

### 5.4 Manual Invite

Three steps in the app: pick contacts → relationship → send. Contacts are the **phone's own contacts** (and "Add Someone" typed by
hand, mobile `8` or `9` + 7 digits): the API never searches Convoy users.

**Pick: `POST /app/household/invites/check`** `{ "contacts": [ { "name": "David Tan", "phone": "9177 3301" } ] }` →

```json
{ "data": [ { "name": "David Tan", "phone": "+6591773301", "valid": true, "on_convoy": true, "in_household": false } ] }
```

- `on_convoy: true` → gets an in-app invite; ask for the Relationship (required). `false` → gets the link instead.
- `in_household: true` → already invited, asked, or in the Family: show disabled.
- `valid: false` → not a mobile number (`phone` is `null`). Any country with its code; without a code, a Singapore mobile.

**Send: `POST /app/household/invites`** `{ "contacts": [ { "name": "David Tan", "phone": "9177 3301", "relationship": "Father" }, { "name": "Tan Mei Ling", "phone": "9650 1187" } ] }` →
`201`

```json
{ "data": { "invited": [ { "id": 2, "name": "David Tan", "status": "invited", "relationship": "Father", "...": "an adults row of § 3" } ],
            "link_for": [ { "name": "Tan Mei Ling", "phone": "+6596501187" } ] } }
```

- `invited`: people with an account now show under Adults with the **Invited** badge until they accept. No Admin approval.
- `link_for`: contacts without an account. Go to the "Invite the Rest by Link" step and show the Quick Invite message ([§ 5.1](#51-quick-invite-post-apphouseholdinvite_link)); they ask to join and the Admin approves. When `link_for` is empty, finish.
- Sending the same person again re-sends (a declined invite becomes Invited again). A person already in the Family is skipped.
- `422` "Choose at least one contact", "Choose how <first> is related", "Check the mobile number of <name>".
- Both calls: up to **50 contacts** a call (`422 too_many_contacts` "Pick up to 50 contacts at a time"), and **10 calls per 10
  minutes** per account (`429 too_many_requests` with `retry_after`): check only the contacts the person picked, never the whole
  address book.

### 5.5 Accept / Not Me

The invited person sees the invite on Home (the card is built with Home, a later phase; the call works now). Works for a
person without a Family.

- `GET /app/household/invitations` → `{ "data": [ { "id": 2, "family": "Tan Family", "invited_by": "Rachel Tan", "relationship": "Father", "invited_at": "..." } ] }`
- **Accept**: `POST /app/household/invitations/:id/accept` → `200` the Household (the person is an adult, `you.admin: false`).
  `422` "You are already in a Family" (one Family per person; leaving a Family is not built).
- **Not Me**: `POST /app/household/invitations/:id/decline` → `{ "data": { "declined": true } }`.
- `404` for an invite sent to someone else or already answered; `422` "This Family no longer exists".

## 6. Adult photo: `PATCH /app/household/members/:id`

"Add a Photo of <first>": the bus attendant checks the adult's face against this photo before hand-over, so a person
with no photo cannot receive the children. Any adult can add it, for any adult who has joined (the add-photo button shows
when `can_add_photo`).

`multipart/form-data`: `member[photo]` (image, required) → `200` the Household. `:id` is the adult's `id` in `adults`.
`422` "Add a photo first"; "<first> has not accepted the invite yet". This is the photo for hand-over, not the person's own profile photo.

From Authorised Guardians, **Save and Allow** = this call, then the switch call of § 7.

## 7. Authorised Guardians

Per child (the pills "Can Receive <first> · n of m") the adults who may receive the child at drop-off.

**`GET /app/household/guardians`** →

```json
{ "data": [ {
  "id": 1, "name": "Ethan Tan", "first_name": "Ethan", "can_receive": 2, "of": 3,
  "adults": [
    { "member_id": 1, "name": "Rachel Tan", "photo": null, "relationship": "Mother", "status": "active", "state": "always", "allowed": false, "can_receive": true },
    { "member_id": 2, "name": "David Tan", "photo": null, "relationship": "Father", "status": "active", "state": "always", "allowed": false, "can_receive": true },
    { "member_id": 3, "name": "Tan Mei Ling", "photo": null, "relationship": "Grandparent", "status": "active", "state": "needs_photo", "allowed": false, "can_receive": false }
  ] } ] }
```

| `state` | Show |
| --- | --- |
| `always` | Mother / Father: "Always", the switch locked on |
| `on` / `off` | the switch (on / off) |
| `needs_photo` | "Needs a photo" and the Add Photo button ([§ 6](#6-adult-photo-patch-apphouseholdmembersid), then switch on) |
| `pending` | "Can be switched on once they accept the invite" |

`can_receive` (child) = adults who can receive; `of` = adults listed.

**Switch: `PUT /app/household/dependants/:dependant_id/guardians/:member_id`** `{ "allowed": true }` → `200` that child, as above.
`:member_id` is the adult's `id`. `422` with `code`: `always` (Mother / Father cannot be switched), `not_accepted` ("Can be switched on once <first>
accepts the invite"), `needs_photo` ("<first> needs a photo first"). Switching off always works. Any adult of the Family may switch.

"Add Someone to the Household" → [§ 5](#5-add-family-members).

## 8. Delete Family: `DELETE /app/household`

Admin only (`403 admin_only`; show the button when `can_delete`). Ask first: "Delete <Family name>? The Family, its children and pending
requests are removed for every adult in it. Your own account stays, with your shuttles and bookings. Records the school and
transport company must keep stay with them."

→ `200` `{ "data": { "deleted": true } }`; then `GET /app/household` answers `null` and the person can Set Up Your Family again.
Bus service applications still open (Requested, Under Review, Waitlisted, a lapsed offer) are **withdrawn** with it, so the
transport company can't accept one for a child who is no longer in the app.

**Blocked** while a child has an active bus service, an accepted request or an unpaid bill: `422`
`{ "error": { "code": "family_blocked", "message": "This Family can't be deleted yet. Stop the service with the transport company and settle invoices first.", "details": { "reasons": [ { "code": "active_service", "label": "..." } ] } } }`
→ show the dialog "This Family can't be deleted yet" with an OK button. Until School Bus requests and fees exist (later phases)
nothing blocks it.

If the last adult's account is removed (Delete Account, [account § 6](account.md#6-delete-account-delete-appprofile)) the Family is removed too.
Deleting the Family signs every child out of Child Login.

## 9. Values reference

| Field | Values |
| --- | --- |
| `relationship` | `Mother`, `Father`, `Grandparent`, `Relative`, `Domestic Helper`, `Family Friend` (Mother and Father = the "parents") |
| adult `status` | `active`, `invited` (Accept / Not Me pending). `requested` people are in `asked_to_join`, `declined` ones are not listed |
| `gender` | `girl`, `boy` |
| guardian `state` | `always`, `on`, `off`, `needs_photo`, `pending` |
| child `status.code` | `no_bus` (more with School Bus) |
| error `code` | `no_household` (404), `admin_only`, `not_allowed` (403), `link_expired`, `family_blocked`, `always`, `not_accepted`, `needs_photo` (422) |
| `child_login.state` | `off`, `waiting`, `signed_in` |

## 10. Child Login

Household › child › **Child Login** (`v.kidLogin`): an older child signs in on their own phone by scanning a QR code
shown here (the child's side: [child.md](child.md)). Paths take the child's id.

**Who:** the child's Mother / Father, the Family Admin, and adults switched on as **that child's** guardian
([§ 7](#7-authorised-guardians)) may show a code and sign the child out. Anyone else in the Family reads the state only
(`can_manage: false`; the calls answer `403 not_allowed` "Only {first}'s parents or guardians can do this"). A child of
another Family = `404`.

### 10.1 The page: `GET /app/household/dependants/:dependant_id/child_login`

```json
{ "data": {
  "dependant_id": 12, "first_name": "Ethan", "state": "signed_in", "can_manage": true,
  "session": { "device": "iPhone 13", "platform": "ios", "since": "2026-11-30T07:12:03+08:00",
               "signed_in_by": { "member_id": 1, "name": "Rachel Tan" }, "last_used_at": "2026-12-03T06:40:11+08:00" }
} }
```

| `state` | Card |
| --- | --- |
| `off` | "{first} is not signed in" · "For an older child with their own phone. No username or password: {first} scans a code on your phone." · **Let {first} Sign In** (sheet with the 3 steps → Show QR Code → § 10.2) |
| `waiting` | a code is open but the QR is no longer known to the server (only its digest is kept): show the `off` card again; Let {first} Sign In makes a new code (the old one dies) |
| `signed_in` | "Signed in on {session.device}" · "Since {since as 1 Dec 2026}" · **Sign Out** (§ 10.4). `last_used_at` may be shown as "Last used …" (optional, not in the HTML) |

`session` is `null` unless `signed_in`. "What {first} Sees / Not Shown to {first}" lists are fixed app text.

### 10.2 Let {first} Sign In: `POST /app/household/dependants/:dependant_id/child_login/code`

→ `201 { "data": { "qr": "CVK1.Qm9yZGlu…", "expires_at": "2026-11-30T07:14:03+08:00", "expires_in": 120 } }`

- Draw `qr` as a QR code (the text as it is). "Ask {first} to scan this code" · "Convoy app, Log In, Child Sign-In at the
  top right" · "Waiting for the scan. The code works once and changes every 2 minutes." · Show Steps · Cancel.
- **Changes every 2 minutes:** when `expires_in` runs out while the screen is open, call again and draw the new code
  (each call kills the previous code). Stop when the screen closes.
- The code disappears once scanned: on `AppChannel` the server sends `{ "type": "child_login_changed", "dependant_id": 12 }`
  to every adult with rights → `GET` § 10.1 again (shows Signed in). Without a socket, refetch when the screen comes back.
- Allowed while the child is already signed in: scanning it on another phone moves the child there (the old phone ends).

### 10.3 Cancel: `DELETE /app/household/dependants/:dependant_id/child_login/code` → `204`

The open code no longer works (a scan answers "This code has expired").

### 10.4 Sign Out: `DELETE /app/household/dependants/:dependant_id/child_login` → `204`

Ends the child's session **at once**: the child's phone gets `401` on its next call, its WebSocket closes and its
boarding passes stop working. Flash "{first} is signed out". Already signed out (another adult was quicker) = `204` too.
Other adults get `child_login_changed`.

### 10.5 Alerts

| `kind` | Title · body | To |
| --- | --- | --- |
| `child_signed_in` | "Ethan signed in" · "Child Login on an iPhone 13, by scanning your code. Sign out from Household any time." (other adults: "by scanning Rachel's code"; moved from another phone: "… Ethan is now signed out on a Pixel 8. …") | every adult with rights |
| `child_signed_out` | "Ethan signed out" · "Another Child Login code was used on an iPhone 13, so Ethan is no longer signed in there. Let Ethan sign in again from Household if this was not expected." | every adult with rights on the child who was replaced on that phone |

Both: `target: "child_login"`, `target_id` = the child → open § 10. Pushed like other alerts ([home § 4.1](home.md#41-push-notifications)).
