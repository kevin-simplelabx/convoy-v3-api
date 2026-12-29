# Driver app — Sign in, account security and companies

Select your region, Log in (phone or email), OTP, Create an account, Extra Verification (new device), fingerprint /
Face ID log-in, Forgot Password, Account Security (Change Password, Mobile Number, Logged-in Devices, biometric switch, Delete Account), Log Out,
Account › Transport Company (Switch Company, Disconnect), invitations and Employment History.
Conventions: [README.md](README.md). Paths start with `/api/v1`.

## Contents

1. [Region, phone and the sign-in device](#1-region-phone-and-the-sign-in-device)
2. [Log in with the mobile number](#2-log-in-with-the-mobile-number)
3. [Log in with email and password](#3-log-in-with-email-and-password-post-driversessionemail)
4. [New device: Extra Verification](#4-new-device-extra-verification)
5. [Biometric log-in (Fingerprint, Face ID, Face Unlock)](#5-biometric-log-in-fingerprint-face-id-face-unlock)
6. [Forgot Password](#6-forgot-password)
7. [Account Security](#7-account-security) (Change Password, Logged-in Devices, Mobile Number, Delete Account)
8. [The session](#8-the-session-get-driversession)
9. [Switch Company and Log Out](#9-switch-company-and-log-out)
10. [Companies, invitations, Employment History](#10-companies-invitations-employment-history)
11. [Values reference](#11-values-reference)

---

## 1. Region, phone and the sign-in device

| Field | Sent with | What |
| --- | --- | --- |
| `country` | code request and **every** sign-in | The region picked on Select your region: `SG`, `MY`, `TW`, `TH`, `HK` (list: `GET /driver/regions`, § 1.1). Saved on the account at each sign-in (`account.country`). `422` "Pick your region" (`details.country`) when unknown; `422` `code: "region_closed"` ("Malaysia is not open yet") when Convoy Admin has not opened it, for the code request, every sign-in and sign-up. |
| `phone` | code request, mobile sign-in | Always with `+` and the region's dial code (`"+65 9123 4567"`, spaces allowed). A number without `+` is refused: `422` "Enter a valid mobile number" (`details.phone`). |
| `device_id` | every sign-in | A random id the app makes **once per install** and keeps in secure storage (Keychain / Keystore), up to 200 characters, e.g. a UUID. The server keeps only its SHA-256. It is how the server knows "a phone the account has not used before" (§ 4) and which phone a biometric key belongs to (§ 5). `422` (`details.device_id`) when missing. |
| `device_name` | every sign-in (optional) | "Pixel 8", shown in Logged-in Devices. |
| `platform` | every sign-in (optional) | `ios` or `android` (icon in Logged-in Devices). |

### 1.1 Select Your Region list

`GET /driver/regions` (no sign-in, public cache 30 s) → `{ data: [ { code, name, open, phone_prefix } ] }` in the order SG, TW, MY, TH, HK.
`open: true` can be picked; `open: false` is greyed out with the **Coming soon** pill. Convoy Admin switches them (Convoy OS >
Regions). If the saved region is closed later, Continue falls back to Singapore (the first open region). Ask again when the screen opens.

Every 6-digit code (SMS or email) works **once, for 30 minutes, with 5 tries**; asking again stops the older one. At most 5
codes an hour per mobile / email for each kind of code: `422` "Too many codes asked for. Try again in an hour".
`expires_in` (seconds) comes with every code answer. Wrong code: `422` "That code is not right. Check the SMS (or email) and try
again" (`details.code`); used / expired / replaced: "That code has expired. Send a new one".

**Emailed codes** (new device, Forgot Password, Add Email) are sent from "Convoy". On **staging only** the answer also has
`dev_code` (the code), and only `@simplelabx.io` / `@convoy.sg` addresses get real email.

## 2. Log in with the mobile number

| Screen / button | Call | Next |
| --- | --- | --- |
| Log in (phone) → Continue; Create an account → Join as a driver → Continue | `POST /driver/session/code { phone, country }` | the code boxes |
| Six digits typed | `POST /driver/session { phone, code, country, device_id, device_name, platform }` | the session (§ 8), or Extra Verification (§ 4) |
| Resend OTP | `POST /driver/session/code` again | older codes stop working |

### 2.1 Send OTP: `POST /driver/session/code`

`{ phone, country }` → `{ phone, phone_display, new_account, expires_in }`

- The answer gives the number in E.164 (`"+6591234567"`) and as shown (`"+65 9123 4567"`).
- **No SMS is sent yet: the code is always `123456`.** Nothing changes in the app when real SMS starts.
- `new_account: true` = no account for this mobile yet: the correct code creates it (Create an account uses the same calls).
- `expires_in`: 1800 ("The OTP will be valid for 30 minutes").

### 2.2 Sign in with the code: `POST /driver/session`

`{ phone, code, country, device_id, device_name, platform }` → the session (§ 8) with `token`, **or** the new-device step
(§ 4) when the answer has `next: "new_device"` and no `token`.

- On the first sign-in, every company record with this mobile (drivers the companies added or invited) becomes the
  driver's (see `memberships`). A driver with exactly one active company gets it picked at once.
- A brand-new account never gets the new-device step.
- **Several phones may be signed in at once** (no more "one phone at a time"): signing in here leaves the other phones
  signed in. See Logged-in Devices (§ 7.2).

Send `Authorization: Bearer <token>` on every later call. The token lasts 30 days; after that, or after Log Out of All
Other Devices / a password change on another phone / a password reset, calls answer `401` and the app goes back to Log in.

### 2.3 Suspended by Convoy (V5-A4)

Convoy Admin can suspend an account (Sign-ups). The driver is signed out of every phone at once (calls answer `401`, the
WebSocket closes, biometric log-in is switched off) and **every sign-in** (code, email + password, biometric, new-device
code) answers **`403`** `{ code: "suspended", message: "Your Convoy Driver account is suspended. Contact Convoy for help" }`.
Sending a code still works (`POST /driver/session/code`): the refusal only comes after the code or password is correct, so
nobody learns it from the number alone. The reason is not sent to the driver. There is no refusal screen in the prototype:
show the message on the log-in screen. After Convoy lifts the suspension the driver signs in as usual.

## 3. Log in with email and password: `POST /driver/session/email`

"Use email address instead": `{ email, password, country, device_id, device_name, platform }` → the session (§ 8), or the
new-device step (§ 4). Works once the driver has added an email and password in Account ([profile § 3](profile.md#3-email-and-password-patch-driverprofileemail)). `401` "Email or password is incorrect" otherwise.

## 4. New device: Extra Verification

When an account **with a verified email** (`account.email_verified`) signs in by mobile code or password on a phone
(`device_id`) it has not signed in on before, the answer is not a session:

```json
{ "data": { "next": "new_device", "email_masked": "e***g@gmail.com", "pending_token": "eyJfcmFpbHMi...",
            "expires_in": 1800, "dev_code": "482913" } }
```

Show **Extra Verification** ("New device detected. An additional verification is required to protect your account.",
"We have sent you an OTP to your email", `email_masked`). A code was emailed.

| Button | Call | Answer |
| --- | --- | --- |
| Six digits typed | `POST /driver/session/new_device { pending_token, code }` | the session (§ 8); the phone is known from now on |
| Resend OTP | `POST /driver/session/new_device/code { pending_token }` | the same shape as above (new code) |

- `pending_token` is good for 30 minutes and only for this account and phone. `422` code `sign_in_expired` "This sign-in
  has expired. Log in again" when it is too old, or the password / email changed meanwhile: go back to Log in.
- Accounts with no email, or an email not verified yet, are not asked (the mobile code alone signs in).
- Biometric log-in never asks: the phone is already known.

## 5. Biometric log-in (Fingerprint, Face ID, Face Unlock)

The phone makes an **EC P-256 key pair** whose private key is unlocked only by the phone's biometrics (iOS Secure Enclave
with `.biometryCurrentSet`; Android Keystore with `setUserAuthenticationRequired(true)` and Class 3 / strong biometrics, so a
new fingerprint ends the key). The server keeps only the public key, per phone. Convoy never receives the fingerprint or face.

| Screen / button | Call |
| --- | --- |
| "Log in faster next time?" → Use Fingerprint (right after a code / password sign-in) | `PUT /driver/biometric { public_key }` |
| Account › Log in with Fingerprint switch **on** later: Confirm it's you | `POST /driver/biometric/code`, then `PUT /driver/biometric { public_key, code }` |
| Switch **off** | `DELETE /driver/biometric` → `204` |
| Log in screen fingerprint button | `POST /driver/session/challenge { device_id }`, then `POST /driver/session/biometric { device_id, challenge, signature, country, device_name, platform }` |

### 5.1 Turn on: `PUT /driver/biometric`

`{ public_key, code }` → `{ biometric: true, enabled_at }`.

- `public_key`: the public key as **Base64 of the DER SubjectPublicKeyInfo** (a PEM is accepted too). `422`
  (`details.public_key`) "is not an EC P-256 public key".
- Within **10 minutes** of a sign-in by code or password (also after Extra Verification) no `code` is needed (the driver
  just proved it). Later (from Settings), or on a sign-in made by biometric log-in: `422` code `confirm_needed` "Confirm
  it's you first" → send `POST /driver/biometric/code` (an SMS code to the account's mobile; `{ phone_display, expires_in }`;
  `123456` for now), then `PUT` again with `code`.
- One key per phone: a key another account had on this phone ends. Turning on again replaces the key.
- The phone's state is `this_phone.biometric` in the session (§ 8).

### 5.2 Log in

1. `POST /driver/session/challenge { device_id }` → `{ challenge, expires_in: 120 }`. `422` code `biometric_off` "Biometric
   log-in is not on for this phone yet. Log in with your phone number; you can turn it on after" when this phone has no
   key (show the HTML's "Fingerprint log-in is not on for this phone yet…").
2. Unlock the key with the phone's biometric prompt and sign the `challenge` string (its UTF-8 bytes) with
   **ECDSA SHA-256** (iOS `ecdsaSignatureMessageX962SHA256`, Android `SHA256withECDSA`); send the DER signature in Base64.
3. `POST /driver/session/biometric { device_id, challenge, signature, country, device_name, platform }` → the session (§ 8),
   `this_phone.sign_in_method: "biometric"`. `422` code `biometric_failed` "Biometric log-in failed. Log in with your phone
   number" for a wrong signature, a used or expired challenge (2 minutes, one use).

### 5.3 When the key ends

The phone's key stays when the driver logs out on it or signs in on another phone. It ends when the driver turns the switch
off, on **Log Out of All Other Devices** (the other phones' keys), a **password change** (other phones), a **password reset**
(every phone), or account deletion. A phone whose key ended answers `biometric_off`: log in with the phone number and offer
it again.

## 6. Forgot Password

From Log in ("Forgot Password?") or Change Password ("Forgot your current password?"):

| Step | Call | Answer |
| --- | --- | --- |
| Email → Send Code | `POST /driver/password/code { email }` | `{ email, expires_in }` |
| Six digits | `POST /driver/password/verify { email, code }` | `{ reset_token, expires_in: 900 }` |
| New Password + Confirm → Save Password | `POST /driver/password/reset { reset_token, password, password_confirmation }` | `{ email }` |

- **An email with no account gets the same answer** (no email is sent, and the code step then answers "That code has
  expired. Send a new one"), so nobody can find out which emails have accounts.
- `reset_token`: 15 minutes, once. `422` code `reset_expired` "This reset has expired. Ask for a new code".
- Password rules: § 11. `422` `details.password` lists what is missing; `details.password_confirmation` when they differ.
- After the reset **every phone is logged out** and every biometric key ends; the app is not signed in. Show "Password
  changed … Other devices have been logged out" and go to Log in with the `email` filled in. The reset also marks the email
  verified.

## 7. Account Security

### 7.1 Change Password: `PATCH /driver/password`

`{ current_password, password, password_confirmation }` → `{ signed_out }` (how many other phones were logged out).

- `422` "Your current password is not right" (`details.current_password`); "Add an email and password first" when the
  account has none (the row opens Add Email: [profile § 3](profile.md#3-email-and-password-patch-driverprofileemail)).
- `429` after 10 tries in 10 minutes on one account.
- **This phone stays signed in; every other phone is logged out** and loses its biometric key ("Password updated … Other
  devices have been logged out.").

### 7.2 Logged-in Devices: `GET /driver/sessions`

→ `{ data: [ { id, name, platform, country, this_phone, signed_in_at, last_active_at, sign_in_method } ] }`, this phone
first, then by `last_active_at` (newest first). `last_active_at` is updated at most every 5 minutes. Show "This phone"
on `this_phone: true`, "Last active …" on the others; `country` is the region of that sign-in.

### 7.3 Log Out of All Other Devices: `DELETE /driver/sessions/others`

→ `{ signed_out }`. Every other phone is logged out (they log in again with an OTP) and their biometric keys end. This
phone stays signed in. With no other phones, show "Only this phone is logged in." (the list has one row).

### 7.4 Change Mobile Number: `/driver/mobile`

Account Security › Mobile Number. Mobile numbers can be recycled, so it needs a **verified email first**. Other phones
stay signed in (only a password change logs them out).

| Step | Call | Answer |
| --- | --- | --- |
| 1. Row tapped / Send Code | `POST /driver/mobile/code` | `{ email_masked, expires_in }` (+ `dev_code` on staging); a 6-digit code is emailed |
| 2. Code + new number (region flag + dial code) | `POST /driver/mobile/number { code, phone }` | `{ change_token, phone, phone_display, expires_in }`; a code goes to the new number |
| Resend (step 3 screen) | `POST /driver/mobile/resend { change_token }` | the same answer with a new code |
| 3. Code from the new number | `PATCH /driver/mobile { change_token, code }` | `{ phone, phone_display }` |

- Step 1 errors: `422` code `email_needed` "Add an email first" (show Add Email and Password: [profile § 3](profile.md#3-email-and-password-patch-driverprofileemail)); code `email_unverified` "Verify your email first".
- Step 2 errors (`details.phone` / `details.code`): the new number must start with `+` and differ from the current one ("This
  is already your number. Enter a new one"); "That number is already used for another Driver account"; "`{company}` already
  has another driver with that number. Ask them to change it first" (a company the driver works for has a different driver
  with it); `details.code` "is not right" / "has expired". Keep the `change_token` (30 minutes) for step 3.
- Step 3: `422` `details.code` "is not right"; code `change_expired` "This change has expired. Start again" (token old, or
  already used). After it the account's `phone` is the new number everywhere; every sign-in stays valid. Show "Mobile number
  changed … Transport companies you are connected to see your new number." The companies' records (invitations and
  active drivers) take the new number at once; companies the driver left keep the old one.

### 7.4a Time Format: `PATCH /driver/account`

`PATCH /driver/account { account: { time_format: "12" | "24" } }` → the account (as in the session, with `time_format`).
Configurations › Time Format (V9-A1): the phone's setting stays the source for the screens; send it on every change (and once
after an update of the app, if the driver had picked 24-hour) so the bell, the pushes and the errors use it. Default `12`.
Another value: `422`, field `time_format`.
When the driver has not picked a format, the screens follow the company's (`GET /driver/config` `time_format`): send that one, and
again after Switch Company. The server never copies the company's format into the account (one account, several companies).

### 7.5 Delete Account: `/driver/account`

| Step | Call | Answer |
| --- | --- | --- |
| Continue (after "I understand") | `POST /driver/account/code` | `{ phone_display, expires_in }`; a code goes to the account's mobile |
| Confirm the code | `DELETE /driver/account { code }` | `{ deletion_requested_at, delete_on }` |

- `422` `details.code` "is not right" / "has expired".
- Done = "Account scheduled for deletion" with `delete_on` (30 days after the request), then back to Log in. **Every phone
  is signed out** (this token stops working; do not call anything else with it), the biometric keys end, and each phone is
  forgotten (the next sign-in on it asks for the email code like a new device).
- The driver is **disconnected from every company at once**: accepted companies become `past` (off their buses from today)
  and pending invitations are declined. Trip records stay with the companies.
- **Cancel = log in again within 30 days** (mobile code, or email and password). No screen is needed: the sign-in answer
  (§ 8) carries `notice: { kind: "deletion_cancelled", message: "Deletion cancelled" }`; show it once (e.g. a toast).
  The companies do not come back: they have to send a new connection request.
- After 30 days a daily job removes the profile, licences, card photos, profile photo, email and password; the account
  cannot be recovered and the same number starts a new empty account. "Keep My Account" only closes the info screen.

## 8. The session: `GET /driver/session`

Also the answer of every sign-in (with the token):

```json
{ "data": {
  "token": "eyJhbGciOi...", "token_type": "Bearer", "expires_at": "2026-12-03T10:15:00+08:00",
  "account": { "id": 1, "phone": "+6592104100", "phone_display": "+65 9210 4100", "name": "Eric Pang", "country": "SG",
               "email": "eric.pang@gmail.com", "email_verified": true, "password_set": true,
               "photo": { "url": "/api/v1/downloads/eyJfcmFpbHMi...", "thumb_url": "/api/v1/downloads/eyJfcmFpbHMi...",
                          "name": "eric.jpg", "size": 48213, "content_type": "image/jpeg" } },
  "this_phone": { "biometric": false, "sign_in_method": "code" },
  "memberships": [
    { "key": "driver-4", "kind": "own", "status": "active",
      "company": { "id": 1, "name": "SimpleDrive", "display_name": "SimpleDrive", "theme_color": "#004F59", "logo": null },
      "employer_name": "SimpleDrive", "managed_by": null, "name_on_record": "Eric Pang",
      "invited_at": "2026-05-03T09:00:00+08:00", "joined_at": "2026-05-03T09:00:00+08:00", "left_at": null },
    { "key": "driver-21", "kind": "own", "status": "pending", "company": { "id": 3, "name": "Island Coaches", "...": "..." },
      "employer_name": "Island Coaches", "invited_at": "2026-11-01T10:00:00+08:00", "joined_at": null, "left_at": null },
    { "key": "driver-20", "kind": "own", "status": "past", "company": { "id": 2, "name": "Comfort Charter Services", "...": "..." },
      "joined_at": "2023-01-10T00:00:00+08:00", "left_at": "2024-09-30T00:00:00+08:00" }
  ],
  "shift": { "on": true, "since": "2026-12-19T06:12:00+08:00" },
  "current": { "key": "driver-4", "...": "the picked membership, or null" }
} }
```

- `token`, `token_type`, `expires_at` only in sign-in answers.
- `notice`: only in the sign-in answer that cancelled a scheduled account deletion: `{ kind: "deletion_cancelled", message: "Deletion cancelled" }` ([§ 7.5](#75-delete-account-driveraccount)).
- `account.name`: `null` until the driver fills it in (Personal Details). Show `current.name_on_record` (or the first
  membership's), then `phone_display`.
- `account.country`: the region of the latest sign-in. `account.email_verified`: the email was confirmed with a code (only
  then does a new phone get Extra Verification).
- `this_phone.biometric`: biometric log-in is on for this phone (the switch). `sign_in_method`: `code`, `password` or
  `biometric` (how this sign-in was made).
- `account.photo`: the driver's photo, `{ url, thumb_url, name, size, content_type }` signed links (no header needed), or
  `null` (show the initials).
- `memberships`: active first, then pending (invitations), then past; by company name inside each. Declined invitations
  are not listed.
- `shift`: On Shift / Off Shift of the **driver** (one state, whatever company is picked; `since` = when it began, null with `on: true` until the first change). Show the switch from it, also after Switch Company or on a second phone ([gps § 5](gps.md#5-on-shift--off-shift-put-drivershift)).
- `current: null` = no company picked (several active companies, or none): show the company picker, or the invitations.
- `logo`: `{ url, thumb_url, name, size, content_type }` signed link (no header needed), or null.

## 9. Switch Company and Log Out

### 9.1 Switch Company: `PATCH /driver/session`

Account › Switch Company → pick one: `{ membership: "operator_driver-2" }` → the session.

- Only an `active` membership can be picked: `422` "You can only switch to a company you work for". Unknown key → `404`.
- Picking a company starts the driver's app session in that company (Ops Control shows the driver as signed in to the app).
  Each phone picks its own company.

### 9.2 Log Out: `DELETE /driver/session`

→ `204`. This phone's token stops working and its push token is removed ([notifications § 5](notifications.md#5-push-notifications)).
Other phones stay signed in; this phone's biometric log-in stays on (the fingerprint button still logs in).

## 10. Companies, invitations, Employment History

| Screen / button | Call |
| --- | --- |
| Account › Transport Company, Employment History, invitations | `GET /driver/companies` |
| Invitation → Accept | `POST /driver/companies/:key/accept` |
| Invitation → Decline | `POST /driver/companies/:key/decline` |
| Account › Transport Company › Disconnect from … | `POST /driver/companies/:key/disconnect` |
| View Company Profile | `GET /driver/companies/:key` ([§ 10.5](#105-company-profile-get-drivercompanieskey)) |

### 10.1 List companies: `GET /driver/companies`

→ `{ data: [membership] }`, the same rows as `memberships` in the session, each with `trips_completed` (completed trips at
that company). Employment History = the `active` and `past` rows: company, `joined_at` → `left_at`, "`trips_completed` trips".

### 10.2 Accept an invitation: `POST /driver/companies/:key/accept`

→ the membership with `status: "active"`. It is picked for this sign-in when none was picked. Several companies can be
accepted; the first stays the main one. The request's bell line becomes "You accepted. You are now connected as a driver
for <company>. Your trips will show on Drive once they assign you." ([notifications § 7](notifications.md#7-connection-requests)).

### 10.3 Decline an invitation: `POST /driver/companies/:key/decline`

→ `status: "declined"`; it drops off the list. Ask first in the app ("Decline this request? <company> will be told you
declined. They can send you a new request later."). The company sees the invitation as **Declined** (Drivers page, Declined
tab) and the bell line becomes "You declined this request." The company may send a new request later.

### 10.4 Disconnect from a company: `POST /driver/companies/:key/disconnect`

→ `status: "past"`; if it was the picked company, the session's `current` becomes null. This is the company's Remove: the
driver stops being the default driver of the company's buses from today. The driver's account and profile stay; the
company keeps its record (Past Drivers).

### 10.5 Company Profile: `GET /driver/companies/:key`

View Company Profile (on a connection request, in Employment History, in Transport Company). `key` is a membership key from
`GET /driver/companies` or `request.key` on a bell line; it also works for a request the driver declined or that expired.
No picked company needed. `404` for a key that is not the driver's.

```json
{ "data": { "key": "driver-12", "status": "active",
            "company": { "id": 3, "name": "SimpleDrive Pte Ltd", "display_name": "SimpleDrive", "logo": null, "initial": "S",
                         "theme_color": "#0B6E6E", "verified": true, "email": "ops@simpledrive.sg",
                         "phone": "+65 6222 1100", "website": "https://simpledrive.sg" },
            "connected": true, "connected_on": "2026-05-03", "ended_on": null,
            "metrics": { "from": "2026-05-03", "to": null, "total_trips": 112, "hours_driven": 214.5, "distance_km": 3120.4, "avg_rating": null } } }
```

- Header: `company.logo` (`{ url, thumb_url }`) or, when the company uploaded none, a square with `initial` (first letter).
  Badge **Verified** when `company.verified`, else **Unverified** plus the orange note "Convoy has not checked this company's
  business registration yet. Only accept if you know them." (the app's wording). `email`, `phone`, `website` are null when the
  company has not filled them in: hide the row.
- `metrics` is `null` until the driver has ever been connected with this company (a first request, pending or declined): show "Your metrics with this
  company start once you connect…". Otherwise four tiles: Total trips (`total_trips`), Hours driven (`hours_driven`),
  Distance (`distance_km`), Avg Rating (`avg_rating`: always `null` for now, show "-"; ratings come from the companies once
  they exist), and the period `from` → `to` (`to: null` = now, show it as the current month). The numbers add up the driver's
  completed trips at that company over every record (left and came back), each record from the day the driver joined
  to the day they left (runs before `from` are not counted). Hours: started → ended in the app, else the planned times.
  Distance: only runs recorded with GPS; a run without GPS adds a trip and hours, no distance.
- Footer: **Connected** (green) when `connected`, **Ended on <ended_on>** (red) when `status` is `past`.

For 10.2–10.4, a row in the wrong status (e.g. accept twice) → `422` code `invalid`, `<name>` = the card's `employer_name`:

| Call | Row is | `message` |
| --- | --- | --- |
| accept / decline | `active` | "You already work with <name>" |
| accept / decline | `past` | "This invitation from <name> is no longer open" |
| accept / decline | `pending`, 48 hours passed | "This request from <name> has expired. They can send you a new one" (the request is declined by itself; list the bell again) |
| disconnect | `pending` | "You have not joined <name> yet" |
| disconnect | `past` | "You no longer work with <name>" |

`404` for a key that is not the driver's, or a declined or expired invitation (it is no longer listed; the answer is final, the
company sends a new request).

## 11. Values reference

| Field | Values |
| --- | --- |
| `country` | `SG` Singapore, `MY` Malaysia, `TW` Taiwan, `TH` Thailand, `HK` Hong Kong |
| Password rules | at least 8 characters, a lower case letter, an upper case letter, a number and a special character (anything not a letter or digit). `422` `details.password`: "Password needs at least 8 characters", "Password needs an upper case letter, a number, and a special character" (lists what is missing) |
| `sign_in_method` | `code` (mobile code, also after Extra Verification), `password` (email and password), `biometric` |
| Error `code`s | `sign_in_expired` (§ 4), `confirm_needed`, `biometric_off`, `biometric_failed` (§ 5), `reset_expired` (§ 6), `email_needed`, `email_unverified`, `change_expired` (§ 7.4); others `invalid` |
| Rate limits | code / challenge steps 30 a minute per IP; code checks, password, biometric, reset: 10 a minute per IP and 5 a minute per mobile or email (`429`); off on staging |
| `membership.kind` | `own` (the company's own driver), `managed` (drives for a sub-contractor on the company's trips: show `employer_name`, "Managed by `managed_by`") |
| `membership.status` | `pending` (invitation), `active`, `past` (left) |
