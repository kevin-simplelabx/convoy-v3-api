# Convoy App — School Bus (parents)

Home › **School Bus** and every screen it opens: the School Bus page, Bus Information, **Request School Bus** (3 steps),
**Application Status**, Renew / Change Service / Stop Bus Service, **Change of Address** (3 steps), **Bus Not Required**,
**School Calendar**, **Contact + Report an Issue** and **Stop Photos**.
Conventions: [README.md](README.md); the Family and children: [household.md](household.md). Paths start with `/api/v1/app`.
Every call needs the Bearer token, a finished Create Your Account and a Family (`404 { code: "no_household" }` without one:
show "Set Up Your Family").

> Phase 4b (Bus Not Required, School Calendar, Contact + Report an Issue, Stop Photos) was added 30/11/2026: § 10–13.
> Fees, paying a bill (registration fee, first invoice) and the CCA Bus are in [fees.md](fees.md): the bill ids below open its Invoice.

## Contents

1. [How it works](#1-how-it-works)
2. [School Bus page: `GET /app/school`](#2-school-bus-page-get-appschool)
3. [Bus Information: `GET /app/school/riders/:dependant_id/bus`](#3-bus-information)
4. [Request School Bus](#4-request-school-bus)
5. [Application Status, Withdraw, Agree](#5-application-status-withdraw-agree)
6. [Renew / Change Service / Stop Bus Service](#6-renew--change-service--stop-bus-service)
7. [Change of Address](#7-change-of-address)
8. [The request object](#8-the-request-object)
9. [Values reference](#9-values-reference)
10. [Bus Not Required](#10-bus-not-required)
11. [School Calendar: `GET /app/school/calendar`](#11-school-calendar-get-appschoolcalendar)
12. [Contact and Report an Issue](#12-contact-and-report-an-issue)
13. [Stop Photos](#13-stop-photos)

---

## 1. How it works

- The Family and its children belong to the people (platform). A **request** goes to the transport company that runs
  the child's school; the company answers in Convoy OS. When the company **accepts**, the Family becomes the school's
  family there (every adult a guardian) and the child joins the rider list. Nothing is matched by phone number.
- **Any adult** of the Family can look at everything here and send requests. **Money is the Billing Contact's**: bills
  (registration fee, first invoice), their amounts and the Pay buttons only come back for them (`you.billing_contact`).
  Fare estimates and quotes are shown to every adult (they are part of the request).
- One school can be served by several companies (`providers`); each request names the school **of one company**
  (`school_id` from the providers list), and `company { name, mark }` is shown on the cards ("SD").
- Dates are the company's (Singapore). Amounts are strings with 2 decimals.

## 2. School Bus page: `GET /app/school`

```json
{ "data": {
  "family": { "name": "Tan Family", "address": "Blk 412 Bedok North Ave 2, #08-123", "postal": "460412" },
  "you": { "admin": true, "billing_contact": true },
  "riders": [ {
    "dependant_id": 1, "name": "Ethan Tan", "first_name": "Ethan", "level": "P4", "rid": "M-0002",
    "school": { "id": 1, "name": "St. Stephen's School" }, "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
    "next_bus_date": "2026-11-16", "today": true, "can_track": true,
    "legs": [
      { "session": "am", "label": "Pick-up", "main": "Pick-up | 6:55 AM", "time": "06:55", "status": "Ended", "tone": "neutral",
        "route": "SSS AM 1", "stop": "Blk 32 Siglap", "school_time": "07:30" },
      { "session": "pm", "label": "Drop-off", "main": "Not on a route yet", "time": null, "status": "Not on a route", "tone": "neutral" } ] } ],
  "children": [ {
    "dependant_id": 2, "name": "Lucas Tan", "first_name": "Lucas", "meta": "Primary 1 | St. Stephen's School",
    "school": { "id": 40, "name": "St. Stephen's School" },
    "badge": { "label": "Fee Unpaid", "tone": "warning" },
    "line": "Requested 16 Nov 2026 for AY2027, est. S$420.00 a month. SimpleDrive replies within 1 to 2 weeks",
    "request_id": 24, "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
    "action": { "kind": "pay_registration", "label": "Pay Registration Fee", "bill_id": 22, "request_id": 24 } } ],
  "address_change": {
    "from": "2027-01-04", "address": "Blk 216 Bedok North St 1, #05-22, S460216", "names": [ "Ethan Tan" ], "status": "Accepted",
    "line": "SimpleDrive confirmed the change. The fare goes from S$420.00 to S$460.00 a month (The new stop is on a longer route). Agree to apply it.",
    "ask": true, "badge": { "label": "Agree to New Fare", "tone": "warning" }, "request_ids": [ 25 ],
    "fares": [ { "request_id": 25, "name": "Ethan Tan", "from": "420.0", "to": "460.0", "note": "The new stop is on a longer route" } ] },
  "actions": { "renew": { "year": "2027" }, "bus_not_required": true, "school_calendar": true, "guardians": true,
               "change_of_address": true, "change_service": true, "stop": true, "contact": true, "fees": { "due": 1 } }
} }
```

- **`riders`** — one card per child on a rider list (today or from a later start), once no first invoice is owed.
  `next_bus_date` is today or the next day with a bus (up to 15 days ahead); when `today` is false show
  "Next bus day · <date>" over the legs. Leg `status`: `Scheduled`, `On the way`, `Ended`, `Not Required` (+ `note`, the
  reason from Bus Not Required), or `Not on a route` (`main` "Not on a route yet"). A stop with no time yet gives `time: null`
  and `main` "Pick-up" / "Drop-off" (no separator). **Track Bus** only when `can_track` → Live Tracking `GET /app/school/live` ([home.md § 6](home.md#6-live-tracking-get-appschoollive)).
  `can_track` = a morning route today, **with a bus on it**, not Not Required. A child with no route yet, or only a ride
  home, has `can_track: false`; with no route at all `next_bus_date` is `null` (show the legs without "Next bus day").
  Card tap → [Bus Information](#3-bus-information).
- **`children`** — every other child: `school { id, name }` (`id` = Convoy's school directory, as on the Household; `null`
  for a typed name not on the list), `badge` (No Bus Yet, Requested, Under Review, Fee Unpaid, Accepted, Waitlisted,
  Declined, Offer Lapsed), the `line` under it and one button `action` (or none):

  | `action.kind` | Button | Goes to |
  | --- | --- | --- |
  | `request` | Request School Bus | [§ 4](#4-request-school-bus) with `action.school_id` |
  | `view_request` | View Request | [§ 5](#5-application-status-withdraw-agree) with `request_id` |
  | `pay_registration` | Pay Registration Fee (Billing Contact) | the Invoice of `bill_id` ([fees.md § 3](fees.md#3-invoice-get-appfeesinvoicesid)) |
  | `first_invoice` | View First Invoice (Billing Contact) | the Invoice of `bill_id` ([fees.md § 3](fees.md#3-invoice-get-appfeesinvoicesid)) |

  With no request yet the card carries `window { state: open | soon | closed, year, opens_on, closes_on }` and the line
  says "… is accepting bus requests for 2027 until 3 Sep 2027. Service by SimpleDrive", "… opens bus requests for 2027 on
  …", "Bus requests for 2027 closed on …. Ask SimpleDrive about a late request" or "… is not on Convoy yet".
- **`address_change`** — the latest Change of Address (null when none): the orange banner "Address change from <from>" +
  `line`. When `ask`, show **`badge.label`** ("Agree to New Fare" or "Agree to New Date"; `badge` is `null` when not `ask`) / **Don't Agree**: call [Agree](#53-agree-to-new-fare--dont-agree-post-appschoolrequestsidagree) for
  each id in `request_ids`.
- **`actions`** — the quick actions shown when at least one child rides: `renew` (null = hide "Renew for <year>"),
  `fees` is null for anyone but the Billing Contact (`due` = unpaid bills so far, the badge).
- No children: `riders` and `children` are empty → "No children in your Family yet" + Add a Child.

## 3. Bus Information

`GET /app/school/riders/:dependant_id/bus?session=am|pm` (default: the first session the child rides). `404` when the child
does not ride.

```json
{ "data": {
  "child": { "dependant_id": 1, "name": "Ethan Tan", "first_name": "Ethan", "level": "P4", "school": "St. Stephen's School" },
  "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
  "sessions": [ "am", "pm" ], "session": "am", "date": "2027-01-04", "status": { "label": "Scheduled", "tone": "neutral" },
  "bus": { "plate": "PC7475L", "seats": 40, "model": "Yutong ZK6107", "size": "L" },
  "rows": [ { "key": "Route", "value": "SSS AM 1" }, { "key": "Pick-up Point", "value": "Blk 412 Bedok North Ave 2" },
            { "key": "Pick-up Time", "value": "06:55" }, { "key": "Arrive at School", "value": "07:30" }, { "key": "Days", "value": "Mon to Fri" } ],
  "crew": [ { "role": "Driver", "name": "Ahmad Ali", "phone": "+65 9123 4567", "relief": false },
            { "role": "Bus Attendant", "name": "Siti", "phone": "+65 9000 2222", "relief": false } ],
  "guardians": { "count": 2, "text": "2 people can receive Ethan" },
  "can_track": true
} }
```

- The Pick-up / Drop-off control switches `session` (only those in `sessions`). Afternoon rows: Route, Leaves School,
  Drop-off Point, Drop-off Time, Days. `bus` is null when the route has no bus yet; `rows` / `crew` are empty when the child
  is not on a route that day.
- The bus is the run's that day, else a replacement, else the route's regular bus. Calling the **Driver** asks first (HTML);
  the Authorised Guardians row opens [household § 7](household.md#7-authorised-guardians).

## 4. Request School Bus

### 4.1 The form: `GET /app/school/apply?school_id=`

`school_id` = the child's `school.id` from the Household, or `action.school_id` from the page. Every company serving a
school of that name with a scheduled registration comes back in `providers` (usually one; pills when more).

```json
{ "data": {
  "school": { "name": "St. Stephen's School" },
  "home": { "address": "Blk 412 Bedok North Ave 2, #08-123", "postal": "460412" },
  "providers": [ {
    "school_id": 1, "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" }, "year": "2027",
    "window": { "state": "open", "opens_on": "2026-10-18", "closes_on": "2027-09-03", "starts_on": "2027-01-04", "ends_on": "2027-12-31" },
    "mid_year": null,
    "start": { "options": [ "first", "pref", "fixed" ], "default": "first", "first_day": "2027-01-04", "dates": null, "default_on": "2027-01-04",
               "fix_why": [ { "value": "move", "label": "Moving House" }, { "value": "ready", "label": "Not Ready Before Then" }, { "value": "other", "label": "Other Reason" } ] },
    "levels": [ "P1", "P2", "P3", "P4", "P5", "P6" ], "sessions": [ "AM", "PM", "CCA" ],
    "services": [ { "value": "both", "label": "Two Ways" }, { "value": "am", "label": "One Way Morning" }, { "value": "pm", "label": "One Way Afternoon" } ],
    "cca": { "on": true, "per": "trip", "per_ride": "8.0", "starts_on": "2027-01-04" },
    "show_fare": true, "registration_fee": "50.0",
    "agreement": { "text": "I have read and agree to the Payment & Refund Policy, …", "extra_terms": null },
    "children": [ { "dependant_id": 1, "name": "Ethan Tan", "level": "Primary 4", "student_id": "S4-0412", "can_apply": false, "reason": "Already rides the bus", "request_id": null },
                  { "dependant_id": 2, "name": "Lucas Tan", "level": "Primary 1", "student_id": null, "can_apply": true, "reason": null, "request_id": null } ] } ]
} }
```

- **Step 1**: School, Service Provider (`company`), Academic Year "AY<year> · requests until <closes_on>", the children
  switches (only `can_apply`; default on) + Add New Child ([household § 4.1](household.md#41-add-a-child-post-apphouseholddependants)).
  `window.state` other than `open` → the request is refused; show the line from the page instead.
- **Step 2, per child**: Level in <year> (`levels`, required), Student ID, **When Should the Bus Start?** — before term
  (`mid_year` null): `first` From the First School Day (`first_day`) / `pref` Preferred Date / `fixed` Fixed Date (a date
  from `first_day` to `ends_on`); mid-year (`mid_year { ack_days, plan_weeks }`): `asap` As Soon As Possible / `pref` /
  `fixed` with a date from `dates` (the next 8 Mondays, default `default_on`). Fixed → **Why This Date?** (`fix_why`;
  `other` needs text). **Service Requirement** (`services`). **Pick-up Point · Morning** / **Drop-off Point · Afternoon**:
  Home Address (`home`) or Different Point (6-digit postal + "Block, street, unit"). **CCA / ASA bus** switch only when
  `cca.on`: `per: "period"` adds a monthly amount ([§ 4.2](#42-review-and-estimated-fare-post-appschoolapplyreview)),
  `per: "trip"` is booked per ride at `per_ride` (CCA Bus, [fees.md § 5](fees.md#5-cca-bus-week-get-appcca)); CCA Bus From: Start of CCA (`starts_on`) or a date.
- `show_fare: false` = the company does not show fares to parents: hide the estimate amounts.

### 4.2 Review and Estimated Fare: `POST /app/school/apply/review`

Same body as Submit without `agree` ([§ 4.3](#43-submit-post-appschoolapply)); checks everything Submit checks (the same
`422` messages, so call it on step 2's Next for the last child) and saves nothing.

```json
{ "data": {
  "school": { "id": 1, "name": "St. Stephen's School" }, "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" }, "year": "2027", "show_fare": true,
  "children": [ { "dependant_id": 2, "name": "Lucas Tan", "level": "P2", "student_id": null, "service": "both",
                  "start": { "start_when": "first", "start_on": "2027-01-04", "text": "From the first school day, 4 Jan 2027" },
                  "pickup": { "home": true, "address": "Blk 412 Bedok North Ave 2, #08-123", "postal": "460412" },
                  "dropoff": { "home": true, "address": "Blk 412 Bedok North Ave 2, #08-123", "postal": "460412" },
                  "cca": false, "cca_from": null,
                  "estimate": { "shown": true, "amount": "840.0", "fare": "840.0", "cca": null, "cca_later": false, "cca_per_ride": null, "unit": "semester",
                                "km": "1.2", "rule_text": null, "text": "About 1.2 km from school | two ways S$840.00 a semester" } } ],
  "riders": 1, "total": "840.0", "registration_fee": { "each": "50.0", "total": "50.0" },
  "note": "SimpleDrive reviews in 1 to 2 weeks and sends the final quote. Once accepted, the first invoice is issued here"
} }
```

- The fare is the company's **real Bus Fares**: the tier for the straight-line distance from school to the pick-up point
  (the drop-off point for afternoon only) or the zone of the home, for the billing period the start falls in (`unit`: `month`, or the year's
  `term` / `semester`), two ways or one way; `cca` = the CCA bus a bill when charged per period, part of `amount`; `cca_later: true` = it starts after the first bill, so `amount` leaves it out until then. `amount: null` (and
  `total: null`) = no Bus Fares apply ("The fare comes with the transport company's quote").
- **Different pick-up and drop-off** (two ways): the school's own rule. `rule_text` says how it adds up: "Half of each fare: S$420.00 + S$600.00",
  "Two 1-way trips: S$504.00 + S$720.00" or "Different morning and afternoon stops: the higher fare applies"; `null` with one place (the same postal
  code, or within 50 m). `text` ends with it. `amount: null` also when one of the two places is not on the map.
- `registration_fee` null → "No registration fee or deposit at this school"; else "Registration fee S$<total> is paid
  now". The bill adds GST when the company charges it (Finance Settings).

### 4.3 Submit: `POST /app/school/apply`

```json
{ "application": {
  "school_id": 1, "agree": true,
  "children": [ {
    "dependant_id": 2, "level": "P2", "student_id": "S1-0099",
    "start_when": "fixed", "start_on": "2027-02-01", "fix_why": "other", "fix_note": "Moving in late January",
    "service": "both",
    "pickup": { "point": "home" },
    "dropoff": { "point": "other", "postal": "460216", "address": "Blk 216 Bedok North St 1" },
    "cca": true, "cca_from": "cca" } ] } }
```

→ `201 { data: [request] }` ([§ 8](#8-the-request-object)), one per child. `pickup` is ignored for afternoon only,
`dropoff` for morning only. `cca_from`: `"cca"` (start of CCA) or a date. When the school charges a registration fee, **one
bill** for all the children is issued at once; each request shows `Fee Unpaid` until it is paid. Then go to Application
Status (no fee) or the bill's Invoice (Billing Contact, [fees.md](fees.md)).

`422` messages (shown as is): "Agree to the Transport Procedures and Safety Rules to continue", "Choose at least one child",
"Choose a child from your Family", "<first> goes to <school>, not <school>", "<first> already has a bus request for 2027",
"<first> already rides the bus at <school>", "Choose the level", "Enter the pick-up postal code and address", "Enter the
drop-off postal code and address", "Pick a start date from tomorrow", "Pick a date from the first school day, 4 Jan 2027",
"Pick a date in the 2027 school year, up to 31 Dec 2027. Requests for a later year open with its registration", "Say why the
bus has to start on this date", "<school> has no morning / afternoon / CCA bus to ask for", "<school> opens bus requests on
<date>", "Bus requests for <school> closed on <date>", "<school> is not taking bus requests yet".

## 5. Application Status, Withdraw, Agree

### 5.1 `GET /app/school/requests/:id`

The [request object](#8-the-request-object). `404` for a request of another Family. Screen: "<child> · AY<year>", the
`badge`; when `status` is `Accepted`: "SimpleDrive accepted the request for <first>", "Final quote S$x a month (you were
shown S$y)." or ", as estimated." from `fare.quote` / `fare.estimate`, `fare.note`, "pay it by <offer.by>" and **View First
Invoice** (`first_invoice`, Billing Contact); `message { title, text }` for Waitlisted / Declined / Lapsed / a mid-year
acknowledgement; the rows (School, Service Provider, Service `service_text`, Start Date `start.text`, Pick-up Point,
Drop-off Point, CCA Bus from, Final / Estimated Fare + km, Registration Fee `registration_fee.paid`); `timeline` (4 steps,
`state` done / current / todo). `Active` → "Service confirmed. Starts <start.on>. SimpleDrive sends the pick-up point, bus
and crew before then. Invoices are under Fees."

### 5.2 Withdraw Request: `POST /app/school/requests/:id/withdraw`

Only when `can.withdraw` (a bus service application not yet Active or Declined). → the request, `status: "Withdrawn"`.
An accepted request withdrawn before its first invoice is paid tells the company to take the child off the rider list.

### 5.3 Agree to New Fare / Don't Agree: `POST /app/school/requests/:id/agree`

`{ "yes": true }` or `{ "yes": false }`; only when `can.agree`: `badge` "Agree to New Fare" (a Change of Address or Change of Service the
company confirmed at a fare above what you pay and above what you accepted) or "Agree to New Date" (a Change of Address that starts on another
date, no higher fare). Use the badge as the button's label; `line` says what changes. Yes → `Active` (and, for a move sent with "Update the Family's
residential address", the Family's address changes now; the bus changes from the date); no → `Not Agreed` ("You did not agree to the new fare.
SimpleDrive will contact you"). `422` "This request is not waiting for the parent".

## 6. Renew / Change Service / Stop Bus Service

### 6.1 The screen: `GET /app/school/changes?kind=renew|svc|stop`

```json
{ "data": { "kind": "svc",
  "children": [ { "dependant_id": 1, "name": "Ethan Tan", "first_name": "Ethan", "level": "P4", "school": { "id": 1, "name": "St. Stephen's School" },
                  "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" }, "service": "both", "cca": false,
                  "fares": { "both": "840.0", "am": "504.0", "pm": "504.0", "cca": null } } ],
  "mine": [ request ],
  "from_dates": [ "2027-01-11", "2027-01-18", "…8 Mondays" ] } }
```

- `children` — the children who ride. Renew lists only children whose school takes renewals for a later year and adds
  `year`, `closes_on`, `next_level` (default of Level in <year>; null in the final level), `final_level` (show "Final level
  at <school>. Renew only if <first> stays at the school in <year>." and default the switch off), `levels`, `fares` (that
  year's Bus Fares, or null with `fare_note` "The 2028 fare comes with SimpleDrive's confirmation"). Change Service adds
  `fares` per service for "Now S$x a month · after the change about S$y". Stop adds `notice { n, unit, earliest_on }` for
  "Notice period 1 months, so the earliest last day is …. You can ask for an earlier day, but fees are charged up to …"
  and `current_fare`.
- `mine` — the Family's requests of that kind so far, newest first ([§ 8](#8-the-request-object)): show `child.name`,
  `change.what`, `badge`, `line`; **Agree to New Fare / Don't Agree** when `can.agree`; **Pay S$x** when
  `can.pay_first_invoice` (accepted renewal, Billing Contact: [fees.md § 4](fees.md#4-pay-post-appfeesinvoicesidpay)).
- `from_dates` (svc): Change From (default the third); `why` (stop): the Reason list.

### 6.2 Send

| Button | Call | Body |
| --- | --- | --- |
| Send Renewal | `POST /app/school/renewals` | `{ renewal: { children: [ { dependant_id, level, service, cca } ] } }` |
| Send Change | `POST /app/school/service_changes` | `{ service_change: { from, children: [ { dependant_id, service, cca } ] } }` |
| Send Request to Stop | `POST /app/school/stops` | `{ stop: { last_on, why, why_note, children: [ { dependant_id } ] } }` |

→ `201 { data: [request] }`. `422`: "Choose at least one child", "Choose a child who rides the school bus", "Pay the first
invoice for <first> first" (accepted, first invoice not paid: nothing to renew, change or stop yet), "Choose the
level for 2028", "<school> is not taking renewals now", "<first> already has a renewal for 2028", "Pick the date from the
list", "Pick a different service for at least one child", "Pick a last day from tomorrow", "Say why the bus is no longer
needed", "<first> already has a request to stop".

## 7. Change of Address

### 7.1 Step 1: `GET /app/school/address_change[?dependant_ids[]=1]`

```json
{ "data": {
  "home": { "block": "412", "street": "Bedok North Ave 2", "floor": "08", "unit": "123", "postal": "460412", "address": "Blk 412 Bedok North Ave 2, #08-123" },
  "children": [ { "dependant_id": 1, "name": "Ethan Tan", "school": "St. Stephen's School", "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
                  "sessions": [ "am", "pm" ], "riding": true, "current_fare": "420.0" } ],
  "rule": { "notice_days": 14, "start": "any", "max_days": 90, "from": "2026-11-30", "to": "2027-02-14" },
  "dates": [ "2026-11-30", "2026-11-30", "…" ], "default_on": "2026-11-30" } }
```

- `children` = every child who rides and every child with an application in progress; switches default on.
- **Bus From the New Address On**: only dates in `dates` (the calendar greys the rest). The rule is the strictest of the
  children's schools (notice days, `start` any day / `mon` a Monday / `first` the first school day of a month, how far
  ahead). Call again with `dependant_ids[]` when the switches change, to get the dates for those children.
- Postal search: `GET /app/household/postal?postal=` ([household § 2.1](household.md#21-postal-code-get-apphouseholdpostalpostal460412)).
  Switch **Update the Family's residential address** (default on) → `update_home`.

### 7.2 Step 2 → 3: `POST /app/school/address_change/review`

Body as Submit. Step 2 lists, per child, the `sessions` that move (send `am` / `pm` false to keep one). →

```json
{ "data": { "move_on": "2027-01-18", "new_address": "Blk 216 Bedok North St 1, #05-22, S460216",
  "children": [ { "dependant_id": 1, "name": "Ethan Tan", "school": "St. Stephen's School", "company": { "…": "…" },
                  "old_address": "Blk 412 Bedok North Ave 2, #08-123, S460412", "moves": [ "Morning pick-up moves", "Afternoon drop-off moves" ],
                  "current_fare": "840.0", "new_fare": "900.0", "difference": "60.0", "unit": "month", "school_pays": false, "must_accept": true, "rule_text": null } ],
  "must_accept": true,
  "note": "SimpleDrive confirms the new pick-up point and fare before 18 Jan 2027. The current service runs unchanged until then." } }
```

- Only the morning or only the afternoon moves (two ways): `new_fare` follows the school's rule for the two places, and `rule_text` is the line to
  show, as in [§ 4.2](#42-review-and-estimated-fare-post-appschoolapplyreview); else `null`. The other session keeps its place.
- `current_fare` = what the Family is billed now: the fare agreed with the company, else Bus Fares.
- "Up S$60.00 a month from 18 Jan 2027": `difference` (minus = down; `null` when one of the two is not known), `unit` (`month`, `term`, `semester`…), `move_on`.
- `school_pays: true`: the school pays the bus, so there is no fare to accept (`must_accept: false`, `accepted_fare` not needed).
- `current_fare` and `new_fare` include the CCA bus when the child takes it and the school charges it per billing period.
- `must_accept: true` (any child's fare goes up): show **I accept the new fare**; Send Request stays off until it is on. `new_fare: null` = the fare comes with the
  company's answer, nothing to accept.

### 7.3 Confirm Change: `POST /app/school/address_change`

```json
{ "address_change": { "postal": "460216", "block": "216", "street": "Bedok North St 1", "floor": "05", "unit": "22",
                      "move_on": "2027-01-18", "update_home": true, "children": [ { "dependant_id": 1, "am": true, "pm": true, "accepted_fare": "900.0" } ] } }
```

- `accepted_fare`: the `new_fare` of the review, for each child with `must_accept` once the switch is on. The parent is asked again (Agree to New Fare / New
  Date) only when the company goes above it or moves the date.
- `422` on `children[0].accepted_fare`: code `must_accept` "Accept the new fare to send the request"; or `code: "fare_changed"` "The new fare for Ethan is now S$920.00 a
  month. Check it and accept it again": call the review again and show the new amounts.

→ `201 { data: [request] }` (kind `adr`). The Family's address does **not** change now: with `update_home` it changes when
the company confirms the move (or the parents agree to a higher fare); a declined move never changes it. `422`: "Enter a
6-digit postal code", "Enter the block or house number and the street", "Choose at least one child", "Choose at least one
service", "Pick the date from the calendar".

## 8. The request object

```json
{ "id": 24, "code": "REQ-0024", "kind": "new", "renew": false, "status": "Requested",
  "badge": { "label": "Fee Unpaid", "tone": "warning" }, "submitted_at": "2026-11-16T19:41:55.000+08:00",
  "school": { "id": 1, "name": "St. Stephen's School" }, "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" }, "year": "2027",
  "child": { "dependant_id": 2, "name": "Lucas Tan", "first_name": "Lucas" }, "level": "P2", "student_id": null,
  "service": "both", "service_text": "Two Ways | To School and Home", "cca": false, "cca_from": null,
  "start": { "when": "first", "on": "2027-01-04", "text": "From the first school day, 4 Jan 2027" },
  "pickup": { "address": "Blk 412 Bedok North Ave 2, #08-123", "postal": "460412" },
  "dropoff": { "address": "Blk 412 Bedok North Ave 2, #08-123", "postal": "460412" },
  "fare": { "estimate": "420.0", "km": "1.2", "quote": null, "unit": "month", "note": null, "current": null, "from_on": null },
  "offer": null, "message": null, "line": "Sent to SimpleDrive on 16 Nov 2026",
  "timeline": [ { "name": "Requested", "meta": "Submitted 16 Nov 2026 | registration fee unpaid", "state": "done" },
                { "name": "Under Review", "meta": "Waiting for SimpleDrive to open it | usually 1 to 2 weeks", "state": "current" },
                { "name": "Accepted", "meta": "Final quote and first invoice issued | pay to confirm", "state": "todo" },
                { "name": "Active", "meta": "Service starts 4 Jan 2027 | pick-up point and bus shared before then", "state": "todo" } ],
  "change": null,
  "can": { "withdraw": true, "agree": false, "pay_first_invoice": false, "pay_registration": true },
  "registration_fee": { "paid": false, "amount": "50.0",
                        "bill": { "id": 22, "number": "INV-2026-000022", "period": "Registration | AY2027", "total": "54.5",
                                  "due_on": "2026-11-16", "due_at": "2026-11-16T19:41:55.000+08:00", "paid": false } },
  "first_invoice": null }
```

- `status` is the company's word (Lapsed / Stopped worked out from the dates); `badge` is what the app shows (Fee Unpaid,
  Offer Lapsed, Agree to New Fare…). `line` = the one-line status of the Renew / Change / Stop lists and the address banner.
- `fare.unit`: `month`, or the school's word when it bills per term (`term`, `semester`); the lines say it too.
- `fare.note` = the company's reason for another fare and its note; `fare.from_on` = the start date of the offer (`null` before one).
- `offer { by, hours_left }` while an accepted application waits for its first invoice (48 hours by default).
- `change` (kinds `adr`, `svc`, `stop`): `effective_on`, `what` ("Morning Only from 18 Jan 2027", "Last day 20 Jan 2027",
  "Move from …"), `old_address`, `new_address`, `new_postal`, `new_stop`, `update_home`, `from_service`, `to_service`,
  `last_on`, `earliest_on`, `early`, `stop_reason`, `notice { n, unit }`, `pay_to`.
- **Billing Contact only**: `registration_fee.amount`, `registration_fee.bill`, `first_invoice`, `can.pay_*`. Others get
  `registration_fee { paid, amount: null, bill: null }`, `first_invoice: null` and false.

## 9. Values reference

| Field | Values |
| --- | --- |
| `kind` | `new` (application; `renew: true` = Renew), `adr` Change of Address, `svc` Change Service, `stop` Stop Bus Service |
| `status` | Requested, Under Review, Accepted, Active, Waitlisted, Declined, Lapsed, Withdrawn, Not Agreed, Stopping, Stopped |
| `badge.label` | No Bus Yet, Requested, Under Review, Fee Unpaid, Accepted, Active, Waitlisted, Declined, Offer Lapsed, Withdrawn, Agree to New Fare, Agree to New Date |
| `badge.tone` | `info`, `success`, `warning`, `danger`, `neutral` |
| `service` | `both` Two Ways, `am` One Way Morning, `pm` One Way Afternoon |
| `start_when` | `first`, `asap`, `pref`, `fixed`; `fix_why`: `move`, `ready`, `other` |
| `why` (stop) | `leave` Leaving the School, `move` Moving House, `noneed` No Longer Needed, `other` Other Reason |
| `window.state` | `open`, `soon`, `closed` |
| Leg `status` | Scheduled, On the way, Ended, Not Required, Not on a route |
| Bus Not Required `trip` / `reason` | `both`, `am`, `pm` / `sick`, `away`, `other` (an entry made in Convoy OS may carry another reason; show `meta`) |
| Bus Not Required day `state` | `open`, `not_required`, `no_service`, `today`, `past`, `closed`, `beyond` |
| Calendar `kind` | `public_holiday`, `school_holiday`, `no_school`, `changed` |
| Issue `trip` / `category` | `am`, `pm`, `other` / `late`, `no_show`, `missed_stop`, `conduct`, `safety`, `lost_item`, `other` |

---

## 10. Bus Not Required

Quick action **Bus Not Required** (`actions.bus_not_required`) and the child card. Any adult of the Family. Only children
on a rider list (`riders` on the School page). The days are saved for the transport company: Convoy OS (Scheduler
passengers, School Live Ops), the Client Portal and the Driver app show the child as Bus Not Required on those runs (the
driver sees it on the run's passenger list; nothing is pushed, except for today's afternoon below). The School page leg shows `status: "Not Required"` with
`note` "Sick | Fever".

Rules (enforced by the API):
- Only **school bus days** of the child: not weekends, public holidays, school holidays, days between terms or other
  no-school days of the school's calendar, nor days the child is not on the rider list.
- From **tomorrow**, up to **120 days** ahead.
- A day **closes at 20:00 the day before** (company time, Singapore) for adding **and** removing. Today is closed:
  "For today, call the bus attendant." **One exception:** when the child asked with **Ask My Parent** (child mode,
  [child § 13](child.md#13-ask-my-parent-post-appchildskip_request)), today's **afternoon** (`trip: "pm"`, Drop-off) can be
  added until the bus leaves school (the driver starts the afternoon run, or its planned leaving time, whichever is first).
  A morning entry already there for today becomes Both. The driver gets a bell line + push ("Passenger change"). Removing
  today stays closed. The child then gets "{first} said OK".
- A new entry for a date **replaces** the one already there (any adult; the last one wins).
- `trip`: `both`, `am` (Pick-up), `pm` (Drop-off). A leg the child does not ride is refused.

### 10.1 The page: `GET /app/school/absences?dependant_id=&month=YYYY-MM`

Both parameters optional (first riding child; this month). `month` is clamped to `months.first … months.last`.

```json
{ "data": {
  "kids": [ { "dependant_id": 1, "name": "Ethan Tan", "first_name": "Ethan", "school": "St. Stephen's School" } ],
  "child": { "dependant_id": 1, "name": "Ethan Tan", "first_name": "Ethan", "sessions": [ "am", "pm" ] },
  "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
  "month": "2026-11", "months": { "first": "2026-11", "last": "2027-03" },
  "days": [
    { "date": "2026-11-02", "state": "past", "today": false, "absence_id": null, "trip": null },
    { "date": "2026-11-03", "state": "today_open", "today": true, "absence_id": null, "trip": null },
    { "date": "2026-11-04", "state": "not_required", "today": false, "absence_id": 7, "trip": "am" },
    { "date": "2026-11-05", "state": "open", "today": false, "absence_id": null, "trip": null },
    { "date": "2026-11-07", "state": "no_service", "today": false, "absence_id": null, "trip": null } ],
  "cutoff": { "time": "20:00", "text": "Changes close at 8:00 PM the day before. For today, call the bus attendant." },
  "today_open": { "date": "2026-11-03", "trips": [ "pm" ], "until": "13:50",
                  "text": "Ethan asked to skip this afternoon's bus. You can set Bus Not Required for this afternoon until 1:50 PM, when the bus leaves school." },
  "upcoming": [
    { "id": 7, "date": "2026-11-04", "label": "Wed 4 Nov", "trip": "am", "trip_label": "Pick-up only", "reason": "sick",
      "note": "Fever", "meta": "Sick | Fever", "locked": false, "can_remove": true, "closes_at": "2026-11-03T20:00:00.000+08:00",
      "reported_by": "Rachel Tan" } ],
  "options": {
    "trips": [ { "value": "both", "label": "Both" }, { "value": "am", "label": "Pick-up" }, { "value": "pm", "label": "Drop-off" } ],
    "reasons": [ { "value": "sick", "label": "Sick" }, { "value": "away", "label": "Away" }, { "value": "other", "label": "Other" } ] }
} }
```

- `kids` = the child pills (one per riding child). No riding child: `{ "kids": [], "child": null }`.
- `days` = every date of the month. `state`:

  | `state` | Cell | Tappable |
  | --- | --- | --- |
  | `open` | normal day | yes |
  | `not_required` | red ("Not Required"); `absence_id` + `trip` | no (remove from Upcoming) |
  | `no_service` | struck through on weekdays ("No Service"), plain on weekends | no |
  | `today` | today's outline | no |
  | `today_open` | today, open because the child asked (Ask My Parent) | yes: only Drop-off (`today_open.trips`) |
  | `past` | grey | no |
  | `closed` | tomorrow after 20:00 | no |
  | `beyond` | past the 120 days | no |

- `upcoming` = "Upcoming for {first_name}" (today on, every month). `label` is "Today" for today. `locked` = past the
  cut-off: show the lock ("Past the cut-off") instead of the Remove button. `meta` = the reason line ("Sick | Fever").
- The 20:00 note under the calendar: `cutoff.text`.
- `today_open` (null unless the child asked and the bus has not left): show `text` above the calendar; when today is
  picked, offer only Drop-off. The parent's alert "{first} asked to skip the afternoon bus today" opens this page
  (`target: bus_not_required`, `target_id` = the child).

### 10.2 Mark Not Required: `POST /app/school/absences`

```json
{ "absence": { "dependant_id": 1, "dates": [ "2026-11-04", "2026-11-05" ], "trip": "am", "reason": "sick", "note": "Fever" } }
```

`201` with the page (§ 10.1) for the month of the first date, plus `"message": "Saved. Driver and bus attendant notified"`
(flash it). All dates are checked first: one bad date refuses the whole send (`422`). Up to 31 dates per send; note up to
200 characters (optional).

| `422` message | When |
| --- | --- |
| Pick at least one day / Pick up to 31 days at a time / Dates must be YYYY-MM-DD | `dates` |
| For today, call the bus attendant | today (no Ask My Parent from the child, or the afternoon bus has left) |
| For today, only Ethan's afternoon bus (Drop-off) can be set | today with `both` / `am` while `today_open` |
| Mon 2 Nov has passed | a past date |
| Pick a day within the next 120 days | too far |
| No bus on Sat 7 Nov | not a school bus day of the child |
| Changes for Wed 4 Nov closed at 20:00 on Tue 3 Nov. Call the bus attendant | after the cut-off |
| Choose Both, Pick-up or Drop-off / Choose Sick, Away or Other | `trip` / `reason` |
| Ethan has no drop-off bus | a leg the child does not ride |
| This day was changed just now. Try again | another adult saved the same date at the same moment |

`404` when `dependant_id` is not a riding child of the Family. The adult who saved gets an inbox line, already read:
"Bus not required recorded" · "Ethan Tan, Wed 4 Nov and Thu 5 Nov. Sick." (`kind: absence_recorded`, `target:
bus_not_required`, `target_id` = the child). Other adults are not told (as the HTML).

### 10.3 Remove: `DELETE /app/school/absences/:id`

`200` with the page for that date's month + `"message": "Removed. Bus resumes Wed 4 Nov"`. `422` "Changes for … closed at
20:00 on …" after the cut-off; `404` when the entry is not one of the Family's children's.

## 11. School Calendar: `GET /app/school/calendar`

Quick action **School Calendar** (`actions.school_calendar`), the notice chip / Alerts `target: school_calendar`. Read only,
from the school's calendar in Convoy OS (Schools & Year Setup: terms, holidays, special days) and the company's public
holidays. Parameters (optional): `school_id` (from `schools`, when the children are at different schools), `month=YYYY-MM`.

```json
{ "data": {
  "schools": [ { "id": 40, "name": "St. Stephen's School", "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" } } ],
  "school": { "id": 40, "name": "St. Stephen's School", "year": "2026" },
  "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
  "month": "2026-11", "months": { "first": "2026-01", "last": "2027-12" },
  "days": [
    { "date": "2026-11-09", "kind": "school_holiday", "label": "Mid-term Break", "sub": "School holiday", "bus": "No bus", "today": false },
    { "date": "2026-11-11", "kind": "public_holiday", "label": "Deepavali", "sub": "Public holiday", "bus": "No bus", "today": false },
    { "date": "2026-11-13", "kind": "changed", "label": "Early Dismissal", "sub": "School ends 11:30 AM | Prize Giving Day",
      "bus": "The afternoon bus leaves earlier", "today": false } ],
  "coming_up": [
    { "from": "2026-11-20", "to": "2026-12-24", "kind": "school_holiday", "label": "School Holidays", "sub": "Between terms",
      "title": "School Holidays | Nov", "range": "20 Nov to 24 Dec 2026", "resumes_on": "2027-01-04",
      "bus": "No bus. Service resumes Mon 4 Jan 2027" } ],
  "note": "From the school's calendar, kept by SimpleDrive. Afternoon buses move with Early Dismissal; morning buses move with Late Arrival."
} }
```

- Header: `school.name` · `school.year`. No riding child: `{ "schools": [], "school": null }`.
- `days` = weekdays of the month with an entry (a normal school day and weekends have none). Colour by `kind`:

  | `kind` | Legend |
  | --- | --- |
  | `public_holiday` | Public Holiday |
  | `school_holiday` | School Holiday (a named holiday, or "School Holidays" between terms) |
  | `no_school` | No School (a weekday the school does not operate) |
  | `changed` | Changed Times (Early Dismissal, Late Arrival, Early Arrival, Late Dismissal, Changed Times; the bus runs) |

- `coming_up` = from today, 5 months: one row per run of weekdays with the same entry (weekends inside do not break
  it). Row: day-of-week + day number of `from`, `title`, `range` (null for one day; else `sub` is joined after it, as the
  HTML), `bus` (red for no-bus kinds, orange for `changed`). `resumes_on` = the next school bus day after a no-bus run
  (the `bus` line says it for runs of a week or more).
- `months` = the school's academic years (at least up to 5 months ahead), for the month arrows.

## 12. Contact and Report an Issue

### 12.1 Contact page: `GET /app/school/contact`

```json
{ "data": {
  "companies": [ { "id": 1, "name": "SimpleDrive", "mark": "SD", "phone": "+65 6333 1234", "hours": "Mon to Fri, 06:00 to 19:00",
                   "text": "For anything about today's trip, call the office. The crew is reached through SimpleDrive while driving." } ],
  "crew": [ { "role": "Bus Attendant", "name": "Mdm Rosnah", "phone": "+6591112233", "relief": false, "session": "am",
              "plate": "SBA3546K", "label": "SBA3546K | morning", "children": [ "Ethan" ] } ],
  "form": {
    "children": [ { "dependant_id": 1, "name": "Ethan Tan", "company_id": 1 } ],
    "trips": [ { "value": "am", "label": "Pick-up" }, { "value": "pm", "label": "Drop-off" }, { "value": "other", "label": "Other" } ],
    "categories": [ { "value": "late", "label": "Bus was late" }, { "value": "no_show", "label": "Bus did not come" },
                    { "value": "missed_stop", "label": "Missed my stop" }, { "value": "conduct", "label": "Driver or attendant conduct" },
                    { "value": "safety", "label": "Safety concern" }, { "value": "lost_item", "label": "Lost item" },
                    { "value": "other", "label": "Other" } ] },
  "recent": [ { "id": 3, "code": "IS-0001", "child_name": "Ethan Tan", "trip": "am", "trip_label": "Pick-up", "category": "late",
                "category_label": "Bus was late", "details": "Came 20 min late", "photo": true, "created_at": "…" } ]
} }
```

- `companies` = the office of each company that runs a riding child's bus (Company Settings ops phone + hours). Call =
  `phone`. One company per header.
- `crew` = today's crew of the children's buses (driver and attendant per session; `[]` when there is no bus today). The
  HTML lists the **attendants** (filter `role`); `label` is the line under the name.
- `form.children` = riding children; `recent` = the Family's last 5 reports (optional list).

### 12.2 Send Report: `POST /app/school/issues` (multipart)

Fields: `dependant_id`, `trip` (`am` / `pm` / `other`), `category` (a `form.categories` value), `details` (required, up to
2000 characters), `photo` (optional, one image: jpg, png, webp, heic; "Take or Choose").

`201`:
```json
{ "data": { "report": { "id": 3, "code": "IS-0001", "...": "as in recent" }, "message": "Report sent to SimpleDrive",
            "reply": "SimpleDrive replies within 1 working day. You will find the reply under Alerts." } }
```
Show the done card "Issue reported · {code}" + `reply`; New Report clears the form. `422`: "Choose the child", "Choose a
child who rides the school bus", "Choose Pick-up, Drop-off or Other", "Choose what happened", "Add a few details", "Keep the
details under 2000 characters", or a photo error. The sender gets an inbox line, already read: "Issue reported | IS-0001" ·
"Bus was late | Ethan Tan | Pick-up. SimpleDrive replies within 1 working day." (`kind: issue_reported`, `target: contact`).
The report is saved for the company (code per company); Convoy OS has no screen for it yet, so no reply arrives for now.

## 13. Stop Photos

A transport company can ask parents for photos of a pick-up point (Convoy OS › Stop Library › Photo Requests). When an
**open** request for parents covers the stop of a Family child (pick-up or drop-off stop, next bus day; in a school break
the next plan's stop), the app shows the help card. Photos go to the company's review; **only a photo the company accepts
becomes the stop's photo** (Live Tracking `my_stop.photo`), so other families never see an unchecked photo.

### 13.1 Asks: `GET /app/school/stop_photos`

Also embedded in Live Tracking as `bus.my_stop.photo_request` (same object, or `null`) — [home.md § 6](home.md#6-live-tracking-get-appschoollive).

```json
{ "data": [ {
  "id": 12, "stop": { "name": "Blk 412 Bedok North" }, "children": [ "Ethan" ], "company": { "id": 1, "name": "SimpleDrive", "mark": "SD" },
  "title": "SimpleDrive asks for your help", "short": "Help wanted: a photo of your stop", "sub": "SimpleDrive asks families at Blk 412 Bedok North",
  "brief": { "title": "Help other families find this stop",
             "body": "We need your help to clearly show where this pick-up point is, so other families can find it easily and board safely. Thank you for contributing.",
             "tips": [ "Take it in daylight so the photo is clear", "Stand about 10 m away and take a wide shot of the area",
                       "Keep the pick-up point in the middle of the photo", "Send up to 3 photos from different angles. You can add an arrow" ],
             "foot": "SimpleDrive reviews every photo before it shows to other families at this stop." },
  "check_text": "SimpleDrive checks them before other families see them",
  "max_photos": 3, "can_send": true,
  "sent": null } ] }
```

- Card: `title` / `sub` (expanded), `short` (minimised sheet). Add Photo → sheet `brief` (tips numbered) → Stop Photos page.
- Page footer: "{n} of {max_photos} photos · {check_text}". `max_photos` ≤ 3 (fewer when the request is nearly full).
- `can_send` false: the Family's photos wait for the check (`sent` = `{ count, at, text }`: show `text`, "Thank you. 2 photos
  sent to SimpleDrive to review before they show here"), or the request is closed / full. After the company accepts or
  rejects them the Family may send again while the request is open.

### 13.2 Send: `POST /app/school/stop_photos/:id/photos` (multipart)

Fields: `photos[]` (1 to 3 images; the app crops to 4:3 as the HTML), `arrows` (JSON text, one entry per photo in the
same order: `{ "x": 0.5, "y": 0.7 }` = the tapped spot as fractions of width / height, or `null` for no arrow; optional),
`street_view_url` (optional, http(s)).

`201 { "data": { "message": "Thank you. 2 photos sent to SimpleDrive", "ask": { …as 13.1, sent filled } } }`. Each photo
becomes a pending submission (role parent, source app, the adult's name) with the arrow stored as the OS editor's
annotation; the request closes when its max is reached. `422`: "Add at least one photo", "Up to 3 photos", "Arrows need x
and y from 0 to 1", "Street View link must start with http:// or https://", "Your photos are waiting for SimpleDrive's
check", "SimpleDrive has all the photos it needs. Thank you", "SimpleDrive has closed this request. Thank you". `404` when
the request is not an ask of this Family.

> **Driver name (V3 G4):** every driver `name` / `photo` here is what the company shows its customers: its Display Name and Display Photo for the driver, else the driver's first name and the photo they shared. The full name is never sent.
