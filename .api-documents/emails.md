# Emails

The API sends these emails (SendGrid; on staging only to `MAIL_ONLY_TO` domains). Designs: `mail_designs/` (the design
team's MJML, built with `bin/rails mail:build`). Business emails (E9–E17) are sent as **"<Company> via Convoy"** from the
Convoy address, and replies go to the company's Ops Email (Company Settings).

## Pages the links open

Each front end must serve these paths. The hosts are server settings: `OS_WEB_URL` (staging
`https://convoy-v3-transport-company.web.app`), `PORTAL_WEB_URL` (default `https://portal.convoy.sg`), `APP_WEB_URL`
(default `https://app.convoy.sg`; the Convoy App should open these as universal / app links).

| Front end | Path | Opens | Email |
| --- | --- | --- | --- |
| Booking link page (`BOOKING_WEB_URL`, default `https://convoy.sg`) | `/booking/<code>` | The booker's booking page ([public-booking-link.md](public-booking-link.md)): View Booking, Check and Accept, Edit Link, Follow the Bus | E9, E14, E17 |
| Booking link page | `/view/<view_code>` | The view-only page (View-Only Link, for passengers) | E9, E17 |
| Convoy App | `/bookings/add?code=<code>` | Add a Booking with the Booking ID filled in (Get the Convoy App; install first when the app is not there) | E9, E17 |
| Convoy OS | `/reset-password?token=…` | Set a New Password: `POST /password/reset` with the token ([README § Signing in](README.md#signing-in-bearer-token)) | E8 |
| Convoy OS | `/ops-control` | Ops Overview (was Ops Control) | E12 |
| Convoy OS | `/bookings/:id` | The booking (Trips › Bookings) | E15 |
| Client Portal | `/bookings/:id` | The booking (sign in first if needed). Not linked from E9 / E14 any more (V8-B4: the booking link page) | — |
| Client Portal | `/bookings/:id?action=approve` / `?action=decline` | The booking with the Approve / Decline dialog open (Decline asks for the reason). Nothing is decided by opening the link | E10 |
| Convoy App | `/bookings/:id` | Booking detail. Not linked from E9 / E14 any more (V8-B4) | — |
| Convoy App | `/fees/invoices/:id` | Invoice (`GET /app/fees/invoices/:id`), Pay | E13a, E13b |
| Convoy App | `/fees` | Fees | E13c |

## The emails

| # | To | When |
| --- | --- | --- |
| E1 | Driver | Driver app email code (new phone, Forgot Password, verify email, change mobile) |
| E2 | Client Portal person | Sign-in code (first sign-in, Forgot Password) |
| E3 | A client's contact | Staff Access: confirm a work email domain |
| E4–E7 | Convoy App person | Mobile moved, email changed, deletion requested, email code |
| E8 | Convoy OS user | Forgot Password |
| E9 | The person who booked: Client Portal / Convoy App bookers and **Public Booking Form** requesters (coordinator email). **Not** bookings made in Convoy OS for a caller: the office copies the booking link from the booking instead | Words agreed 28/12/2026 (checked word for word against the prototype in V9-G1, no difference found). Subject "Booking <Booking ID> <state>". Received (it reached the company: the public form, sent with no approval, or the client's approval done; estimate incl. GST unless the public form hides it), Confirmed (each Approve, or a run we cancelled restored; price; "Bus details come 24 hours before the trip."), Changed (an edit they must accept; "8:15 AM (was 8:30 AM)", Check and Accept), Declined (the company declined a trip, with the reason; View Booking only), Cancelled (the company cancelled its run in the Scheduler, not at the client's request; no links). One email per action, listing every trip it touched. Received / Confirmed / Changed carry the Edit Link + View-Only Link, and the Convoy App block unless an App account already has the recipient's email or the booking's mobile |
| E10 | The Client Portal people the current approval step waits for | A booking needs their approval (on Submit, and when an approval moves to the next step) |
| E11 | The trip's requestor (guests) and the riders' guardians with an email (parents); the person who booked | A replacement saved with Notify › Email. **And by itself (V8-B4)**: a new bus or driver on a booking run that already had its Bus Details (Move, replacement, assignment), to the booker; such a run is left out of the Notify › Email guests so nobody gets it twice |
| E12 | The owner, Admins and users with the Operations Manager permissions | **Off (24/12/2026).** Was: an Action alert not acknowledged in 3 minutes (once per alert). The alerts stay in Ops Overview only; a server setting (`TRIP_ALERT_EMAILS`, off) can turn it back on |
| E13a | The family's Billing Contact | A family bill issued (period bill, first invoice of an accepted request) |
| E13b | Same | 1, 7 and 14 days past the due date and grace days, while money is owed (09:00) |
| E13c | Same | On the 1st (09:00): last month's statement, when the month had a bill, payment or note, or money is owed |
| E14 | The person who booked (as E9, now also public-form requesters) | A cancellation request sent, or trips cancelled (by them, or by the company for them, or a request confirmed). View Booking = the booking link page (V8-B4) |
| E15 | Convoy OS users with bookings access who chose Also by Email for Cancellation request / Cancelled by the client | The customer asked to cancel confirmed trips, or cancelled trips not confirmed yet |
| E16 | — | **Not sent since 25/12/2026 (V8-B4)**: E9 Received replaces it for Public Booking Form requests |
| E17 | The person who booked (as E9) | **Bus Details (V8-B4)**, once per run of a confirmed trip: 24 hours before the pick-up, or at once when the bus is assigned (or the trip confirmed) later than that. Subject "Your bus on 15 Jan 2027, 8:30 AM": bus plate, driver name + phone (the booking page never shows the phone), date, pick-up time, from, to, Booking ID; Follow the Bus (opens the booking link page, which shows the tracking link when one was shared), Edit / View-Only links, Convoy App block. A trip with 2 buses gets one email per bus. **Words agreed 28/12/2026** (checked word for word against the prototype in V9-G1, no difference found); still only on the shared layout — no MJML template from the design team yet |

Every booking email (E9, E10, E11 to a booker, E14, E15, E17) is logged on the server (`booking_email_deliveries`:
kind, variant, recipient, queued / sent / filtered, message id). No endpoint reads it yet.
