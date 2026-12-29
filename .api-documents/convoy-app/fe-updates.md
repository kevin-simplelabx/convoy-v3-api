# Convoy App — changes the front-end must make

Changes to calls the app already uses. Newest first.

## 29/12/2026 — API-ISSUES #63, #64: child mode `time_format`, the address change `badge`

| # | Endpoint / field | Before → after | App |
| --- | --- | --- | --- |
| 1 | `GET /app/school` `address_change.badge` (new) | only `ask` → `{ label, tone }` "Agree to New Fare" or "Agree to New Date" while `ask`, else `null` | The button says `badge.label` ([school § 2](school.md)) |
| 2 | `/app/child/session` (sign-in and `GET`), `GET /app/child/account`: `time_format` (new) | — → the transport company's `"12"` / `"24"` (`"12"` when the child rides with none); the texts already used it | Format the `HH:MM` fields in child mode with it ([child § 2](child.md)) |

## 29/12/2026 — School Bus: the CCA fee on top of an agreed fare

| # | Endpoint / field | Before → after | App |
| --- | --- | --- | --- |
| 1 | Change Service: `fares` of the service the child has, `current_fare`; Change of Address: `current_fare` | an agreed fare without the CCA fee → `fares.<service>` is without it, `fares.cca` is the fee; `current_fare` has it when the child takes the CCA bus | None: now = `fares.<service>` + `fares.cca` when `cca` is on |

## 29/12/2026 — School Bus: CCA fee, the school pays

| # | Endpoint / field | Before → after | App |
| --- | --- | --- | --- |
| 1 | `POST /app/school/address_change/review`: `children[].school_pays` (new) | — → `true` = the school pays: `must_accept` is `false`, Send needs no `accepted_fare` | No accept switch; the fare lines can be hidden |
| 2 | Agree to New Fare | also asked when the school pays → never then (Agree to New Date still is) | None |
| 3 | Estimates: `cca_later` (new) | the CCA bus was in `amount` from the first bill → left out when it starts after that bill | "+ CCA bus S$60.00 a month from <cca_from>" when `true` |
| 4 | `current_fare`, `new_fare` of a move; a period bill's lines | without the CCA bus → with it when charged per billing period; the bill has a line "<child> \| CCA bus" | None |

## 29/12/2026 — Change of Address: I accept the new fare (V9-E2)

| # | Endpoint / field | Before → after | App |
| --- | --- | --- | --- |
| 1 | `POST /app/school/address_change/review`: per child `difference`, `unit`, `must_accept`; `must_accept` for all (new) | — | "Up S$60.00 a month from 18 Jan 2027"; the switch **I accept the new fare** when `must_accept` ([school § 7.2](school.md#72-step-2--3-post-appschooladdress_changereview)) |
| 2 | `POST /app/school/address_change`: `children[].accepted_fare` (new) | a higher fare was sent without a question and asked about later → **required** (the `new_fare` shown) for a child whose fare goes up: `422` `must_accept`, or `fare_changed` when the fare changed since the review | Send it; on `fare_changed` call the review again. A build without it cannot send a move with a higher fare |
| 3 | Agree to New Fare | asked for every higher fare → only when the company goes above the accepted fare or moves the date | None |
| 4 | `current_fare` (Change of Address), `fares` / `current_fare` (Change Service, Stop) | Bus Fares → the fare agreed with the company when there is one | None |
| 5 | `fare.unit` and the lines of a request | always "a month" → the school's unit ("a semester") | Show `fare.unit` |
| 6 | Alert `route_change` with `dependant_id` (documented 29/12) | not sent yet → sent when another child's request changes this child's pick-up or drop-off | None |

## 29/12/2026 — Route changes (V9-R3)

| # | Endpoint / field | Before → after | App |
| --- | --- | --- | --- |
| 1 | Alerts / push `kind: "route_change"` (new, icon `edit_road`, tone `warning`) | — → the company changed a shuttle's timetable or stops from a date: "MBC Campus Shuttle changes from Wed 25 Nov", one line per change; `target: "shuttle_route"`. For riders whose alerts for the route are on. A child's School Bus: "Ethan's bus changes from Mon 4 Jan", "From Mon 4 Jan, Ethan is picked up at 6:40 AM (was 6:45 AM) at Blk 12."; `target: null`, `dependant_id` set (sent since V9-E2, above) | Show it as the other alerts; `target: null` = no tap |

## 28/12/2026 — A shuttle's timetable can change from a date (V9-R2)

| # | Endpoint / field | Before → after | App |
| --- | --- | --- | --- |
| 1 | `GET /app/shuttles/:employer_id/routes/:id?date=`, `…/schedule?date=` | one timetable for every date → the timings, stops and `direction` list of the date asked | None: read them from the answer of each date |
| 2 | `usual.time` on the route page | always set → `null` when the usual timing does not run on that date's timetable | Show the usual without a time |
| 3 | `run_id`, `stop_id` | — | They stay the same when the timetable changes: pins, the usual shuttle, stop bells and Alert Settings are kept. A timing taken off for good: the Home card says "Pick your usual shuttle", as before |

## 28/12/2026 — School Bus fares: different pick-up and drop-off, Agree to New Date (V9-R5, V9-E4, V9-R8)

| # | What to change | Doc |
| --- | --- | --- |
| 1 | New `rule_text` in the estimate of Request School Bus review and per child in Change of Address review: how the fares of two places add up ("Half of each fare: S$75.00 + S$120.00"). Show it under the fare when it is not `null`. The amounts now follow the school's rule; before, only the pick-up counted | [school § 4.2](school.md#42-review-and-estimated-fare-post-appschoolapplyreview), [§ 7.2](school.md) |
| 2 | New badge "Agree to New Date": the company starts a change of address on another date, with no higher fare. Same call as Agree to New Fare; use the badge as the button's label | [school § 5.3](school.md) |
| 3 | The parent is asked again only when the fare is above what they accepted, or the date moved | same |
| 4 | Estimates: schools with fares by zone now have one; `km` is the distance bills use (+0.05 km, rounded up to 0.1); no estimate (`amount: null`) when one of the two places is not on the map | [school § 4.2](school.md#42-review-and-estimated-fare-post-appschoolapplyreview) |
| 5 | `fare.from_on` on a request (new): the start date of the company's offer; `fare.note` has the reason for another fare too | [school § 8](school.md#8-the-request-object) |

## 28/12/2026 — Times with AM / PM and the Time Format setting (V9-A1, V9-R6)

| # | What to change | Doc |
| --- | --- | --- |
| 1 | New `time_format` (`"12"` / `"24"`, default `"12"`) on the account. Account › Time Format (under Language) saves it with `PATCH /app/profile { profile: { time_format } }`; it follows the person to a new phone | [account § 3](account.md#3-account-changes-patch-appprofile) |
| 2 | Texts from the server have their times in that format: alerts and pushes, Home and Activity lines, `return_text`, `state_text`, the CCA rule and deadline ("Saturday 11:59 PM"), Bus Not Required cut-off, errors. Show them as they are | [README](../README.md#base-url-and-format) |
| 3 | Bus Information `rows[].value` and child My Stops `times[].value` are now formatted too ("6:55 AM", was "06:55"): do not parse them | [school](school.md), [child](child.md) |
| 4 | After a change of format, fetch the screens again: alerts already in the inbox change too (only alerts made before this release keep `07:30`) | [home](home.md) |
| 5 | Child mode has no setting: it uses the transport company's format | [child](child.md) |

Fields that are only a time (`time`, `start_time`, `usual_time`…) stay `HH:MM`: format them with the account's `time_format`.

## 26/12/2026 — A trip ends when the bus leaves the last point (V8-D4); shorter school bus start text (V8-G1)

- Run state on Home, Activity, Bookings (runs + Track Buses) and Shuttles turns `ended` once the bus leaves the trip's last
  point, even while the driver's run stays open (e.g. the bus attendant's drop-off after a School Run). Same values; nothing to change.
- The school bus request start text now reads "From 16/11/2026 at the earliest (moving house)" (was "…, not earlier (…)").
  Text only.

## 26/12/2026 — Shuttle times changed for one day only (V8-A4, no breaking change)

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Every timing (route page `timings[]` + `timing`, View Schedule `timetable.timings[]`) has `time` + `usual_time` + `shift_minutes`, also on a cancelled run: show the new time **bold** with the usual time crossed out under it when they differ (time buttons and stops; stop times are already the new times). Timings come in the order of the new times | [shuttles § 5.1](shuttles.md#51-times-changed-for-one-day-v8-a4) |
| 2 | New day data `time_changes [{ direction, name, minutes, runs [{ run_id, usual_time, time, minutes }], cancelled [{ run_id, usual_time, time }] }]` + `your_run` on the route page `day`, `strip[]`, `next_change`, the list card `next_change`, View Schedule `days[]` (`time_changes` only) and `timetable.day`. Build the banner ("Changed times tomorrow only" / "Evening buses leave 2 hours earlier" / "The 18:15 bus leaves at 17:30" / "The 18:15 bus is cancelled", See Evening Times) and the list line ("Tomorrow: evening buses leave 2 hours earlier", "your 18:15 bus leaves at 17:30" from `your_run`) from it, in the 3 languages. No reason text | same |
| 3 | New change kind `time`: a bus's `change` `{ kind: "time", minutes, usual_time }`, a timing's `change` / `strip[].changes` `"time"`. An unknown kind must not break the screen | same |
| 4 | New inbox / push kind **`shuttle_restored`** "Shuttle back on" (icon `event_available`, tone `success`, `target: shuttle_route`): a run the rider was told was cancelled is back on | [shuttles § 8](shuttles.md#8-alerts-the-app-receives-inbox) |
| 5 | `shuttle_service_day` now also comes **at once** for a change made after 12:00 the day before or on the day ("…today"), for pinned routes, and with the prototype's titles ("Tomorrow your 18:15 bus leaves at 17:30", "Shuttle times change tomorrow"; "Changed times tomorrow" is gone) | same |
| 6 | Alert Settings of a **pinned** route never saved: `enabled: true`, `run_ids: []`, only `notify.service_days` on (`saved: false`). Turning it off saves the setting; un-pinning keeps it | [shuttles § 7](shuttles.md#7-alert-settings-and-pause-alerts) |
| 7 | Home Up Next shuttle card: `depart.time` is today's time (it was the timetable time), + `depart.usual_time` (crossed out, `null` when not moved), badge "New time today" | [home § 3](home.md) |

Try it: `rachel.tan@google.com` (Work tab, OTP `123456`) → Shuttles: route F (MBC Campus Shuttle) and the pinned Cross-site Shuttle show the next run day's
changed times (seed `99zzw`: F evening buses 2 hours earlier, Cross-site 12:00 → 12:30).

## 26/12/2026 — Booking prices from the rate card (V8-B5)

`POST /app/bookings/estimate`: each trip + `amount_with_gst`, `distance_note`; the answer + `gst_on`, `total_with_gst`.
Prices are the company's rate card, as Convoy OS: remove any prices or peak hours the app worked out itself. GST on top
(`gst_on: true`): show the price "incl. GST" from `amount_with_gst` / `total_with_gst`. `distance_note` = `"plus distance"`:
show it after the price. Send `distance_km` / `return_distance_km` (road km of the path on the form) on each trip.

## 25/12/2026 — Add a Booking by Booking ID (V8-B3)

- New: `GET /app/bookings/link/preview?code=` and `POST /app/bookings/link { code, last4 }` ([bookings.md §12](bookings.md#12-add-a-booking-by-booking-id)).
  `code` may be a pasted link, small letters or dashes. Errors `invalid_code`, `view_only`, `not_found`, `already_added`,
  `over`, `contact_company`, `last4_needed`, `last4_wrong`, `link_locked` (422, field `code` / `last4`); 429 after 20 unknown IDs an hour.
- Booking card + detail: + **`linked`** (true = added by its Booking ID): show **Share View-Only Link** (`view_url`); `actions.book_again`
  is false on it.
- Booking accounts: + **`can_book`**. An added booking shows in the Personal account of its company; a company that takes no
  personal bookings then has a Personal account with `can_book: false` (hide New Booking; form / estimate / create → `422 cannot_book`).

## 25/12/2026 — Booking emails open Add a Booking (V8-B4)

- E9 / E17 emails to people without the app have **Get the Convoy App** → `APP_WEB_URL/bookings/add?code=<Booking ID>`.
  Open it as a universal / app link: the Add a Booking screen with the ID filled in (store page first when the app is
  not installed). The add itself is V8-B3.
- E9 / E14 no longer link `APP_WEB_URL/bookings/:id`; their View Booking opens the booking link page (`convoy.sg/booking/<id>`).

## 25/12/2026 — Usual time on shuttle timings (V8-R6)

- Route page `timings[]`: + `usual_time` ("HH:MM", the timetable time before a calendar or one-day change). `shift_minutes`
  is now `time - usual_time` (same values as before). Additive; the banner / alerts using it come with V8-A4.

## 24/12/2026 — Booking ID (V8-B1, V8-B2)

- Booking card + detail: + `code` (the Booking ID, e.g. `K7MP3XQT`) and `view_url` (View-Only link, `convoy.sg/view/<id>`).
  Additive. Add a Booking by Booking ID comes with V8-B3. The public page is in [public-booking-link.md](../public-booking-link.md).
- A cancellation asked on the public link has `source: "link"`.

## 24/12/2026 — Trip status follows the driver, not the clock (V8-A2)

- Booking `status` **`not_completed`** ("Trip Not Completed", tone `warning`, Past tab): the booking's days passed but a run of a
  confirmed trip was not completed by the driver or the company. `completed` now means every run was completed.
- Trip `status` **`not_completed`** ("Not Completed", warning): its day passed (or its runs are over) with a run not completed.
  `done` only when its runs were completed.
- Trip `live` ("On the way") and Track only once the driver pressed Start (was 30 minutes before the start by the clock); a bus
  still on the road past its planned end stays live until the driver ends it.

## 24/12/2026 — Clear errors: Convoy App (V8-B7, pass 7)

About 175 errors rewritten (log in, profile, household, children, School Bus requests, fees, CCA, shuttles, bookings, child login); do not match on texts, use `code` and `fields`. `field` leaves the wrapper off (`postal`, not `household.postal`; `children[1].dependant_id`, `children[0].start_on`, `picks[0].date`, `contacts[2].relationship`). Wrong sign-in code: `code_expired` / `code_wrong` (field `code`); too many: `too_many_codes`. Password rules answer `fields` for `password` and `password_confirmation`. New codes: `work_email_needed`, `already_linked`, `contact_needed`, `login_needed`, `nothing_to_pay`, `already_in_family`, `already_answered`, `family_gone`, `identity_missing`, `reverify`, `not_accepted`, `in_use`, `on_other_account`, `not_work_email`, `changed`, `call_attendant`, `invoice_unpaid`, `not_withdrawable`, `closed`, `pending`, `full`, `past`, `bus_off`.


## 24/12/2026 — Clearer CCA Bus errors (V8-B7, passes 4–5)

CCA Bus payment texts are rewritten (they now end with what to do, such as "Pick another day"); do not match on them.

## 24/12/2026 — Clearer booking errors (V8-B7, passes 2–3)

Booking form and cancel texts are rewritten; do not match on them. The booking form now sends `fields` with the path (`days[0].trips[0].points[1].name`, `…vehicles`, `…pax`, `days[0].date`).

## 24/12/2026 — Errors name the field (V8-B7, pass 1)

Every error body adds **`fields: [{ field, code, message }]`** (always there, `[]` when no field is to blame); `code`, `message` and `details` stay. `field` is the param you sent (`name`, `client_id`, `stops_attributes[1].name`); mark it and move to the first. A model's 422 `message` is now the first problem only, as a whole sentence (before: every problem joined in one Rails sentence); the rest are in `fields`. Codes and shape: [../README.md](../README.md) § Errors. Area wording follows in the next passes.

## 24/12/2026 — Booking route path (V7-F1)

`POST /app/bookings` (and estimate) take `vias: [{ lat, lng }]` on each of `days[].trips[].points[]` / `back_points[]`: the waypoints of the dragged route path to the next point (white dots; Reset Path = `[]`). `GET /app/bookings/:id` `trips[].points[]` returns `vias`, and `back_points[]` (own way back only) now also `lat`, `lng` and `vias`. Booking Again (copy) keeps them. Rules: [bookings.md](bookings.md).

## 23/12/2026 — Phone numbers (V7-G4)

Every mobile field takes any country (country picker). Singapore needs 8 digits starting with 8 or 9; other countries need a full number (422 "Enter the full mobile number with its country code"). `display` is formatted per country; masked numbers read "+60 **** 789". The booking contact accepts any country and the `contact_phone_format` text changed.

## 23/12/2026 — Wording (V7-M1)

Booking status label "Declined". All server-built labels, lines and push titles use " | " instead of " · " (do not split or match on "·"). Cancellation money and booking-change dates that come from the OS follow the company date format.

## 23/12/2026 — A child with no bus (V7-N1)

No new endpoint or field; values and texts change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `can_track` (School page, Bus Information) is now also `false` when the route has no bus yet. Hide Track Bus when it is false | school § 2 |
| 2 | A child on no route: `next_bus_date: null`, legs "Not on a route yet". Home can show "Ethan has no morning route yet" / "… have …", followed by another child's next-step card | school § 2, home § 1 |
| 3 | A Home `school_bus` card whose route has no bus has `open.kind: "school"`; Activity gives `bus_info` instead of `live` | home § 1, § 3 |
| 4 | Alert `chip` is `track_bus` only when `target` is `live` (null on the afternoon leg or without a bus) | home § 4 |
| 5 | A stop with no time: `time: null`, `main` "Pick-up" / "Drop-off"; child status "Pick-up, time to be confirmed"; no dangling separators | school § 2, child § 9 |
| 6 | Live Tracking `stops` can have fewer than four rows and `vehicle` can be null; do not assume four | home § 6 |

## 23/12/2026 — Run state `missed` (V7-A1)

New value. Docs: [shuttles.md](shuttles.md), [home.md](home.md).

- Shuttle timings (`state`, `status.key`), Activity rows, the Home shuttle badge and Track Buses (`state`) can be `missed` / "Missed": the driver
  did not start the bus within 2 hours of its start. Treat it like `ended` (past, no live map).

## 21/12/2026 — Booking vehicle types: ranges and VIP (V6-A3)

Not breaking (new fields). Doc: [bookings.md](bookings.md).

- New Booking payers' `vehicle_types[]` gain `min_seats` (fewest seats of a range, null = exact), `vip` and `short` ("Minibus 9–11 seats",
  "MPV VIP 6 seats"). Show `short` and a VIP badge; seat totals still use `seats`.

## 20/12/2026 — Notices pushed only when the office ticks Push

Not breaking. Doc: [home.md § 4.1](home.md#41-push-notifications).

- A notice (`school_notice`, `shuttle_notice`, `trip_notice`, child bell `notice`) is still written to the inbox / bell and shown as a banner, but the phone is pushed only when the notice has the **Push** channel. Before: every notice was pushed.

## 19/12/2026 — Notices to Passengers and Students (V5-B3)

Not breaking (new alert kind). Docs: [home.md § 5](home.md#5-which-alerts-are-written-and-when), [child.md](child.md).

- New inbox kind `trip_notice` ("Notice · <trip>", filter group Notices, icon `campaign`): a notice the company sent to the Passengers of a trip the person booked; tap opens the booking (`target: booking`). Home banner as other notices.
- The child's bell `notice` now comes only when the office ticks **Students** (before: every School Bus notice to parents).

## 19/12/2026 — Splash taglines from the server (V5-G1)

New, nothing breaks. Doc: [auth § 10.1, § 10.4](auth.md#101-app-start-get-appsession).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Replace the bundled `data/taglines.js` with `GET /app/taglines` (public, no token): active lines `{ code, audience, tagline, min_age, max_age, signature }` in bank order. Keep the list on the phone and revalidate with `ETag` / `If-None-Match`. Picking (shuffle bag, signature on first launch, kids by age) stays in the app | [auth § 10.4](auth.md#104-splash-taglines-get-apptaglines-public) |
| 2 | The session (`GET /app/session` and every log-in answer) has `splash_audiences`: some of `parent`, `corporate`, `school_staff`, or `["general"]`. Use it instead of the prototype's persona mapping. A person can have more than one | [auth § 10.1](auth.md#101-app-start-get-appsession) |

## 19/12/2026 — Shuttle stop note is the rider note (V5-F1)

Not breaking (same field name). Doc: [shuttles.md](shuttles.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Route page `stops[].note` (and the closed-day `stops[].note`) now carries the stop's **rider note** (Convoy OS: "For Riders", max 500 characters) instead of the driver note, which riders never get. `null` when the office wrote none. Show it as before under the stop name and in the stop viewer | [shuttles.md](shuttles.md) |

## 16/12/2026 — Bus Change Notices from the office (V4-E1)

Not breaking (one new alert kind). On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Doc: [shuttles.md § 8](shuttles.md#8-alerts-the-app-receives-inbox).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | New inbox / push alert `kind: "bus_change_notice"` (icon `swap_horiz`, tone `warning`): the office told riders about a bus change on their shuttle (any date ahead, not only today / tomorrow). Title "Bus change: <plate>", body "On 19/11/2026, the 07:30 <route> shuttle runs on PD5126A instead of PC8841T." (or "From …"). Tap = `target: shuttle_route`, `target_id` = the employer link, `trip_id` = the route, like `shuttle_bus_change`. Draw it like `shuttle_bus_change`; an unknown kind must not break the list | [shuttles § 8](shuttles.md#8-alerts-the-app-receives-inbox), [home § 5](home.md#5-which-alerts-are-written-and-when) |
| 2 | A run covered by such a notice gets no "Different bus" (`shuttle_bus_change`) alert 1 hour before the stop for the same bus (nobody is told twice). Nothing to change; it explains why some changes come as `bus_change_notice` only | same |

## 09/12/2026 — Links in emails

Not breaking (new app links). Doc: [emails.md](../emails.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Handle universal / app links on `APP_WEB_URL`: `/bookings/:id` (booking detail; E9, E14), `/fees/invoices/:id` (invoice with Pay; E13a, E13b), `/fees` (E13c) | [emails.md](../emails.md#pages-the-links-open) |

## 09/12/2026 — Shuttles list rebuilt + stop picture (V3 H1, H2)

**Breaking for the Shuttles list** (the tag chips are gone, as the design says). Route page: additions only. Doc:
[shuttles.md § 2, § 5](shuttles.md#2-route-list-get-appshuttles).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /app/shuttles`: `tag` param and the `tags` / `tag` keys are **removed**. New params `region_id`, `lat`, `lng` (send the phone's location when Location is on), `q` (search), `site` (Going to chip). New keys: `region`, `home_region`, `away`, `travel`, `location`, `mine`, `sites`, `q`, `site`, `found`, `groups`. Build Your Shuttles from `mine` (ids into `routes`), Find a Route from `found` / `sites`, Show All from `groups` | [§ 2](shuttles.md#2-route-list-get-appshuttles) |
| 2 | Route cards (`routes[]`) get `route_label`, `route_color`, `route_text_color` (label band), `shape` (both / one_way / loop), `from`, `to`, `stops`, `site`, `sites`, `distance_m`, `direction`, `dest`, `every_minutes`, `back`, `next` (stop, day, 3 times, `more`, `last`), `late_minutes` ("Running N min late") and `next_change` (the notice line). `directions[]` gets `dest` + `every_minutes`. Kept: `id`, `name`, `label`, `by`, `pinned`, `no_fixed_bus`, `directions`, `now`, `usual`. Routes are sorted by `route_label` (no longer pinned first: `mine` does that) | [§ 2](shuttles.md#2-route-list-get-appshuttles) |
| 3 | **Regions**: an employer with shuttles from two transport companies (the person accepted both staff links) is now **one** entry in `employers`; the other company is a region (`travel`, `away`). Use `employer.id` (the region on show) for every route call. Show "Travelling?", "You are in Taiwan…" and **Back to Singapore** from `travel` / `away` / `home_region`. Always "Region", never "Country" | [§ 2](shuttles.md#2-route-list-get-appshuttles) |
| 4 | Route page: `route` gets `route_label`, `route_color`, `route_text_color`, `shape`, `from`, `to`, `site`, `sites`; `directions[].dest` and top-level `direction_dest` name the direction ("To East Coast Office", "Loop") for the header and the swap; `employer.region` | [§ 5](shuttles.md#5-route-page) |
| 5 | Route page: `next_change` now **skips weekends and other days the route never runs** and also returns a day whose only change is a changed run (`changes`: cancelled / bus / driver); `strip[].run_day` (false = never a dot). Date strip folded behind the date dropdown (FE) | [§ 5](shuttles.md#5-route-page) |
| 6 | Stop picture (H2): every stop (`timing.stops[]` and the no-service `stops[]`) gets `note` (the stop description riders see) and `photos` (show `photos[0]`); `street_view_url` as before (Street View exists = not null). Closed-day `stops[]` also gets `address`. Replace the Street View button with the picture + viewer | [§ 5](shuttles.md#5-route-page) |
| 7 | My Usual Shuttle sheet (`GET …/usual`): routes get `route_label`, `route_color`, directions get `dest` | [§ 3](shuttles.md#3-my-usual-shuttle) |

## 08/12/2026 — Driver name = Display Name (V3 G4)

Not breaking (same fields, different values). Docs: [bookings](bookings.md), [shuttles](shuttles.md), [school](school.md), [child](child.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Every driver name and photo customers see is the company's Display Name / Display Photo, else the driver's **first name** and the photo they shared: booking Buses and Track Buses `driver`, Shuttle route page `driver` + `regular_name`, Live Tracking and Home crew, child Home / My Stops crew, "relief driver" texts and the alerts / pushes written from them. Full driver names are no longer sent | [bookings](bookings.md) |

## 08/12/2026 — What's new call (V3 G2)

Not breaking (a new public call). Doc: [whats-new.md](whats-new.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /apps/consumer/releases?up_to=&lang=` (no sign-in, live releases only). The Convoy App HTML has no What's new screen yet, so nothing to change now; the Convoy App 1.0.1 notes are a draft until Convoy sets them Live | [whats-new.md](whats-new.md) |

## 08/12/2026 — Invoice being prepared (V3 F3)

Not breaking (a new `sub` text). Doc: [bookings § 3](bookings.md#3-a-booking-get-appbookingsid).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | School / company bookings: `payment_status.sub` can read **"Invoice being prepared"** (the transport company makes its invoices in its own software and has not made this one yet). Nothing to change: show `sub` as before | [bookings § 3](bookings.md#3-a-booking-get-appbookingsid) |

## 08/12/2026 — Payment status row (V3 F2)

Not breaking (a new field). Doc: [bookings § 3](bookings.md#3-a-booking-get-appbookingsid).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /app/bookings/:id` → new `payment_status { key, label, tone, sub, timing, timing_label, timing_text, copied }`: a Payment status row (chip `label` / `tone`, `sub` under it). Personal / Pay Myself: Paid, then Released once everything is cancelled and refunded (Card Held is never sent while payments are simulated); school / company: the organisation's status (Billed After Trip, Invoiced, …) | [bookings § 3](bookings.md#3-a-booking-get-appbookingsid) |

## 08/12/2026 — Cancellation fee by the booking's policy (V3 F1)

Breaking for the Cancel sheet. Doc: [bookings § 7](bookings.md#7-cancel).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /app/bookings/:id/cancel` → each scope: `late_cancel_hours` removed; `fee_text` is now the total ("S$340.00 incl. GST"); new `rows [{ trip_id, label, tier, fee }]`, `policy_text`, `policy_copied`. Show each trip with its tier and fee, the total, the policy sentence under it. "Charge" → "cancellation fee" everywhere | [bookings § 7](bookings.md#7-cancel) |
| 2 | Booking detail `cancel_parts[]`: `status` `accepted` → **`open` / `done`**; new `policy_fee`, `fee_type`, `fee_text`, `billing`, `refund`, `due`, `trips`; rows read "… · S$40.88 incl. GST cancellation fee, S$34.12 refunded" / "…, on <school>'s next invoice". Banner "Cancellation fee …" | [bookings § 7](bookings.md#7-cancel) |
| 3 | `GET /app/bookings/form` → each payer has `cancellation_policy_text`: show it with the terms line on New Booking | [bookings § 6](bookings.md) |
| 4 | Alerts: "Cancellation accepted · …" → "Cancellation confirmed · …" ("… (cancellation fee S$x)") | [home.md](home.md) |

## 30/11/2026 — Work-tab sign-in email cannot be removed (R8, verification pass)

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /app/identities` → `sign_in` is now also `true` on the work email a Work-tab account was made with (as the HTML's `signIn`). `DELETE` on it answers `422` "Used to sign in. Add another first, then switch". Hide the X when `sign_in` | [account § 4.4](account.md#44-remove-delete-appidentitiesid) |

## 30/11/2026 — Child mode: Ask My Parent, Watch Live, the pass scan (tasks D3b + B10)

New calls; one small addition to `pass_key`. No breaking change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | After school card: `after_school.ask` (`open`, `reasons`, `asked`). **Ask My Parent** → `POST /app/child/skip_request { reason }` → show `asked.text` instead of the button. Remove the prototype's 6-second "said OK" timer: the answer comes as the bell kind `parent_ok` and `asked.answered` / `asked.text` on the next Home | [child § 13](child.md#13-ask-my-parent-post-appchildskip_request) |
| 2 | Parent inbox: new `kind` **`child_skip_request`** (HTML wording), `target: bus_not_required` + `target_id` = the child → open that child's Bus Not Required page | [child § 13](child.md#13-ask-my-parent-post-appchildskip_request) |
| 2b | Bus Not Required page: new `today_open` (null, or `{ date, trips: ["pm"], until, text }`) and day state **`today_open`**: today is tappable, Drop-off only, until the bus leaves school; show `text`. New `422` "For today, only {first}'s afternoon bus (Drop-off) can be set". Unchanged otherwise (today stays closed without an ask; removing today stays closed) | [school § 10](school.md#10-bus-not-required) |
| 3 | **Watch Live** from `GET /app/child/live` on a real map (drop the drawn map and the animated bus): bus `position`, line `path`, Your stop pin, ETA panel, Look for, Go to your stop now (`go_now`); states `near` / `closed` / `on_board` / `not_required` / `none`. Live: `TrackChannel` `screen: "child_live"` on the child socket | [child § 14](child.md#14-watch-live-get-appchildlive) |
| 4 | Bell: new kind `parent_ok` (target `home`); `watch_live` targets now open Watch Live | [child § 12](child.md#12-notifications-and-push) |
| 5 | Boarding Pass: `pass_key` now carries `server_time` (as the session answer does): draw codes on server time (keep the offset). Store the secret in Keychain / Keystore. The bus crew's scan is live (Driver app) | [child § 5](child.md#5-boarding-pass-key) |

Try it: Ethan's seeded bell has yesterday's "Rachel said OK"; Rachel's and David's inbox have "Ethan asked to skip the
afternoon bus today". Ask My Parent works on a school-day morning (seeded runs follow the school calendar; during the
holidays Home shows the next term's bus and `ask` is null).

## 30/11/2026 — Child mode: Home, My Stops, Account, notifications (task D3a)

New calls for the child mode screens (child token `cvc_…`). No breaking change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Child Home from `GET /app/child/home`: the server picks the leg (morning until the bus reaches school, then afternoon, then the next bus day); status strip from `leg.status.key` / `text` (new keys `scheduled` and `on_board` beside the HTML's), time, where, ROUTE tile `route_label`, bus, crew (`covering_today`, `name: null` = "Driver to be confirmed"; no phone numbers), orange `change` strip, `watch_live.open`, Coming up, After school, `help`, bell badge `unread`. `leg: null` = no bus in the next 2 weeks | [child § 8–9](child.md#8-which-bus-the-child-sees-next-leg) |
| 2 | My Stops from `GET /app/child/stops` (home stop + school bus bay; photos, where to wait, times, Street View, lat / lng). Drop the sample stop pictures and wording | [child § 10](child.md#10-my-stops-get-appchildstops) |
| 3 | Account from `GET /app/child/account` (Your Family, Signed you in, switches, quiet time); switches → `PATCH /app/child/account { notify_near / notify_changes }`. Remove "Back to Parent" (prototype only) | [child § 11](child.md#11-account-get--patch-appchildaccount) |
| 4 | Bell from `GET /app/child/notifications`; opening it → `POST /app/child/notifications/read_all`; tap → `target`. Drop the two sample Earlier notices | [child § 12](child.md#12-notifications-and-push) |
| 5 | Push on the child's phone: `PUT /app/child/push_token` after sign-in / token refresh; create an Android channel **`quiet`** without sound (quiet-time pushes use it) | [child § 12](child.md#12-notifications-and-push) |
| 6 | `ChildChannel` now sends `notifications_changed` → refetch Home and the open bell | [../websocket.md](../websocket.md#3-channels-and-messages) |

Ask My Parent, Watch Live and the crew's pass scan: see the D3b + B10 section above. Try it: sign Ethan in (Rachel Tan
`+65 9188 2045` → Household › Ethan › Let Ethan Sign In → send the `qr` to `POST /app/child/session`); his bell has seeded
lines.

## 30/11/2026 — Child Login (task D2)

New calls for buttons that had no API (hide → wire them). No breaking change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Household child row: new `child_login { state: off \| waiting \| signed_in, device, since }` → "Signed in on {device}" / "Child Login · waiting for the scan" / "Child Login off" (also in the add / edit child answers) | [household § 3](household.md#3-the-household-screen-get-apphousehold) |
| 2 | Child Login page: `GET /app/household/dependants/:id/child_login` (`state`, `can_manage`, `session`); Let {first} Sign In → `POST …/child_login/code` → draw `qr`, ask again when `expires_in` (120 s) runs out; Cancel → `DELETE …/child_login/code`; Sign Out → `DELETE …/child_login` (ends the child's phone at once). `403 not_allowed` for adults who are not Mother / Father / Admin / that child's guardian (hide the buttons when `can_manage` is false) | [household § 10](household.md#10-child-login) |
| 3 | `AppChannel` new message `child_login_changed { dependant_id }` → refetch the Child Login page / Household (the QR disappears once scanned) | [../websocket.md](../websocket.md#3-channels-and-messages) |
| 4 | Log In › **Child Sign-In** (was "Scan"): camera → `POST /app/child/session { code, device_id, device_name, platform }` → store `token` + `pass_key` in secure storage → "Signed in as {first}" / Show My Bus. Failure screens from `error.code`: `code_expired`, `code_used` (red), `code_not_recognised`; offline / camera off stay on the phone | [child § 2](child.md#2-child-sign-in-post-appchildsession) |
| 5 | Child mode token (`cvc_…`) only on `/app/child/*`: app start `GET /app/child/session`; `401` = signed out by a parent → Log In. No Sign Out button for the child | [child § 3–4](child.md#3-the-child-token) |
| 6 | Boarding Pass QR made on the phone every 30 s from `pass_key` (HMAC-SHA256, test vector in the doc; correct the clock with `server_time`). Replaces any use of the old `CVR1-…` pass; the crew's scan arrives with the Driver app task B10 | [child § 5](child.md#5-boarding-pass-key) |
| 7 | Child WebSocket: `POST /app/child/cable_ticket` → `ChildChannel` (no messages yet; closed on Sign Out) | [child § 6](child.md#6-websocket-post-appchildcable_ticket) |
| 8 | Alerts inbox: new `kind` `child_signed_in`, `child_signed_out`, `target: child_login` (`target_id` = child → Child Login page) | [household § 10.5](household.md#105-alerts) |

Try it: Rachel Tan `+65 9188 2045` → Household › Ethan shows "Signed in on iPhone 13" (seed); Let Lucas Sign In, then
send the `qr` text to `POST /app/child/session` with any `device_id`.

## 30/11/2026 — Phase 4b: Bus Not Required, School Calendar, Contact + Report an Issue, Stop Photos (task D1)

New calls for buttons that had no API (hide → wire them), plus small additions to calls the app already uses. No breaking
change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Bus Not Required** (quick action + child card): `GET /app/school/absences?dependant_id=&month=`, `POST /app/school/absences`, `DELETE /app/school/absences/:id`. The API enforces the rules: school bus days only, from tomorrow to 120 days, closes **20:00 the day before** for add **and** remove (cell `state: closed`, Upcoming `locked`), a new entry replaces the same date | [school § 10](school.md#10-bus-not-required) |
| 2 | **School Calendar** (quick action, notice chip, Alerts `target: school_calendar`): `GET /app/school/calendar?school_id=&month=` | [school § 11](school.md#11-school-calendar-get-appschoolcalendar) |
| 3 | **Contact** + **Report an Issue**: `GET /app/school/contact`, `POST /app/school/issues` (multipart, one photo); done card "Issue reported · {code}" | [school § 12](school.md#12-contact-and-report-an-issue) |
| 4 | **Stop Photos**: help card from `GET /app/school/live` → `bus.my_stop.photo_request` (new field, `null` when none) or `GET /app/school/stop_photos`; send `POST /app/school/stop_photos/:id/photos` (multipart `photos[]` + `arrows` JSON) | [school § 13](school.md#13-stop-photos), [home § 6](home.md#6-live-tracking-get-appschoollive) |
| 5 | Alerts inbox: new `kind` `absence_recorded`, `issue_reported` (already read, sender only) and `target` `bus_not_required` (`target.id` = child), `contact` | [home § 5](home.md#5-which-alerts-are-written-and-when) |
| 6 | `GET /app/school` leg `note` for Not Required now uses the app's words: "Sick · Fever" (was "Unwell. Fever") | [school § 2](school.md#2-school-bus-page-get-appschool) |
| 7 | Shuttles More › Report a Lost Item / Contact Transport Desk stay hidden: Contact is for School Bus children only | [screen-map](screen-map.md) |

## 30/11/2026 — School search and Schools to Check (V2 28/11 + 29/11: tasks C6, C7)

**Breaking** for the child form: the School dropdown becomes a search.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /app/household/options`: `schools` removed. The School field calls `GET /app/schools?q=` (new) from 2 letters: max 6 rows + `meta.count` ("Showing 6 of N…" / "No school matches…"), last row Add "{q}", `meta.typed` for the note under a typed name | [household § 2.4](household.md#24-school-search-get-appschoolsqbedok-gr) |
| 2 | Child `school_id` is now an id from `GET /app/schools` (Convoy's school directory), not a transport company's school; Add "{q}" sends `school_name` (no more "Other") | [household § 4](household.md#4-children) |
| 3 | Child row (`GET /app/household`, add / edit answers): `school { id, name, listed }` (`id` = directory school, `null` for a typed name not on the list) + new `school_note` (show under the school when not null). Label "Added by you · not on our list yet" when `listed` is false | [household § 3](household.md#3-the-household-screen-get-apphousehold) |
| 4 | Level list: the picked school's `levels` (from the search row), else `default_levels` | [household § 2.4](household.md#24-school-search-get-appschoolsqbedok-gr) |
| 5 | `GET /app/school` `children[].school.id` = the directory school id too (was a company school id or null); the Request School Bus action still carries the company's `school_id` | [school.md](school.md) |

## 30/11/2026 — Work tab: direct link and Request Access (V2 28/11: task A5)

New fields and one new call, no breaking change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `POST /app/session/work` for a **new** account has `work_link { linked, message, name_guess }`: prefill Your Name, flash `message` after it ("<client> added you. Its shuttle is on Home") | [auth § 4.2](auth.md#42-post-appsessionwork-public) |
| 2 | `GET /app/home` has `work_access` (Request Access card or `null`); Send Request = `POST /app/access_requests { company_name, message }` | [home § 1](home.md#1-home-get-apphome) |

## 30/11/2026 — Staff shuttles only from Live domains (V2 28/11: task C4)

No call changes. A work email now links a client's shuttle only when its domain is **Live** in Convoy OS Staff Access. When a
domain stops being Live, its shuttle links end at once: they leave `GET /app/organisations` `links`, Shuttles and Home on
the next fetch (refetch on screen focus; nothing to show the person). If the domain is Live again, the person gets a fresh
invitation (Accept / Not Me as usual). [organisations § 1, § 6](organisations.md#6-remove-link)

## 30/11/2026 — Log In, Create Account, passwords, new phone, Face ID, Confirm it is you (V2 28/11: tasks A1–A4)

On staging (`e82664b`, data wiped and re-seeded 16/12/2026). **Breaking**: the old one-step "sign in = sign up" is gone. Follow V2 `Convoy App.dc.html`.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | **Every log-in sends `device_id`** (your id for the install, kept on the phone), `device_name`, `platform`: `POST /app/session`, `/session/email`, `/session/work`, `/session/biometric`, `/signup`, `/password/reset`. Missing → `422` "This phone has no device id" | [auth § 1](auth.md#1-the-rules-in-short) |
| 2 | **Log In, Mobile tab**: `POST /app/session/code` takes `{ mobile }` only and answers `422 no_account` for a mobile no account has (show the "No account with … yet" card + Create Account). `POST /app/session` takes `{ mobile, code, … }` only and never creates an account. Code answers carry `expires_in` | [auth § 2](auth.md#2-log-in-mobile-tab) |
| 3 | **Log In, Email tab** (new): `POST /app/session/email { email, password, … }`; answers `no_account`, `work_email` ("Use the Work tab"), `no_password`, `wrong_password` (`422`, `error.code`) | [auth § 3](auth.md#3-log-in-email-tab-post-appsessionemail) |
| 4 | **Log In, Work tab** (new): `POST /app/session/work/code { email }` (`personal_email` → Use Email Tab), `POST /app/session/work { email, code, … }`: logs in, or **creates the account** (`profile_complete: false` → Your Name) | [auth § 4](auth.md#4-log-in-work-tab) |
| 5 | **New phone**: any log-in may answer `{ next: "new_device", sent_to { kind, display (masked) }, pending_token }` instead of the session → New Phone screen → `POST /app/session/new_device { pending_token, code }` (Resend: `/session/new_device/code`) | [auth § 5](auth.md#5-new-phone-the-second-code) |
| 6 | **Create Account** (new, 4 steps): `POST /app/signup/code` (`account_exists` → Log In Instead) → `POST /app/signup` (session) → `PATCH /app/profile` (Your Name) → step 4: by mobile = Add Personal Email with `password` (+ Later); by email = `PUT /app/password` then Add Mobile (+ Later, Skip the Mobile) | [auth § 6](auth.md#6-create-account) |
| 7 | **Face ID / Fingerprint** (new): offer after Create Account → `PUT /app/biometric { public_key }` (ECDSA P-256, same as the Driver app); Log In With Face ID = `POST /app/session/challenge` → `POST /app/session/biometric`; Log-in card switch = `PUT` (with `password` or a `code` from `POST /app/biometric/code` when not just logged in) / `DELETE /app/biometric` | [auth § 7](auth.md#7-log-in-with-face-id--fingerprint) |
| 8 | **Forgot Password** (new): `POST /app/password/code { email }` → `/verify { email, code }` → `/reset { reset_token, password, … }` = Save and Log In (other phones signed out) | [auth § 8](auth.md#8-forgot-password) |
| 9 | **Log-in card**: Password Set / Change = `PUT /app/password { password, password_confirmation, current_password }` (Change signs other phones out: `signed_out`) | [auth § 9](auth.md#9-set--change-password-log-in-card-put-apppassword) |
| 10 | Session / profile `account` has **`login { password_set, personal_mobile, personal_email, work_only }`** (Log-in card, Secure-your-account card on Home: 4 wordings) and **`this_phone { biometric, sign_in_method }`** | [account § 2](account.md#2-the-account-get-appprofile) |
| 11 | **Add Personal Email** (the first one, no password yet) sends `password` + `password_confirmation` in both `identities/code` and `identities/verify`; `verify` answers `told` and `login` too | [account § 4.2](account.md#42-add-code-then-verify) |
| 12 | **Change Mobile / Change Personal Email** start with **Confirm it is you**: `POST /app/identities/confirm { identity_id, challenge + signature \| password \| code }` (code: `POST /app/identities/confirm/code`) → `confirm_token`, sent with `replace: true` in both steps (else `422 confirm_needed`). Change Mobile with no personal email → `422 email_needed` (open Add Personal Email first). Message after: "Mobile changed. We told {told}, in case it was not you" | [account § 4.3](account.md#43-change-confirm-it-is-you-first) |
| 13 | Identity rows have **`sign_in`**: the Sign-in chip; those rows cannot be removed (the personal mobile and email, the last one): disable the X | [account § 4.4](account.md#44-remove-delete-appidentitiesid) |
| 14 | Sample accounts: Email tab password `Convoy123!` (Rachel, Mei Lin); new Mei Lin Ong (no mobile), Daniel Lim (no password) | [README](README.md#sample-accounts-staging-and-local-seed) |

## 30/11/2026 — Shuttles "Run by" and Get Started (V2 29/11: task E1)

On staging (`e82664b`, data wiped and re-seeded 16/12/2026). Two new fields, no breaking change.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | `GET /app/shuttles` route cards have `by` (the transport company running the route): show "Run by {by}" with a bus icon on each card; the header shows only the employer name (drop "· by {employer.by}") | [shuttles § 2](shuttles.md) |
| 2 | `GET /app/home` has `has_work_email` (any work email on the account): hide the **Staff Shuttle** Get Started row when `true` | [home § 1](home.md) |

## 25/11/2026 — Push: new Firebase project (no API change)

**Live on staging** (deployed `5575e0f` 25/11; Firebase checked from the server: project `convoy-v3-transport-company`, sign-in OK).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Firebase project is now **`convoy-v3-transport-company`** (not `convoy-transport-company-stg`, row 1 of 23/11): add the Convoy App's Android packages (with SHA-1s) and iOS bundle ids there, replace the Firebase config files, and upload the APNs key (.p8) under Project settings → Cloud Messaging. Calls do not change; the app registers its new token with `PUT /app/device` as now. Until the app is on the new project, no push arrives | [home § 4.1](home.md#41-push-notifications) |
| 2 | `PUT /app/device` calls sent at the same moment now all answer `204` and keep one token per sign-in (two calls at once could answer `500` or keep two tokens) | [auth § 4.1](auth.md#111-register-the-push-token-patch-appdevice) |

## 23/11/2026 — Push notifications (no breaking change)

**Live on staging** (deployed `0f13284` 23/11). The app already
registers its token (`PUT /app/device`); nothing changes in the calls.

| # | What to change | Doc |
| --- | --- | --- |
| 1 | Firebase project `convoy-transport-company-stg` (as the old Convoy apps): register the Convoy App there; on iOS turn on Push Notifications + Background Modes → Remote notifications. Send the **FCM** token on iOS too (no APNs setup needed) | [auth § 4.1](auth.md#111-register-the-push-token-patch-appdevice) |
| 2 | Each new inbox alert arrives as a push: `title` / `body` as in the inbox, `data` = `type: "app_alert"`, `id`, `kind`, `target`, `target_id`, `trip_id` (strings). Tap → `POST /app/alerts/:id/read`, open `target` as in the inbox | [home § 4.1](home.md#41-push-notifications) |
| 3 | Notifications › Push (`notify_push`) now really stops push on every phone of the account | [account § 3](account.md#3-account-changes-patch-appprofile) |

## 19/11/2026 — Live updates over a WebSocket (**breaking**: stop polling)

The app no longer polls. Guide: [../websocket.md](../websocket.md).

| # | What to change | Doc |
| --- | --- | --- |
| 1 | New: `POST /app/cable_ticket` (after Create Your Account) → open `wss://<host>/cable?ticket=…` (subprotocol `actioncable-v1-json`) | [websocket § 1–2](../websocket.md#1-connect) |
| 2 | `AppChannel` while signed in: `alerts_changed` → fetch the Alerts inbox / badge again | [websocket § 3](../websocket.md#3-channels-and-messages) |
| 3 | `TrackChannel` per open live screen with its REST params: `home`, `school_live` (`bus`), `shuttle_route` (`employer_id`, `route_id`, `date`, `direction`, `run_id`), `booking_track` (`booking_id`). `run_changed` → fetch the screen again; `position` → move the bus marker; `gone` → fetch again and unsubscribe | [websocket § 4](../websocket.md#4-convoy-app-screens-trackchannel) |
| 4 | Live Tracking: `poll_seconds` is gone from `GET /app/school/live`; remove every polling timer (Live Tracking, Track Buses, shuttle route page, Home) | [home § 6](home.md#6-live-tracking-get-appschoollive) |
| 5 | New fields to match `position.run_id` and `run_changed.run_id`: `bus.occurrence_id` (Live Tracking), `timing.occurrence_id` + `timings[].occurrence_ids` (shuttle route page), `up_next[].occurrence_ids` (Home); Track Buses already had `buses[].occurrence_id` | [home](home.md), [shuttles](shuttles.md), [bookings § 9](bookings.md#9-track-buses) |
| 6 | Fetch once on (re)connect and when the app comes to the front (the socket is closed in the background); reconnect with a new ticket | [websocket § 5](../websocket.md#5-reconnecting-and-the-app-in-the-background) |

Try it: Rachel Tan `+65 9188 2045` → Live Tracking of Ethan's St. Stephen's AM 1 bus (Siti Nurhaliza drives it today);
Rachel Tan `rachel.tan@google.com` → MBC Campus Shuttle route page.
