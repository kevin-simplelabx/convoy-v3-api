# Convoy App — Log In, Create Account, passwords, Face ID, session

Log In (tabs **Mobile | Email | Work**), Create Account (4 steps), the new-phone code, Log In With Face ID / Fingerprint,
Forgot Password, Set / Change Password, the session, Sign Out, the push token, and the rules every call follows:
`profile_required`, codes, rate limits. Conventions: [README.md](README.md). Paths start with `/api/v1`.
Screens: V2 `Convoy App.dc.html` (`v.signin`, `v.signup`, `v.otp`, `v.setup`, `v.secure`, `v.bioAsk`, `v.forgot`, `v.newpw`).

## Contents

1. [The rules in short](#1-the-rules-in-short)
2. [Log In, Mobile tab](#2-log-in-mobile-tab)
3. [Log In, Email tab](#3-log-in-email-tab-post-appsessionemail)
4. [Log In, Work tab](#4-log-in-work-tab)
5. [New phone: the second code](#5-new-phone-the-second-code)
6. [Create Account](#6-create-account)
7. [Log In With Face ID / Fingerprint](#7-log-in-with-face-id--fingerprint)
8. [Forgot Password](#8-forgot-password)
9. [Set / Change Password (Log-in card)](#9-set--change-password-log-in-card-put-apppassword)
10. [The session and Sign Out](#10-the-session-and-sign-out)
11. [Several phones and the push token](#11-several-phones-and-the-push-token)
12. [profile_required](#12-profile_required)
13. [Codes and rate limits](#13-codes-and-rate-limits)
14. [Values reference](#14-values-reference)

---

## 1. The rules in short

- **Log In never creates an account**, except the **Work tab**. A mobile or email no account has answers `no_account`
  **before** any code or password: show "No account with {x} yet. Check for a typo, or create an account with it" +
  **Create Account** (keep what was typed).
- Mobile logs in with a **code**. A personal email logs in with a **password**. A work email logs in with a **code** each
  time, **never a password**.
- Password: **8+ characters, a letter and a number**. It belongs with the personal email: an account sets one only once it
  has a personal email.
- Every log-in sends the phone: **`device_id`** (required; your own id for the install, kept in the keychain / keystore,
  up to 200 characters), `device_name` ("Pixel 8"), `platform` (`ios` / `android`, optional).
- On a phone the account has not used before, a **second code** goes to the account's other personal contact (§ 5).
- Errors are `422` with `error.code` (show `error.message`): `no_account`, `account_exists`, `wrong_password`,
  `no_password`, `work_email`, `personal_email`, `email_needed`, `confirm_needed`, `sign_in_expired`, `reset_expired`,
  `biometric_off`, `biometric_failed`, or `invalid` (a form field, `details`).
- **Codes to an email are emailed** (random in production; always `123456` on staging, which also emails them only to
  allowed test domains). **Codes to a mobile are `123456` and not sent** until SMS is set up. Nothing changes in the app
  when real codes start.

## 2. Log In, Mobile tab

### 2.1 `POST /app/session/code` (public)

`{ mobile }` → `{ "data": { "kind": "mobile", "value": "+6591882045", "display": "+65 9188 2045", "expires_in": 600 } }`

- `mobile`: a mobile of **any country**, with its country code (country picker), spaces and dashes allowed. Without a
  code it is a Singapore number. Singapore needs 8 digits starting with 8 or 9 (`422` "Enter an 8-digit Singapore mobile
  number"); other countries need a full number (`422` "Enter the full mobile number with its country code").
- `value` is E.164 (`+6591882045`, `+60123456789`); `display` is formatted ("+65 9188 2045", "+60 12-345 6789"). Masked
  numbers read "+65 **** 2045", other countries "+60 **** 789". This applies to every mobile field of the app (Create
  Account, Change Mobile, Confirm it is you, Family invites, booking contact).
- `422 no_account` when no account has it (no code is made).
- `422` "Too many codes asked for. Try again in an hour" (5 an hour per mobile, § 13).

### 2.2 `POST /app/session` (public)

`{ mobile, code, device_id, device_name, platform }` → the session (§ 10) **with** `token`, or the new-phone step (§ 5).

```json
{ "data": {
  "token": "eyJhbGciOi...", "token_type": "Bearer", "expires_at": "2026-12-30T10:15:00+08:00",
  "account": {
    "id": 1, "first_name": "Rachel", "last_name": "Tan", "name_order": "first", "display_name": "Rachel Tan",
    "delete_requested_at": null, "profile_complete": true, "needs_identity": false, "photo": null,
    "notifications": { "push": true, "sms": false, "email": true },
    "login": { "password_set": true, "personal_mobile": true, "personal_email": true, "work_only": false },
    "this_phone": { "biometric": false, "sign_in_method": "code" },
    "identities": [ { "id": 1, "kind": "mobile", "tag": "personal", "value": "+6591882045", "display": "+65 9188 2045" } ]
  }
} }
```

- `422` "That code is not right. Try again" (`details.code`); "That code has expired. Send a new one" (no code asked for,
  used, older than 10 minutes, or 5 wrong tries).
- `422` "This phone has no device id" (`details.device_id`); "Unknown platform".
- Logging in within 30 days of Delete Account cancels it (`delete_requested_at: null`).

## 3. Log In, Email tab: `POST /app/session/email`

Public. `{ email, password, device_id, device_name, platform }` → the session, or the new-phone step (§ 5).

Answers, checked in this order (`422`, `error.code`):

| `code` | When | `message` (show it) |
| --- | --- | --- |
| `no_account` | no account has the email | "No account with {email} yet. Check for a typo, or create an account with it" |
| `work_email` | it is a work email (R3) | "This is a work email. Use the Work tab." → switch to the Work tab with the email |
| `no_password` | the account has no password yet (R1) | "No password set yet. Log in with your mobile number" (no mobile on the account: "No password set yet. Tap Forgot Password to set one") |
| `wrong_password` | wrong password | "Wrong password. Try again or tap Forgot Password" |

**Forgot Password?** under the password field: § 8.

## 4. Log In, Work tab

"For staff shuttles and company bookings. We send a code to your work email each time, no password. New here? This also
creates your account."

### 4.1 `POST /app/session/work/code` (public)

`{ email }` → `{ kind: "email", value, display, expires_in }`.

- `422 personal_email` "This looks like a personal email. Log in with the Email tab, or enter your work email." for
  Gmail, Outlook and the other personal providers, and for an email someone has as their **personal** email → show
  **Use Email Tab**.
- The answer never says whether the email has an account.

### 4.2 `POST /app/session/work` (public)

`{ email, code, device_id, device_name, platform }` →

- an account with that work email: the session, or the new-phone step (§ 5);
- **no account: it is created here** (the only log-in that creates one): the session with `profile_complete: false` and
  `login.work_only: true` → **Your Name** ("Last step", [account § 1](account.md#1-create-your-account-patch-appprofile)),
  then the Face ID offer (§ 7), then Home.

**Work tab only (Q11):** a **new** account also gets `work_link` beside `account`:

```json
"work_link": { "linked": [ { "id": 31, "organisation": "Google Asia Pacific", "company": "SimpleDrive" } ],
               "message": "Google Asia Pacific added you. Its shuttle is on Home",
               "name_guess": { "first_name": "Rachel", "last_name": "Tan" } }
```

- `linked` not empty: the work email's domain is **Live** on a client's Staff Access, so the shuttle is linked **at once**
  (accepted, no Accept card, no invitation alert). Prefill Your Name with `name_guess` (`null` when the email does not
  look like a name), then flash `message` after Your Name.
- `linked: []` (`message`, `name_guess` null): nothing is linked; Your Name stays empty; Home shows the **Request Access**
  card ([home § 1](home.md#1-home-get-apphome), `work_access`). The same answer whether or not the company is on Convoy.
- Absent on every later log-in. A work email added in Mobile and Emails keeps Accept / Not Me (organisations § 3).
- Booking links (a client user with that email) are still offered as an invitation (Accept / Not Me) on Home.

## 5. New phone: the second code

Any log-in (mobile code, email password, work code) on a phone **this account has not used before** answers, instead of
the session:

```json
{ "data": { "next": "new_device", "sent_to": { "kind": "email", "display": "r***l@gmail.com" },
            "pending_token": "eyJfcmFpbHMi...", "expires_in": 600 } }
```

Show **New Phone**: "This phone has not been used with your account before. To keep your account safe, we also sent a code
to your other contact." with `sent_to.display` (**masked**: the person has not proved who they are yet).

| Logged in with | Second code to |
| --- | --- |
| mobile | the personal email |
| personal email (password) | the mobile |
| work email | the mobile, else the personal email |

- **No second code** (the session comes at once) when the account has only one contact, only work emails, or no personal
  contact of the other kind (R4); after Create Account; after Forgot Password (R5); with Face ID (the phone is known).
- `POST /app/session/new_device` `{ pending_token, code }` → the session. Wrong / expired code as in § 2.2.
- `POST /app/session/new_device/code` `{ pending_token }` → the same answer with a new code (Resend).
- The pending token lasts 10 minutes, is for this account and phone only, and dies when the password or the contacts change:
  `422 sign_in_expired` "This log-in has expired. Log in again" → back to Log In.
- Once in, the phone is known: the next log-in on it needs no second code. Each phone is known separately.

## 6. Create Account

"Don't have an account? **Create Now**" on Log In. Four steps; the step number is shown at the top.

### Step 1 — `POST /app/signup/code` (public)

`{ mobile }` **or** `{ email }` → `{ kind, value, display, expires_in }`.

- `422 account_exists` "There is already an account with {x}." → **Log In Instead** (open Log In with it).
- An email here is always the **personal** email, even at a company domain (R2). Hint under the field: "Use an email that
  is yours, not your work email." Small link "Riding your company's shuttle? **Use Your Work Email**" → Log In, Work tab.
- An account that started Create Account but never finished Your Name is **not** "already an account": its code carries on
  with that account.

### Step 2 — `POST /app/signup` (public)

`{ mobile | email, code, device_id, device_name, platform }` → the session with `token` and `profile_complete: false`.
Title "Verify Mobile" / "Verify Email". No new-phone code.

### Step 3 — Your Name

`PATCH /app/profile` (first name, last name, Show My Name As, terms): [account § 1](account.md#1-create-your-account-patch-appprofile).

### Step 4 — Secure Your Account

| Signed up with | Fields | Calls | **Later** |
| --- | --- | --- | --- |
| mobile | Personal Email, Password, Confirm Password | `POST /app/identities/code` then `/verify` with `{ kind: "email", tag: "personal", value, password, password_confirmation }`: the password is saved **only once the email is verified** ([account § 4.2](account.md#42-add-code-then-verify)) | skips the email **and** the password |
| email | Password, Confirm Password (required: "Set a password that meets every rule. You log in with it"), Mobile Number | `PUT /app/password { password, password_confirmation }` (§ 9), then `POST /app/identities/code` / `/verify` for the mobile | "Later, Skip the Mobile": keeps the password, skips the mobile |

Then the **Face ID offer** (§ 7, "Turn On" / "Not Now"; not shown when the phone has neither), then Home. The account's
`login` flags drive the **Secure your account** card on Home ([account § 2](account.md#2-the-account-get-appprofile)).

## 7. Log In With Face ID / Fingerprint

Same scheme as the Driver app: the phone makes an **ECDSA P-256** key pair kept behind its biometrics; the server keeps the
public key for **this phone** and logs in whoever signs a fresh challenge with the private key. Per phone; off for a new
phone until turned on.

### 7.1 Turn on: `PUT /app/biometric`

`{ public_key, password | code }` → `{ "data": { "biometric": true, "enabled_at": "..." } }`

- `public_key`: the public key, DER SubjectPublicKeyInfo, Base64 (PEM accepted). `422` "This key cannot be used" otherwise.
- Within **10 minutes** of a code or password log-in (the offer after Create Account / Your Name), nothing else is needed.
- Later (Account Details › Log-in card switch, R6): send the **`password`**, or a **`code`** from
  `POST /app/biometric/code` → `{ sent_to: { kind, display }, expires_in }` (to the mobile, else the personal email,
  else the work email). Neither → `422 confirm_needed` "Confirm it is you first"; a wrong password → `422 wrong_password`.
- One key per phone: turning it on for another account on the same phone turns the first one off.

### 7.2 Turn off: `DELETE /app/biometric` → `204` (this phone).

Also turned off: Change Password (other phones), Forgot Password (every phone), Delete Account (every phone). Sign Out
keeps it on (the Log In screen still shows **Log In With Face ID**).

### 7.3 Log in

1. `POST /app/session/challenge` `{ device_id }` → `{ challenge, expires_in: 120 }`. `422 biometric_off` when Face ID is
   not on for this phone (hide the button).
2. Sign the `challenge` string (UTF-8 bytes) with the private key, **SHA-256**, DER signature, Base64.
3. `POST /app/session/biometric` `{ device_id, challenge, signature, device_name, platform }` → the session (no new-phone
   code). `422 biometric_failed` "Face ID did not work. Log in with your password or a code" → fall back to the Mobile /
   Email tabs (R7). A challenge works once, for 2 minutes.

`account.this_phone.biometric` (session, profile) = the switch on the Log-in card.

## 8. Forgot Password

Log In, Email tab › **Forgot Password?** → email → code (title "Reset Password") → **New Password** → **Save and Log In** →
Home ("Password changed. You are logged in"). Box under it: "No longer have this email? Log in with your mobile number
instead…" → **Log In With Mobile**.

1. `POST /app/password/code` `{ email }` → `{ kind, value, display, expires_in }`. `422 no_account` "No account with this
   email. Check for a typo"; `422 work_email` "This is a work email. Use the Work tab." (work emails have no password).
2. `POST /app/password/verify` `{ email, code }` → `{ reset_token, expires_in: 900 }` (wrong / expired code as § 2.2).
3. `POST /app/password/reset` `{ reset_token, password, password_confirmation, device_id, device_name, platform }` → the
   session with `token` (this phone is logged in, **no new-phone code**, R5).
   - `422` "Set a password that meets every rule" with `details.password` (e.g. `["needs a number"]`) /
     `details.password_confirmation` (`["doesn't match Password"]`).
   - `422 reset_expired` "This reset has expired. Ask for a new code" (15 minutes, works once).
   - **Every other phone is signed out** and Face ID is turned off on every phone (someone may know the old password).

It also sets a first password for an account that never had one (R1).

## 9. Set / Change Password (Log-in card): `PUT /app/password`

Account › Account Details › Log-in card › Password: **Set** (`login.password_set: false`) or **Change**.

`{ password, password_confirmation, current_password }` → `{ "data": { "password_set": true, "signed_out": 1 } }`

- **Set** needs a personal email: `422 email_needed` "Add a personal email first, then set a password" (the card says "Add a
  personal email first, then set a password" and opens Add Personal Email, which asks the password itself).
- **Change** needs `current_password`: `422 wrong_password` "Current password is wrong".
- Rules as § 8. Show "Password set. You can log in with your email" / "Password changed".
- Change signs out **every other phone** and turns their Face ID off; `signed_out` = how many sign-ins ended. Set signs
  out nobody (`0`).
- `PATCH` works the same.

## 10. The session and Sign Out

### 10.1 App start: `GET /app/session`

→ `{ "data": { "account": { ... }, "splash_audiences": [...] } }`: the same `account` as § 2.2, **without** `token`. `401` = signed out;
`profile_complete: false` = Your Name; `needs_identity: true` = the banner in [account § 2](account.md#2-the-account-get-appprofile).

- `login`: `password_set`, `personal_mobile`, `personal_email`, `work_only` (Log-in card, Secure-your-account card).
- `this_phone`: `biometric` (Face ID on for this phone), `sign_in_method` (`code`, `password`, `biometric`).

`splash_audiences` (also on every log-in answer that returns the session) = which tagline pools the person belongs to,
for the logged-in splash: any of `parent` (a Family with a child), `corporate` (an accepted staff shuttle link of a
company), `school_staff` (an accepted link of a school); `["general"]` when none. Pick the line on the phone, see § 10.4.

### 10.2 Sign Out: `DELETE /app/session`

→ `204`. Ends **this phone's** sign-in only and removes its push token; Face ID stays on for the phone.

### 10.3 Child Sign-In (child mode)

Log In › **Child Sign-In** (top right) is not an account log-in: the child's phone scans a parent's Child Login QR and gets
a **child token** (`cvc_…`) that works only on `/app/child/*` (and parent tokens do not work there). No expiry, no Sign
Out for the child. Everything: [child.md](child.md); parent side: [household § 10](household.md#10-child-login).

### 10.4 Splash taglines: `GET /app/taglines` (public)

No token. → `{ "data": [ { code, audience, tagline, min_age, max_age, signature } ], "meta": { count } }`: every **active**
line of the bank (183 seeded: `kids` 59, `general` / `parent` / `school_staff` / `corporate` 31 each) in bank order. `audience`
is `kids | general | parent | school_staff | corporate`; `min_age` / `max_age` only on `kids`; `signature` = the audience's
first-launch "…Really." line (K21, K52, G00, P00, S00, C00). Not translated. The internal pop-culture `reference` is never sent.
Sends an `ETag` (+ `Cache-Control: public, max-age=300`): keep the list on the phone and revalidate with `If-None-Match` (`304`).

Picking stays on the phone (as in the prototype): kids mode → `kids` lines whose age range holds the child's age; otherwise
the lines of the `splash_audiences` (without `general`) plus the first `max(3, 25 %)` `general` lines (all `general` when the
person has no other audience); a shuffle bag per audience set; the first launch for that set shows its `signature` line;
no lines → "The bus is coming. Really." Throttled 60 per minute per IP.

## 11. Several phones and the push token

- A person can be signed in on several phones at once; each sign-in has its own token (`device_name`).
- Delete Account signs out every phone and turns Face ID off ([account § 6](account.md#6-delete-account-delete-appprofile)).

### 11.1 Register the push token: `PATCH /app/device`

`{ device: { platform, push_token } }` → `204`. `platform` is `ios` or `android`; `push_token` is the FCM token (up to 4096
characters; with Firebase on iOS too, give the FCM token, not the raw APNs one). `PUT` works the same. Call it after
log-in and whenever the OS gives a new token. Works before Your Name.

- One token per sign-in: a second call replaces the first. A token that another sign-in registers moves to that sign-in.
- Calls sent at the same moment are fine: they wait for each other, each answers `204`, and the last one wins.
- Flat parameters (`{ platform, push_token }`) are accepted too.
- `422` an unknown `platform` (`details`); `400` / `422` when `push_token` is missing.
- New inbox alerts are pushed to it ([home § 4.1](home.md#41-push-notifications)).

### 11.2 Remove it: `DELETE /app/device` → `204`. Sign Out removes it too.

## 12. `profile_required`

Until Your Name is saved (first + last name, terms), every call except the ones below answers
`403 { "error": { "code": "profile_required", "message": "Create your account first" } }`.

Reachable before Your Name: every public call above (Log In, Create Account, Forgot Password, Face ID log-in),
`GET` / `DELETE /app/session`, `GET` / `PATCH /app/profile`, all of `/app/identities`, `PATCH` / `DELETE /app/device`.
`PUT /app/password`, `/app/biometric`, `DELETE /app/profile` and `POST /app/company_suggestions` need a finished account.

Read `account.profile_complete` from the log-in answer or `GET /app/session`; the `403` is the safety net.

## 13. Codes and rate limits

Every code (log in, Create Account, Work tab, new phone, Forgot Password, Confirm it is you, add / change a contact):

| Rule | Value |
| --- | --- |
| Works | once |
| Lifetime | 10 minutes (`expires_in`) |
| Wrong tries | 5, then it is "expired" |
| A new code | replaces older unused codes of the same purpose for that mobile / email |
| Codes asked for | 5 an hour per mobile / email (`422` "Too many codes asked for. Try again in an hour") |

Per request (`429`, usual body, `Retry-After` header):

| Calls | Limit |
| --- | --- |
| Code and challenge steps: `session/code`, `session/work/code`, `session/new_device/code`, `session/challenge`, `signup/code`, `password/code`, `identities/code`, `identities/confirm/code`, `biometric/code` | 30 a minute per IP |
| Credential checks: `POST session`, `session/email`, `session/work`, `session/new_device`, `session/biometric`, `signup`, `password/verify`, `password/reset`, `identities/verify`, `identities/confirm` | 10 a minute per IP, and 5 a minute per mobile / email typed (any IP) |
| Child Sign-In: `POST /app/child/session` | 10 a minute per IP |
| `POST /app/session/email` | 20 an hour per email (any IP) |
| Signed-in checks: `PUT /app/password`, `POST /app/identities/confirm`, `PUT /app/biometric` | 10 per 10 minutes per account |
| every `/api/` call | 300 a minute per IP |

```json
HTTP 429  Retry-After: 42
{ "error": { "code": "too_many_requests", "message": "Too many tries. Try again in 42 seconds", "details": { "retry_after": 42 } } }
```

Show `message` as is, and disable the button for `details.retry_after` seconds.

## 14. Values reference

| Field | Values |
| --- | --- |
| `kind` (identity) | `mobile`, `email` |
| `tag` (identity) | `personal`, `work` (a mobile is always `personal`) |
| `name_order` | `first` ("Rachel Tan"), `last` ("Tan Rachel") |
| `platform` | `ios`, `android` |
| `this_phone.sign_in_method` | `code`, `password`, `biometric` |
| `next` | `new_device` |
| error `code` | `no_account`, `account_exists`, `wrong_password`, `no_password`, `work_email`, `personal_email`, `email_needed`, `confirm_needed`, `sign_in_expired`, `reset_expired`, `biometric_off`, `biometric_failed`, `profile_required`, `too_many_requests`, `invalid`, `unauthorized`, `not_found`, `bad_request` |
