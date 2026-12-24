# Convoy App API — Front-end Guide

The consumer phone app of Convoy (parents, staff who ride a company shuttle, people who book buses). Design reference:
`Convoy App.dc.html`. It uses this API only.

**Status (2026-11-16):** built and documented here: account and sign-in, Mobile and Emails, Household, Organisations,
School Bus (page, Bus Information, Request School Bus, Application Status, Renew / Change Service / Stop, Change of Address),
Fees and CCA Bus, Shuttles, Bookings, Home, Activity, the Alerts inbox and Live Tracking. Phase 4b (Bus Not
Required, School Calendar, Contact + Report an Issue, Stop Photos) is in [school.md](school.md) § 10–13 (30/11/2026). Child Login (parent QR, Child Sign-In, child session, boarding pass key) is in [child.md](child.md) +
[household.md § 10](household.md#10-child-login) (30/11/2026); the child's Home, My Stops, Account and bell are in [child.md](child.md) § 8–12, Ask My Parent and Watch Live in § 13–14 (30/11/2026). A few HTML screens are not built by decision (Discover, Language, Send Feedback,
Download My Data, prepaid school bookings): [screen-map.md § Not built](screen-map.md#not-built).

Start with [screen-map.md](screen-map.md): every screen, sheet and button of the HTML → the call → the section that
explains it (or "FE only" / "Not built").

## Documents

| Area | Document |
| --- | --- |
| Screen and button → call | [screen-map.md](screen-map.md) |
| Log In (Mobile, Email, Work), Create Account, new phone, Face ID, Forgot / Set / Change Password, the session, Sign Out, several phones, push token, `profile_required`, rate limits | [auth.md](auth.md) |
| Create Your Account, Account (name, photo, notifications), Mobile and Emails, Suggest Convoy, Delete Account | [account.md](account.md) |
| What's new in each version (public call, no screen in the HTML yet) | [whats-new.md](whats-new.md) |
| Household: Set Up Your Family, children, Quick / Manual Invite, Asked to Join, Accept / Not Me, adult photo, Authorised Guardians, Delete Family, Child Login (parent side) | [household.md](household.md) |
| Child mode on the child's phone: Child Sign-In, the child token, boarding pass key, child WebSocket, Home, My Stops, Account, bell + push, Ask My Parent, Watch Live | [child.md](child.md) |
| School Bus (parents): School Bus page, Bus Information, Request School Bus, Application Status, Renew / Change Service / Stop, Change of Address, Bus Not Required, School Calendar, Contact + Report an Issue, Stop Photos | [school.md](school.md) |
| Fees (bills, payments, invoice, Pay: simulated) and CCA Bus per ride (next week, pay to confirm, Not Riding, Same Days Every Week) | [fees.md](fees.md) |
| Shuttles (staff): employer route list, tags, pins, My Usual Shuttle, route page (14-day strip, timings, buses, changes, stops, bell), View Schedule, Alert Settings, Pause Alerts, the change alerts | [shuttles.md](shuttles.md) |
| Bookings: accounts (Personal, school / company), list, booking detail, New Booking (estimate, approval preview, Pay Myself), Pick a Point, Accept Changes / Can't Accept, Cancel (charge first), Book Again, Track Buses | [bookings.md](bookings.md) |
| Home (greeting, invitations, notice banners + dismiss, Up Next, tiles + badges, Get Started), Activity, the Alerts inbox (filter, read, Mark All Read, every alert kind and when it is written), Live Tracking (10-minute rule, privacy) | [home.md](home.md) |
| Changes the app must make (newest first) | [fe-updates.md](fe-updates.md) |
| Live updates: the WebSocket (ticket, AppChannel for alerts, TrackChannel for Home / Live Tracking / shuttle route / Track Buses, reconnecting); no polling | [../websocket.md](../websocket.md) |

Apidog: import [`../convoy-v3-api.openapi.json`](../convoy-v3-api.openapi.json); the Convoy App's calls are in the folder
**Convoy App** (security scheme `appAuth`).

## Conventions

The shared rules (JSON in snake_case, `{ data }` answers, the error format, rate limits, signed file links) are in
[../README.md](../README.md). For the app:

- Every path starts with **`/api/v1/app`**. Examples in these documents leave out `/api/v1`.
- One **account per person**, not per company, with a mobile, a personal email and work emails
  ([account.md § 4](account.md#4-mobile-and-emails)).
- **Log In** (tabs Mobile | Email | Work): mobile → one-time code; personal email → password; work email → code (never a
  password). Log In never creates an account except the Work tab; **Create Account** is its own 4-step flow. A phone the
  account has not used gets a second code; Face ID per phone; Forgot Password by code ([auth.md](auth.md)). Codes to an
  email are emailed (random in production; `123456` on staging); codes to a mobile are `123456` until SMS is set up. Every log-in sends `device_id`. Send `Authorization: Bearer <token>`
  on every call. The token has its own scope: a Convoy OS, Client Portal or Driver app token gets `401` here, and an app
  token gets `401` on their endpoints.
- **Several phones at once**: each sign-in has its own token; Sign Out ends only that phone.
- Until **Create Your Account** is done (first and last name, Terms accepted) every call other than the session, the
  profile, Mobile and Emails and the push token answers `403` with `code: "profile_required"`
  ([auth.md § 12](auth.md#12-profile_required)). The sign-in answer says it too: `account.profile_complete: false`.
- **Errors**: `{ "error": { "code", "message", "details" } }`. `message` is written for the person and can be shown as
  is; `details.<field>` names the field of a form. `400` a required parameter is missing, `401` signed out, `403`
  `profile_required`, `404` not the person's own, `422` a rule or a wrong code, `429` too many tries (`Retry-After`).
- **Files** (account, adult and child photos): `multipart/form-data`, JPEG / PNG / WebP / HEIC. A file comes back as
  `{ url, name, size, content_type, thumb_url }`: signed links valid for an hour that need no header (an image
  source); fetch the account again for fresh links.
- **Push**: every new inbox alert is pushed to each phone that registered its token ([auth.md § 11](auth.md#11-several-phones-and-the-push-token))
  while Notifications › Push is on ([home.md § 4.1](home.md#41-push-notifications)). Every alert is in the inbox too (`GET /app/alerts`).
- Names shown to people (`display_name`) follow **Show My Name As** (`name_order`): "Rachel Tan" or "Tan Rachel".

## Sample accounts (staging and local seed)

Log In: **Mobile** tab = the mobile + code `123456`; **Email** tab = the personal email + password **`Convoy123!`**;
**Work** tab = the work email + code `123456`. A phone the account has not used gets a second code (`123456` too) when
it has both a mobile and a personal email.

| Log in with | Person | Good for |
| --- | --- | --- |
| `+65 9188 2045` or `rachel.tan@gmail.com` / `Convoy123!` | Rachel Tan (parent) | a mobile, a personal email and a password; new-phone code; Admin and Billing Contact of the **Tan Family** (2 children, a live invite link); **School Bus**: Ethan rides at St. Stephen's (a Change of Address waits for Agree; Live Tracking, boarded / alighted yesterday, running late this morning; Bus Not Required on 2 school days (Pick-up, Sick "Fever"); a report IS-0001 "Bus was late"; SimpleDrive asks for photos of his stop), Lucas has an AY 2027 application with the registration fee unpaid; **Fees**: Term 3 paid in the app, Term 4 due, the registration fee; **CCA Bus**: a ride the bus did not run (S$8 credit), Same Days Every Week Tue + Thu, a ride next week booked with that credit; **Bookings** (Personal with SimpleDrive): one paid by PayNow waiting for confirmation (receipt in a company name), one paid by card and confirmed; a full **Alerts** inbox and Home (Early Dismissal notice banner) |
| `+65 9177 3301` | David Tan (parent) | mobile only (Secure your account: "Add a personal email and a password…"); Father in the Tan Family (sees Ethan's bus and alerts, no Fees: `403 billing_only`); try Change Mobile with Rachel's number (after adding a personal email) to see a mobile move |
| `+65 9650 1187` | Tan Mei Ling (grandparent) | has a Tan Family invite waiting: Accept / Not Me |
| `rachel.tan@google.com` (Work tab) | Rachel Tan (Google staff) | work email only: no mobile, no personal email, no password (Secure your account: work-only wording); **Shuttles**: Google Asia Pacific link accepted, My Usual Shuttle = MBC Campus Shuttle 07:45 from Alexandra Road (pinned), next weekday a relief driver on the 07:45 and another bus on the 08:15, a Cross-site run cancelled the day after; a shuttle notice in the inbox |
| `+65 9166 7720` or `priya_nair@moe.edu.sg` (Work tab) | Priya Nair (St. Stephen's teacher) | a mobile and a work email (a Work-tab log-in on a new phone sends the second code to the mobile); **Bookings**: St. Stephen's account (accepted) with a booking waiting for Ms Lim's approval, a confirmed one and one changed by SimpleDrive (Accept / Can't Accept); also Personal |

| `meilin.ong@gmail.com` / `Convoy123!` | Mei Lin Ong | signed up by email, no mobile (Secure your account: "Add a mobile number…") |
| `+65 9122 6688` or `daniel.lim@gmail.com` | Daniel Lim | a mobile and a personal email but **no password**: the Email tab answers `no_password`, Forgot Password sets one (Secure your account: "Set a password…"); **no bus** cases: Dylan has only the ride home, Emma is not on a route yet |

Any other mobile or personal email can **Create Account** (`profile_complete` is `false` until Your Name is saved); any
other work email creates an account on the **Work** tab. Log In with something no account has answers `no_account`.
