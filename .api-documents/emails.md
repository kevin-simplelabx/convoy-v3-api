# Emails

The API sends these emails (SendGrid; on staging only to `MAIL_ONLY_TO` domains). Designs: `mail_designs/` (the design
team's MJML, built with `bin/rails mail:build`). Business emails (E9–E16) are sent as **"<Company> via Convoy"** from the
Convoy address, and replies go to the company's Ops Email (Company Settings).

## Pages the links open

Each front end must serve these paths. The hosts are server settings: `OS_WEB_URL` (staging
`https://convoy-v3-transport-company.web.app`), `PORTAL_WEB_URL` (default `https://portal.convoy.sg`), `APP_WEB_URL`
(default `https://app.convoy.sg`; the Convoy App should open these as universal / app links).

| Front end | Path | Opens | Email |
| --- | --- | --- | --- |
| Convoy OS | `/reset-password?token=…` | Set a New Password: `POST /password/reset` with the token ([README § Signing in](README.md#signing-in-bearer-token)) | E8 |
| Convoy OS | `/ops-control` | Ops Overview (was Ops Control) | E12 |
| Convoy OS | `/bookings/:id` | The booking (Trips › Bookings) | E15 |
| Client Portal | `/bookings/:id` | The booking (sign in first if needed) | E9, E14 |
| Client Portal | `/bookings/:id?action=approve` / `?action=decline` | The booking with the Approve / Decline dialog open (Decline asks for the reason). Nothing is decided by opening the link | E10 |
| Convoy App | `/bookings/:id` | Booking detail | E9, E14 |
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
| E9 | The person who booked (Client Portal / Convoy App; not bookings made in Convoy OS) | Received (it reached the company: sent with no approval, or the client's approval done), confirmed (each Approve), changed (an edit they must accept), cancelled (the company declined a trip, or cancelled its run in the Scheduler not at the client's request). One email per action, about the earliest trip it touched |
| E10 | The Client Portal people the current approval step waits for | A booking needs their approval (on Submit, and when an approval moves to the next step) |
| E11 | The trip's requestor (guests) and the riders' guardians with an email (parents) | A replacement saved with Notify › Email |
| E12 | The owner, Admins and users with the Operations Manager permissions | **Off (24/12/2026).** Was: an Action alert not acknowledged in 3 minutes (once per alert). The alerts stay in Ops Overview only; a server setting (`TRIP_ALERT_EMAILS`, off) can turn it back on |
| E13a | The family's Billing Contact | A family bill issued (period bill, first invoice of an accepted request) |
| E13b | Same | 1, 7 and 14 days past the due date and grace days, while money is owed (09:00) |
| E13c | Same | On the 1st (09:00): last month's statement, when the month had a bill, payment or note, or money is owed |
| E14 | The person who booked | A cancellation request sent, or trips cancelled (by them, or by the company for them, or a request confirmed) |
| E15 | Convoy OS users with bookings access who chose Also by Email for Cancellation request / Cancelled by the client | The customer asked to cancel confirmed trips, or cancelled trips not confirmed yet |
| E16 | The person who sent a Public Booking Form request (V7-E2) | Their request reached the company: reference, each trip (date, time, route, vehicles), the estimate when the form shows it. No link (they have no account). Interim design on the shared layout until the design team sends one |
