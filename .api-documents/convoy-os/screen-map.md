# Screen Map — Convoy OS screen → API

A reverse index for front-end developers: find the screen and the button you are building in the Convoy OS prototype
(`Convoy OS.dc.html`), and this table gives the API call and the section that explains it (params, response, messages).

- Read [README.md](../README.md#base-url-and-format) first (sign-in, errors, paging, files, background reads, runs).
- Paths start with `/api/v1`. **FE only** = no API call (the screen does it alone).
- Menus are in the order of the rail. A dialog opened from several screens (Trip form, Maintenance, Notice, Replace,
  Edit Vehicle, External Vehicle) is listed once under [Shared dialogs](#shared-dialogs); screens link to it.
- Menus with no API yet are listed at the end: [Not built yet](#not-built-yet).

## Contents

- [Sign-in and app shell](#sign-in-and-app-shell)
- [Scheduler](#scheduler)
- [Trips](#trips): Trips · Trip History · Notices · Bookings · Rate Cards
- [Fleet](#fleet): Vehicles · Drivers · Bus Attendants · External Vehicles · Fuel & Energy · Maintenance · Vehicle Types
- [Transport Operators](#transport-operators): Managed Operators · Operator Vehicles · Operator Drivers
- [Clients](#clients): Managed Clients · client record · Client Users
- [Convoy Admin](#convoy-admin): Transport Companies · Message Terms · Discover · Company Leads · App Releases
- [Dashboard](#dashboard)
- [Reports](#reports): Shuttle Report
- [School Bus: Schools & Year Setup](#school-bus-schools--year-setup)
- [Plan](#plan)
- [Dry Runs](#dry-runs)
- [Bus Change Notices](#bus-change-notices)
- [Ops Overview](#ops-overview) (was Ops Control)
- [Live Ops](#live-ops) (views per client as tabs)
- [Live Map](#live-map)
- [Finance](#finance): Client Invoices · Documents · Operator Payments · Vehicle Financials · Finance Settings
- [HR](#hr): Drivers · Earnings · Pay Schemes · Rate Plans · Bonuses · Points · Rewards · Salary Simulator · Audit Log
- [Settings](#settings): Company Settings · Users · Calendars
- [Shared dialogs](#shared-dialogs)
- [Public pages (no sign-in)](#public-pages-no-sign-in)
- [Not built yet](#not-built-yet)

---

## Sign-in and app shell

| Screen / element | API | Doc |
| --- | --- | --- |
| Sign-in page: Sign In | `POST /session` → `data.token`, then `Authorization: Bearer <token>` on every call | [README](../README.md#signing-in-bearer-token) |
| Page load: who am I, company name / logo / theme colour, date and time formats, rail items by permission | `GET /session` | [README](../README.md#signing-in-bearer-token) |
| Account menu: Profile (picture, Display Name, Mobile) | `GET` / `PATCH /profile` | [settings § 2](settings.md#2-profile) |
| Account menu: Company Settings | Opens Settings > Company Settings | [Settings](#settings) |
| Sign Out | `DELETE /session` | [README](../README.md#signing-in-bearer-token) |
| Convoy Admin: pick the company to view | `PATCH /session` `{ company_id }` (company list: `GET /companies`) | [README](../README.md#signing-in-bearer-token) |
| Any image or file (`<img src>`, open in a new tab) | The `url` / `thumb_url` already in the record (`GET /downloads/:token`, no header) | [README](../README.md#files-uploads-and-downloads) |
| Any "Read with Claude" (log card, insurance, invoice, receipt, route list, trip message) | `POST /document_reads`, poll `GET /document_reads/:id` | [README](../README.md#reading-documents-with-claude-background-reads) |

---

## Scheduler

Rail icon `calendar_view_week`.

### Grid and toolbar

| Screen / element | API | Doc |
| --- | --- | --- |
| Open the Scheduler (grid: vehicles, runs, maintenance blocks, unassigned tray, horizon) | `GET /scheduler?from=&to=` | [scheduler § 1](scheduler.md#get-scheduler) |
| Day / Week, ‹ ›, date picker, Today | `GET /scheduler?from=&to=` with the new range | [scheduler § 2](scheduler.md#2-toolbar) |
| Search, filter chips, Sort | `GET /scheduler` with filter params | [scheduler § 1](scheduler.md#get-scheduler) |
| Table view / a driver's day | `GET /occurrences?...` / `GET /occurrences?driver_id=&date=` | [scheduler § 1](scheduler.md#get-occurrences--runs-as-a-list-table-view-drivers-day) |
| Assign Trips (badge) | `GET /scheduler/assign_summary` → Assign page | [scheduler § 2](scheduler.md#get-schedulerassign_summary) |
| Replacements | `GET /replacements` | [Replace dialog](#replace-dialog-and-replacements-list) |
| Change a Day | Calendars | [Change a Day](#change-a-day-calendars) |
| Maintenance | `GET /maintenance_visits/new?vehicle_id=` | [Maintenance dialog](#maintenance-dialog-and-workshops) |
| External Vehicle | `POST /vehicles/external` | [External Vehicle](#new-external-vehicle) |
| New Trip | Trip form | [Trip form](#trip-form) |
| How It Works, Legend, Edit / View Only lock, zoom, link lines | FE only | [scheduler § 2](scheduler.md#2-toolbar) |
| Driver Time Off blocks (striped amber, "N trips to decide"), run tooltip "Driver …: … at this time" | `GET /scheduler` → `time_offs[]`, `occurrences[].time_off` | [scheduler § 19](scheduler.md#19-driver-time-off-v5-b1) |
| Time Off dialog: open / Save / Delete (driver, kind, dates, times, note, files) | `GET /driver_time_offs/:id`, `POST` / `PATCH /driver_time_offs` (multipart `files[]`, `remove_file_ids[]`), `DELETE /driver_time_offs/:id`; list `GET /driver_time_offs?driver_id=&from=&to=` | [scheduler § 19](scheduler.md#19-driver-time-off-v5-b1) |
| Time Off dialog: Keep a run (or undo) | `PUT` / `DELETE /driver_time_offs/:id/keeps/:occurrence_id?date=` | [scheduler § 19](scheduler.md#19-driver-time-off-v5-b1) |
| Amber **update** marker on a card (time changed for one date) | run `time_change` (`GET /scheduler`, `GET /occurrences`) | [scheduler § 1](scheduler.md#1-load-the-grid) |

### Drag and drop, empty slot

| Screen / element | API | Doc |
| --- | --- | --- |
| Drop a run on another vehicle: the dialog (Just This Date / From This Date On, warnings) | `GET /occurrences/:id/move_preview?vehicle_id=` | [scheduler § 3.1](scheduler.md#31-before-the-dialog-get-occurrencesidmove_previewvehicle_id) |
| Confirm the move | `POST /occurrences/:id/move` | [scheduler § 3.2](scheduler.md#32-confirm-post-occurrencesidmove) |
| Empty slot → New Trip | Trip form prefilled (vehicle, date, time) | [scheduler § 4](scheduler.md#4-empty-slot-menu) |
| Empty slot → Maintenance | `GET /maintenance_visits/new?vehicle_id=&date=&start_time=&end_time=` | [scheduler § 4](scheduler.md#4-empty-slot-menu) |
| Select a time range on a bus → Driver Time Off | Time Off dialog prefilled (driver of that bus, date, times) | [scheduler § 19](scheduler.md#19-driver-time-off-v5-b1) |
| Empty slot → Inspection | Coming soon, no API | [scheduler § 4](scheduler.md#4-empty-slot-menu) |

### Trip drawer (click a run)

| Screen / element | API | Doc |
| --- | --- | --- |
| Open the drawer | `GET /occurrences/:id` | [scheduler § 5.1](scheduler.md#51-open-a-run-get-occurrencesid) |
| Cancel / Restore | `PATCH /occurrences/:id/cancel` / `restore` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| More › Force End Trip (run on the road) | `PATCH /occurrences/:id/end` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Raise an Issue / Clear Issue | `POST` / `DELETE /occurrences/:id/issue` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Change the pick-up time (Shift-drag or the pencil; one-off: Save; recurring: This Date Only / Every Run From [date]; shuttle and School Bus route runs: This Date Only; Back to the usual time) | `PATCH /occurrences/:id/time` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Why the Time Changed (note, Save) | `PATCH /occurrences/:id/time_note { note }`; or `note` with `PATCH /occurrences/:id/time` `scope: today` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Why the Time Changed: attach / view / remove a file | `POST /occurrences/:id/time_files` (multipart `file`, one per call) / `time_change.files[].url` / `DELETE /occurrences/:id/time_files/:file_id` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Undo / Redo (Scheduler bar, Ctrl+Z / Ctrl+Shift+Z) | the opposite call per change | [scheduler § 5.7](scheduler.md#57-undo--redo-v4-c4) |
| Change Vehicle | `move_preview` then `move` | [scheduler § 3](scheduler.md#3-drag-and-drop) |
| Back to Regular Bus | `PATCH /occurrences/:id/regular_bus` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Assign External Vehicle | `POST /vehicles/external`, then `move` | [External Vehicle](#new-external-vehicle) |
| Replace (Driver Unavailable, Vehicle Down, Crew Swap, Handover) | Replace dialog with `occurrence_id` | [Replace dialog](#replace-dialog-and-replacements-list) |
| Send Notice | Notice form prefilled with the trip | [Notice form](#notice-form) |
| Share Tracking Link | `POST /occurrences/:id/tracking_link` | [scheduler § 16](scheduler.md#16-public-trip-tracking-page) |
| Edit Trip | `GET /trips/:trip_id` → Trip form | [Trip form](#trip-form) |
| Edit Trip › Changes box | `POST /trips/:id/changes_preview` | [scheduler § 7.2](scheduler.md#changes-box) |
| Route Changes dialog (bell, Live Ops, School Live Ops), Mark as Told | `GET /route_changes/:id`, `POST /route_changes/:id/told` | [scheduler § 7.2](scheduler.md#route-changes-dialog) |
| Changes: Tell Now, Change Time | `PATCH /route_changes/:id/tell` | [scheduler § 7.2](scheduler.md#when-to-tell) |
| Delete trip | `DELETE /trips/:trip_id` | [scheduler § 5.2](scheduler.md#52-drawer-actions) |
| Passenger List (School Run): open / mark boarded, alighted, absent | `GET /occurrences/:id/passengers` / `PATCH /occurrences/:id/passengers/:key` | [scheduler § 5.3](scheduler.md#53-passenger-list-school-run) |
| Stops: add / remove a photo | `POST /trips/:trip_id/stops/:stop_id/photos` / `DELETE /trips/:trip_id/stops/:stop_id/photos/:id` | [scheduler § 5.4](scheduler.md#54-stop-photos-stops-section-of-the-drawer) |
| Runs That Move Together: group / ungroup | `POST /trips/:trip_id/run_groups` / `DELETE /trips/:trip_id/run_groups/:id` | [scheduler § 5.5](scheduler.md#55-runs-that-move-together-shuttles) |
| No Fixed Bus | `PATCH /trips/:trip_id` `{ trip: { no_fixed_bus } }` | [scheduler § 5.6](scheduler.md#56-no-fixed-bus) |
| Copy Info, Street View, call buttons | FE only | [scheduler § 5.2](scheduler.md#52-drawer-actions) |

### Vehicle panel (click a vehicle name)

| Screen / element | API | Doc |
| --- | --- | --- |
| Vehicle details, driver | The grid's `vehicles` row, or `GET /vehicles/:id` | [scheduler § 6](scheduler.md#6-vehicle-panel) |
| Replacements on this vehicle | `GET /replacements?vehicle_id=` | [scheduler § 6](scheduler.md#6-vehicle-panel) |
| Driver Away / Vehicle Down | `POST /replacements` (`kind: drv` / `veh`, `scope: range`) | [Replace dialog](#replace-dialog-and-replacements-list) |
| Edit Vehicle | Edit Vehicle screen | [Edit Vehicle](#edit-vehicle) |

### Assign page (Assign Trips → a shuttle)

| Screen / element | API | Doc |
| --- | --- | --- |
| Open the page (runs per day, history) | `GET /trips/:trip_id/assignments?from=` | [scheduler § 8](scheduler.md#8-assign-page) |
| Give ticked runs (own bus / operator / none, pay) | `POST /trips/:trip_id/assignments` | [scheduler § 8](scheduler.md#8-assign-page) |
| Remove a history entry | `DELETE /trips/:trip_id/assignments/:id` | [scheduler § 8](scheduler.md#8-assign-page) |
| If the Client Cancels a Run | `PATCH /trips/:trip_id` `{ trip: { operator_cancel_rule } }` | [scheduler § 8](scheduler.md#8-assign-page) |

---

## Trips

Rail icon `assignment`.

### Trips page

| Screen / element | API | Doc |
| --- | --- | --- |
| The list (dates, search, Type / Operator menus, status chips, paging) | `GET /occurrences/list?from=&to=` | [trips § 1](trips.md#1-trips-page) |
| Click a row | Opens the Scheduler on that date with the run selected (FE) | [trips § 1](trips.md#1-trips-page) |
| New Trip | Trip form | [Trip form](#trip-form) |

### Trip History

| Screen / element | API | Doc |
| --- | --- | --- |
| The list (past 30 days by default, filters, chips) | `GET /trip_history` | [trips § 5](trips.md#list--get-trip_history) |
| Open a record (timeline, stops, on-time, speed, passengers) | `GET /trip_history/:id` | [trips § 5](trips.md#record--get-trip_historyid) |
| Speed chart / route replay | `GET /trip_history/:id/track` | [trips § 5](trips.md#gps-track--get-trip_historyidtrack) |
| Add Note | `POST /trip_history/:id/notes` | [trips § 5](trips.md#add-note--post-trip_historyidnotes) |
| Correct Record | `POST /trip_history/:id/correction` | [trips § 5](trips.md#correct-record--post-trip_historyidcorrection) |
| Cancelled by Client / by Us | Set when cancelling in the drawer (`by_client`) | [trips § 5](trips.md#cancelled-by-client--by-us) |

### Notices

| Screen / element | API | Doc |
| --- | --- | --- |
| Tabs Active / Scheduled / Ended, search | `GET /notices?state=&q=` | [trips § 2](trips.md#get-notices) |
| End Now / Edit / Duplicate / Delete | `PATCH /notices/:id/end_now` / `PATCH /notices/:id` / `POST /notices/:id/duplicate` / `DELETE /notices/:id` | [trips § 2](trips.md#get-notices) |
| New Notice | Notice form (no trip picked) | [Notice form](#notice-form) |
| Templates card: list / Add Template / edit / remove | `GET` / `POST /notice_templates`, `PATCH` / `DELETE /notice_templates/:id` | [trips § 2](trips.md#templates-card) |

### Bookings

| Screen / element | API | Doc |
| --- | --- | --- |
| The list | `GET /bookings` | [trips § 4](trips.md#list--get-bookings) |
| Booking details | `GET /bookings/:id` | [trips § 4](trips.md#booking-details--get-bookingsid) |
| Record Booking / Save Changes | `POST /bookings` / `PATCH /bookings/:id` | [trips § 4](trips.md#record-booking--save-changes--post-bookings--patch-bookingsid) |
| Price estimate while editing | `POST /bookings/estimate` | [trips § 4](trips.md#estimate-while-editing--post-bookingsestimate) |
| Approve & Convert to Trip / Approve Without Waiting | `POST /booking_trips/:id/approve` | [trips § 4](trips.md#approve-reject-and-the-clients-steps) |
| Reject | `PATCH /booking_trips/:id/reject` | [trips § 4](trips.md#approve-reject-and-the-clients-steps) |
| Client Acknowledged / client approval done / declined | `PATCH /booking_trips/:id/acknowledge` / `client_approve` / `client_decline` | [trips § 4](trips.md#approve-reject-and-the-clients-steps) |
| Open in Scheduler | FE (uses `scheduler_trips`) | [trips § 4](trips.md#approve-reject-and-the-clients-steps) |
| Cancellation Policy (company) | `GET` / `PATCH /cancellation_policy` | [trips § 4](trips.md#cancellations-v3-f1) |
| Cancel Booking / Day / Trip for the client, Confirm / Decline a request, dialog values | `POST /bookings/:booking_id/cancellations`, `.../cancellations/:id/confirm`, `.../decline`, `GET .../cancellations/preview` | [trips § 4](trips.md#cancellations-v3-f1) |
| Accounting Steps | `GET /bookings/:booking_id/cancellations/:id/accounting` | [trips § 4](trips.md#cancellations-v3-f1) |
| Payment filter + All tab, row follow-up line | `GET /bookings?tab=all&payment=` | [trips § 4](trips.md#list--get-bookings) |
| Payment timeline, Add Follow-up, View (read only) | `GET /bookings/:id` (`payment.timeline`), `POST /bookings/:booking_id/follow_ups`, `GET /bookings/:booking_id/invoices/:id` | [trips § 4](trips.md#payment-follow-up-and-timeline-v3-f4) |
| The bell: list, badge, mark seen | `GET /booking_notifications`, `PATCH /booking_notifications/seen` | [trips § 4](trips.md#notifications-the-bell) |
| The bell: Trips section (Started early), mark seen | `GET /trip_notifications`, `PATCH /trip_notifications/seen` | [trips § 4](trips.md#trips-section-start-trip-early-v3-g3) |
| The bell: Settings dialog | `GET` / `PATCH /booking_notifications/preferences` | [trips § 4](trips.md#notifications-the-bell) |
| Files: add / remove | `POST /bookings/:booking_id/attachments` / `DELETE /bookings/:booking_id/attachments/:id` | [trips § 4](trips.md#files--post-bookingsbooking_idattachments--delete-bookingsbooking_idattachmentsid) |

### Rate Cards

| Screen / element | API | Doc |
| --- | --- | --- |
| The list | `GET /rate_cards` | [trips § 3](trips.md#list--get-rate_cards) |
| View / Edit | `GET /rate_cards/:id`, then `PATCH /rate_cards/:id` | [trips § 3](trips.md#view--edit--get-rate_cardsid) |
| New Rate Card | `GET /rate_cards/new` | [trips § 3](trips.md#new-rate-card--get-rate_cardsnew) |
| Save | `POST /rate_cards` / `PATCH /rate_cards/:id` | [trips § 3](trips.md#save--post-rate_cards--patch-rate_cardsid) |
| Duplicate | `GET /rate_cards/:id`, then `POST /rate_cards` | [trips § 3](trips.md#list--get-rate_cards) |
| Make Default / Archive / Unarchive | `PATCH /rate_cards/:id/make_default` / `archive` / `unarchive` | [trips § 3](trips.md#list--get-rate_cards) |
| Priority and Coverage while editing | `POST /rate_cards/check` | [trips § 3](trips.md#live-warnings-while-editing--post-rate_cardscheck) |
| Use <other> / Keep <used> | `POST /rate_cards/:id/overlaps/check` | [trips § 3](trips.md#view--edit--get-rate_cardsid) |
| Client Rate Cards: list / change a client's card | `GET /rate_card_assignments` / `PATCH /rate_card_assignments/:client_id` | [trips § 3](trips.md#client-rate-cards--get-rate_card_assignments) |

---

## Fleet

Rail icon `directions_bus`. Writing needs the `vehicles` permission.

### Vehicles

| Screen / element | API | Doc |
| --- | --- | --- |
| The list, team chips, search, sort | `GET /vehicles?ownership[]=own` | [fleet § 1.1](fleet.md#11-list-get-vehicles) |
| Manage Teams | `PUT /vehicle_teams/bulk` | [fleet § 1.2](fleet.md#12-manage-teams-put-vehicle_teamsbulk) |
| Vehicle record (with upcoming drivers, fuel summary) | `GET /vehicles/:id` | [fleet § 1.3](fleet.md#13-vehicle-record-get-vehiclesid) |
| Record: Log Card / Insurance sections | `GET /vehicles/:vehicle_id/log_cards` / `insurance_policies` | [Edit Vehicle](#edit-vehicle) |
| Add Vehicle / Edit | Edit Vehicle screen | [Edit Vehicle](#edit-vehicle) |
| Delete Vehicle | `DELETE /vehicles/:id` | [fleet § 1.4](fleet.md#14-delete-vehicle-delete-vehiclesid) |
| Record: Financials section | `financials` of `GET /vehicles/:id` (users with `vehfin`; `null` = hide) | [finance § 6](finance.md#6-vehicle-financials-purchase-and-loan) |

### Drivers

| Screen / element | API | Doc |
| --- | --- | --- |
| Tabs Active / Pending Invites / Declined / Past Drivers, search | `GET /drivers?status=&q=` | [fleet § 2.1](fleet.md#21-tabs-get-driversstatusactive) |
| Invite Driver / Edit | `POST /drivers` / `PATCH /drivers/:id` | [fleet § 2.2](fleet.md#22-invite-and-edit) |
| Resend / Mark Accepted / Mark Declined / Remove driver / Invite Again | `PATCH /drivers/:id/resend` / `accept` / `decline` / `remove` / `reinvite` | [fleet § 2.3](fleet.md#23-row-buttons) |
| Cancel invite / Delete | `DELETE /drivers/:id` | [fleet § 2.3](fleet.md#23-row-buttons) |
| View Details: Parks the Bus At card, Change | `GET` / `POST /drivers/:driver_id/parkings` | [plan § 3.1](plan.md#31-driver-get--post-driversdriver_idparkings) |
| View Details | `GET /drivers/:id/details` | [fleet § 2.4](fleet.md#24-view-details-get-driversiddetails-get-operator_driversiddetails) |
| View Details: Shift Log card (now, last 14 days) | `GET /drivers/:driver_id/shifts` | [fleet § 2.4](fleet.md#24-view-details-get-driversiddetails-get-operator_driversiddetails) |
| "Suspended by Convoy" label (rows, details) | `account_suspended` | [convoy-admin § 10.1](convoy-admin.md#101-drivers) |
| Shown to Your Customers | `PATCH /drivers/:id/display` (multipart) | [fleet § 2.5](fleet.md#25-shown-to-your-customers-patch-driversiddisplay-patch-operator_driversiddisplay) |

### Bus Attendants

| Screen / element | API | Doc |
| --- | --- | --- |
| List, search / Add Attendant / Edit / Delete | `GET` / `POST /attendants`, `PATCH` / `DELETE /attendants/:id` | [fleet § 6](fleet.md#6-bus-attendants) |

### External Vehicles

| Screen / element | API | Doc |
| --- | --- | --- |
| The list, "3 of 10 external vehicles" | `GET /vehicles?ownership[]=external` (`meta.external_cap`) | [fleet § 4.1](fleet.md#41-list-and-slots) |
| Add External Vehicle / Edit | `POST /vehicles/external` (Edit: with `vehicle_id`) | [fleet § 4.2](fleet.md#42-add--edit--remove) |
| Remove | `DELETE /vehicles/:id` | [fleet § 4.2](fleet.md#42-add--edit--remove) |
| Share Form link / New link | `GET /external_share_link` / `POST /external_share_link/reset` | [fleet § 4.3](fleet.md#43-share-form-link) |
| Answers waiting: list / Review and Add / Dismiss | `GET /external_vehicle_submissions`, `POST /vehicles/external` with `submission_id`, `PATCH /external_vehicle_submissions/:id/dismiss` | [fleet § 4.5](fleet.md#45-answers-waiting) |

### Fuel & Energy

| Screen / element | API | Doc |
| --- | --- | --- |
| The month's log | `GET /fuel_entries?month=` | [fleet § 8.1](fleet.md#81-the-months-log-get-fuel_entriesmonth2026-11) |
| Add Entry (blank form) / Save Entry / Delete | `GET /fuel_entries/new?vehicle_id=`, `POST /fuel_entries`, `PATCH` / `DELETE /fuel_entries/:id` | [fleet § 8.2](fleet.md#82-add--edit--delete-an-entry) |
| Drop a Receipt / read a receipt | `POST /document_reads` `kind: fuel_receipt`, then save with `document_read_id` | [fleet § 8.3](fleet.md#83-reading-a-receipt) |
| Vehicle cards | `GET /fuel_entries/vehicles?month=` | [fleet § 8.4](fleet.md#84-vehicle-cards-get-fuel_entriesvehiclesmonth2026-11) |
| Fuel Companies window | `GET /fuel_companies`, `PUT /fuel_companies/bulk` | [fleet § 8.6](fleet.md#86-fuel-companies-window) |
| KPI row | `GET /fuel/kpis?month=&vehicle_id=` | [fleet § 8.7](fleet.md#87-kpi-row-get-fuelkpismonth2026-11vehicle_id) |
| Needs a Look: tabs / Mark Checked / Undo | `GET /fuel_alerts?status=`, `PATCH /fuel_alerts/:id/check` / `reopen` | [fleet § 8.8](fleet.md#88-needs-a-look) |
| Usage card | `GET /fuel/usage` | [fleet § 8.9](fleet.md#89-usage-card-get-fuelusage) |
| How It Works | FE only | [fleet § 10](fleet.md#10-not-built-yet) |

### Maintenance

| Screen / element | API | Doc |
| --- | --- | --- |
| Tabs Upcoming / To Record / Completed / Cancelled | `GET /maintenance_visits?tab=&from=&to=&vehicle_id=` | [fleet § 7.1](fleet.md#71-list-get-maintenance_visitstabupcoming) |
| KPI tiles, spend, tyre changes | `GET /maintenance_visits/summary?vehicle_id=` | [fleet § 7.2](fleet.md#72-kpi-tiles-spend-and-tyre-changes-get-maintenance_visitssummaryvehicle_id) |
| Schedule Maintenance / open a visit / Workshops | Maintenance dialog | [Maintenance dialog](#maintenance-dialog-and-workshops) |

### Vehicle Types

| Screen / element | API | Doc |
| --- | --- | --- |
| The table | `GET /vehicle_types` | [fleet § 5.1](fleet.md#51-table-get-vehicle_types) |
| Offered switch | `PATCH /vehicle_types/:id/toggle` | [fleet § 5.1](fleet.md#51-table-get-vehicle_types) |
| Tyres / Remove (Convoy Admin) | `PATCH /vehicle_types/:id` / `DELETE /vehicle_types/:id` | [fleet § 5.1](fleet.md#51-table-get-vehicle_types) |
| Request a New Type: Send Request / Your Requests | `POST` / `GET /vehicle_type_requests` | [fleet § 5.2](fleet.md#52-request-a-new-type) |
| Requests From Companies (Convoy Admin): Add Type / Decline | `PATCH /vehicle_type_requests/:id/approve` / `decline` | [fleet § 5.2](fleet.md#52-request-a-new-type) |

---

## Transport Operators

In the Fleet menu, group Transport Operators.

| Screen / element | API | Doc |
| --- | --- | --- |
| Managed Operators: the list | `GET /operators?q[kind_eq]=managed` | [fleet § 3.1](fleet.md#31-list-get-operatorsqkind_eqmanaged) |
| Managed Operators: Add / Edit | `POST /operators` / `PATCH /operators/:id` | [fleet § 3.2](fleet.md#32-add--edit) |
| Managed Operators: bank picker, branch from account number | `GET /banks`, `GET /banks/:id/branch?account_number=` | [fleet § 3.3](fleet.md#33-banks) |
| Operator Vehicles: the list | `GET /vehicles?ownership[]=managed` | [fleet § 1](fleet.md#1-vehicles-and-operator-vehicles) |
| Operator Vehicles: Change Driver | `GET /operator_drivers/assign_preview`, then `PATCH /operator_drivers/:id/assign_vehicle` | [fleet § 1.5](fleet.md#15-operator-vehicles-change-driver--operator-drivers-assign-bus) |
| Operator Drivers: tabs, Invite Operator Driver, row buttons, View Details | Same as Drivers on `/operator_drivers` | [fleet § 2](fleet.md#2-drivers-and-operator-drivers) |
| Operator Drivers: Resend, Mark Accepted / Declined, Invite Again, Remove driver | `PATCH /operator_drivers/:id/resend` · `/accept` · `/decline` · `/reinvite` · `/remove` | [fleet § 2.3](fleet.md#23-row-buttons) |
| Operator Drivers: View Details, Shown to Your Customers | `GET /operator_drivers/:id/details`, `PATCH /operator_drivers/:id/display` | [fleet § 2.4](fleet.md#24-view-details-get-driversiddetails-get-operator_driversiddetails) |
| Operator Drivers: Assign Bus / Swap Bus | Same as Change Driver | [fleet § 1.5](fleet.md#15-operator-vehicles-change-driver--operator-drivers-assign-bus) |
| Connected Operators | Coming Soon, no API | [fleet § 10](fleet.md#10-not-built-yet) |

---

## Clients

Rail icon `corporate_fare`. The trip form also uses `/clients` (Client picker, Add New Client, Add New Customer): [Trip form](#trip-form).

| Screen / element | API | Doc |
| --- | --- | --- |
| Managed Clients list, search | `GET /clients` | [clients § 1.1](clients.md#11-list-get-clients) |
| Add Managed Client / Edit Details (school, school calendar) | `POST /clients` / `PATCH /clients/:id` | [clients § 1.2](clients.md#12-add--edit-details) |
| Client record page, On-Time Allowance | `GET /clients/:id`, `PATCH /clients/:id` | [clients § 1.3](clients.md#13-record-page-get-clientsid) |
| Delete Client | `DELETE /clients/:id` | [clients § 1.4](clients.md#14-delete-client-delete-clientsid) |
| Sites: Add Site, Edit Site (school, own billing, Send Invoices To), remove | `/clients/:client_id/sites` | [clients § 2.1](clients.md#21-sites) |
| Their Customers | `/clients/:client_id/end_customers` | [clients § 2.2](clients.md#22-their-customers-main-contractor) |
| Bookable Vehicles | `PUT /clients/:id/bookable_vehicle_types` | [clients § 2.3](clients.md#23-bookable-vehicles-put-clientsidbookable_vehicle_types) |
| Saved Pick-up Points | `/clients/:client_id/pickup_points` | [clients § 2.4](clients.md#24-saved-pick-up-points) |
| Client Users: Add User, Edit, Remove | `/clients/:client_id/users` | [clients § 3](clients.md#3-client-users) |
| Role Permissions window, role select | `GET /client_users/roles` | [clients § 4](clients.md#4-values-reference) |
| Connected Clients | Coming Soon, no API | [clients § 7](clients.md#7-not-built-yet) |
| Lists other forms pick from (vehicle types, teams, operators, drivers, attendants...) | See the doc | [scheduler § 15](scheduler.md#15-lists-the-forms-pick-from) |

---

## Convoy Admin

Convoy staff only (rail items Discover, Company Leads, Transport Companies, App Releases; Message Terms in the menu).

| Screen / element | API | Doc |
| --- | --- | --- |
| Transport Companies: list, New Company, External Vehicles limit, add-ons | `/companies` | [convoy-admin § 1](convoy-admin.md#1-transport-companies) |
| Transport Companies: Open | `PATCH /session { company_id }` | [convoy-admin § 1](convoy-admin.md#1-transport-companies) |
| Message Terms | `/message_terms` | [convoy-admin § 2](convoy-admin.md#2-message-terms) |
| Discover: advertisers, placements, KPIs, pause / resume / end / duplicate | `/discover/advertisers`, `/discover/placements` | [convoy-admin § 3](convoy-admin.md#3-discover) |
| Discover: Pause, Resume, End now, Duplicate | `POST /discover/placements/:id/pause` · `/resume` · `/end` · `/duplicate` | [convoy-admin § 3](convoy-admin.md#pause-resume-end-now-duplicate) |
| Company Leads | `/leads` | [convoy-admin § 4](convoy-admin.md#4-company-leads) |
| App Releases: Driver App / Convoy App switch, list, New Release, Edit, Delete, "In the app now" | `GET /app_releases?app=`, `POST` / `PATCH` / `DELETE /app_releases` | [convoy-admin § 7](convoy-admin.md#7-app-releases) |
| Regions: Open switch per region, counts, "Last changed by …" | `GET /regions`, `PATCH /regions/:code { open }` | [convoy-admin § 9](convoy-admin.md#9-regions) |
| Sign-ups › Drivers: list, search, tab counts, Edit, Suspend / Lift, Delete | `GET /driver_accounts`, `GET` / `PATCH /driver_accounts/:id`, `POST …/suspend { reason }` / `…/lift`, `DELETE /driver_accounts/:id` | [convoy-admin § 10.1](convoy-admin.md#101-drivers) |
| Sign-ups › Transport Companies (status New / Using Convoy / Suspended, UEN, fleet, drivers) | `GET /companies?q=&sort=newest` | [convoy-admin § 10.2](convoy-admin.md#102-transport-companies) |
| Vehicle type requests (Add Type / Decline), country change requests | `/vehicle_type_requests`, `/country_requests` | [fleet § 5.2](fleet.md#52-request-a-new-type), [settings § 3.3](settings.md#33-request-a-country-change) |

---

## Dashboard

Rail icon `dashboard` (Company Dashboard).

| Screen / element | API | Doc |
| --- | --- | --- |
| Card tray, sections (Open button by `can_open`) | `GET /dashboard/widgets` | [dashboard § 1](dashboard.md#1-cards-roles-and-layout) |
| Pages (the role's start until the user arranges their own), drag / resize / add / remove cards, Save, Reset | `GET` / `PUT` / `PATCH` / `DELETE /dashboard/layout` | [dashboard § 1](dashboard.md#1-cards-roles-and-layout) |
| View As (beside the title), Customise a role, back to standard | `GET /dashboard/roles`, `GET` / `PUT` / `DELETE /dashboard/roles/:role`, `?as_role=` | [dashboard § 2](dashboard.md#2-view-as-and-customise-a-role) |
| Period select, every card's figures (Open Ops Overview Alerts is live; locked cards have none) | `GET /dashboard?period=` | [dashboard § 3](dashboard.md#3-figures) |
| How It Works, ⓘ explainers, charts | FE only | — |

---

## Reports

Rail icon `insert_chart`. Needs `vehicles`, `finance` or `finview`.

| Screen / element | API | Doc |
| --- | --- | --- |
| Client, Shuttle Route, Period selects | `GET /reports/shuttle/options` | [reports § 1](reports.md#1-filters) |
| KPIs, Utilisation by Shuttle Timing, Stop Activity, Monthly Trend, chart | `GET /reports/shuttle?trip_id=&period=` | [reports § 2](reports.md#2-the-report) |
| Riders per Timing per Day, On Time Report (Month select) | `GET /reports/shuttle/grid?trip_id=&month=` | [reports § 3](reports.md#3-month-grids) |
| On-time allowance −1 / +1 min | `PATCH /clients/:id { client: { on_time_allowance } }` | [reports § 2](reports.md#2-the-report) |
| Click a count / time → stop record, Amend Record | `GET /trip_history/:id`, `POST /trip_history/:id/correction` | [reports § 4](reports.md#4-stop-record-and-amend-record) |
| Export CSV / Export PDF, How It Works | FE only | — |

---

## Finance

Rail icon `account_balance`. Needs `finance` or `finview`; Finance Settings `finset`; Vehicle Financials `vehfin`.

| Screen / element | API | Doc |
| --- | --- | --- |
| Client Invoices: KPIs, Aging | `GET /finance/invoices/summary` | [finance § 3](finance.md#3-client-invoices-payments-credit-notes-reports) |
| Client Invoices: Ready to Invoice, Create Draft | `GET /finance/invoices/ready`, `POST /finance/invoices` | [finance § 2](finance.md#2-client-invoices) |
| Client Invoices: Ad Hoc Trips, Invoice Now | `GET /finance/invoices/ad_hoc`, `POST /finance/invoices { trip_id }` | [finance § 2](finance.md#2-client-invoices) |
| Client Invoices: tabs, invoice dialog, Save Draft / Issue / Void / Delete | `/finance/invoices` | [finance § 2.2](finance.md#22-the-invoice) |
| Client Invoices: Record Payment, Credit Note, Email | `POST /finance/invoices/:id/payments`, `/credit_note`, `/send` | [finance § 3](finance.md#3-client-invoices-payments-credit-notes-reports) |
| Client Invoices: Clients card, Statement, Billing Details | `GET /finance/invoices/clients`, `/statement`, `/finance/billing/:client_id` | [finance § 3](finance.md#3-client-invoices-payments-credit-notes-reports) |
| Client Invoices: Invoice Settings | Finance Settings > Payment Details, Document Numbers | [finance § 1](finance.md#1-finance-settings) |
| Documents | `GET /finance/documents`, `/finance/documents/brand`, `/finance/documents/payment_notices/:id` | [finance § 5](finance.md#5-documents) |
| Operator Payments: requests, costs, items, approve, ad hoc | `/finance/operator_pay/...` | [finance § 4.1](finance.md#41-requests) |
| Operator Payments: batches, pay date, cancel, pay, bank file | `/finance/operator_pay/batches/...` | [finance § 4.2](finance.md#42-batches) |
| Vehicle Financials: list, vehicle, edit form, schedule, instalments | `/finance/vehicles`, `/finance/vehicles/:vehicle_id` | [finance § 6](finance.md#6-vehicle-financials-purchase-and-loan) |
| Vehicle Financials: P&L, charts, break-even, cost per km, spikes, due, manual entries | `/finance/vehicles/pl`, `/finance/vehicles/:vehicle_id/pl`, … | [finance § 7](finance.md#7-vehicle-financials-profit-and-loss) |
| Finance Settings | `/finance/settings` | [finance § 1](finance.md#1-finance-settings) |
| School Bus Collections | `GET /finance/school_collections` | [school-bus-finance § 6](school-bus-finance.md#6-company-finance-pages) |

---

## HR

Rail icon `badge`. Needs the `finance` or `finview` permission.

| Screen / element | API | Doc |
| --- | --- | --- |
| Drivers: list, search, Pay Scheme Today | `GET /pay/drivers` | [hr § 3](hr.md#3-drivers) |
| Drivers: Assign Scheme, dates, remove | `POST /pay/drivers/:id/schemes`, `PATCH` / `DELETE /pay/drivers/:id/schemes/:assignment_id` | [hr § 3](hr.md#3-drivers) |
| Drivers: Pay Rate Override card (Add with reason, edit, End Now, remove) | `POST /pay/drivers/:id/rate_overrides`, `PATCH` / `DELETE …/rate_overrides/:override_id`, `POST …/:override_id/end_now` | [hr § 3.1](hr.md#31-pay-rate-override) |
| Earnings: month, list, totals | `GET /pay/earnings?month=` | [hr § 5](hr.md#5-earnings) |
| Earnings: a driver (runs, breakdown, chart, bonuses) | `GET /pay/earnings/:driver_id?month=` | [hr § 5](hr.md#5-earnings) |
| Earnings: Raise an Issue / Clear Issue | `POST` / `DELETE /occurrences/:id/issue` | [hr § 5](hr.md#5-earnings) |
| Earnings: Confirm Month / Reopen Month | `POST` / `DELETE /pay/earnings/:driver_id/confirm` | [hr § 5](hr.md#5-earnings) |
| Earnings: Export Statement | FE only (print from the driver's month) | [hr § 5](hr.md#5-earnings) |
| Pay Schemes: list, editor, Save / Save and Lock, Lock / Unlock, Delete | `/pay/schemes` | [hr § 2](hr.md#2-pay-schemes) |
| Rate Plans: list, editor, Save / Save and Lock, Lock / Unlock, Delete | `/pay/rate_plans` | [hr § 1](hr.md#1-rate-plans) |
| Rate Plans: Priority and Coverage (order, coverage, overlaps) | `priority` in `GET /pay/rate_plans/:id`; while editing `POST /pay/rate_plans/check` | [hr § 1.2](hr.md#12-priority-and-coverage) |
| Rate Plans: Use <other> / Keep <used> | `POST /pay/rate_plans/:id/overlaps/check` | [hr § 1.2](hr.md#12-priority-and-coverage) |
| Rate Plans: Coverage in half hours, empty rates | `GET /pay/rate_plans/:id/coverage` | [hr § 1.2](hr.md#12-priority-and-coverage) |
| Rate Plans: Use the Sample; Pay Schemes: Use the Sample / Use the Sample Rate Plan | `POST /pay/rate_plans/sample` / `POST /pay/schemes/sample` | [hr § 1](hr.md#1-rate-plans), [§ 2](hr.md#2-pay-schemes) |
| Bonuses: list, editor, period options, Lock / Unlock, Delete | `/pay/bonuses`, `GET /pay/bonuses/periods` | [hr § 6](hr.md#6-bonuses) |
| Points: drivers, balance, history, Award / Deduct | `/pay/points`, `/pay/points/:driver_id` | [hr § 7.1](hr.md#71-points) |
| Rewards: list, editor, photo, Delete | `/pay/rewards` | [hr § 7.2](hr.md#72-rewards) |
| Salary Simulator: month, Fill Sample Month, Templates | `POST /pay/simulate`, `GET /pay/simulate/sample`, `/pay/simulator_templates` | [hr § 4](hr.md#4-salary-simulator) |
| Audit Log | `GET /pay/audit_log` | [hr § 8](hr.md#8-audit-log) |
| How It Works, ⓘ explainers | FE only | — |

---

## Settings

Rail footer icon `settings`.

### Company Settings

| Screen / element | API | Doc |
| --- | --- | --- |
| Open the page, View only banner (`can_edit`) | `GET /companies/:id` (id from `GET /session`) | [settings § 3.1](settings.md#31-open-and-save) |
| Save Changes (logo, Short Name, UEN, Theme Colour, Timezone, Date / Time Format, Business Units) | `PATCH /companies/:id` | [settings § 3.1](settings.md#31-open-and-save) |
| Country cards | `GET /countries`; pick once: `PATCH /companies/:id { company: { country } }` | [settings § 3.2](settings.md#32-countries-get-countries) |
| Request a Change, Withdraw | `POST /country_requests`, `POST /country_requests/:id/withdraw` | [settings § 3.3](settings.md#33-request-a-country-change) |
| Convoy Admin: Approve / Decline | `POST /country_requests/:id/approve` / `decline` | [settings § 3.3](settings.md#33-request-a-country-change) |

### Users

| Screen / element | API | Doc |
| --- | --- | --- |
| The list, Show Permissions | `GET /users` | [settings § 1.2](settings.md#12-list-get-users) |
| View Role Permissions, Start From a Role | `GET /users/roles` | [settings § 1.1](settings.md#11-roles-and-permissions-get-usersroles) |
| Add User / Edit (Save User) | `POST /users` / `PATCH /users/:id` | [settings § 1.3](settings.md#13-add-user--edit) |
| Suspend / Turn back on / Delete | `POST /users/:id/suspend` / `activate`, `DELETE /users/:id` | [settings § 1.4](settings.md#14-row-buttons) |

### Calendars

| Screen / element | API | Doc |
| --- | --- | --- |
| Tabs, Add Calendar, rename, delete, Observed Holidays, Regular Sessions | `/calendars` | [settings § 4.1](settings.md#41-tabs-get-calendars) |
| Public Holidays tab: year list, Add a Holiday, Add MOM Dates, remove | `/public_holidays` | [settings § 4.2](settings.md#42-public-holidays-tab-get-public_holidaysyear2026) |
| A calendar's days, Add a Day, remove | `GET /calendars/:id?year=`, `/calendars/:calendar_id/days` | [settings § 4.3](settings.md#43-a-calendars-days-get-calendarsidyear2026), [Change a Day](#change-a-day-calendars) |
| Trips Using This Calendar | `GET /calendars/:id/trips?year=` | [settings § 4.4](settings.md#44-trips-using-this-calendar-get-calendarsidtripsyear2026) |

---

## Shared dialogs

### Trip form

| Screen / element | API | Doc |
| --- | --- | --- |
| Open: New Trip / Edit | New: empty form on the FE (prefilled from the empty slot or Fill from Message) / Edit: `GET /trips/:id` | [scheduler § 7.1](scheduler.md#71-open) |
| Save / Save changes / Delete | `POST /trips` / `PATCH /trips/:id` / `DELETE /trips/:id` | [scheduler § 7.2](scheduler.md#72-save) |
| Every field, stops, vehicles, timings | In the save body | [scheduler § 7.3](scheduler.md#73-trip-fields-trip), [§ 7.4](scheduler.md#74-nested-lists-send-the-whole-list-existing-rows-with-id-_destroy-true-to-remove) |
| Attachments | `POST /trips/:trip_id/attachments` / `DELETE /trips/:trip_id/attachments/:id` | [scheduler § 7.5](scheduler.md#75-attachments) |
| Prices: Revenue by Vehicle / Price From Rate Card | `GET /trips/:id/prices?date=` / `POST /rate_cards/quote` | [scheduler § 7.6](scheduler.md#76-prices) |
| Client picker, Add New Client | `/clients` | [scheduler § 7.7](scheduler.md#77-client-picker-and-add-new-client) |
| Fill with Convoy AI (New Trip, New Booking, Update From a New Route List) | `POST /document_reads` `kind: trip_fill` (+ `POST /document_reads/:id/cancel` = Stop) | [scheduler § 7.8](scheduler.md#78-fill-with-convoy-ai) |
| Stop: Add a note for the driver / Add a note for riders | `stops_attributes[].driver_note` / `rider_note` (≤ 500) | [trips § Trip form fixes](trips.md#trip-form-fixes-v4-b4) |
| Ad Hoc stop times (pick-up time alone is enough) | `stops_attributes[].scheduled_time`, `end_time` | [scheduler § 7.3](scheduler.md#73-trip-fields-trip) |
| Require Main Contractor App: a listed app / Other app (name, Android, iOS) | `partner_app_id` (`GET /partner_apps?active=true`) or `contractor_app_name` / `_android` / `_ios` | [trips § Contacts and partner app](trips.md#contacts-and-partner-app-on-the-trip-v4-b3) |
| Autosave draft; "You have a trip you did not finish" strip: Continue / Delete | `PUT /trip_drafts/:id` (client uuid), `GET /trip_drafts`, `GET /trip_drafts/:id`, `DELETE /trip_drafts/:id`; `POST /trips { trip_draft_id }` | [trips § Trip form drafts](trips.md#trip-form-drafts-v5-f3) |
| School Run: Import Route List, review, Save Pick-up Point, Earlier Lists, Next 12 Months | `POST /route_lists/review`, `POST /trips/:trip_id/route_list`, `/pickup_points`, `GET /trips/:trip_id/route_list_versions`, `GET /trips/:trip_id/school_run_bill` | [scheduler § 7.9](scheduler.md#79-school-run-import-route-list) |

### Replace dialog and Replacements list

| Screen / element | API | Doc |
| --- | --- | --- |
| Preview while filling in | `GET /replacements/preview?...` | [scheduler § 9.1](scheduler.md#91-preview-while-the-dialog-is-filled-in) |
| Save | `POST /replacements` / `PATCH /replacements/:id` | [scheduler § 9.2](scheduler.md#92-save) |
| Replacements list (toolbar), remove | `GET /replacements?from=&vehicle_id=&scope=`, `DELETE /replacements/:id` | [scheduler § 9.3](scheduler.md#93-replacements-list-toolbar-and-remove) |

### Change a Day (calendars)

| Screen / element | API | Doc |
| --- | --- | --- |
| Calendars, a calendar's days | `GET /calendars`, `GET /calendars/:id` | [scheduler § 10](scheduler.md#10-change-a-day-calendars) |
| Change a Day / Add a Day / edit / remove | `POST /calendars/:calendar_id/days`, `PATCH` / `DELETE .../days/:id` | [scheduler § 10](scheduler.md#10-change-a-day-calendars) |
| New / edit / delete calendar | `POST /calendars`, `PATCH` / `DELETE /calendars/:id` | [scheduler § 10](scheduler.md#10-change-a-day-calendars) |
| Public holidays, Add MOM Dates | `/public_holidays`, `POST /public_holidays/import` | [scheduler § 10](scheduler.md#10-change-a-day-calendars) |

### Maintenance dialog and Workshops

| Screen / element | API | Doc |
| --- | --- | --- |
| New visit (defaults) | `GET /maintenance_visits/new?vehicle_id=&date=&start_time=` | [scheduler § 11](scheduler.md#11-maintenance-dialog-and-workshops) |
| Open a visit (purple block) | `GET /maintenance_visits/:id` | [scheduler § 11](scheduler.md#11-maintenance-dialog-and-workshops) |
| Plan the Visit / Record the Work / Cancel visit | `POST /maintenance_visits` or `PATCH /maintenance_visits/:id` / `PATCH /maintenance_visits/:id` (`status: completed`) / `PATCH /maintenance_visits/:id/cancel` | [scheduler § 11](scheduler.md#11-maintenance-dialog-and-workshops) |
| Delete ("Delete this maintenance record?") | `DELETE /maintenance_visits/:id` | [scheduler § 11](scheduler.md#11-maintenance-dialog-and-workshops) |
| Read the invoice | `POST /document_reads` `kind: maintenance_invoice` | [scheduler § 11](scheduler.md#11-maintenance-dialog-and-workshops) |
| Workshops window | `GET` / `POST /workshops`, `PATCH` / `DELETE /workshops/:id` | [scheduler § 11](scheduler.md#11-maintenance-dialog-and-workshops) |

### Notice form

| Screen / element | API | Doc |
| --- | --- | --- |
| Templates | `GET /notice_templates` | [scheduler § 12](scheduler.md#12-notice-form) |
| Send / Edit (scheduled) | `POST /notices` / `PATCH /notices/:id` | [scheduler § 12](scheduler.md#12-notice-form) |
| School Routes: school picker / route chips | `GET /schools` / `GET /schools/:id/routes?date=` | [scheduler § 12](scheduler.md#12-notice-form) |
| Send To chips (by trip type; hint until a trip is picked; default ticked) | `GET /notices/audiences?trip_id=` or `?school_id=` → send `audiences[]` | [scheduler § 12.1](scheduler.md#121-send-to-who-a-notice-can-go-to-v5-b3) |
| Delivery channels (In-App Banner, Push, SMS) and the Sent line | `channels[]` in the save body; `sent[]` per audience | [scheduler § 12](scheduler.md#12-notice-form) |

### New External Vehicle

| Screen / element | API | Doc |
| --- | --- | --- |
| Save (from the Scheduler or External Vehicles) | `POST /vehicles/external` | [scheduler § 13](scheduler.md#13-new-external-vehicle) |

### Edit Vehicle

| Screen / element | API | Doc |
| --- | --- | --- |
| Open / Save / Add / Remove | `GET` / `PATCH /vehicles/:id`, `POST /vehicles`, `DELETE /vehicles/:id` | [scheduler § 14.1](scheduler.md#141-vehicle) |
| Vehicle record: Depot card, Change | `GET` / `POST /vehicles/:vehicle_id/depots` | [plan § 3.2](plan.md#32-bus-get--post-vehiclesvehicle_iddepots) |
| Default Driver: history / change from a date / remove an upcoming change | `GET` / `POST /vehicles/:vehicle_id/driver_schedules`, `DELETE .../driver_schedules/:id` | [scheduler § 14.2](scheduler.md#142-default-driver-own-buses) |
| Log Card: list / upload / pick the plate / delete | `/vehicles/:vehicle_id/log_cards`, `PATCH .../log_cards/:id/resolve_plate` | [scheduler § 14.3](scheduler.md#143-log-card) |
| Insurance: policies / files / Renew Policy | `/vehicles/:vehicle_id/insurance_policies`, `/insurance_documents`, `POST .../insurance_policies/renew` | [scheduler § 14.4](scheduler.md#144-insurance) |

---

## Public pages (no sign-in)

| Screen / element | API | Doc |
| --- | --- | --- |
| Trip Tracking page (link shared from the drawer) | `GET /public/tracking/:token` | [scheduler § 16](scheduler.md#16-public-trip-tracking-page) |
| External Vehicle Share Form: open / send | `GET` / `POST /public/share_forms/:token` | [fleet § 4.4](fleet.md#44-the-public-share-form-page-no-sign-in) |
| Client Portal sign-in (email, password, one-time code, set password, account picker, sign out) | `/portal/session`, `/portal/password` (own Portal token) | [client-portal/auth](../client-portal/auth.md) |

---

## School Bus: Schools & Year Setup

Rail icon `school`. Read: any company user (their schools). Changes: see [school-bus-setup](school-bus-setup.md).

| Screen / element | API | Doc |
| --- | --- | --- |
| Schools list, New School | `GET /schools`, `POST /schools` | [§ 1](school-bus-setup.md#1-schools) |
| School record header, Route Labels tab | `GET /schools/:id`, `PUT /schools/:id/route_labels` | [§ 1.3](school-bus-setup.md#13-school-record-and-route-labels) |
| Rider Data tab: lists, check file, Import, Delete | `/schools/:id/rider_datasets` (+ `/preview`) | [§ 2.1](school-bus-setup.md#21-rider-data-tab) |
| Riders tab: chips, search, paging, Add Rider, Export CSV | `/schools/:id/riders` (+ `/export`) | [§ 2.2](school-bus-setup.md#22-riders-tab) |
| Year selector, New Academic Year, Terms & Semesters, Save Calendar, Unlock, Delete Year | `/schools/:id/academic_years`, `/academic_years/:id` (+ `/calendar`, `/unlock`) | [§ 3](school-bus-setup.md#3-terms--semesters-academic-years) |
| Holidays & Special Days, Import Public Holidays | `PUT /academic_years/:id/holidays`, `GET /academic_years/:id/public_holidays` | [§ 4](school-bus-setup.md#4-holidays--special-days) |
| School Levels | `/schools/:id/levels`, `POST /schools/:id/unlock` | [§ 5](school-bus-setup.md#5-school-levels) |
| Bus Sessions, Copy AY X Sessions | `/academic_years/:id/sessions` (+ `/copy`) | [§ 6](school-bus-setup.md#6-bus-sessions) |
| Bus Attendants | `/schools/:id/bus_attendants` | [§ 7](school-bus-setup.md#7-bus-attendants) |
| Setup strip, Summary | `GET /academic_years/:id/setup` | [§ 8](school-bus-setup.md#8-setup-strip-and-summary) |
| Bus Fares: wizard, Save & Lock, Copy AY X Fares, fare table | `/academic_years/:id/fares` (+ `/copy`) | [money § 1–2](school-bus-money.md#1-bus-fares) |
| Extra Charges: list, add / edit / delete, Set End, preview | `/academic_years/:id/extra_charges` (+ `/preview`, `/:id/end`) | [money § 3](school-bus-money.md#3-extra-charges) |
| Payment & Refund Policy: versions, New Version, Publish | `/schools/:id/policy` | [money § 4](school-bus-money.md#4-payment--refund-policy) |
| Payment Methods | `/schools/:id/payment_methods` | [money § 5](school-bus-money.md#5-payment-methods) |
| Operator Pay, Break Month Calculator, BA prices | `/schools/:id/operator_pay` (+ `/calculator`) | [money § 6](school-bus-money.md#6-operator-pay) |
| Stop Library: list, search, stop detail, add / edit (confirm for shared stops), archive, Nearby | `/stops` (+ `/nearby`) | [stops § 1](school-bus-stops.md#1-stops-stop-library) |
| Stop Library: Requests tab, Add to the Stop Library, Approve / Keep for School | `/stops/requests`, `/stops/:id/library`, `/stops/:id/review` | [stops § 2](school-bus-stops.md#2-library-membership-and-requests) |
| Stop Assignment: School Stops / Needs Attention, catchment (postal codes, areas, points off), Browse Library, Import, Unlink | `/schools/:id/stops` (+ `/import`) | [stops § 3](school-bus-stops.md#3-a-schools-stops-and-catchments) |
| Stop Assignment: riders, candidates, Select Riders / Select Links | `/schools/:id/stop_assignment`, `/schools/:id/rider_links` (+ `/remove`) | [stops § 4](school-bus-stops.md#4-stop-assignment) |
| PUDO photo, photo requests, Accept / Reject, auto requests | `/stops/:id/points/:point_id/photo`, `/stop_photo_requests` | [stops § 5](school-bus-stops.md#5-photos-and-photo-requests) |
| Route Plans: Parameters, Priority, Run Routing, run progress | `/routing/settings`, `POST /schools/:id/routing_runs`, `GET /routing_runs/:id` | [routes § 1–2](school-bus-routes.md#1-parameters) |
| Route Plans: plan list and badges, plan detail (KPIs, unassigned, students, routes), Draw Routes, rename, comments, Compare, delete | `/schools/:id/plans`, `/plans/:id` (+ `/comments`, `/compare`) | [routes § 3](school-bus-routes.md#3-plans) |
| Route drawer and map tools: stops / riders, New Route, bus type, lock / hide, attendant, delete, Reset, Route Again | `/routes/:id` (+ `/stops`, `/reset`), `/plans/:plan_id/routes`, `/plans/:plan_id/route_again` | [routes § 4](school-bus-routes.md#4-hand-edits-and-route-again) |
| Adopt Plan, cancel scheduled; Stop Assignment: assigned PUDO, Set as assigned, Move All Riders Here, Notify | `/plans/:id/adopt`, `/plans/:id/cancel_adoption`, `/schools/:id/rider_assignments` (+ `/move`, `/notify`) | [routes § 5](school-bus-routes.md#5-adopt-plan-and-rider-assignments) |
| Route vehicle history, operator price, Route Charges | `/routes/:id/vehicle`, `/routes/:id/prices`, `/routes/:id/charges`, `/schools/:id/route_charges`, `/route_charges/:id` | [routes § 6](school-bus-routes.md#6-route-bus-and-money) |
| Feasibility Studies | `/feasibility_studies`, `/feasibility_scenarios/:id` | [routes § 7](school-bus-routes.md#7-feasibility-studies) |
| How It Works, Year / Week at a Glance, templates, unlock prompt | FE only | — |
| Families & Riders: list, search, add / rename / delete, guardians, link / unlink riders, Link Existing Rider, CSV import / export | `/schools/:id/families` (+ `/import`, `/export`), `/families/:id` (+ `/guardians`, `/riders`, `/candidates`) | [parents § 1](school-bus-parents.md#1-families--riders) |
| Bus Service Registration (Year Setup): schedule, who can apply, auto-accept, fees, form, 12 messages, Schedule / Unschedule, Release Now | `/academic_years/:id/registration` (+ `/schedule`, `/unschedule`, `/release`) | [parents § 2](school-bus-parents.md#2-bus-service-registration) |
| Bus Service Requests: year cards, windows, tiles, tabs, filters, list, drawer, Add Application, Acknowledge, Move Answer Date, Waitlist / Decline, Message | `/schools/:id/bus_requests` (+ `/decide`, `/message`), `/bus_requests/:id` (+ `/open`, `/acknowledge`, `/move_answer`) | [parents § 3–4](school-bus-parents.md#3-bus-service-requests-list-and-detail) |
| Route Fit / service check, Accept and Send Quote, bulk Accept, auto-accept and cover banners, Re-offer, Record First Invoice Paid | `/bus_requests/:id/accept`, `/schools/:id/bus_requests/accept`, `/bus_requests/:id/reoffer`, `/bus_requests/:id/record_payment` | [parents § 4](school-bus-parents.md#4-new-service-review-accept-first-invoice) |
| Review on Map (Route Plans panel): every bus with stops, times and reasons, Before / After, move the new stop | `GET /bus_requests/:id/move_check` | [parents § 4](school-bus-parents.md#move-check) |
| Accept / Confirm with the bus picked, When to Tell Them; in the lists: fare difference, who has been told, Tell Now, See on Route Plans | `pick`, `tell` on `/bus_requests/:id/accept`, `/confirm_change`, `/confirm_stop`; `POST /bus_requests/:id/tell_now` | [parents § 4](school-bus-parents.md#pick-tell) |
| Change of Address / Service / Stop Service tabs, Not Agreed, End Rider | `/bus_requests/:id/confirm_change`, `/confirm_stop`, `/not_agreed`, `/end_rider` | [parents § 5](school-bus-parents.md#5-change-of-address-change-of-service-stop-service) |
| Bus requests bell, strip (Ops Control, School Live Ops), 08:00 email preview | `GET /bus_requests/alerts`, `GET /bus_requests/digest` | [parents § 6](school-bus-parents.md#6-alerts-and-the-0800-email) |
| CCA Rides: settings, week, Bus Not Running, No School credit | `/schools/:id/cca_rides` (+ `/not_running`) | [parents § 7](school-bus-parents.md#7-cca-rides) |
| Collections › Family Bills: period, draft / Draft Again, issue, settings | `/schools/:id/bill_runs` (+ `/issue`), `PATCH /school_bills/settings` | [finance § 1](school-bus-finance.md#1-family-bills-draft-and-issue) |
| Collections: KPIs, filters, list, CSV, Mark Paid, billing differences | `/schools/:id/bills` (+ `/export`, `/pay`, `/differences`) | [finance § 2](school-bus-finance.md#2-collections) |
| Collections: open a bill, Record Payment, Waive Late Fee, Credit / Debit Note, print | `/school_bills/:id` (+ `/payments`, `/waive_late`, `/notes`) | [finance § 3](school-bus-finance.md#3-one-bill-payments-notes-late-fees) |
| Documents: list, filters, print, Void receipt, Statement of Account | `/schools/:id/documents`, `/school_documents/:id` (+ `/void`), `/schools/:id/statement` | [finance § 4](school-bus-finance.md#4-documents-and-statements) |
| Operator Payments (school): month, routes, lines + files, invoice no., Send / Recall / Send Back / Approve / Reopen, Pay, voucher | `/schools/:id/payouts` (+ `/:operator_id/...`), `/school_payouts/:id/voucher` | [finance § 5](school-bus-finance.md#5-operator-payments-pay-runs) |
| School Dashboard › Operations: today, sessions, Needs Attention, coming up, next 90 days, students (distance bins, levels) | `GET /schools/:id/dashboard` | [live § 3](school-bus-live.md#3-dashboard--operations) |
| School Dashboard › Finance: month KPIs, Expected / Billed / Collected, overdue, year chart, money ahead, Needs Attention | `GET /schools/:id/dashboard/finance` | [live § 4](school-bus-live.md#4-dashboard--finance) |
| Route Costs (prototype page `costs`) | Not a page of its own: the prototype always opens the School Dashboard (`go('costs')` → dashboard). Use School Dashboard › Finance | [live § 4](school-bus-live.md#4-dashboard--finance) |
| Live Ops: session picker, KPIs, Needs Attention, filters, route list, overview map | `GET /schools/:id/live` | [live § 1](school-bus-live.md#1-live-ops-the-session) |
| Live Ops route: banner, KPIs, boarding methods, crew, log, stops and children, route map | `GET /schools/:id/live/runs/:id`, `GET /live_map/runs/:id/track` | [live § 2](school-bus-live.md#2-live-ops-one-run) |
| Live Ops weather, traffic, incidents | **No API yet** (hide) | [live § 5](school-bus-live.md#5-not-built-yet) |

---

## Plan

Trips > Plan (code name FleetPlan). Every company user reads and changes it like the Scheduler; a Convoy Admin read only.

| Screen / element | API | Doc |
| --- | --- | --- |
| Goals and Costs: targets, % above the target, Fixed Costs table (Standard / From records), Per km table, Company Depot | `GET` / `PATCH /fleet_plan/settings` | [plan § 1](plan.md#1-goals-and-costs) |
| Goals for [plate]: Target a Month, Stretch Goal %, Fixed Costs a Month for This Bus; bus order | `GET` / `PATCH /fleet_plan/vehicles/:id/goals` | [plan § 2](plan.md#2-goals-of-one-bus) |
| Version History (list), Save Version, View (read-only board), Compare with Live | `GET` / `POST /fleet_plan/versions`, `GET …/:id`, `GET …/:id/compare` | [plan § 11](plan.md#11-version-history) |
| Drag a bus column by its header (manual bus order, for everyone) | `PATCH /fleet_plan/order` | [plan § 12](plan.md#12-bus-order-patch-fleet_planorder--vehicle_ids-3-1-2-) |
| Notices button | `GET /bus_change_notices?source=plan` | [plan § 13](plan.md#13-notices-button) |
| Company Depot (also in Company Profile) | `PATCH /fleet_plan/settings { depot }` or `PATCH /companies/:id` (`depot_address`, `depot_lat`, `depot_lng`) | [plan § 1](plan.md#1-goals-and-costs), [settings](settings.md) |
| Fleet > Drivers > Parks the Bus At; Fleet > Vehicles > Depot | `/drivers/:driver_id/parkings`, `/vehicles/:vehicle_id/depots` | [plan § 3](plan.md#3-where-a-bus-parks) |
| Goals and Costs: Shared Fixed Costs card | `PATCH /fleet_plan/settings { shared: [...] }` (whole list) | [plan § 1](plan.md#1-goals-and-costs) |
| The board (Live or a draft), columns, cards, money; How Break-even Adds Up | `GET /fleet_plan/board?date=` (`money.shared`, `money.breakdown`) | [plan § 6](plan.md#6-the-live-board) |
| Best Bus for This Trip | `GET /fleet_plan/board/fit` | [plan § 7](plan.md#7-best-bus-for-this-trip) |
| Drafts: list, start, move a card, change a driver, Compare, Apply | `/fleet_plan/drafts` | [plan § 8](plan.md#8-drafts), [§ 9](plan.md#9-apply-draft) |
| Unconfirmed (n) list, New / Edit / Delete unconfirmed trip | `GET` / `POST /fleet_plan/unconfirmed_trips`, `GET` / `PATCH` / `DELETE …/:id` | [plan § 15](plan.md#15-unconfirmed-trips-v5-c2) |
| Drag an Unconfirmed card (`p|<id>`) to another bus, on Live or a draft | `PATCH /fleet_plan/unconfirmed_trips/:id { vehicle_id }` | [plan § 15](plan.md#15-unconfirmed-trips-v5-c2) |
| Convert to Trip | `GET /fleet_plan/unconfirmed_trips/:id/trip_form?date=` → Trip form → `POST /trips { fleet_plan_unconfirmed_trip_id }` | [plan § 15](plan.md#15-unconfirmed-trips-v5-c2) |

## Dry Runs

Plan & Dispatch › Records › Dry Runs (after Trip History). Every company user; a Convoy Admin read only.

| Screen / element | API | Doc |
| --- | --- | --- |
| Tabs with counts (All, Upcoming, Due Soon, Done, Overdue), search, rows (date, deadline, original trip, Trip ID, stops, bus, driver, status, photos x of y) | `GET /dry_runs?tab=&q=` | [dry-runs § 1](dry-runs.md#1-the-list) |
| Record: header, drive time against the plan, Stops (planned / driven / difference, minutes from the stop before, photo, note) | `GET /dry_runs/:id` | [dry-runs § 2](dry-runs.md#2-a-dry-runs-record) |
| Use as Stop Photo | `POST /dry_runs/:id/photos/:photo_id/use` | [dry-runs § 3](dry-runs.md#3-use-on-the-original-trip) |
| Copy to Stop Note | `POST /dry_runs/:id/stops/:stop_id/use_note` | [dry-runs § 3](dry-runs.md#3-use-on-the-original-trip) |
| Use These Times on the School Run / Use This Drive Time on the Trip | `POST /dry_runs/:id/use_times` | [dry-runs § 3](dry-runs.md#3-use-on-the-original-trip) |
| Export CSV, Download Photos | `GET /dry_runs/:id/export.csv`, `GET /dry_runs/:id/photos.zip` | [dry-runs § 4](dry-runs.md#4-export-csv-and-download-photos) |
| Open Scheduler | `date` / `trip_id` / `occurrence_id` of the row | FE only |
| The bell: route change not seen (`route_change_not_seen`) | `GET /trip_notifications` | [trips § 4](trips.md#trips-section-start-trip-early-v3-g3) |
| The bell: dry run results (`kind: dry_run_results`) | `GET /trip_notifications` | [dry-runs § 5](dry-runs.md#5-the-bell) |

---

## Bus Change Notices

Plan & Dispatch › Dispatch › Bus Change Notices (n). Every company user; a Convoy Admin read only (no Send, Don't Send, tick boxes).

| Screen / element | API | Doc |
| --- | --- | --- |
| Menu badge (n) = pending notices | `GET /bus_change_notices` → `meta.pending_total` | [bus-change-notices § 3](bus-change-notices.md#3-the-list) |
| Tabs To Send / Sent / Not Sent / All, Sent by, From / Trip date, search, rows (trip + date / time, message, who is told, from, decided by / when, time left, orange edge) | `GET /bus_change_notices?tab=&sent_by=&source=&window=&q=` | [bus-change-notices § 3](bus-change-notices.md#3-the-list) |
| Send Now, Select All + Send N Selected | `POST /bus_change_notices/send { ids }` | [bus-change-notices § 4](bus-change-notices.md#4-send-delay-to-and-dont-send) |
| Goes Out day + hour / Keep Pending, Delay To | `POST /bus_change_notices/delay { ids, send_at }` | [bus-change-notices § 4](bus-change-notices.md#4-send-delay-to-and-dont-send) |
| Don't Send | `POST /bus_change_notices/:id/drop` | [bus-change-notices § 4](bus-change-notices.md#4-send-delay-to-and-dont-send) |
| Scheduler move dialog: Send Later / Send Now / Keep Pending / Don't Send, Notify Now tick | `move_preview` → `notice`; `move { notice, send_at, notify_now }` | [scheduler § 3](scheduler.md#3-drag-and-drop) |
| The bell: Bus Changes to Tell (`bus_change_pending`), Sent automatically (`bus_change_auto`) | `GET /trip_notifications` | [bus-change-notices § 5](bus-change-notices.md#5-the-bell) |
| Plan board Notices button | `GET /bus_change_notices?source=plan` (V4-F4) | — |

---

## Ops Overview

Renamed from Ops Control (17/12/2026; menu Today › Right Now, page id `opsctl`; paths stay `/ops_control`). Rail icon `desktop_windows`.
Needs `vehicles` or `plans`. Poll the board every 10–15 s.

| Screen / element | API | Doc |
| --- | --- | --- |
| KPI tiles, action banner, tabs with counts, client select, search, sort, trip table (status, Trip Status, Device, Driver App, GPS, ETA, timeline, issue) | `GET /ops_control?tab=&client_id=&q=&sort=` | [ops-control § 1](ops-control.md#1-the-board), [§ 1.1](ops-control.md#11-trip-status-and-device-v5-d3) |
| Trip details drawer (progress, Stops / Pick-up Order, students counts), Locate dialog | `GET /ops_control/runs/:id` | [ops-control § 1.2](ops-control.md#12-trip-details-drawer-and-locate-v5-d3) |
| Rules card | `meta.rules` (static text) | [ops-control § 2](ops-control.md#2-rules) |
| Acknowledge (row, banner) | `POST /ops_control/runs/:id/acknowledge` | [ops-control § 3](ops-control.md#3-acknowledge) |
| Call | `tel:` driver phone | FE only |
| Alert Log | `GET /ops_control/log` | [ops-control § 4](ops-control.md#4-alert-log) |
| Alarm Sound, Full Screen, How It Works, ⓘ | FE only | — |
| Requests banner (School Bus) | `GET /bus_requests/alerts` | [parents § 6](school-bus-parents.md#6-alerts-and-the-0800-email) |

---

## Live Ops

Today › Right Now › Live Ops (page id `lvops`; V5-D1, replaces Saved Live Views). Needs `vehicles` or `plans` (Convoy Admin: shared views, read only).
Poll the board every 30 s.

| Screen / element | API | Doc |
| --- | --- | --- |
| View tabs (order, last tab), empty state | `GET /live_views` | [live-ops § 1.1](live-ops.md#11-list-tabs) |
| Tab drag, tab pick | `PUT /live_views/prefs` | [live-ops § 1.3](live-ops.md#13-tab-order-and-last-tab) |
| New View / Edit View dialog, Delete | `GET /live_views/clients`, `POST`, `PATCH`, `DELETE /live_views/:id` | [live-ops § 1.2](live-ops.md#12-new--edit-view-dialog) |
| Filters, KPIs, Needs Attention, status tabs, trip table, map | `GET /live_views/:id/board` | [live-ops § 2](live-ops.md#2-board) |
| Trip drawer (row, Needs Attention item, bus on the map) | `GET /live_views/:id/runs/:key` | [live-ops § 3](live-ops.md#3-trip-drawer) |
| Clock, Full Screen, map style / layers / Fit | FE only (map feeds as Live Map) | — |

---

## Live Map

Rail icon `map`. Needs `vehicles` or `plans`. Poll the board every 10–15 s.

| Screen / element | API | Doc |
| --- | --- | --- |
| Fleet panel: On Trip / Available / Offline counts, search, group by team, rows; bus markers | `GET /live_map?q=&state=&team_id=` | [live-map § 1](live-map.md#1-the-board) |
| Click a bus: Vehicle and Device window, trip drawer (points, On Board, ETA Last, stops, students) | `GET /live_map/vehicles/:id` | [live-map § 2](live-map.md#2-one-bus) |
| Trace switch (live) | `GET /live_map/runs/:id/track?since=` | [live-map § 3](live-map.md#3-trace-and-replay) |
| Replay: date, bus, run, play | `GET /live_map/vehicles/:id/runs?date=`, `GET /live_map/runs/:id/track` | [live-map § 3](live-map.md#3-trace-and-replay) |
| Themes, Plates / Drivers / Routes, Fit, panel, replay speed | FE only | — |
| Rain, Traffic, Road, location Check | **No API yet** (hide) | [live-map § 4](live-map.md#4-front-end-only) |

---

## Not built yet

Every rail menu of Convoy OS has its API. Connected Operators and Connected Clients are "Coming Soon" in the prototype (placeholder pages, no API).
Smaller gaps inside built menus are listed in [trips § 6](trips.md#6-not-built-yet) and
[fleet § 10](fleet.md#10-not-built-yet), [settings § 5](settings.md#5-not-built-yet), [clients § 7](clients.md#7-not-built-yet), [hr § 10](hr.md#10-not-built-yet) and [finance § 8](finance.md#8-not-built-yet).
