# Driver app — Screen map

Every screen and button of `Convoy Driver.dc.html` and the call behind it. Paths start with `/api/v1`. Driving actions
carry `{ client_id, at }` ([driving.md § 1](driving.md#1-how-every-action-works)); their answer is the trip again.

## Sign in

| Screen / button | Call | Doc |
| --- | --- | --- |
| Select your region → Continue (closed regions "Coming soon", not pickable) | `GET /driver/regions` (public); send the region as `country` with the code request and every sign-in (`422 region_closed` for a closed one) | [auth § 1.1](auth.md#11-select-your-region-list) |
| Sign-in refused: Suspended by Convoy | any sign-in → `403 suspended`; a signed-in token of a suspended account → `401` | [auth § 2.3](auth.md#23-suspended-by-convoy-v5-a4) |
| Log in (phone) → Continue; Create an account → Join as a driver → Continue; Resend OTP | `POST /driver/session/code` | [auth § 2.1](auth.md#21-send-otp-post-driversessioncode) |
| OTP boxes (code `123456` for now) | `POST /driver/session` (session, or `next: "new_device"`) | [auth § 2.2](auth.md#22-sign-in-with-the-code-post-driversession) |
| Use email address instead → Continue | `POST /driver/session/email` | [auth § 3](auth.md#3-log-in-with-email-and-password-post-driversessionemail) |
| Extra Verification (New device detected): OTP boxes / Resend OTP | `POST /driver/session/new_device` / `…/new_device/code` | [auth § 4](auth.md#4-new-device-extra-verification) |
| Fingerprint / Face ID button | `POST /driver/session/challenge`, then `POST /driver/session/biometric` | [auth § 5.2](auth.md#52-log-in) |
| "Log in faster next time?" → Use Fingerprint | `PUT /driver/biometric` | [auth § 5.1](auth.md#51-turn-on-put-driverbiometric) |
| Forgot Password? → Send Code → code → new password | `POST /driver/password/code`, `/verify`, `/reset` | [auth § 6](auth.md#6-forgot-password) |
| App start (who am I, which company) | `GET /driver/session`, then `GET /driver/config` | [auth § 8](auth.md#8-the-session-get-driversession), [gps § 1](gps.md#1-app-settings-get-driverconfig) |
| Connection request card (Notifications, setup screen) | `GET /driver/notifications` (`kind: connection_request`) | [notifications § 7](notifications.md#7-connection-requests) |
| Connection request → Accept / Decline | `POST /driver/companies/:key/accept` / `decline` (`key` = `request.key`) | [auth § 10](auth.md#10-companies-invitations-employment-history) |
| View Company Profile (request, Employment History, Transport Company) | `GET /driver/companies/:key` | [auth § 10.5](auth.md#105-company-profile-get-drivercompanieskey) |

## Drive (Home)

| Screen / button | Call | Doc |
| --- | --- | --- |
| Today / Tomorrow trip cards, New badge, status chip | `GET /driver/runs` (`?date=` for Tomorrow) | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |
| Header plate | `GET /driver/vehicle` → `current.plate` | [vehicle § 1](vehicle.md#1-my-vehicle-today-get-drivervehicle) |
| Bell with red dot | `GET /driver/notifications` → `meta.unread` | [notifications § 1](notifications.md#1-the-bell-get-drivernotifications) |
| Switch Vehicle card | `GET /driver/runs` → `meta.vehicle_switches` | [vehicle § 2](vehicle.md#2-the-switch-vehicle-card-on-drive) |
| On Shift / Off Shift switch, "since …" | `PUT /driver/shift { on, at, source, event_id }`; status message `POST /driver/status` (every 2 min while On Shift) | [gps § 5](gps.md#5-on-shift--off-shift-put-drivershift), [§ 6](gps.md#6-status-message-post-driverstatus) |
| Card chip **Time changed** "was …" | run `time_change` | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |
| Route change cards: "Route changes from …", "Changes start tomorrow" / "today" | `GET /driver/runs` → `meta.route_changes` | [driving § 16](driving.md#16-route-changes-got-it-post-driverroute_changesidseen) |
| Amber / teal line "Changes from …" on a trip | run `next_route_change`, `route_change` | same |
| Floating on-going trip (every tab) | `GET /driver/runs/on_going` | [runs § 3](runs.md#3-the-on-going-trip-get-driverrunson_going) |
| GPS strip (location off), Internet / GPS dots | app only (phone permissions) | — |

## Plan

| Screen / button | Call | Doc |
| --- | --- | --- |
| Amber dot, banner "Changes start on this day" | `GET /driver/runs/schedule` → `days[].route_change` | [driving § 16](driving.md#16-route-changes-got-it-post-driverroute_changesidseen) |
| Month dots | `GET /driver/runs/schedule?month=` | [runs § 2](runs.md#2-plan-days-with-runs-get-driverrunsschedule) |
| Week strip / a day's trips (past days read-only with the record) | `GET /driver/runs?from=&to=` / `?date=` | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |

## Trip Details

| Screen / button | Call | Doc |
| --- | --- | --- |
| Open a trip (clears New) | `GET /driver/runs/:id`, `POST /driver/runs/:id/seen` | [runs § 4–5](runs.md#4-trip-details-get-driverrunsid) |
| Amber banner "Time changed for this trip" (from, to, why) | `time_change` of `GET /driver/runs/:id` | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns) |
| What Changed, All Stops, marks on the stop list | `route_change`, `points[].was_at` / `was` / `is_new` of `GET /driver/runs/:id` | [driving § 16.1](driving.md#161-where-it-is) |
| Got It | `POST /driver/route_changes/:id/seen` | [driving § 16.2](driving.md#162-got-it) |
| Card "Next stop moved" / "Point 5 moved", OK | bell line `route.changed_now` (`stops`), `POST /driver/notifications/:id/read` | [driving § 16.3](driving.md#163-the-bell-push-and-next-stop-moved) |
| Client, route, tiles, Trip Value, airport, disposal, Day n of N, notes, attachments, standby | `GET /driver/runs/:id` | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |
| Arrive at Standby Location / Go to Point 1 / Skip Standby | `POST /driver/runs/:id/standby_arrive` · `standby_leave` · `standby_skip` | [driving § 14](driving.md#14-standby-area-post-driverrunsidstandby_arrive--standby_leave--standby_skip) |
| Map pins, road route, waypoints, stop stepper, recorded times / counts | `points` | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |
| Point of Contact (requester, guest, main contractor; School Bus: attendant, school office; operations) | `contacts`; `GET /driver/company` → `operations` | [runs § 4](runs.md#4-trip-details-get-driverrunsid), [profile § 5](profile.md#5-transport-company-get-drivercompany) |
| Before You Go (children not riding, skipped points) | `before_you_go` | [runs § 4](runs.md#4-trip-details-get-driverrunsid) |
| Swipe to start (On the Way) | `POST /driver/runs/:id/start` | [driving § 2](driving.md#2-start-the-trip-post-driverrunsidstart) |
| Edit Route (not riding today, skip a point) | `PATCH /driver/runs/:id/route` | [driving § 8](driving.md#8-edit-route-patch-driverrunsidroute) |
| Main contractor app (listed, or the contractor's own app typed in the trip form; Open hidden when no store id): Continue on {name} / Stay on Convoy Driver App (after Start), "I have completed my trip on {name}" | `contractor` (`requires_app`, `choice`); `POST /driver/runs/:id/app_choice`, then `POST /driver/runs/:id/complete` with `on_contractor_app: true` | [runs § 1](runs.md#1-drive-the-days-runs-get-driverruns), [driving § 12](driving.md#12-main-contractor-app-post-driverrunsidapp_choice) |

## On Route

| Screen / button | Call | Doc |
| --- | --- | --- |
| GPS while the trip runs (every few seconds, in batches) | `POST /driver/positions` | [gps § 2](gps.md#2-send-positions-post-driverpositions) |
| Geofence fires (start the 10 s countdown) | `POST /driver/runs/:id/geofence` | [gps § 3](gps.md#3-geofence-alert-post-driverrunsidgeofence) |
| Arrive (button or countdown) | `POST /driver/runs/:id/arrive` | [driving § 3](driving.md#3-arrive-at-a-point-post-driverrunsidarrive) |
| Leave (button or countdown); Leave without attendance warning → leave anyway | `POST /driver/runs/:id/leave` (`force: true`) | [driving § 4](driving.md#4-leave-a-point-post-driverrunsidleave) |
| Skip point (reasons); empty point skipped on the way | `POST /driver/runs/:id/skip_stop` (`auto: true`) | [driving § 5](driving.md#5-skip-a-point-post-driverrunsidskip_stop) |
| Take Attendance, All Passengers (correct a mark), child photo / Call Parent | `POST /driver/runs/:id/attendance`; `passengers` | [driving § 6](driving.md#6-take-attendance-post-driverrunsidattendance) |
| Scan Boarding Pass (smart result by the open tab, colours, Old code) | `POST /driver/runs/:id/scan` (check only; Confirm saves with `method: "qr"`) | [driving § 6.1](driving.md#61-scan-a-boarding-pass-post-driverrunsidscan) |
| Count passengers | `POST /driver/runs/:id/count` | [driving § 7](driving.md#7-count-passengers-post-driverrunsidcount) |
| Complete Trip (feedback) | `POST /driver/runs/:id/complete` | [driving § 9](driving.md#9-complete-the-trip-post-driverrunsidcomplete) |
| Force End Trip (reasons, call operations) | `POST /driver/runs/:id/force_end` | [driving § 10](driving.md#10-force-end-trip-post-driverrunsidforce_end) |
| Skip Trip (reasons) | `POST /driver/runs/:id/skip` | [driving § 11](driving.md#11-skip-the-whole-trip-post-driverrunsidskip) |
| Phone icon (call the office) | `GET /driver/company` → `operations.phone` | [profile § 5](profile.md#5-transport-company-get-drivercompany) |

## Disposal

| Screen / button | Call | Doc |
| --- | --- | --- |
| Start Disposal (odometer, dash photo, agreed / now) | `POST /driver/runs/:id/disposal_start` | [disposal § 2](disposal.md#2-start-the-disposal-post-driverrunsiddisposal_start) |
| Block timer, overtime, standing by | `disposal.record.clock` | [disposal § 6](disposal.md#6-the-block-clock) |
| Start Run / End Run | `POST /driver/runs/:id/disposal_run_start` / `disposal_run_end` | [disposal § 3](disposal.md#3-runs) |
| Extend Time (step 1 driver, step 2 client signs) | `POST /driver/runs/:id/disposal_extend` | [disposal § 4](disposal.md#4-extend-time-post-driverrunsiddisposal_extend) |
| End Disposal (odometer, photo, released by, signature) | `POST /driver/runs/:id/disposal_end` | [disposal § 5](disposal.md#5-end-the-disposal-post-driverrunsiddisposal_end) |

## Switch Vehicle

| Screen / button | Call | Doc |
| --- | --- | --- |
| Switch Vehicle screen (the bus, when) | `GET /driver/vehicle` → `switches` | [vehicle § 1](vehicle.md#1-my-vehicle-today-get-drivervehicle) |
| Six photos, mark up a photo, Anything to Highlight? (extra photos + note), declaration → Confirm | `POST /driver/vehicle/handovers` | [vehicle § 3](vehicle.md#3-handover-inspection-post-drivervehiclehandovers) |

## Notifications

| Screen / button | Call | Doc |
| --- | --- | --- |
| List, unread dot | `GET /driver/notifications` | [notifications § 1](notifications.md#1-the-bell-get-drivernotifications) |
| "Time changed: <day>" line / push (opens the run) | kind `time_changed` | [notifications § 1](notifications.md#1-the-bell-get-drivernotifications) |
| Tap a line / Mark all read | `POST /driver/notifications/:id/read` / `read_all` | [notifications § 2](notifications.md#2-mark-as-read) |
| Notice detail (text, picture, link) | `GET /driver/notices/:id` | [notifications § 3](notifications.md#3-open-a-notice-get-drivernoticesid) |
| Acknowledge | `POST /driver/notices/:id/acknowledge` | [notifications § 4](notifications.md#4-acknowledge-a-notice-post-drivernoticesidacknowledge) |
| Push token (after sign-in, new token from Firebase) / notifications off on this phone | `PUT /driver/device` / `DELETE /driver/device` | [notifications § 5](notifications.md#5-push-notifications) |
| Tap a push notification | `PATCH /driver/session` (other company), `GET /driver/notifications`, then as a tap on the line | [notifications § 5.3](notifications.md#53-the-message) |

## Account

| Screen / button | Call | Doc |
| --- | --- | --- |
| Company › My Earnings row (shown when `earnings.visible`; hint "This month" when `earnings.own`) | `GET /driver/config` | [earnings § 1](earnings.md#1-when-to-show-the-row-get-driverconfig) |
| My Earnings: month switcher, card, parts, on hold note, Trips this month | `GET /driver/earnings?month=` | [earnings § 2](earnings.md#2-the-month-get-driverearningsmonth2026-11) |
| My Earnings › Download Statement (PDF) (earlier months; printed by the app) | `statement` of `GET /driver/earnings?month=` | [earnings § 3](earnings.md#3-statement-earlier-months) |
| Profile card, Career Metrics (This Company / All Time) | `GET /driver/profile` | [profile § 1](profile.md#1-the-profile-get-driverprofile) |
| Personal Details, Complete My Profile (name, DOB, nationality, address, photo, NRIC once) | `PATCH /driver/profile` | [profile § 2](profile.md#2-personal-details-patch-driverprofile) |
| Email and password (Complete My Profile step 2, Add Email); email OTP / Resend | `PATCH /driver/profile/email`; `POST /driver/profile/email/verify` / `…/email/code` | [profile § 3](profile.md#3-email-and-password-patch-driverprofileemail) |
| Account Security › Change Password | `PATCH /driver/password` | [auth § 7.1](auth.md#71-change-password-patch-driverpassword) |
| Account Security › Mobile Number (email code → new number → code) | `POST /driver/mobile/code`, `POST /driver/mobile/number`, `POST /driver/mobile/resend`, `PATCH /driver/mobile` | [auth § 7.4](auth.md#74-change-mobile-number-drivermobile) |
| Account Security › Delete Account (I understand → code) | `POST /driver/account/code`, `DELETE /driver/account` | [auth § 7.5](auth.md#75-delete-account-driveraccount) |
| Account Security › Logged-in Devices; Log Out of All Other Devices | `GET /driver/sessions`; `DELETE /driver/sessions/others` | [auth § 7.2–7.3](auth.md#72-logged-in-devices-get-driversessions) |
| Log in with Fingerprint switch (Configurations, Account Security): on (Confirm it's you) / off | `POST /driver/biometric/code`, `PUT /driver/biometric` / `DELETE /driver/biometric` | [auth § 5.1](auth.md#51-turn-on-put-driverbiometric) |
| Update with Singpass | not available yet (fields verified with Singpass are shown locked) | [profile § 1](profile.md#1-the-profile-get-driverprofile) |
| Driving Licence / Vocational Licence capture (front + back, or Singpass screenshot) → Submit | `POST /driver/licences/capture` | [profile § 4.4](profile.md#44-capture-a-licence-post-driverlicencescapture) |
| Driving Credentials: add / edit / delete a licence | `POST` / `PATCH` / `DELETE /driver/licences` | [profile § 4](profile.md#4-driving-credentials) |
| Transport Company, Contact Operations, Company Links | `GET /driver/company` | [profile § 5](profile.md#5-transport-company-get-drivercompany) |
| Switch Company | `PATCH /driver/session` | [auth § 9.1](auth.md#91-switch-company-patch-driversession) |
| Disconnect from … | `POST /driver/companies/:key/disconnect` | [auth § 10.4](auth.md#104-disconnect-from-a-company-post-drivercompanieskeydisconnect) |
| Shift History (days, periods, totals) | `GET /driver/shifts?from=&to=` (≤ 62 days) | [gps § 8](gps.md#8-shift-history-get-drivershifts) |
| Employment History | `GET /driver/companies` | [auth § 10.1](auth.md#101-list-companies-get-drivercompanies) |
| My Vehicle Today, Vehicle History | `GET /driver/vehicle`, `GET /driver/vehicle/history` | [vehicle § 1, 4](vehicle.md#1-my-vehicle-today-get-drivervehicle) |
| App Language, Appearance, Larger Text, Date / Time Format | app only (defaults: `GET /driver/config`) | [gps § 1](gps.md#1-app-settings-get-driverconfig) |
| Help Centre, Terms, Privacy, Permissions | app only (static pages) | — |
| Drive card "What's new in Convoy Driver {v}", What's new page, About Convoy › What's new in this version | `GET /apps/driver/releases?up_to=&lang=` (public) | [whats-new](whats-new.md) |
| Log Out (this phone) | `DELETE /driver/session` | [auth § 9.2](auth.md#92-log-out-delete-driversession) |
