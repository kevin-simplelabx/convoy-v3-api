# Finance — API Guide

The Finance menu (rail icon `account_balance`): **Client Invoices**, **Documents**, **Operator Payments**,
**Vehicle Financials**, **Finance Settings**, **Invoice Log** ([§ 10](#10-how-you-invoice-and-the-invoice-log-v3-f3)), and **School Bus Collections** (see [school-bus-finance § 6](school-bus-finance.md#6-company-finance-pages)). What is not built
yet is in [§ 8](#8-not-built-yet).

Conventions (sign-in, errors, paging, files, background reads) are in [README.md](../README.md). All paths start with `/api/v1`.

**Permissions.** Finance pages need `finance` or `finview` (read); changing needs `finance`. Finance Settings need `finset`;
Vehicle Financials need `vehfin`. Unlock needs an Admin (admin, Super Admin or the `users` permission). Convoy Admin: read only.

**Document numbers.** Every document type has its own prefix (Finance Settings) and a running number that restarts each
year: `INV-2026-000001`. Numbers are given when a document is issued and never repeat (taken inside the same transaction as
the save, so a failed issue gives the number back: no gaps, no duplicates under concurrency). With **Manual** invoicing
([§ 10](#10-how-you-invoice-and-the-invoice-log-v3-f3)) the number is the one from the company's own software, typed at Mark Done.

**Printing.** Invoices, statements, credit notes and payment notices are printed by the front end from the data of each
call (the prototype's layouts). Email is recorded only (no email is sent yet).

## Contents

1. [Finance Settings](#1-finance-settings)
2. [Client Invoices](#2-client-invoices)
3. [Client Invoices: payments, credit notes, reports](#3-client-invoices-payments-credit-notes-reports)
4. [Operator Payments](#4-operator-payments)
5. [Documents](#5-documents)
6. [Vehicle Financials: purchase and loan](#6-vehicle-financials-purchase-and-loan)
7. [Vehicle Financials: profit and loss](#7-vehicle-financials-profit-and-loss)
8. [Not built yet](#8-not-built-yet)
9. [Changes to existing endpoints (02/11/2026)](#9-changes-to-existing-endpoints-02112026)
10. [How You Invoice and the Invoice Log (V3 F3)](#10-how-you-invoice-and-the-invoice-log-v3-f3)

---

## 1. Finance Settings

| Action | Call |
| --- | --- |
| Open | `GET /finance/settings` |
| Save / Save & Lock | `PATCH /finance/settings { settings: {...}, lock: false }` |
| Lock / Unlock (Admin) | `POST /finance/settings/lock`, `POST /finance/settings/unlock` |
| How You Invoice (saved at once) | `PATCH /finance/settings/invoicing { mode: convoy \| manual }` → the settings ([§ 10](#10-how-you-invoice-and-the-invoice-log-v3-f3)) |

Fields (save body = response):

| Card | Fields |
| --- | --- |
| GST | `gst_on`, `gst_rate` (default 9), `gst_mode` (`excl` Fares Are Before GST / `incl` Fares Include GST), `gst_reg_no` |
| Payment Details | `bank_id` (`GET /banks`), `account_number`, `account_name`, `paynow`, `payment_note` |
| Convoy App personal bookings | `booking_card_on` (default true), `booking_card_fee_pct` (default 3.7, 0–20: "+3.7% card fee"), `booking_paynow_on` (default true); at least one on (`422` "Keep card or PayNow on for personal bookings") |
| Operator Pay Run Approval | `approval` (`single` One Person / `maker` Maker-Checker), `approvers [{ user_id, can_prepare, can_approve }]` (response adds `name`, `email`, `active`) |
| On Documents | `brand_name`, `brand_uen`, `brand_address`, `brand_phone`, `brand_email`, `brand_note` (+ the company logo) |
| Document Numbers | `prefix_inv`, `prefix_cn`, `prefix_dn`, `prefix_rcp`, `prefix_pv`, `prefix_pn`, `prefix_pb` (upper-cased, A–Z 0–9, up to 6); `doc_types` (read only) = the label of each prefix |

Also: `invoicing_mode` (`convoy` \| `manual`), `invoicing_modes [{ value, label }]` (Convoy Invoices / Manual (Your Own Software)),
`invoicing_text` (the line under the choice), `locked`, `locked_at`, `locked_by`, `active_users`, `maker_checker_warning` ("Maker-checker is on, but only 1 active
user is left, so no pay run can be approved. Switch to One Person"). Disable Maker-Checker when `active_users < 2`
("Needs at least two active users…"). GST examples on the mode cards are worked out on the front end from the rate.

`doc_types`: `{ "inv": "Invoice", "cn": "Credit Note", "dn": "Debit Note", "rcp": "Receipt", "pv": "Payment Voucher", "pn": "Payment Notice", "pb": "Payment Batch" }`
(the key is the `prefix_<key>` field).

**Partial save is allowed**: `settings` may hold one card only (e.g. Payment Details alone:
`{ settings: { bank_id, account_number, account_name, paynow, payment_note } }`); fields left out stay as they are, and
approvers change only when `approvers` is sent.

`422`: "Finance Settings are locked. Unlock to change them", "Enter a GST rate between 0 and 100", "Every document type needs a
prefix", "Each document type needs its own prefix", "Enter the account number", "Add at least one approver for operator pay
runs", "Maker-checker needs at least two active users. Add another user first", "Maker-checker needs at least two people: add
a second approver or a preparer", "Some approvers are not users of this company".

## 2. Client Invoices

Invoices to clients for the trips in the Scheduler. Recurring trips are invoiced monthly (one line per trip with its date
range); one-off trips can be invoiced any time, before or after the trip (Invoice Now).

| Action | Call |
| --- | --- |
| Month picker → Ready to Invoice | `GET /finance/invoices/ready?month=2026-10` |
| Ad Hoc Trips | `GET /finance/invoices/ad_hoc` (one row per billed party of a trip; `client` = the party billed) |
| Create Draft | `POST /finance/invoices { client_id, client_site_id, month: "2026-10" }` |
| Invoice Now | `POST /finance/invoices { trip_id, client_id? }` (`client_id` = a billed party, e.g. the Ad Hoc Trips row's `client.id`; default the first billed party; another client → `422` "This client is not billed for the trip") |
| Tabs Drafts / In Invoice Log / Unpaid / Paid / Void / Credit Notes | `GET /finance/invoices?tab=drafts\|in_log\|unpaid\|paid\|void\|credit_notes&client_id=&q=` (`meta { page, limit, count, pages, tab, counts }`; a missing or unknown `tab` = `drafts`) |
| Open an invoice | `GET /finance/invoices/:id` |
| Save Draft | `PATCH /finance/invoices/:id { invoice: {...} }` |
| Issue / Add to Invoice Log (Manual) | `POST /finance/invoices/:id/issue` |
| Void (confirm in the prototype) | `POST /finance/invoices/:id/void` |
| Delete draft ("Delete this draft? Its runs go back to Ready to Invoice") | `DELETE /finance/invoices/:id` |
| Billing Details (a client) | `GET` / `PATCH /finance/billing/:client_id` |

### 2.1 Which runs are billed

- **Who is billed** (V7-R1): the trip's billed parties (`parties[]` with `billed: true` on the trip, [trips.md § Trip
  parties](trips.md#trip-parties-v7-r1)): the trip's client, the End Customer with Bill To (V7-G1), or the parties ticked
  under Who Do You Bill? on a School Run (V7-G2). A run is billed once per party. While a trip has one billed party, a run
  already on an invoice (not void) is not offered again, even to a different party, so runs invoiced before the client
  changed stay with the old one. The trip's own-billing site counts only for the party it belongs to.
- **Split School Run** (V7-G2, [trips.md § School Run with several schools](trips.md#school-run-with-several-schools-v7-g2)):
  each payer is billed **its share** of each run on its own invoice (Ready to Invoice shows one row per payer); a school
  closed that day pays nothing (per trip / day, or per month with Charge for No School Days off) and the run is simply not
  on its invoice. A run invoiced **whole** before the trip was split stays with that party (not offered to the others). A
  cancellation fee is charged to each payer by its own policy on its share (one fee line on each payer's invoice).
- Runs of the month up to today (Invoice Now: every run of the trip, also future ones), not skipped / removed, not on an
  invoice that is not void.
- A run with no client price → not billed ("No client price on the trip"); with an issue raised → not billed ("An issue is
  raised on this run"). These come back in `blocked` for the tooltip.
- **Cancellation fees** (V3 F1; the old cut-off `late_cancel_hours` is gone):
  - a Scheduler run **the client cancelled** (`cancelled_by_client`, Scheduler › Cancel Trip "by the client") is charged by
    the client's cancellation policy (its own, else the company's; [trips § Cancellations](trips.md#cancellations-v3-f1)),
    measured from when it was cancelled (`cancelled_at`, date and time), on the run's price incl. GST. No fee = not billed;
  - a trip cancelled **from a booking** carries the fee confirmed then (from the booking's cancellation, not from its runs);
    prepaid bookings carry none (settled in the app);
  - the company cancelling for its own reasons (Cancel Trip not "by the client") is never billed (E9).
  Each fee is one line ("Cancellation fee, 15 Jan 8:30 AM trip, 50%, less than 48 hours before (title)") that can be Waived
  (with a reason) or Billed on the draft. Other cancelled runs are not billed.
- Runs of a booking **paid in the Convoy App** (`payer: "self"`: Personal / Pay Myself) are never billed here: the person paid
  when booking (refunds and cancellation charges are settled in the app).
- **When They Pay** (V3 F2, the booking's copy, else the client's setting now): runs of a booking paid **before the trip** are
  on the booking's own invoice and never billed here (not even Invoice Now); runs of a booking invoiced **per booking** are
  left off the month-end (Invoice Booking on the booking takes them; Invoice Now on one trip still can). Cancellation fees
  of a prepaid cancellation (before the trip) are settled on the booking (Refund Due / Balance Due), never here.
- A trip whose site is billed as its own entity (Clients > site > own billing) bills that site; otherwise the client.

Ready to Invoice row: `{ client_id, client_site_id, name ("<billing name> | <site>" for a site), trips, runs, cancellation_fees, amount,
drafts_open, blocked [{ date, trip_label, reason }] }` → "N trips, M runs", "N cancellation fees", "N cannot be billed", "N drafts open".
Ad Hoc row: `{ trip_id, ref, title, client { id, name }, date, amount, done, client_site_id }` (chip Upcoming / Done; up to 12).

### 2.2 The invoice

List row: `{ id, kind, number, status, display_status, client_id, client_name, client_site_id, invoice_id, trip_id, bill_to_name,
issued_on, due_on, period_from, period_to, period_label, subtotal, gst, total, balance }`.
`display_status`: `draft`, `in_log`, `void`, `paid`, `overdue`, `partly_paid`, `issued` (chips Draft / In Invoice Log / Void / Paid / Overdue / Partly Paid / Issued).
`status` can be **`todo`** (Manual invoicing: waiting in the Invoice Log, `number: null`, `balance: null`; never counts as
invoiced or paid). `booking_cancellation_id`: the cancellation a credit note / cancellation fee invoice was made for (V3 F3).

Tabs: `drafts` (kind `invoice` or `credit_note`, status `draft`), `in_log` (invoices waiting in the Invoice Log), `unpaid` (issued invoices with a balance), `paid` (issued,
nothing left), `void`, `credit_notes` (every credit note). `kind`: `invoice` / `credit_note`; a credit note has `invoice_id` and
`invoice_number` (list rows too: "For INV-…").

Invoice (`GET /finance/invoices/:id`) adds `bill_to_uen, bill_to_address, attention, po, terms_days, gst_on, gst_rate, gst_mode,
notes, reason, issued_at, voided_at, created_at, invoice_number, paid, credited, lines, payments, credit_notes, sends`
([§ 3](#3-client-invoices-payments-credit-notes-reports)). `reason` = a credit note's reason; `invoice_number` = the
invoice a credit note is for (`null` on an invoice).
`payments [{ id, paid_on, amount, method, reference, credit_note_id, by }]` (`by` = the user's shown name; `method: "Credit note"` +
`credit_note_id` = paid from a credit note, see [§ 10](#10-how-you-invoice-and-the-invoice-log-v3-f3)),
`credit_notes [{ id, number, issued_on, total, credit_applied, reason, status }]`, `sends [{ at, to, cc, by }]`.
V3 F3 also adds `credit_applied` (a credit note: how much of it paid another invoice), `issue_label` ("Issue Invoice" or, with
Manual invoicing, **"Add to Invoice Log"**: the draft dialog's button) and `log_item { id, status, reference }` (a record that
came from the Invoice Log, else `null`).
Line: `{ id, source: trip | late_cancel | manual, trip_id, ref, description, details, period_text, quantity, unit_price, amount,
amount_overridden, runs_amount (not on manual lines),
runs [{ id, occurrence_id, booking_cancellation_item_id, date, start_time, trip_label, amount, waived, waive_reason, waived_by, waived_at,
fee_text, cancelled_hours_before }] }`. A `late_cancel` line is one cancellation fee: `description` = "Cancellation fee, 4 Dec 08:00
trip, 50%, less than 48 hours before (trip title)", `amount` = the fee before GST when prices are quoted before GST, one
"run": a Scheduler run (`occurrence_id`) or a booking cancellation's trip (`booking_cancellation_item_id`, `occurrence_id`
null, `date` null). `fee_text` = the tier. `cancelled_hours_before` (runs only, else `null`): hours before the start the
client cancelled, rounded → "<date> <time> | <trip> | cancelled 3 h before". Never below 0.

Save Draft body (drafts only, `422` "Only drafts can be changed"):

```json
{ "invoice": { "bill_to_name": "Google Asia Pacific", "bill_to_uen": "200817984R", "bill_to_address": "…", "attention": "Priya Raman",
               "po": "PO-77", "issued_on": "2026-11-02", "terms_days": 30, "notes": "", "gst_mode": "excl",
               "manual_lines": [ { "ref": "ERP-OCT", "description": "ERP charges", "details": "Oct trips via CTE", "period_text": "Oct 2026",
                                   "quantity": 1, "unit_price": 15, "amount": null } ],
               "lines": [ { "id": 10, "ref": "TID103716", "description": "MBC Shuttle (Corporate Shuttle)", "period_text": "1 to 31 Oct 2026",
                            "details": "Route A | Labrador MRT to MBC", "quantity": 1, "amount": 2400 } ],
               "remove_line_ids": [12], "waivers": [ { "run_id": 88, "reason": "Client goodwill" } ] } }
```

- `manual_lines` is the whole list of manual lines (Add Line): `ref` (the Trip ID box), `description`, `details`, `period_text`, `quantity`,
  `unit_price`, `amount` (given = used as is, empty = quantity × unit price).
- `lines` edits the trip and late cancellation lines (send only the lines changed): Trip ID `ref`, `description`,
  `period_text`, `details`; on a **trip** line also `amount` and `quantity`. A typed amount is kept (`amount_overridden: true`,
  `unit_price` becomes `null` so the printed Unit does not disagree); `amount: ""` goes back to the runs' total. A late
  cancellation line's amount always comes from its runs ("From runs"). Each line shows `runs_amount` (its billed runs' total)
  to compare with a typed amount. Changes are audited. Editing a line keeps its runs on the invoice; only removing the line
  sends them back to Ready to Invoice.
- `remove_line_ids`: trip / late cancellation lines taken off (their runs go back to Ready to Invoice).
- `waivers`: the whole list of cancellation fees **Waived**, each with its reason (dialog "Why Waive This Fee (internal)",
  required: `422` "Enter why this fee is waived"); who and when are kept (`waived_by`, `waived_at`). A fee left out of the list
  is billed (**Bill It** = send the list without it).
- GST (`gst_on`, `gst_rate`) comes from Finance Settings when the draft is made; `gst_mode` can change while a draft:
  `excl` "Charge GST on Top", `incl` "Prices Include GST". With GST off in Finance Settings, no GST is charged (the front end shows the note; the API has no message for it).
- Bill-to, attention, terms and PO start from the client (or the site billed as its own entity). Terms: the client's
  `payment_terms_days`, else 0 for individuals ("Due on receipt") and 30 for others.

- Invoices made for a booking (V3 F2) have `booking_id` (and `booking_number` in the dialog): pay before the trip (issued
  at once from the booking, lines `source: "booking_trip"`, each with one run `{ booking_trip_id, start_time, trip_label,
  amount }` and no `occurrence_id`) or Invoice Booking (a normal draft of the booking's runs). Show "Booking SD26…" on the
  invoice and in the list; the line sources `booking_trip` behave as `trip` lines (amount from their run).

Issue: numbered `INV-2026-000001` (year of the invoice date), `issued_on` = the date set or today, `due_on` = date + terms.
Manual invoicing: the same call returns `status: "todo"`, `number: null` and adds a **New Invoice** item to the Invoice Log
(toast "Added to the Invoice Log").
`422`: "Add at least one line", "Enter who the invoice is billed to". Void: issued invoices with no payments
(`422` "<number> has payments. Use a credit note instead"); its runs go back to Ready to Invoice.

### 2.3 Billing Details

`{ client_id, name, kind, billing_name, bill_name, uen, billing_address, payment_terms_days, terms_days,
cancellation_policy: { own, text }, payment: { timing, timing_label, terms_days, text, pay_day, pay_day_text }, payment_timings: [{ value, label }],
billing_contacts [{ id, name, email, send_as, attention }] }`. `cancellation_policy`
replaces the Late Cancellation Cut-off field: show `text` (read only) with a **Change** link that opens the client's policy
(Managed Clients › Cancellation Policy, [clients.md](clients.md#cancellation-policy)).
`payment_terms_days` = the saved value (`null` = not set; this is the field to edit), `terms_days` = the terms used (read
only: the saved value, else 0 for individuals and 30 for others). Save body `{ billing: { billing_name, uen, billing_address,
payment_terms_days, payment_timing, pay_day, billing_contacts: [...] } }` (people rules as Edit Site,
[clients § 2.1](clients.md#21-sites)).

- **When They Pay** (V3 F2), next to Payment Terms: a select from `payment_timings` (`month` "After the trip, monthly",
  `booking` "After the trip, per booking", `before` "Before the trip"); `payment.timing` = the one used. There is no
  "Default" choice (V8-B6): a new client starts monthly (company) or before the trip (individual). Save `payment_timing`;
  empty or another value → 422 with `fields[].field = "payment_timing"`. Hint under it: "Only new bookings take
  a change." `payment.text` is the sentence ("Before the trip: due 7 days after the invoice, no later than 3 days before the
  first trip" / "After the trip, monthly, 30 days"). What each does: [trips § Payment](trips.md#payment-v3-f2).

- **Billing Name** (field "Billing Name"): the legal name invoices are billed to; blank = the client's name. `bill_name` is
  the one used (new invoices' `bill_to_name`). The client can also change it in the Client Portal (Legal Name), with UEN,
  address, the first person invoices go To and the Attention name.

## 3. Client Invoices: payments, credit notes, reports

| Action | Call |
| --- | --- |
| KPIs and Aging card | `GET /finance/invoices/summary?month=2026-11` |
| Clients card (balance by billing entity) | `GET /finance/invoices/clients` → `[{ client_id, client_site_id, name, balance, invoices, overdue, pay_day_text }]` (`overdue` = invoices past due with a balance: "N overdue"; `pay_day_text` = Usual Pay Day sentence or `null`) |
| Statement (print) | `GET /finance/invoices/statement?client_id=&client_site_id=` → `{ rows, balance, aging }` |
| Record Payment | `POST /finance/invoices/:id/payments { paid_on, amount, method, reference }` |
| Credit Note | `POST /finance/invoices/:id/credit_note { amount, reason }` |
| Email | `POST /finance/invoices/:id/send { to: [], cc: [] }` (recorded only) |

Statement row: `{ date, type: invoice | payment | credit_note, number, text, charge, credit, balance }` (every amount a string;
`text` = "Invoice INV-…", "Payment for INV-…, <reference>", "Credit note CN-…"; payments add `method`, credit notes `reason`).

All three need an issued invoice (`422` "Only an issued invoice can take this") and return the invoice.

- **Payments**: `method` one of `Bank Transfer`, `PayNow`, `GIRO`, `Cheque`, `Cash`; `paid_on` defaults to today, `amount` to the balance on the
  front end. `422` "Enter the amount received", "More than the balance of S$x", "Pick how it was paid".
  Shown as "<paid_on> | <method> <reference>".
- **Credit note**: a document of its own (`kind: credit_note`, `CN-2026-000001`, no GST breakdown) that reduces the invoice's balance.
  Manual invoicing: `status: "todo"`, `number: null` + a **Credit Note** item in the Invoice Log; it reduces the balance only
  once ticked off (Mark Done with the credit note number from their software).
  `422` "Enter the credit amount", "More than the balance of S$x", "Enter the reason". Listed in the Credit Notes tab and in the invoice's `credit_notes`.
- **Email**: no email is sent yet; `to` / `cc` default to the billing people (To / CC). `422` "Add who the invoice goes To in Billing Details".
  `sends [{ at, to, cc, by }]` → "Emailed to <to> on <date> (recorded)".
- Invoice amounts: `paid`, `credited`, `balance` = total − paid − credit notes (not below 0). `credited` counts issued credit
  notes only, less what of them was applied to another invoice (`credit_applied`), so a credit is never counted twice.
- `Credit note` payments (a cancellation fee invoice paid from the credit note for the cancelled trips) are made by Convoy,
  never typed: `method` stays one of the five above in Record Payment. They are not money received: **Collected** and the
  Statement leave them out (the credit note is on the Statement once, at its full value).

Summary: `{ owed, owed_count, overdue, overdue_count, invoiced, collected, month, aging [{ key, label, amount, count }] }` — Owed to You
(open balances; "`owed_count` unpaid invoices"), Overdue ("`overdue_count` past the due date"), Invoiced <Mon> (issued that month), Collected <Mon> (payments that month). Aging buckets: `current`
(not past due), `1_30`, `31_60`, `61_90`, `over_90` (days past due).

Clients: `[{ client_id, client_site_id, name, balance, invoices }]`, largest balance first.

Statement: `{ client, client_site_id, date, rows [{ date, type: invoice | payment | credit_note, number, text, charge, credit, balance }],
balance, aging }` — the Statement of Account with a running balance.

## 4. Operator Payments

Everything the company owes operators. Finance approves requests and sets the pay date; approvals with the same pay date
pool into one batch, which makes one bank file and one payment notice per operator. Approving, changing pay dates and
recording payments need an approver of Finance Settings (`422` "Only approvers in Finance Settings can approve requests,
set pay dates and record payments"); when no approver is set, anyone with `finance` can.

| Action | Call |
| --- | --- |
| Payment Requests tab, KPIs | `GET /finance/operator_pay/requests` |
| Set a run's cost | `PUT /finance/operator_pay/costs { ref, amount }` (`422` "Enter a cost of 0 or more"); empty `amount` removes the cost set by hand (back to the worked-out cost, or "Set the cost") |
| Add Item for <operator> | `POST /finance/operator_pay/items { operator_id, sign: pay \| deduct, description, item_on, amount }` → `201`, no body (`422` "Enter the amount" when zero) |
| Delete an item | `DELETE /finance/operator_pay/items/:id` → `204`; `422` "This item is in a batch. Cancel the batch first" once it is in a batch |
| Set a run's cost (response) | `PUT /finance/operator_pay/costs` → `204`, no body; refresh the requests |
| Approve and Set Pay Date | `POST /finance/operator_pay/approve { refs: [], pay_date }` or `{ refs: [], batch_id }` (Or add to an open batch) → `201` with the batch |
| Ad Hoc Payment / Pay Now | `POST /finance/operator_pay/ad_hoc { operator_id, pay_date, refs: [], extra: { description, amount } }` |
| Batches tab | `GET /finance/operator_pay/batches` |
| A batch | `GET /finance/operator_pay/batches/:id` |
| Change Pay Date (pool into another batch) | `PATCH /finance/operator_pay/batches/:id { pay_date, merge: true }` |
| Cancel Batch | `DELETE /finance/operator_pay/batches/:id` |
| Pay (one operator) | `POST /finance/operator_pay/batches/:id/payments { batch_operator_id, paid_on, amount, method, reference }` |
| Mark All Paid | `POST /finance/operator_pay/batches/:id/mark_paid { paid_on, reference }` (`422` "Pick the date paid") |
| Take out of batch | `DELETE /finance/operator_pay/batches/:id/operators/:batch_operator_id` → the batch, or `204` when it had no other operator (the batch is gone). Confirm first: "Take <Operator> out of <PB-no>? Its items go back to Payment Requests" |
| Make Bank File | `POST /finance/operator_pay/batches/:id/bank_file { transfer_type: FAST \| GIRO }` → the batch + `csv`, `filename` |
| Download Again | `GET /finance/operator_pay/batches/:id/bank_file.csv` (CSV file) |

The bank CSV lists only operators with something left to pay; Payment Type is `PayNow` for PayNow UEN, else the transfer type.

### 4.1 Requests

`data`: one group per operator `{ operator { id, name }, client_id, pays_by { method, to, warn }, to_approve, not_ready, items }`.
`client_id` is `null` except for a commission group whose transport company has no Managed Operator linked yet (V7-G1):
then `operator.id` is `null`, `operator.name` is the client's name, `pays_by` says "Add payment details in Managed Operators"
(`warn`), and every item waits with `why` "Link <client> to its Managed Operator (Managed Clients > Edit) to pay the
commission" → link it with `PATCH /clients/:client_id { client: { operator_id } }`.
Item: `{ ref, source: trip | commission | replacement | item | school, description, details, item_on, amount, ready, why, editable, item_id }`.
`item_id` is the id of a manual item (`source: item`, `null` otherwise): use it for `DELETE /finance/operator_pay/items/:id`.
`ref` is an opaque key: send it back as is (`refs`, `PUT …/costs`), never parse it. Today it looks like `run:<id>:<date>`,
`commission:<id>:<date>`, `replacement:<id>`, `item:<id>` or `school_payout:<id>`.

- `trip`: a run on the operator's bus (3 months back to the end of this month) at its operator cost: the pay agreed on the
  assignment (split per run for day / month pay), else the trip's operator cost, else the external operator's cost per trip,
  or the cost set here (`editable`). Cancelled runs count only when the trip pays operators in full for cancellations.
  `why`: "Set the cost", "Not run yet".
- `commission` (V7-G1): our commission to a transport company for one run of its trip billed to the End Customer
  ([trips.md § Bill To and commission](trips.md#bill-to-and-commission-v7-g1)), paid to the Managed Operator linked to that
  client. **GST included**: never add GST to it. Amount: a percent of the run's price before GST; S$ per trip = that amount
  for each run (each bus); S$ per day / month = spread like the price (each run its share). One line per run that is not
  cancelled (none for the second half of a handover), 3 months back to the end of this month; ready once the run is past or
  ended (Missed runs too), else `why` "Not run yet". `description` "Commission | <trip name>" (+ " (bus 2 of 3)"),
  `details` "<Trip ID> | <time> | Billed to <End Customer> | 10% of S$200.00 (or agreed amount) | GST included". Not `editable`.
- `replacement`: a replacement bus we arranged for the operator: its deduction and premium, taken off (negative).
- `item`: a manual item (negative = deduction).
- `school`: a school's pay run for the operator's month (School Finance, [school-bus-finance.md](school-bus-finance.md)):
  what is left to pay; ready once the pay run is sent to Finance.
- A company that is not known yet (External Vehicles, [fleet.md § 4.2](fleet.md#42-add--edit--remove)): `pays_by.warn` with
  "Add the company name in External Vehicles", and every item of it has `ready: false` with the same `why`. Ad Hoc Payment and
  paying a school pay run of it answer `422` with that message.
- `meta`: `{ waiting, waiting_items, waiting_operators, approved_unpaid, approved_batches, next_pay { date, number, amount, overdue } | null, can_approve }`
  (Waiting for Approval, Approved Not Paid, Next Pay Date; `can_approve` false → the note for non-approvers).

`422` on approve: "Select the requests to approve", "Pick the pay date", "Pick today or a later pay date",
"<n> of the items are not ready: <why>", "<batch> has gone to the bank, so this starts a new batch".
Ad hoc: "Describe the extra line", "The payment must be more than S$0".

### 4.2 Batches

Batch: `{ id, number (PB-2026-000001), kind: batch | adhoc, pay_date, transfer_type, bank_file_at, status, open, total, paid, operators_count,
created_at, created_by { id, name }, bank_file_by { id, name } | null }` ("Created by … on `created_at` | Bank file (`transfer_type`) by … on `bank_file_at`"),
`status`: `scheduled`, `sent_to_bank`, `overdue`, `part_paid`, `paid`, `nothing_to_pay` (new: every operator in the batch is `nothing_to_pay`, e.g. deductions only; never `overdue`; Pay, Mark All Paid and Bank File answer 422 "… has nothing to pay (deductions only)"). `total` and `paid` are decimal strings with 2 decimals (`"-30.00"`, `"0.00"`). `open` = no bank file and nothing paid (new approvals
for its date join it). A batch adds `operators [{ id, operator, pays_by, notice_number, total, paid, left, status, lines, payments }]`;
operator `status`: `to_pay` (nothing paid), `part_paid`, `paid`, `nothing_to_pay` (the operator's total is 0 or less and nothing is paid, e.g. deductions only: nothing to pay, nothing to mark paid); `total`, `paid`, `left` are always decimal strings (`"0.00"` when zero); `can_remove` = the batch is still open (show "Take out of
batch"; approvers only). Taken out, every item of the operator goes back to the requests (an ad hoc extra line as an extra item). `lines [{ id, ref, source, description, details, item_on, amount }]`,
`payments [{ id, paid_on, amount, method, reference, by }]`. `operators[].id` is the **batch operator id**: use it for Pay
(`batch_operator_id`) and for the payment notice (`GET /finance/documents/payment_notices/:id`).

- Change Pay Date onto a date with another open batch: `422` "<other> already pays on <date>. Pool <batch> into it?" → send `merge: true`.
- Cancel Batch: its items go back to the requests (`422` when it has payments). Tell the bank if the file was made.
- Bank file: every operator needs payment details ("Add payment details for X in Managed Operators first"); FAST allows up to
  S$200,000 per bank payment ("… Use GIRO for X"). Issues each operator's payment notice (`PN-2026-000001`) with how it is
  paid, and locks the batch. CSV columns: Value Date, Payee Name, Payment Type, Bank Name, Bank Code, Branch Code, Account Number,
  Account Name, PayNow Proxy Type, PayNow Proxy, Amount (SGD), Reference (the PN), Payee Email.
- Payments: `method` `FAST`, `GIRO`, `Bank Transfer`, `PayNow`, `Cheque`, `Cash`; `422` "Enter the amount paid", "Pick the date paid",
  "Amount is more than the S$x left to pay". Mark All Paid records what is left for every operator, by its pay method, on `paid_on`; each payment's reference
  is the PN plus the bank reference given ("PN-2026-000001 DBS-7781").
- Payment notice (print): the operator's lines, total, payments; "We will pay S$x on <date> by <method>…" / "Paid in full."

## 5. Documents

| Action | Call |
| --- | --- |
| List, type filter, search, one school | `GET /finance/documents?type=&q=&school_id=&page=&limit=` |
| Print a client invoice / credit note | `GET /finance/invoices/:id` |
| Print a payment notice | `GET /finance/documents/payment_notices/:id` |
| Header / footer of every printed document | `GET /finance/documents/brand` |

`type` takes one type or several, comma separated: the "Invoices" chip sends `type=invoice,school_invoice`, "Credit Notes"
`credit_note,school_credit_note`. `q` matches the number, who it is to, a credit note's reason, a payment reference, the batch
number (payment notices) and the school name.

Row: `{ type, id, number, date, to, amount, status, batch_id }`; `type`: `invoice`, `credit_note`, `payment_notice`, and the School Bus
types `school_invoice`, `school_credit_note`, `debit_note`, `receipt`, `payment_voucher` (rows add `school_id`, `school`, `school_type`;
they open from School Finance, see [school-bus-finance § 6](school-bus-finance.md#6-company-finance-pages)). `meta { page, limit, count, pages, counts { per type }, types }`: paged (50), no cap; `counts` are of the whole list; `count` = documents matching the filters (no `shown`, no `total`). Status: invoices as `display_status`; credit notes `issued` / `void`; payment notices
`issued`, `part_paid`, `paid`; School Bus documents as in School Finance.

Brand: `{ name, uen, gst_reg_no (when GST is on), address, phone, email, note, logo, payment { bank, account_number, account_name, paynow, note } }`.
Title of an invoice: "Tax Invoice" when the invoice has GST, else "Invoice".

Payment notice: `{ number, pay_date, batch, operator { id, name, uen, email }, pays_by { method, to }, total, paid, left, lines, payments, brand }`.
Before the bank file is made, `number` is `null` (a draft notice) and `pays_by` is the operator's current payment details; after it,
the details saved with the bank file.

## 6. Vehicle Financials: purchase and loan

Own vehicles only. Needs the `vehfin` permission.

| Action | Call |
| --- | --- |
| List, filter All / Loan / Paid in Full / No Details, search, KPIs | `GET /finance/vehicles?filter=all\|loan\|cash\|none&q=`. Rows (and the vehicle below) carry `ownership_type` (`owned` / `rental`): a rental bus has no purchase or loan |
| A vehicle (purchase, loan, schedule) | `GET /finance/vehicles/:vehicle_id` |
| Edit form → Save | `PATCH /finance/vehicles/:vehicle_id { financial: {...} }` (multipart with `financial[schedule_file]`) |
| Remove File (the lender's schedule) | `PATCH /finance/vehicles/:vehicle_id { financial: { remove_schedule_file: true } }` (the file and its reading go; instalments marked paid stay) |
| Upload the lender's schedule (Claude) | `POST /document_reads` `kind=vehicle_loan_schedule`, poll, then Save with `document_read_id` |
| Tick instalments paid / unpaid | `POST /finance/vehicles/:vehicle_id/instalments { numbers: [1, 2], paid: true, paid_on }`; without `paid_on` each instalment is paid on its due date (today when not due yet), e.g. Mark Overdue Paid |
| Financials on the vehicle record | `financials` of `GET /vehicles/:id` (users with `vehfin`) |

Row: `{ vehicle_id, plate, make, model, status, funding, lender, purchase_price, owed, monthly, due_this_month, next_due }`;
`next_due { n, due_on, amount, of }` (the first unpaid instalment; `null` with no loan or all paid) → Next Due "<due_on>", "No. `n` of `of` | `amount`".
`meta { purchase_cost, owed, monthly, due_this_month }` (Fleet Purchase Cost, Still Owed on Loans, Monthly Instalments, Due This Month).
`status`: `no_details` (No Details), `paid_in_full`, `incomplete` (loan terms missing), `overdue`, `loan_paid_off`, `loan_active`.

Vehicle adds `financial` (the form fields + `schedule_file { url, name }`), `schedule` and `rows`:

- Form fields: `funding` (`loan` / `cash` = Paid in Full), `purchase_price`, `down_payment` (empty = price − loan), `bought_on`, `lender`,
  `account_number`, `loan_amount`, `rate` (% a year), `tenure_months`, `term_charge`, `first_due_on`, `first_instalment`,
  `monthly_instalment`, `last_instalment` (empty = worked out). A loan needs Loan Amount, Tenure and First Instalment Due.
- `schedule`: `{ loan, rate, tenure, term_charge, term_charge_auto, total, scheduled, first, monthly, monthly_auto, last, last_auto, down,
  valid, paid_count, paid_amount, owed, principal_owed, interest_paid, interest_owed, next_due, overdue_count, ends_on, check }`.
  Auto values: term charge = loan × rate × tenure / 12 (flat rate); monthly = (loan + term charge) / tenure rounded up; last = the rest.
  `check` = "The instalments add up to S$x, but loan plus term charge is S$y. Check the figures against the schedule" (or `null`).
- `rows`: `[{ n, due_on, amount, interest, principal, balance, paid_on, paid_by, status: paid | overdue | due | upcoming }]` (interest
  spread evenly; `paid_by` = who ticked it: "<paid_on> | <paid_by>").
- Loan schedule read `result` (keys with no value are left out; amounts are numbers):

  ```json
  { "plate": "PC7475L", "lender": "Hong Leong Finance", "account_number": "HLF-88231", "bought_on": "2024-03-15",
    "loan_amount": 180000, "rate": 2.78, "term_charge": 35028, "tenure_months": 84, "first_instalment": 2563,
    "monthly_instalment": 2560, "last_instalment": 2532, "first_due_on": "2024-04-15", "make": "Toyota", "model": "Coaster",
    "chassis_number": "XZB70-1012345", "engine_number": "N04C-UV12345", "registered_on": "2024-03-12",
    "paid": [ { "n": 1, "paid_on": "2024-04-15" }, { "n": 2, "paid_on": "2024-05-15" } ] }
  ```
  `422` (read `failed`, `error`): "This does not look like a loan schedule".
- **Upload a Loan Schedule from the list** (no vehicle picked yet): `POST /document_reads kind=vehicle_loan_schedule` → poll →
  match `result.plate` against the list rows' `plate` on the front end → found: `PATCH /finance/vehicles/:vehicle_id
  { document_read_id }` (`financial` may be left out); not found: let the user pick a vehicle (Attach to an Existing Vehicle) and send the same call.
- **A schedule for a plate that is not in the fleet** (prototype: "Create Vehicle <plate>"): `POST /vehicles` `{ "vehicle": { plate, make, model, chassis_number, engine_number, registered_on } }` from `result` (Edit Vehicle pre-filled; a new vehicle is an own bus) → `201`, then `PATCH /finance/vehicles/:vehicle_id { document_read_id }` (the new vehicle's id) to attach the loan.
- Reading a schedule fills only empty fields and marks the instalments it shows as paid. A schedule for another plate:
  `422` "This schedule is for PD1234A, not PC7475L. Use Anyway or Remove File first" → resend with `use_anyway: true`.

A rental bus (`ownership_type: "rental"`, [fleet.md § 1.6](fleet.md#16-ownership-owned-or-rental-add-vehicle-and-add-operator-vehicle)) cannot be given a purchase or loan: `PATCH /finance/vehicles/:vehicle_id` returns `422` "A rental bus has no purchase or loan. Its rent is the Rental line". Its row in `GET /finance/vehicles` stays with `status: "no_details"`.

Vehicle record `financials`: `{ status, funding, purchase_price, bought_on, lender, loan_amount, monthly, owed, ends_on }`, `{ status: "no_details" }`,
or `null` for users without `vehfin` and operator buses.

## 7. Vehicle Financials: profit and loss

| Action | Call |
| --- | --- |
| Period, basis, fleet totals, profit by vehicle, categories, 12-month chart, cost per km by bus size | `GET /finance/vehicles/pl?period=&basis=&month=2026-10` |
| A vehicle's P&L, break-even, manual entries | `GET /finance/vehicles/:vehicle_id/pl?period=&basis=&month=` |
| Cost Spikes / Mark Checked | `GET /finance/vehicles/spikes?month=`, `POST /finance/vehicles/spikes/ack { vehicle_id, category, month: "2026-10" }` |
| Due in the next 90 days | `GET /finance/vehicles/due` |
| Add a manual revenue / cost | `POST /finance/vehicles/:vehicle_id/entries { entry: { kind, category, entry_on, amount, repeats_monthly, note } }` |
| Stop a repeat from a month / edit | `PATCH /finance/vehicles/:vehicle_id/entries/:id { entry: { repeat_until: "2026-12-31" } }` |
| Delete an entry (repeating: "Delete <cat> from every month it repeats in?") | `DELETE /finance/vehicles/:vehicle_id/entries/:id` |

`period`: `month` (the `month` given), `ytd` (Year to Date), `this_year`, `last_year`, `last_12` (Last 12 Months), `all` (All Time).
`basis`: `profit` (depreciation and loan interest) or `cash` (purchase / down payment and loan instalments when paid out).

Fleet: `{ period, basis, from, to, revenue, cost, profit, margin, vehicles [{ vehicle_id, plate, seats, revenue, cost, profit, break_even }] (weakest first),
categories [{ kind, category, amount }], chart [{ month, revenue, cost, profit, running_total }] (12 months to `month`),
running_total (the Month period's "Running Total" card: profit to the end of `month`; `null` for other periods),
cost_per_km [{ size: Minibus | Medium Bus | Coach, vehicles, km, cost_per_km, revenue_per_km, profit_per_km }] }`.
Bus sizes by seats (the API's bands; the prototype's 15 / 30 are not used): **Minibus ≤ 13**, **Medium Bus 14–29**, **Coach 30+**.
A bus with no seats set is in none. `chart`: `[{ month: "2026-10", revenue, cost, profit, running_total }]` × 12, oldest first. `running_total` is the profit from the
first month on record (the earliest purchase, at most 36 months back) to the end of that month, so the first point may not be 0
(prototype "Running Total", `fleet.js` `vfBody`). Draw it as the second line for Monthly Profit / Running Total; the Month card
shows `running_total` ("Profit to the end of <month>"). A vehicle's view has the same two fields.
Fleet `vehicles[]` also carry `categories [{ kind, category, amount }]` (the vehicle's bar, stacked by category).

Vehicle: the same totals, `categories` **with the dive** (`children`), `chart`, `break_even { revenue, cost, trip_revenue, runs, per_run, runs_needed, gap }`
("Short by" when `gap` > 0, else "Covered by") and `entries [{ id, kind, category, entry_on, amount, repeats_monthly, repeat_until, note, by }]`.
`break_even` is the same in each fleet vehicle (Break-even table: Runs Done = `runs`, Runs Needed = `runs_needed`, never below 0;
`runs_needed: null` = no trip revenue to measure a run by).

**Dive** ("Click a vehicle to dive in"; on the fleet view call `GET /finance/vehicles/:vehicle_id/pl` with the same period
and basis when a vehicle is clicked): each vehicle category has `children [{ name, amount, children: [{ name, amount }] }]`,
biggest first; `%` = amount ÷ the parent's amount. Empty `children` = "No further breakdown for this line".

| Category | Level 1 | Level 2 |
| --- | --- | --- |
| "<Trip kind> (auto)" | client ("No client set") | trip |
| "School Bus (auto)" | school | route |
| "Fuel and Energy (auto)" | Diesel / Petrol / AdBlue (DEF) / Electricity | fuel company ("Company not set") |
| "Maintenance (auto)" | Parts / Tyres / Labour / Other | "item, tyre position \| workshop" (with its share of the GST) |
| "Driver Salary (auto)" | driver | — |
| "Employer CPF (auto)" | "<driver> at x%" | — |
| Manual entries | the note ("No note"; revenue "Entered without a note") | — |
| "Rental (auto)" | the rental company | — |
| Insurance, Depreciation, Loan Interest / Instalments, Down Payment, Purchase | — | — |

What is counted (each month):

| Category | Kind | From |
| --- | --- | --- |
| "<Trip kind> (auto)", e.g. "Ad Hoc / Charter (auto)", "Shuttle (auto)" | revenue | Client price of runs on the bus, not cancelled, up to today |
| "School Bus (auto)" | revenue | The route pay of the School Bus routes the bus runs (what an operator's bus would be paid, School Finance › Operator Payments) |
| Manual entries | revenue / cost | Once in the month of `entry_on`, or every month from it until `repeat_until` |
| "Insurance Premium (auto)" | cost | Each policy's premium (before GST) spread over its cover months |
| "Fuel and Energy (auto)" | cost | Fuel & Energy entries |
| "Maintenance (auto)" | cost | Completed maintenance visits (with GST) |
| "Driver Salary (auto)", "Employer CPF (auto)" | cost | Each default driver's pay scheme for the month with no trips (fixed pay and top-up), × the share of the month they were the bus's default driver; CPF for Citizens / PR by age band (KYC) |
| "Rental (auto)" | cost | A rental bus's monthly price from `starts_on` to `ends_on` (no end date: up to the end of this month). A partial first or last month is prorated by days: price × days rented ÷ days in the month, e.g. S$3,100 from the 10th of a 30-day month = 21 days = S$2,170. Dive: the rental company. A rental bus has no Purchase / Down Payment / Loan Instalments / Loan Interest / Depreciation lines |
| "Depreciation" (profit) | cost | Purchase price over the months to COE expiry (else 120 months) from the buying month |
| "Loan Interest" (profit) | cost | Interest of each instalment in its due month |
| "Purchase" / "Down Payment", "Loan Instalments" (cash) | cost | In the buying month / each instalment's due month |

Manual categories: revenue `School Bus`, `Charter and Trips`, `Contract`, `Other Revenue`; cost `Road Tax`, `Parking and ERP`,
`Cleaning`, `Other Cost`. `422`: "Enter an amount above zero", "Pick the date", "Category is not a <kind> category".
The "Is This Already Counted?" question before adding revenue is front end only.

Cost spike: `{ vehicle_id, plate, category, amount, usual, month, checked }` — a cost this month above 1.5 × its median of the six
months before (present in at least three) and S$100 over it.

Due: `[{ vehicle_id, plate, date, kind: instalment | insurance | road_tax | coe, text, amount }]` — unpaid instalments (also overdue),
insurance renewals (last premium total), road tax expiry (estimated from the Road Tax entries), COE expiry.

## 8. Not built yet

- School Bus Collections, documents and school pay runs are in [school-bus-finance.md](school-bus-finance.md).
- Debit notes and receipts for client invoices (the prototype has none).
- Sending email (sends are recorded only); bank-specific file formats (one generic CSV now); PDF files (printed by the front end).
- Connected clients (their own Convoy account).

## 9. Changes to existing endpoints (02/11/2026)

| Endpoint | Before | Now |
| --- | --- | --- |
| `GET /vehicles/:id` | `financials: null` | The Vehicle Financials summary for users with `vehfin` ([§ 6](#6-vehicle-financials-purchase-and-loan)) |
| `GET /users` | `meta.counts` | Also `meta.maker_checker_warning` ([settings § 1.2](settings.md#12-list-get-users)) |

## 10. How You Invoice and the Invoice Log (V3 F3)

<a id="10-how-you-invoice-and-the-invoice-log-v3-f3"></a>**Finance Settings › Client Invoices › How You Invoice** (`finset`, saved at once, refused while the
settings are locked: `422` "Finance Settings are locked. Unlock to change them"; unknown mode `422` "Pick Convoy Invoices or Manual"):

| `invoicing_mode` | Label | What happens |
| --- | --- | --- |
| `convoy` (default) | Convoy Invoices | Convoy numbers and issues invoices and credit notes, records payments, keeps payment status |
| `manual` | Manual (Your Own Software) | The company makes invoices in its own accounting software. Convoy keeps a record of each (no number, `status: "todo"`) so bookings, the Client Portal and payment status work, and lists every change to make in the **Invoice Log** |

Linking Xero / QuickBooks is not built (Integrations later; decided 08/12/2026: Xero stays manual, no API, no import file).

**What goes to the Invoice Log** (Manual only; Convoy Invoices makes the documents itself):

| Item `kind` | `kind_label` | From |
| --- | --- | --- |
| `invoice` | New Invoice | A pay-before booking once every trip is decided / Issue Invoice; Invoice Extra Trips (a separate invoice); any Client Invoices draft (Invoice Booking, Create Draft, Invoice Now) at **Add to Invoice Log** |
| `credit_note` | Credit Note | Client Invoices › Credit Note; after a cancellation: the full value of cancelled trips already invoiced or prepaid |
| `fee_invoice` | Cancellation Fee Invoice | After a cancellation with a fee (prepaid or already invoiced); a line says the credit to apply |
| `refund` | Refund | What is left of the credit after the fee (prepaid). In sync with the booking: Mark Done marks the refund paid back; **Mark Refunded** on the booking ticks it off (note "Marked refunded on the booking") |
| `other` | Change | The fee still to collect after a prepaid cancellation ("Collect S$x still due …") |

Billed after the trip and not invoiced yet: nothing goes to the log (the fee goes on the next invoice, § 2.1).

| Action | Call |
| --- | --- |
| Finance flyout | `GET /finance/invoice_log/summary` → `{ mode, manual, open_count, done_count, shown }`: show **Invoice Log (`open_count`)** when `shown` (Manual on, or items still open after switching to Convoy Invoices) |
| Page (To Do / Done, search) | `GET /finance/invoice_log?tab=open\|done&q=&page=` (newest first; `q` = title, sub, client, booking number, reference) → `meta { page, limit, count, pages, tab, mode, manual, open_count, done_count, shown }` |
| Mark Done | `POST /finance/invoice_log/:id/done { reference, note }` → the item + `meta` (summary) |
| Undo | `POST /finance/invoice_log/:id/undo` → the item + `meta` |

Item:

```json
{ "id": 41, "kind": "invoice", "kind_label": "New Invoice", "status": "open",
  "title": "Invoice booking ICS26000001, due 15 Dec 2026", "sub": "Pay before the trip",
  "lines": [ "ICS26000001 Ad Hoc / Charter, 22 Dec 2026 09:00 (Mapletree Business City to Resorts World Sentosa): S$123.00" ],
  "amount": "134.07", "client": { "id": 9, "name": "Mapletree Investments" }, "booking": { "id": 77, "number": "ICS26000001" },
  "booking_cancellation_id": null, "client_invoice": { "id": 310, "kind": "invoice", "number": null, "status": "todo" },
  "reference": null, "reference_label": "Invoice Number in Your Software", "needs_number": true,
  "hint": "The number goes on Convoy's record of this invoice, so bookings and the Client Portal show it with its payment status.",
  "note": null, "created_by": "Island Coaches Finance", "created_at": "…", "done_by": null, "done_at": null, "done_text": null }
```

Row: icon by `kind`, `kind_label`, `title`, sub line = client | "Booking " + number | date (`created_at`), `lines`, `amount`
(when not null), **Open Booking** when `booking`, **Mark Done** (open) / **Undo** (done) for finance users (`finance`; Convoy
Admin and `finview` read only). Done rows show `done_text` ("Done by Mei Ling on 9 Dec 2026 | INV-0042 | Sent by email").
Empty: "Nothing to do. New invoices, credit notes and refunds show here as they come up." / "Nothing ticked off yet" /
"Nothing matches" (search).

**Mark Done** dialog "Mark Done | <title>": field `reference_label` (Invoice Number in Your Software / Credit Note Number /
Reference), Note, `hint`. When `needs_number` the number is required (`422` "Enter the invoice number from your software" /
"Enter the credit note number from your software") and must be unused in the company (`422` "<number> is already used by
another invoice or credit note"); it goes on Convoy's record, which becomes `issued` with that number (booking, Client Portal and
Record Payment work as usual). A cancellation fee invoice ticked off is paid from that cancellation's credit note (payment
`method: "Credit note"`). `422` `code: "already_done"` when ticked twice.

**Undo**: back to To Do; the record goes back to waiting (`todo`, no number). Refused: `code: "has_payments"` ("<number> has a
payment recorded, so it cannot go back to the list"), `code: "has_credit_notes"`, `code: "credit_applied"` (a credit note already
used to pay the fee invoice: undo the fee invoice first). The credit applied to a fee invoice is taken back; a refund item
un-marks the booking's refund.

**Switching** Manual → Convoy Invoices keeps open items (`shown` stays true) until they are ticked off; new invoices are then
numbered by Convoy.

**Convoy Invoices after a cancellation** (prepaid booking, or trips already on an issued invoice; not Convoy App personal
bookings): Convoy issues a **credit note** for the full value of the cancelled trips (against the invoice they are on; reason
"Cancelled trips on booking SD… (full value)") and a **cancellation fee invoice** (`booking_cancellation_id` set, due today,
GST standard-rated, one `late_cancel` line whose runs are the fee items, so Client Invoices never bills them again), paid from
the credit note (payment `method: "Credit note"`, `reference` = the credit note number). The refund left stays on the booking
(Refund Due, Mark Refunded). The booking's Accounting Steps list both ([trips § Cancellations](trips.md#cancellations-v3-f1)).
