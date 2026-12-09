# Email spec additions: cancellations (E14, E15)

Add to section 2.2 of the email spec. Decided 07/12/2026 (full rules in docs/CLIENT PORTAL PLAN.md, Cancellations):

- The Client Portal cancels exactly like the Convoy App; Convoy OS does the same and can also waive or reduce the fee, with a reason that stays internal.
- Each transport company sets its own **cancellation policy** (Convoy OS, Bookings page), with an optional policy per Managed Client. Each tier charges a % of the trip price or a fixed S$ fee. A booking keeps the policy it was made under. The default policy: free 48 hours or more before pick-up, 50% less than 48 hours before, full on the day.
- The word is **cancellation fee** (never "charge" or "refund less fees").
- **GST**: a GST-registered transport company charges GST on the cancellation fee. Every fee amount in these emails includes GST, and the totals say "incl. GST" (`gst` = `yes`). Companies not registered for GST send `gst` empty.
- In the portal, the person who made the booking can cancel, plus Super Admins, Admins and the Site Admins of the booking's site.

**Which email when**

| What happened | Customer gets | Transport company gets |
| --- | --- | --- |
| Customer cancels parts not confirmed yet (portal or app) | E14, `status` cancelled, `fee_type` none | E15, `status` cancelled |
| Customer asks to cancel confirmed parts (portal or app) | E14, `status` requested, `fee_type` policy | E15, `status` requested |
| Transport company confirms that request in Convoy OS | E14, `status` cancelled, `fee_type` policy, reduced or waived | none |
| Transport company cancels for the customer in Convoy OS (the client phoned) | E14, `status` cancelled, any `fee_type`, `cancelled_by` "SimpleDrive, at your request" | none |
| Transport company cancels for its own reasons (cannot run it) | E9, `status` cancelled (no fee) | none |

**Billing line in E14 (`billing`)**, sent only with `status` cancelled:

| Case | `billing` | Shown |
| --- | --- | --- |
| Prepaid, fee less than what was paid for these trips | `refund` | "SimpleDrive will refund S$270.00 (S$360.00 paid, less the cancellation fee). Invoice SD27000088 for the fee is sent to rachel.tan@gmail.com." |
| Prepaid, no fee (not confirmed, or waived) | `refund_full` | "SimpleDrive will refund S$360.00, everything you paid for these trips." |
| Prepaid, fee more than what was paid (deposit or part payment only) | `due` | "Invoice SD27000091 for the cancellation fee is sent to rachel.tan@gmail.com, with S$130.00 still to pay after what you paid for these trips." |
| Billed after the trip, fee above zero | `next_invoice` | "The S$90.00 cancellation fee will be a line on your next invoice." |
| Billed after the trip, no fee | empty | nothing |

#### E14. Cancellation update — proposed
- **To:** the person who made the booking (Client Portal user or Convoy App user). When someone else cancelled (a colleague, or the transport company), `cancelled_by` says who.
- **When:** a cancellation request is sent (confirmed trips), or a cancellation is done (free, or confirmed by the transport company with the final fee).
- **Subject:** depends on `status`:
  - `requested`: `Cancellation requested: booking {{booking_ref}}`
  - `cancelled`: `Cancellation confirmed: booking {{booking_ref}}`
- **Content (proposed):**
  - Headline: "Cancellation Requested" / "Cancellation Confirmed".
  - "Hi {{name}},"
  - First line depends on `status`:
    - `requested`: "{{company}} has received your request to cancel the trips below on booking {{booking_ref}}. They are confirmed, so a cancellation fee applies under {{company}}'s cancellation policy. The trips stay booked until {{company}} confirms the cancellation."
    - `cancelled`: "The trips below on booking {{booking_ref}} with {{company}} are cancelled."
  - Then by `scope`: `booking` "This is the whole booking."; `day` "This is every trip on {{day}}; the rest of the booking stays as it is."; `trip` "The rest of the booking stays as it is."
  - "Cancelled by {{cancelled_by}}." when given.
  - A details box: one row per cancelled trip (date and time, from and to, the fee and the policy tier that applied), "Policy Fee {{policy_fee}}" when the fee was lowered, then "Expected Fee" (requested) or "Cancellation Fee" (cancelled) `{{fee_total}}`.
  - Line by `fee_type`:
    - `none`: "No cancellation fee: these trips were not confirmed yet."
    - `policy`: nothing extra.
    - `reduced`: "{{company}} reduced the fee from {{policy_fee}} to {{fee_total}}."
    - `waived`: "{{company}} waived the cancellation fee of {{policy_fee}}."
  - Billing line by `billing` (table above).
  - Button: **View Booking** → `{{booking_url}}`
- **Data:**
  - `name`, `company`, `booking_ref`, `status` (`requested` / `cancelled`), `scope` (`booking` / `day` / `trip`), `day` (when scope is day)
  - `trips`: list of `trip_date`, `pickup_time`, `pickup`, `dropoff`, `fee` (the policy fee for that trip), `rule` (the tier from the booking's policy, written out, e.g. "Free, 48 hours or more before", "50%, less than 48 hours before", "Full, on the day", "S$50.00 admin fee", "Not confirmed yet")
  - `fee_type` (`none` / `policy` / `reduced` / `waived`), `fee_total` (what the customer pays), `policy_fee` (the policy total; only when reduced or waived, else empty)
  - `cancelled_by` (optional)
  - `billing` (`refund` / `refund_full` / `due` / `next_invoice` / empty), `paid_amount`, `refund_amount`, `amount_due`, `invoice_no`, `bill_to` (the billing account the fee invoice goes to: company name or email); send only the ones the case uses
  - `gst`: `yes` when the company is GST-registered (fee amounts include GST), else empty
  - Never sent: the staff's reason for waiving or reducing the fee.
- **Sample data (`sample.json`):** see `e14_cancellation_update/sample.json` (a day cancelled by the transport company at the client's request, fee reduced from S$180.00 to S$90.00, prepaid S$360.00, S$270.00 refunded, invoice for the fee).

#### E15. Cancellation notice to the transport company — proposed
- **To:** the transport company's booking staff (Convoy OS users who chose Also by Email for booking notifications).
- **When:** a client sends a cancellation request for confirmed trips (needs action), or cancels trips that were not confirmed yet (for information).
- **Subject:** depends on `status`:
  - `requested`: `Cancellation to confirm: {{client}}, booking {{booking_ref}}`
  - `cancelled`: `Cancelled by client: {{client}}, booking {{booking_ref}}`
- **Content (proposed):**
  - Headline: "Cancellation to Confirm" / "Booking Cancelled by Client".
  - First line depends on `status`:
    - `requested`: "{{requested_by}} at {{client}} asked to cancel the trips below on booking {{booking_ref}}. They are confirmed, so the fee from the cancellation policy applies. Confirm the cancellation in Convoy OS; you can waive or reduce the fee with a reason."
    - `cancelled`: "{{requested_by}} at {{client}} cancelled the trips below on booking {{booking_ref}}. They were not confirmed yet, so there is no fee. Check the Scheduler for any vehicle or driver assigned to them."
  - A details box: one row per trip (as E14) and "Policy Fee {{fee_total}}".
  - Button: **Review in Convoy OS** (requested) or **View Booking** (cancelled) → `{{booking_url}}`
- **Data:**
  - `client`, `requested_by`, `booking_ref`, `status` (`requested` / `cancelled`)
  - `trips` (as E14), `fee_total`, `gst` (as E14), `booking_url`
- **Sample data (`sample.json`):** see `e15_cancellation_notice/sample.json`.
