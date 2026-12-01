# API issues found while wiring the Driver app

Mismatches between the Driver app API on staging (https://convoy-api-staging.convoy.sg) and its docs
(convoy-v3-api/.api-documents/driver/). Each endpoint is called on staging before it is wired; the scrubbed answers are
kept as test fixtures in test/fixtures/. The backend answers in fe-updates.md.

Last re-checked 2026-12-01 against convoy-v3-api 694a253 ("Update API for 30 Nov html version"). **Open: 4 (#35–#38).**
The next issue is #39. #22–#34 (design changes 24–29/11) are answered and live on staging: closed below; the app work
they need is under [Breaking now](#breaking-now-the-api-of-0112-already-on-staging). App-side gaps (the API has it,
the app doesn't use it yet) and features of the old app are under [Gaps](#gaps-app-side-2611).

## Open

New issues go here, newest on top, in the integration.md § 9 format:

    ## N. <Area> (dd/mm)
    ```
    Endpoint: METHOD /driver/...   (sample account)
    Got:      what staging answered
    Doc says: <doc>.md § x — what the doc says, and what the app does meanwhile
    ```

### 38. Company Profile: distance (01/12)
```
Endpoint: GET /driver/companies/driver-7 (Siti)
Got:      metrics { from 2026-10-19, total_trips 278, hours_driven 75.6, distance_km 14.5, avg_rating null }
Doc says: auth § 10.5: Distance tile from distance_km (example 112 trips, 3120.4 km)
Needs:    14.5 km for 278 trips looks wrong (seed with no km, or the sum misses most runs); 75.6 h for 278 trips too.
```

### 37. Seed: Siti's SSS AM 1 (run 1841) attendance against the records (01/12)
```
Endpoint: GET /driver/runs/1841 (Siti, 20/11)
Got:      Ethan Tan board_position 1, board_off_point true, boarded_at 06:30 (point 0's arrival), board_method qr, but
          point 1 is skipped (06:38, "Passengers are late"). Six children have board_position and alight_position 3;
          the records say boarded 5 at point 0 and alighted 5 at point 3.
Doc says: fe-updates 30/11 attendance: "Counts come from the records … recounted by the server after each attendance
          call and Complete"
Needs:    the seed to match the new rule (or the recount to run on seeded runs), so Plan shows the same numbers as the
          passenger list.
```

### 36. Docs say "Not deployed yet", but staging serves it, and sign-in breaks (01/12)
```
Endpoint: POST /driver/session/code { phone } → 400 bad_request "param is missing or the value is empty or invalid:
          country"; POST /driver/session { phone, code, device_name } → 422 "This phone has no device id"
Got:      everything in fe-updates 30/11 is on staging already (probed: /earnings, /sessions, PUT /shift,
          /shift/still_here, /companies/:key, /runs/:id/scan, the new config, session, profile, runs and passenger
          fields, the new-device step with dev_code). The app on staging today cannot sign in.
Doc says: fe-updates 30/11, every section: "Not deployed yet"; auth § 1: a missing country is 422 "Pick your region"
          (details.country)
Needs:    the docs to say what is live; a missing country answered 422 "Pick your region" like the doc, not the Rails
          400 text. Tell us before a breaking change reaches staging.
App:      sign-in must send country, device_id, platform and handle next: new_device (see Breaking now).
```

### 35. Earnings: November answers 500 (01/12)
```
Endpoint: GET /driver/earnings?month=2026-11 (Siti) → 500 internal_server_error, every time; ?month=2026-12, 2026-10,
          2026-09 → 200; Eric ?month=2026-11 → 200. ?month=2026-11-01 (Siti) → 500; ?month=nov (Eric) → 422
          "Month must look like 2026-11".
Doc says: earnings § 2: month YYYY-MM, any month in `months` (Siti's lists 2026-12 … 2026-09)
Needs:    Siti's November to load; a malformed month answered 422, not 500.
```

## Breaking now: the API of 01/12, already on staging

The current app breaks on staging, or shows wrong data, until these are done (fe-updates 30/11; probed 01/12 with
Siti, Eric and Tony):

| Area | What changed on the server | App today | Doc |
| --- | --- | --- | --- |
| Sign-in | `country` on `/session/code` and every sign-in; `device_id` (once per install, secure storage), `platform`; numbers must start with `+` | sends `{ phone }` / `{ phone, code, device_name }`: **cannot sign in** | auth § 1–3 |
| Sign-in | A code or password sign-in may answer `{ next: "new_device", email_masked, pending_token, expires_in }` for a verified email on a new phone → `POST /session/new_device` (staging gives `dev_code`) | expects a token (Eric now gets this step) | auth § 4 |
| Sessions | Several phones stay signed in; push token per phone | assumes one phone at a time (the "signed in elsewhere" 401 toast) | auth § 7.2 |
| Passwords | 8+ with lower, upper, number, special | phone checks 8 characters | auth § 11 |
| QR | `passengers[].qr_code` gone; `POST /runs/:id/scan { code, mode, position }` → `{ result, tone, text, passenger_id, name, set }` | matches `qr_code` on the phone: **every scan is unknown** | driving § 6.1 |
| Profile | `residential_status` is `Citizen`, `Permanent Resident`, `Work Pass`, `Other` (others 422); `id_label` FIN for Work Pass | offers Singapore Citizen / Employment Pass / S Pass / Work Permit: **saving fails** | profile § 7 |
| Profile | `completeness.items` keys `phone`, `personal_details`, `email_password`, `driving_licence`, `vocational_licence`, `photo`, `address`, each with `required`; `total` 7; `required_done` | maps the old keys `name`, `date_of_birth`, `licences` | profile § 1 |
| Bell | Answers with no company picked (account lines: requests, Welcome); `important`, `request`, `meta.important`; kinds `connection_request`, `welcome` | handles the old kinds only; Welcome lines show as unknown | notifications § 7 |
| Runs | `standby` on the card too, new shape `{ same, at_first_point, location, minutes, report_time, pickup_time, times }`; `null` when no standby step | model has the old Trip Details shape | runs § 1, § 4 |
| Attendance | `requires` null for ad hoc / charter / airport / disposal (Eric: all null) | already follows `requires` | runs § 1 |

New API the app can now build on (each was a #22–#34 question):

| Feature (change note) | API on staging |
| --- | --- |
| Shift, off-shift reminder (#22) | `PUT /driver/shift { on, at }` (`on_a_trip` 422), `POST /driver/shift/still_here`, `shift` in the session, `gps` idle/warm-up keys and `shift_reminder` in the config; positions off shift `recorded: 0, shift: false` |
| My Earnings (#23) | `GET /driver/earnings?month=` (`state` `ok` / `not_own_driver` / `no_earnings`), `earnings { visible, scope, own }` in the config; statement as data, PDF built on the phone |
| Account Security (#24) | `PATCH /driver/password`, `/password/code` → `/verify` → `/reset`, `GET /driver/sessions`, `DELETE /driver/sessions/others`, change mobile (`/mobile/code`, `/mobile/number`, `PATCH /mobile`), delete account (`/account/code`, `DELETE /account`, `notice` on sign-in) |
| Region, new device, email verify (#25) | `country`, `next: new_device`, `PATCH /profile/email` → `email_code` → `POST /profile/email/verify`, `account.email_verified` / `country` |
| Biometric log-in (#26) | `PUT` / `DELETE /driver/biometric`, `POST /biometric/code`, `POST /session/challenge`, `POST /session/biometric`; `this_phone.biometric` |
| Connection requests (#27) | bell kind `connection_request` with `request { key, state, company { verified }, requested_by, expires_at }`, 48 h auto-decline, push `data.kind` |
| Company Profile (#28) | `GET /driver/companies/:key` (verified, email, phone, website, metrics; pending ones too) |
| Licence capture (#29) | `POST /driver/licences/capture` (multipart, `kind`, `card_version` physical / digital, `expires_on`); `card_version`, `captured`, `captured_at`; counts without classes |
| Start with GPS off (#30) | `gps_off: true` on `start` / `disposal_start`; `gps_off_at` on runs |
| Standby (#31) | `standby_arrive`, `standby_leave`, `standby_skip` (errors `standby_open` …); `at_first_point` decided by the server |
| Attendance (#32) | `board_position` / `alight_position`, `board_off_point` / `alight_off_point`, `has_pass`; `position` on marks; re-save replaces; records recounted by the server |
| Rotating QR (#33) | `POST /runs/:id/scan` (checked: junk code → `not_on_trip`, danger, "Not on this trip"); offline = tick by hand |
| Drive list (#34) | a move to another bus with the same driver stays (`replacement.kind: "veh"`, "Replacement Vehicle"); `replaced` = Handed Over. Force End on a disposal (`end_odometer` null) |

## Gaps, app side (26/11)

An audit of the app against the docs (3a683a3) and the old app (`../../convoy_driver`). Not server issues: the API has
what is needed unless the last column says otherwise. Nothing here is fixed yet; remove a row when it is done.

### API not used, or used in part

| Area | Gap | Doc |
| --- | --- | --- |
| Push | `DELETE /driver/device` is never called (`removeDevice()` unused); the Trip Alerts toggle is saved on the phone only and doesn't stop pushes | notifications § 5.2 |
| Start | Swipe window fixed at `Constants.startWindowMinutes = 60`; `config.start_early_minutes` used by GPS only. `too_early` / `busy` show only as a toast | auth § config, driving § 2 |
| Start | No late-start warning: `config.late_warning_minutes` unused (the old app warned after 30 min) | driving § 2 "the app shows its warning from `starts_at`" |
| Force End | No `feedback` field in the sheet; not sent | driving § 10 |
| Disposal | End Disposal sends no `feedback` (server summary always used); `early_start`, `late_minutes`, start/end photos, release signature and the `extensions` history are not shown | disposal § 5, § 6 |
| Main contractor | Complete with `on_contractor_app` sends no `feedback`; the run card doesn't say "On {name}'s app" | driving § 12, runs § 1 |
| Attendance | `lat` / `lng` not sent; methods `card` / `palm` unused; QR scans sent on Confirm, not one call per scan | driving § 6 |
| Trip Details | Parsed, not shown: `standby` block, `series` ("Day n of N"), `trip_label`, `parent_phone2` (2nd Call Parent), passenger `boarded_at` / `alighted_at` / `board_method` / `marked_by`; Before You Go rebuilt on the phone instead of `before_you_go.skipped_points` | runs § 4, screen-map |
| Replaced | The temp-driver bar in Trip Details has fixed text without name, plate or `replacement.reason` (the Drive card shows "Handed to {name}" since 30/11) | runs § 1, § 4 |
| Managed drivers | `employer_name` parsed, never shown (the app shows the company name + Managed by) | auth § 6 |
| Vehicle | My Vehicle Today: no `current.photo`, no today's `handovers`, only the first pending switch; Vehicle History handovers text only (model drops `declared_at`, `highlights`, photos); no month picker for `?month=` | vehicle § 1, § 4 |
| Handover | The six side photos can't be marked up (`marked[<side>]`, `marks[<side>]` unused); not queued offline; a missing upload file is skipped silently | vehicle § 3 |
| GPS | `battery_pct`, `gsm_bars` not sent; `POST /positions` answer `vehicle: null` / `recorded: 0` ignored; geofence calls not queued offline and errors dropped; no geofence on disposal meeting points | gps § 1–3 |
| WebSocket | `runs_changed` doesn't reload `GET /driver/vehicle` or the Plan month dots; no socket on the company picker; `reject_subscription` ignored | ../websocket.md |
| Config | `date_format: dmon` shown as dmy | auth § config |

### Local-only or placeholder in the app

| Area | Gap |
| --- | --- |
| Settings | Arrival Sounds toggle saved but nothing plays (no audio code) |
| Settings | App Permissions screen is fixed text ("3 of 3 allowed"), not the real permission state |
| Settings | About: version fixed "v1.0.0 (1)"; "What's new" does nothing. Help Centre rows have no action; Terms / Privacy are one fixed line each |
| Settings | Bahasa Melayu and Tamil listed as "coming later" |
| My Vehicle Today | Fuel is a fixed "Diesel" (no API field) |
| Disposal | "Event Transport Coordinator" is a fixed label, not from `contacts` |
| Code | Leftovers: `Constants.mockLatency`, "mock camera" comment in `qr_scan_screen.dart`, CLAUDE.md still mentions `MockUserRepository.handovers` and a mock attachment viewer |

### Old app features not in the new app

| Feature (old app) | API |
| --- | --- |
| Forgot / reset password (email code → new password) | Live 01/12: auth § 6 |
| Change mobile number with an SMS code | Live 01/12: auth § 7.4 (email code, then new-number code) |
| Change email verified by a code (new app sets it without one) | Live 01/12: `email_code` → `POST /driver/profile/email/verify` (profile § 3) |
| "New device detected" email-code check | Live 01/12: auth § 4 (breaking, see above) |
| Forced update (`GET app_versions`, open the store) | **Not in the docs**: `GET /driver/config` has no version field |
| Region picker before sign-in | Live 01/12: `country` required (SG MY TW TH HK), one host |
| Biometric sign-in (Face / Touch ID) | Live 01/12: device key + signed challenge (auth § 5) |
| Sound cues on trip steps (on the way, arrive, leave, skip, count, end) | Phone-only |
| Screen kept on during a trip (wakelock) | Phone-only |
| Start Trip Early override (before the window, with a warning) | Server refuses `too_early` more than `start_early_minutes` before |
| "Start trip without passengers?" prompt | Phone-only (server checks on Leave: `count_needed` / `attendance_needed`) |
| Signed in on another phone: instant dialog over the socket (new app: toast at the next 401) | No longer applies: several phones stay signed in (01/12) |
| Passenger count sent with each GPS point, shown in the Android location notification | Not in gps.md |
| Road ETA from Mapbox / Google directions (new app: schedule + straight line) | No ETA field; needs a maps key |
| Profile photo crop; licence camera with a card frame; font size small / medium / large (new: on / off) | Phone-only |
| Company links in an in-app webview / PDF viewer (new: external app) | Phone-only |
| Crash reporting (Firebase Crashlytics) | Phone-only (Firebase project convoy-v3-transport-company) |

## Closed

All checked on staging. Numbers are kept so `API-ISSUES #N` references in old commits still match.

| # | Area | Outcome |
| --- | --- | --- |
| 1 | Session | `account.photo` documented |
| 2 | Session | Seed: `invited_at` = `joined_at` |
| 3 | Companies | Wrong-status messages name the company ("You already work with SimpleDrive") |
| 4 | Runs | `ended` with no times = not driven; the app shows "Ended" alone |
| 5 | Runs | Seed: sample runs from today |
| 6 | Trip Details | `points[].note` null on School Bus; `parent_phone2` documented |
| 7 | Trip Details | `driver_end`, `driver_feedback`, contact roles and notes documented |
| 8 | Session | `account.name` null until filled in; the app falls back to `name_on_record` |
| 9 | Trip Details | Point record fields and `left_early` documented |
| 10 | Driving | Count before Start answers `not_started` |
| 11 | Driving | Any action on a run never started answers `ended` (`disposal_start` included) |
| 12 | WebSocket | A bad ticket gets the `disconnect` frame |
| 13 | Notifications | `run.open` on bell lines; the app uses it and dims `open: false` lines |
| 14 | Vehicle History | Counts only runs the driver started |
| 15 | Sample data | Seed bug, fixed 23/11: Siti's SSS AM 1 (run 1841, 20/11) has `left_early: { missing: 1 }`, a skipped point and feedback; runs 603 force ended (Accident) and 605 skipped |
| 16 | Driving | Main contractor app built 23/11: `contractor { name, requires_app, choice, chosen_at }` on every run card, `POST /runs/:id/app_choice`, `complete` with `on_contractor_app`. Wired; the phone-only `extChoice` is gone. Checked: the card field, `not_started`, `not_required`; the success path (Eric's NYP Industry Visit, from 15:00 SGT) not driven yet |
| 17 | Profile | Update with Singpass: not planned. The button stays hidden; verified fields stay locked |
| 18 | Notifications | Push built 23/11 (`PUT` / `DELETE /driver/device`, a push per new bell line). Wired 25/11 on Firebase convoy-v3-transport-company |
| 19 | Environments | Staging only, no production API yet: the prod flavor and CI keep staging until a host is announced |
| 20 | Push | Firebase project is convoy-v3-transport-company (fe-updates 25/11); the app moved there 25/11 |
| 21 | Push | Concurrent `PATCH` / `PUT /driver/device` answered 500; fixed 25/11: all 204, the last wins (checked: 3 at once, same and different tokens). The app still sends one at a time |
| 22 | Shift | Built 30/11: `PUT /driver/shift`, `/shift/still_here`, `shift` in the session, GPS modes and `shift_reminder` in the config. Live on staging (checked 01/12) |
| 23 | Earnings | Built 30/11: `GET /driver/earnings?month=`, `earnings { visible, scope, own }` in the config; PDF made on the phone. Live (Siti's November: #35) |
| 24 | Account Security | Built 30/11: forgot / change password, sessions list and log out others (several phones allowed), change mobile, delete account with 30 days. Live |
| 25 | Sign-in | Built 30/11: `country`, `device_id`, new-device email code, email verify code. Live and breaking (#36) |
| 26 | Biometric | Built 30/11: device key, challenge, `/session/biometric`. Live (not probed: needs a key) |
| 27 | Connection requests | Built 30/11: bell kind `connection_request`, `request`, 48 h expiry, bell without a company. Live (Siti: `meta.important` 1) |
| 28 | Company Profile | Built 30/11: `GET /driver/companies/:key`. Live (distance: #38) |
| 29 | Licence capture | Built 30/11: `POST /driver/licences/capture`, `card_version`; completeness without classes. Not probed (upload) |
| 30 | GPS-off start | Built 30/11: `gps_off: true` on start / disposal_start, `gps_off_at` on runs (field seen) |
| 31 | Standby | Built 30/11: standby on the card in a new shape, `standby_arrive` / `leave` / `skip`, `at_first_point`. Card field live (Siti's shuttles) |
| 32 | Attendance | Built 30/11: positions on passengers and marks, re-save replaces, server recounts. Fields live (seed: #37) |
| 33 | Rotating QR | Built 30/11: `POST /runs/:id/scan`, `qr_code` removed, `has_pass`. Live |
| 34 | Drive list | Answered 30/11: same-driver moves stay with "Replacement Vehicle"; `replacement.kind` in Trip Details (`veh` seen) |
