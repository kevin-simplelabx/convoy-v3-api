# API issues found while wiring the Driver app

Mismatches between the Driver app API on staging (https://convoy-api-staging.convoy.sg) and its docs
(convoy-v3-api/.api-documents/driver/). Each endpoint is called on staging before it is wired; the scrubbed answers are
kept as test fixtures in test/fixtures/. The backend answers in fe-updates.md.

Last re-checked 2026-12-24 against convoy-v3-api 36cf695 (V7, on staging). **Open: 2** (#54 v10 notes: cancelled trips and attendant legs; #53, unstarted Shuttle runs still `ended`). #52 (v9 notes) answered by V7 and built 24/12.
#45 (live flight status) stays postponed by the backend. #49 (v7 notes) and #50 (v8 status message) are answered and
built (21/12), see [Closed](#closed). The next issue is #55 (#42–#44 were dropped 03/12; #51 is a Convoy OS issue).
#22–#34 (design changes 24–29/11) are answered and live on staging; the app work they need is under
[Breaking now](#breaking-now-the-api-of-0112-already-on-staging). App-side gaps (the API has it, the app doesn't use it
yet) and features of the old app are under [Gaps](#gaps-app-side-2611). What is still to do, in one list:
[Left to do](#left-to-do-0212).

## Open

New issues go here, newest on top, in the integration.md § 9 format:

    ## N. <Area> (dd/mm)
    ```
    Endpoint: METHOD /driver/...   (sample account)
    Got:      what staging answered
    Doc says: <doc>.md § x — what the doc says, and what the app does meanwhile
    ```

## 54. v10 notes: cancelled trips and bus attendant legs (24/12)
```
Endpoint: GET /driver/runs, GET /driver/runs/:id, GET /driver/notifications   (V7, 36cf695; Tony)
Got:      no cancel time or who on a run; "back on" only as a run_changed line; no attendant data on a run
Doc says: nothing yet (notes ConvoyTransportSystemHtmlv10/changes/2026-12-23-driver-cancelled-trip.md and
          2026-12-23-driver-bus-attendant.md)
```
**Cancelled trip** (driver-cancelled-trip, built 24/12 from the run status and the bell lines):
- Run fields `cancelled {at, by}` and `restored {at, by}`. The app shows "Cancelled by Your company" with the time of
  the newest `run_cancelled` line until then.
- A bell kind `run_restored` (today a `run_changed` line after a `run_cancelled` of the same run is read as "Trip is
  back on").
- Push `trip.cancelled` / `trip.restored` `{trip_id, at, by}`; the cancel sound when it comes while On the Way or on
  the trip; what was recorded so far is kept when a trip is cancelled mid-way.

**Bus attendant legs** (driver-bus-attendant, not built: no data): the run needs the attendant's pick-up before Point 1
and drop-off after the last point (`attendant_pickup` / `attendant_dropoff` with attendant name and phone, place with
pin, address, photos, Street View, note, time, `before_order`), and actions for them (arrived, left, attendant got on
yes / no, go to the drop-off, arrived there). Convoy OS asks for the trip side in its API-ISSUES #54.

## Left to do (02/12)

Nothing is open on the server side. **New on staging 03/12, wired the same
day**: `fuel` on My Vehicle Today and in Switch Vehicle (#39); the `coordinator` contact's name and Call on the disposal
screen, and its role on Point of Contact (#40); Before You Go places a child by `not_riding[].position` (#41). Everything on [Breaking now](#breaking-now-the-api-of-0112-already-on-staging) is
done; the rest is app work (details in the [Gaps](#gaps-app-side-2611) tables) and checks on a real phone.

**Built 02/12 in the app's own style (no prototype design; for design review)**: late-start warning above the swipe
(`late_warning_minutes`); the disposal record in Trip Details (started early / n min late, start and end odometer with the
dash photos, km, released by with the signature, each extension); "On {name}'s app" on the run card; `trip_label` as the
trip id everywhere (#TID…), "Day n of N" from `series`; the passenger card's second number (`parent_phone2`) and today's
marks (when, how, by whom); marking up the six handover side photos (`marked[<side>]`, `marks[<side>]`). Not built:
attendance by `card` / `palm` (needs hardware).

**Smaller app gaps**: done 02/12: a handover made offline is kept with its `client_id` and sent when back online (also
before Switch Company / sign-out); a photo no longer on the phone goes back to be taken again before sending; disposals
get the meeting point's geofence on the way there (and the Arrive countdown now shows on the way to Point 1). Kept as it
is (decided 02/12): a managed driver's Transport Company row shows the company whose trips they drive. Not possible:
`gsm_bars` on iOS (no API); a socket on the company picker (nothing to watch).

**Placeholders in the app** (no API needed): done 04/12: About's version from
the installed app, "What's new" hidden until there are release notes, mock leftovers removed. Kept as they are
(decided 04/12, waiting on content): Help Centre topics without answers, Terms / Privacy one line each (convoy.sg has no
legal pages yet), Bahasa Melayu and Tamil "coming later".

**Checks on a real phone** (built, tried on simulators / emulators or staging reads only): Face ID, licence camera and
background location on iPhone; QR scan on a live School Bus trip; standby while driving; the off-shift reminder firing;
Force End on a running disposal block; the tablet layout on an iPad; Trip Alerts off stopping pushes; offline geofence
alerts sent later; `battery_pct` / `gsm_bars` on the points. Writes not driven on staging because they change sample
data: Account Security changes, Force End / End Disposal / contractor Complete with `feedback`.

**Outside the app:** APNs key upload (iOS push), a native-speaker check of the Chinese
strings. The old app's features (Gaps › Old app features) are not planned.

## Breaking now: the API of 01/12, already on staging

The current app breaks on staging, or shows wrong data, until these are done (fe-updates 30/11; probed 01/12 with
Siti, Eric and Tony):

| Area | What changed on the server | App today | Doc |
| --- | --- | --- | --- |
| Sign-in | `country` on `/session/code` and every sign-in; `device_id` (once per install, secure storage), `platform`; numbers must start with `+` | **Done 01/12** (`DeviceIdentity`; Siti and Eric checked on the simulator). Select your region built 01/12: `regionProvider` sends the pick as `country`; staging takes `+60 / +886 / +66 / +852` numbers with any region and drops a trunk 0 | auth § 1–3 |
| Sign-in | A code or password sign-in may answer `{ next: "new_device", email_masked, pending_token, expires_in }` for a verified email on a new phone → `POST /session/new_device` (staging gives `dev_code`) | **Done 01/12**: Extra Verification card on Sign In, Resend OTP, `sign_in_expired` back to Log in; staging "Staging: fill" link from `dev_code` (`.maestro/manual/new_device.yaml`) | auth § 4 |
| Sessions | Several phones stay signed in; push token per phone | **Done 01/12**: the 401 toast no longer says another phone; Logged-in Devices lists the sessions (Account Security) | auth § 7.2 |
| Passwords | 8+ with lower, upper, number, special | **Done 01/12**: Email and Password shows "Password should have:" with a tick per rule (prototype wording) and saves only when all five are met; the server's `details.password` still shows under the field. Change Password on its own (`PATCH /driver/password`) and the new-email code step come with Account Security | auth § 11 |
| QR | `passengers[].qr_code` gone; `POST /runs/:id/scan { code, mode, position }` → `{ result, tone, text, passenger_id, name, set }` | **Done 01/12**: each scan calls `/scan` (tab → `mode`, sheet's point → `position`), flash by `tone`; ticks from other points saved at the sheet's point (`position` on the attendance call, also queued); "Already on board / got off" from the sheet; offline "No connection, tick by hand". Not driven on a real trip yet (no School Bus runs on staging in the holidays) | driving § 6, 6.1 |
| Profile | `residential_status` is `Citizen`, `Permanent Resident`, `Work Pass`, `Other` (others 422); `id_label` FIN for Work Pass | **Done 01/12**: the editor offers the four values, Citizen shown when nothing is saved; the ID row follows `id_label` | profile § 7 |
| Profile | `completeness.items` keys `phone`, `personal_details`, `email_password`, `driving_licence`, `vocational_licence`, `photo`, `address`, each with `required`; `total` 7; `required_done` | **Done 01/12**: Complete My Profile lists the server's 7 items in order (prototype "You are in!" labels) with Required / Recommended pills; "n of total" from the server. "Later, go to my trips" (`required_done`) belongs to the onboarding screens, not built | profile § 1 |
| Bell | Answers with no company picked (account lines: requests, Welcome); `important`, `request`, `meta.important`; kinds `connection_request`, `welcome` | **Done 01/12**: Important (pending requests with Decline / Accept and the 48 h countdown, notices to acknowledge) and Recent with Mark all as read (opening no longer marks all read); bell dot on `important`; push for a request opens the bell without Switch Company. View Company Profile on the request card (built 01/12). The bell with no company picked built 01/12 (new account checked on the Android emulator: Welcome line, cable ticket works with no company, runs answer 422 "Pick a company first" so trips are not loaded). The local "App permission required" card built 02/12 (`PermissionCard`) | notifications § 7 |
| Runs | `standby` on the card too, new shape `{ same, at_first_point, location, minutes, report_time, pickup_time, times }`; `null` when no standby step | **Done 01/12**: new shape; Drive card line ("Standby 13:45 · place" / "Report by 15:45 at Point 1"); Trip Details S row and the Point 1 report line; On Route standby leg (below). S pin and dashed line on the Trip Details map (built 01/12; Eric's run 3142 checked on the Android emulator: the bay is 70 m from Point 1, so the S sits under the 1 as in the prototype) | runs § 1, § 4 |
| Attendance | `requires` null for ad hoc / charter / airport / disposal (Eric: all null) | already follows `requires` | runs § 1 |

New API the app can now build on (each was a #22–#34 question):

| Feature (change note) | API on staging |
| --- | --- |
| Shift, off-shift reminder (#22; built 01/12: switch, start dialog, no sharing off shift, idle location mode (Android service: warm-up, 100 m / 1 min, parked with network fixes and still_here; iOS the same in Dart while the app runs, no OS region monitoring), Still working? local notifications and the Drive card. Checked on the Android emulator: idle start and warm-up points sent (Kumar), trip mode in the start window (Siti); parked and the reminders only in tests) | `PUT /driver/shift { on, at }` (`on_a_trip` 422), `POST /driver/shift/still_here`, `shift` in the session, `gps` idle/warm-up keys and `shift_reminder` in the config; positions off shift `recorded: 0, shift: false` |
| My Earnings (#23; built 01/12: Account › Company › My Earnings by `earnings.visible`, month switcher, card and parts, on-hold note, Trips this month, statement PDF made on the phone and shared; checked on staging with Eric (December, November with the statement) and Tony (`not_own_driver`)) | `GET /driver/earnings?month=` (`state` `ok` / `not_own_driver` / `no_earnings`), `earnings { visible, scope, own }` in the config; statement as data, PDF built on the phone |
| Account Security (#24) | **Built 01/12** (Account › Personal › Account Security, `SecurityFlowScreen`): Change Password, Forgot Password (also from Log in), Change Mobile Number (email code → new number → its code; Add an email first), Logged-in Devices with Log Out of All Other Devices, Delete Account (I understand → mobile code → scheduled, then Log in); `notice` toast on sign-in. Checked on staging: sessions list, the 422s (unknown email, wrong code, `email_needed`, wrong current password); the write paths not driven (they change the sample accounts). The new-email code step is built too (see #25) |
| Region, new device, email verify (#25; all built 01/12) | `country`, `next: new_device`, `PATCH /profile/email` → `email_code` → `POST /profile/email/verify`, `account.email_verified` / `country` |
| Biometric log-in (#26; built 01/12: Log in button, offer after sign-in, switch in Configurations and Account Security; enrol and log-in checked on the Android emulator with Eric, switched off after) | `PUT` / `DELETE /driver/biometric`, `POST /biometric/code`, `POST /session/challenge`, `POST /session/biometric`; `this_phone.biometric` |
| Connection requests (#27) | bell kind `connection_request` with `request { key, state, company { verified }, requested_by, expires_at }`, 48 h auto-decline, push `data.kind` |
| Company Profile (#28; built 01/12: from the request card, Employment History and Transport Company; Eric's active, pending and past checked on staging) | `GET /driver/companies/:key` (verified, email, phone, website, metrics; pending ones too) |
| Licence capture (#29; built 01/12: Driving Credentials and Complete My Profile open the flow; camera with the card frame on the Android emulator up to Review, Eric's photos not replaced) | `POST /driver/licences/capture` (multipart, `kind`, `card_version` physical / digital, `expires_on`); `card_version`, `captured`, `captured_at`; counts without classes |
| Start with GPS off (#30; built 01/12: Continue Without GPS sends `gps_off: true`) | `gps_off: true` on `start` / `disposal_start`; `gps_off_at` on runs |
| Standby (#31) | **Built 01/12**: On Route Arrive at Standby Location → Go to Point 1 → Arrive at Point 1, Skip Standby (asks first), statuses Late to report / Reported on time / late; Report by · Pick-up at Point 1; no Point 1 geofence while the standby is open; queued offline. Not driven on staging yet (Siti's 07:45 shuttles, Eric's 14:00 transfer on 02/12) |
| Attendance (#32; built 01/12: re-edit prefills from the positions, tabs keep their ticks, Confirm sends only changes with `expected` for a tick taken off, corrections at the child's own point, on-board total from the children, All passengers in Pick up / Drop off) | `board_position` / `alight_position`, `board_off_point` / `alight_off_point`, `has_pass`; `position` on marks; re-save replaces; records recounted by the server |
| Rotating QR (#33) | `POST /runs/:id/scan` (checked: junk code → `not_on_trip`, danger, "Not on this trip"); offline = tick by hand |
| Drive list (#34) | a move to another bus with the same driver stays (`replacement.kind: "veh"`, "Replacement Vehicle"); `replaced` = Handed Over. Force End on a disposal (`end_odometer` null; built 01/12: Force End in the Trip Details menu during the block too, On Route already had it; offline the block closes with no odometer. Checked on Eric's disposals: before Start `not_started`, after the end `ended`; a running block not force ended on staging) |

## Gaps, app side (26/11)

An audit of the app against the docs (3a683a3) and the old app (`../../convoy_driver`). Not server issues: the API has
what is needed unless the last column says otherwise. Nothing here is fixed yet; remove a row when it is done.

### API not used, or used in part

| Area | Gap | Doc |
| --- | --- | --- |
| Attendance | Methods `card` / `palm` unused (no design, needs hardware) | driving § 6 |
| GPS | `gsm_bars` sent on Android only (iOS has no API for it) | gps § 1–3 |
| WebSocket | No socket on the company picker (no company: nothing to watch) | ../websocket.md |

### Local-only or placeholder in the app

| Area | Gap |
| --- | --- |
| Settings | Waiting on content (kept 04/12): Help Centre rows have no action; Terms / Privacy are one fixed line each |
| Settings | Bahasa Melayu and Tamil listed as "coming later" (waiting on translations, kept 04/12) |

### Old app features not in the new app

| Feature (old app) | API |
| --- | --- |
| Forgot / reset password (email code → new password) | Built 01/12 (auth § 6) |
| Change mobile number with an SMS code | Built 01/12 (auth § 7.4: email code, then new-number code) |
| Change email verified by a code | Built 01/12: after a new email the code step opens (Skip for now); Account Security › Email shows Not verified and asks for a code (profile § 3) |
| "New device detected" email-code check | Built 01/12 (auth § 4) |
| Forced update (`GET app_versions`, open the store) | **Not in the docs**: `GET /driver/config` has no version field |
| Region picker before sign-in | Live 01/12: `country` required (SG MY TW TH HK), one host. Built 01/12 |
| Biometric sign-in (Face / Touch ID) | Live 01/12: device key + signed challenge (auth § 5). Built 01/12 |
| Sound cues on trip steps (on the way, arrive, leave, skip, count, end) | Phone-only |
| Screen kept on during a trip (wakelock) | Phone-only |
| Start Trip Early override (before the window, with a warning) | Server refuses `too_early` more than `start_early_minutes` before |
| "Start trip without passengers?" prompt | Phone-only (server checks on Leave: `count_needed` / `attendance_needed`) |
| Signed in on another phone: instant dialog over the socket (new app: toast at the next 401) | No longer applies: several phones stay signed in (01/12) |
| Passenger count sent with each GPS point, shown in the Android location notification | Not in gps.md |
| Road ETA from Mapbox / Google directions (new app: schedule + straight line) | No ETA field; needs a maps key |
| Profile photo crop; licence camera with a card frame (built 01/12, the photo is cropped to the frame); font size small / medium / large (new: on / off) | Phone-only |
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
| 26 | Biometric | Built 30/11: device key, challenge, `/session/biometric`. Probed 01/12 with a software P-256 key on Siti's probe session: enrol, sign-in (`sign_in_method: biometric`), `confirm_needed`, code, off, `biometric_off`, `biometric_failed` (a failed try uses the challenge) all as documented |
| 27 | Connection requests | Built 30/11: bell kind `connection_request`, `request`, 48 h expiry, bell without a company. Live (Siti: `meta.important` 1) |
| 28 | Company Profile | Built 30/11: `GET /driver/companies/:key`. Live (distance: #38). Probed 01/12: active, pending (`metrics: null`), past (`ended_on`, `connected_on: null`), a managed record (Tony), 404 for another driver's key; as documented |
| 29 | Licence capture | Built 30/11: `POST /driver/licences/capture`, `card_version`; completeness without classes. Probed 01/12 on a new account (+65 9876 9901, no sample data touched): `dl` front + back without expiry (`missing`), `vl` digital with expiry, `vl` physical again keeps the stored expiry, `422` for kind `other` and a missing back; both tick the checklist with no classes. Answers `200` (not `201`) |
| 30 | GPS-off start | Built 30/11: `gps_off: true` on start / disposal_start, `gps_off_at` on runs (field seen) |
| 31 | Standby | Built 30/11: standby on the card in a new shape, `standby_arrive` / `leave` / `skip`, `at_first_point`. Card field live (Siti's shuttles) |
| 32 | Attendance | Built 30/11: positions on passengers and marks, re-save replaces, server recounts. Fields live (seed: #37). Checked 01/12 on run 1841: re-sending the 6 saved alights at point 3 left every point's record as it was (replaces, never adds); the alight times may now read 08:05 |
| 33 | Rotating QR | Built 30/11: `POST /runs/:id/scan`, `qr_code` removed, `has_pass`. Live |
| 34 | Drive list | Answered 30/11: same-driver moves stay with "Replacement Vehicle"; `replacement.kind` in Trip Details (`veh` seen) |
| 35 | Earnings | Any month with a School Bus run answered 500; fixed 01/12 (012b0d3). Checked: Siti 2026-11 → 200; `2026-11-01` → 422 "Month must look like 2026-11" |
| 36 | Sign-in | Docs said "Not deployed yet" while staging had the 30/11 API; fe-updates now marks each section "Live on staging" and promises breaking changes there before they deploy. A missing `country` → 422 "Pick your region" (checked) |
| 37 | Sample data | Siti's run 1841 re-seeded 01/12: Ethan boards at point 2 by QR (`board_off_point`), records 5 / skipped / 1 / alighted 6 match the passengers (checked) |
| 38 | Company Profile | Metrics count from the day the driver joined; distance only from GPS-recorded runs. Siti: from 2026-09-14, 278 trips, 75.6 h (16-minute shuttles), 301.1 km (checked) |
| 39 | My Vehicle Today | `fuel` on `current` and `switches[].vehicle` live on staging 03/12 (Eric: diesel, hybrid); not in the docs yet. App: the Fuel row and the Switch Vehicle card show it (03/12) |
| 40 | Disposal | `coordinator` contact role { name, phone, note } live 03/12 on Eric's 4937–4939; not on the older 3021–3064; not in the docs yet. App: name and Call on the disposal screen (03/12) |
| 41 | Before You Go | `not_riding[].position` live 03/12 (Siti's 1841: Tan Wei Ling at 0); not in the docs yet. App: matches by position, by name only without it (03/12) |
| 45 | Runs | Live flight status `airport.live { eta, status, late, landed }`: postponed 09/12 (no free flight-status plan allows commercial use; waits for a paid one, backend backlog; same shape when built). App: the On Route flight card shows the planned flight, "Lands …" and the wait; the live chip and "Est. landing" appear once `airport.live` is sent |
| 46 | Notifications | Push sound live 09/12 (aad7722, notifications.md § 5.3): `run_assigned`, `run_changed`, `run_cancelled`, `run_removed` and Acknowledge notices carry Android `channel_id` `trip_alerts` + `sound` `alert_new_trip` and APNs `alert_new_trip.caf`; other kinds keep `default`. App: channel and files ship (0cb302f); in front the bell rings only for pushes with that sound (push.dart `_alerting`, 09/12) |
| 47 | Dry runs | Answered 16/12 (V4-D2, driving.md § 15): `kind: "dry_run"` + `dry_run` block, `/driver/runs/:id/dry/briefed`, `dry/photos`, `PUT dry/stops/:stopId`, `dry/done`. App: built (cda29a6), checked on iOS and Android against throwaway staging dry runs |
| 48 | Vehicle assigned | Answered 16/12 (V4-A3, vehicle.md § 5): bell kind `vehicle_assigned` + push. App: sheet once per line, Take Over Now opens Switch Vehicle (16/12) |
| 49 | v7 notes | Answered 19–20/12 (08f7291): run `time_change` + bell `time_changed`, `shift.since` (was `changed_at`), `PUT /driver/shift` `source` / `event_id`, `GET /driver/shifts`, `GET /driver/regions`. App: time-change chip and banner, Shift History, open regions, offline shift changes in order (21/12) |
| 50 | Driver status | Answered 21/12 (5eea223): `POST /driver/status` every `gps.status_seconds` (120) while On Shift; Still here and `network_fix_seconds` removed. App: status message (Android service repeats it), parked = low-power stream, `loc: signal` only on a tracked trip; checked on the iOS simulator against staging (21/12) and the Android 14 emulator (22/12: one heartbeat from the service, Location off / on sent at once with the app closed, perm / bg / back to normal on reopen) |
| 52 | v9 notes | Answered 24/12 (V7, 36cf695): run `repeat {from, until, days}` (not `series`), `kind_label` Recurring, `assigned_at` + `assigned_after_start`, statuses `missed` / `after`, `office_done {by, at}`, start refused with `trip_missed` 120 min after `starts_at` (by `at`), one `run_assigned` per new recurring series, earnings `missed` / `after` with no amount. Built 24/12 (9e6021f). |
| 53 | Runs | Not a bug (24/12): the 23/12 Shuttle runs (15984–15992) were auto-completed by the old OccurrenceCompleteJob before the V7 deploy (24/12 10:34 +07), so they stay `ended` (`completed_via: auto`, never started). Runs after the deploy are saved `missed`. Re-check on the next unstarted Shuttle run |
