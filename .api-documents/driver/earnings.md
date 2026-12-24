# My Earnings (Account › Company › My Earnings)

Added 30/11/2026 (V2 24/11 "My Earnings" and "Companies choose whether drivers see their pay"; WIP B4–B6).

An own driver's pay for a month: the same numbers as Convoy OS **HR › Earnings** (completed runs with no issue raised,
the company's pay scheme, Confirm Month). The company decides what drivers see (OS: HR › Earnings › **Show Pay to
Drivers in the Driver App**). The statement of an earlier month is data: the app builds and prints / shares the PDF
itself (no PDF from the server).

1. [When to show the row](#1-when-to-show-the-row-get-driverconfig)
2. [The month](#2-the-month-get-driverearningsmonth2026-11)
3. [Statement](#3-statement-earlier-months)
4. [Errors](#4-errors)

## 1. When to show the row: `GET /driver/config`

```json
"earnings": { "visible": true, "scope": "live", "own": true }
```

| Field | |
| --- | --- |
| `visible` | `false` = the company picked **Don't Show** (or no company is picked): hide the My Earnings row. |
| `scope` | `live` = **This Month and Confirmed Months** (default): this month as it builds up, and every earlier month. `confirmed` = **Confirmed Months Only**: only months the company confirmed; show the note "Your company shows your pay once a month is confirmed." `null` when hidden. |
| `own` | `false` for a sub-contractor's driver (`operator_driver-…` membership): the row is shown but the screen only explains that their pay comes from their own company. Row hint "This month" only when `own`. |

Read it again after Switch Company and when the app comes back to the front (the company can change the setting any time).

## 2. The month: `GET /driver/earnings?month=2026-11`

`month` (`YYYY-MM`) is optional: without it the newest month the driver may see (this month for `live`, the last
confirmed month for `confirmed`). Needs a picked company.

```json
{ "data": {
  "state": "ok", "scope": "live",
  "months": [ { "month": "2026-11", "confirmed": false }, { "month": "2026-10", "confirmed": false }, { "month": "2026-09", "confirmed": true } ],
  "month": "2026-11", "current": true, "status": "in_progress", "company_name": "SimpleDrive",
  "confirmed": null,
  "total": "2200.0",
  "parts": [
    { "key": "basic", "label": "Basic salary", "amount": "500.0" },
    { "key": "trip_pay", "label": "Trip pay", "amount": "108.0", "trips": 12, "trip_value": "6.0", "rate": "18.0" },
    { "key": "hour_pay", "label": "Hourly pay", "amount": "501.0", "hours": "44.5", "rate": null },
    { "key": "top_up", "label": "Guarantee top-up", "amount": "1091.0" }
  ],
  "deductions": "0.0", "held": 1,
  "days": [
    { "date": "2026-11-30", "total": "35.0", "runs": [
      { "id": 16660, "start_time": "08:00", "end_time": "11:30", "trip_label": "TID114643", "title": "DBS Roadshow Disposal",
        "kind": "disposal", "trip_value": null, "hours": "3.5", "status": "completed", "amount": "35.0" },
      { "id": 16948, "start_time": "16:00", "end_time": "16:45", "trip_label": "TID129251", "title": "NYP Industry Visit",
        "kind": "ad_hoc", "trip_value": "1.0", "hours": null, "status": "running", "amount": null } ] } ],
  "statement": null
} }
```

**`state`** — what the screen shows:
- `ok`: the month below.
- `not_own_driver`: a sub-contractor's driver: "Your pay comes from your own transport company, not from the company that
  gave you this trip, so it is not shown here." Every other field is `null` / `[]`.
- `no_earnings`: nothing to show yet: "No earnings yet. Your pay shows here once you complete trips for your company."
  (`confirmed` scope: no month confirmed yet.)

**Month switcher**: `months` lists every month the driver may open, newest first (left arrow = next item, right arrow =
previous; the right arrow is grey on the first item). It goes back to the driver's **first pay month with this company**
(the first confirmed month or the month of the first run on a company bus). `confirmed` scope lists confirmed months only.

**Card**
- Title: `current` → "Earned so far this month", else "Total for the month"; amount `total` (a confirmed month: the
  confirmed amount).
- `status`: `in_progress` → "In progress · updates as you complete trips" (orange); `confirmed` → "Confirmed by
  {company_name} on {confirmed.at as date}" (teal); `to_confirm` (an earlier month the company has not confirmed yet) →
  "Waiting for your company to confirm" (grey). `confirmed.by` is the office user who confirmed it (the statement shows it).
- `parts` (bar + lines, in this order; parts at 0 are not sent):

  | `key` | Line | Sub line |
  | --- | --- | --- |
  | `basic` | `label` ("Basic salary", "Monthly pay", "Shift salary", "Fallback basic salary") | "Monthly" |
  | `trip_pay` | Trip pay | "{trips} trips · trip value {trip_value} × {rate}"; without `rate` (several rates): "{trips} trips · trip value {trip_value}". `trip_value` is the value **paid** (trips included in basic pay are not in it). |
  | `route_pay` | School route pay | — |
  | `hour_pay` | Hourly pay (disposals, trips paid by the hour, a shift scheme's overtime) | "{hours} hours × {rate}" (without `rate`: "{hours} hours") |
  | `incentives` | Incentives (daily volume, weekly / monthly targets, after-guarantee boost) | — |
  | `top_up` | Guarantee top-up | — |
  | `bonuses` | Bonuses (Trip Target bonuses paid this month) | — |

  The prototype's "Allowances" and "Overtime" sample lines map to `incentives` / `bonuses` and `hour_pay`: the pay
  rules have no meal allowance.
- `deductions`: always `0` for now (the pay rules have none); show the Deductions line only when above 0.
- `held` > 0 → the orange note "{held} trip on hold: your company raised an issue on it. It is paid once they clear it;
  talk to your company if you have questions." The reason is not sent (office note).
- **Download Statement (PDF)**: when `statement` is set (earlier months only), [§ 3](#3-statement-earlier-months).

**Trips this month** — `days`, newest first, runs up to today (upcoming runs are not listed): header `date` + `total`;
each run `start_time`, `title`, sub "#{trip_label} · trip value {trip_value}" (or "{hours} hours" for runs paid by the
hour), right side by `status`: `completed` → `amount` (can be `0.0` when the run is included in basic pay), `on_hold` →
"On hold" (orange), `missed` → "Missed" (red, no amount), `after` → "Assigned After Start" (grey, no amount), `cancelled` → "Cancelled" (grey), `running` → "In progress" (you pressed Start), `not_started` → "Not Started" (orange, no
amount; V8-A2: the start time passed and you have not pressed Start).

Footer (app text): "Worked out from your company's pay rules. Your company confirms the month after it ends; the
confirmed amount is what you are paid. Questions about pay go to your company."

## 3. Statement (earlier months)

`statement` is set for every month before this one (`null` for this month). It carries the same data as Convoy OS
HR › Earnings › **Export Statement**, so the app prints the same page:

```json
"statement": {
  "company": "SimpleDrive", "driver": "Eric Pang", "plate": "PD997M",
  "schemes": [ { "from": "2026-10-01", "to": "2026-10-31", "name": "Basic + Trips", "rate_plan": "Standard" } ],
  "month": "2026-10",
  "confirmed": { "by": "SimpleDrive Ops", "at": "2026-11-02T15:10:00+08:00" },
  "total": "2200.0",
  "breakdown": [ { "from": "2026-10-01", "to": "2026-10-31", "scheme": "Basic + Trips", "rows": [
    { "label": "Basic Salary", "amount": "500.0", "key": "base" },
    { "label": "Trips Counted", "text": "20 trips" },
    { "label": "Trip Pay", "amount": "21.0", "key": "trip_pay" },
    { "label": "Counted Towards Guarantee", "amount": "521.0", "text": "S$521.00 of S$2200.00" },
    { "label": "Guarantee Top-Up", "amount": "1679.0", "key": "top_up" } ] } ],
  "runs": [ { "id": 9, "date": "2026-10-05", "start_time": "07:45", "end_time": "08:30", "trip_label": "TID100007",
              "title": "Jurong East Staff Pick-up", "kind": "ad_hoc", "trip_value": "1.0", "hours": null,
              "status": "completed", "amount": "14.0" } ],
  "printed_on": "2026-11-30"
}
```

Layout (as OS `payStatement`): header "Earnings Statement", `driver` | `plate`, "{scheme} | {rate_plan}" per part (or
"No pay scheme"); right: `company`, the month, and `confirmed` → "Confirmed by {by} on {at}" or, when `null`,
"**Provisional, not yet confirmed**". **Pay Breakdown**: every row of every part (`label`, `amount` or `text`; rows
without `key` only explain and are not added up; a part with `scheme: null` holds the bonuses). Then "Total for
{month}" `total`. **Trips ({runs.length})**: Date / time, Trip ID (`trip_label`), Trip (`title`, `kind`), Value
(`trip_value` or `hours` h), Status (`completed`, `on_hold`, `after`, `missed`, `cancelled`). Footer: "Only trips that have run with no
issue raised are paid. Cancelled, skipped and upcoming trips earn nothing. Printed {printed_on} from Convoy."

## 4. Errors

| Status | `code` | When |
| --- | --- | --- |
| `403` | `earnings_hidden` | "Your company does not show pay in the app" (Don't Show). Hide the row and go back. |
| `422` | `invalid` | "Your company shows your pay once a month is confirmed" (a month that is not confirmed, `confirmed` scope) |
| `422` | `invalid` | "Pick a month from October 2026 to November 2026" (before the first pay month or after this month) |
| `422` | `invalid` | "Month must look like 2026-11" (anything but exactly `YYYY-MM`, e.g. `2026-11-01`, `nov`) |
| `422` | `unprocessable_content` | "Pick a company first" (no company picked) |
