# Onboarding — API Guide

A new transport company lands on an empty console. Two things help it start: a **tour of the menu** (starts by itself the
first time) and a **Get Started checklist** on Today > Dashboard, above the widgets. Conventions are in
[README.md](../README.md); paths start with `/api/v1`. Everyone in the company reads it; no permission is needed except
for the sample pay (`hr`).

Companies made by Convoy Admin (Transport Companies > New Company) start "empty" (`started_empty`): they get the checklist by
itself. Companies that already existed do not; their users open the checklist from the account menu (**Get Started
Checklist**) and the tour from **Take the Tour**.

A **Convoy Admin** viewing a company gets `checklist.show: false` and `tour_auto: false`, and every `POST` below answers
`403`. (The prototype's "Sign In as a New Company" button is not built. The sample company is the seed: see the end.)

## Contents

1. [Read the state](#1-read-the-state)
2. [The tour](#2-the-tour)
3. [The checklist: Hide and Show](#3-the-checklist-hide-and-show)
4. [Use the Samples (driver pay)](#4-use-the-samples-driver-pay)
5. [Front-end only](#5-front-end-only)
6. [Sample company](#6-sample-company)

---

## 1. Read the state

`GET /onboarding` (call it when the Dashboard opens, and again after the user did a step)

```json
{ "data": {
    "tour_done": false,
    "tour_auto": true,
    "checklist": {
      "show": true, "hidden": false, "done_count": 2, "total": 6,
      "steps": [
        { "key": "vehicle", "done": true },
        { "key": "pay", "done": true },
        { "key": "driver", "done": false },
        { "key": "default_driver", "done": false },
        { "key": "trip", "done": false },
        { "key": "trip_on_bus", "done": false }
      ]
    },
    "all_done": false } }
```

| Field | Meaning |
| --- | --- |
| `tour_done` | Someone in the company finished or skipped the tour (one flag for the company) |
| `tour_auto` | Start the tour by itself now: the company started empty, the tour is not done, and it has no vehicle and no trip yet |
| `checklist.show` | Show the card by itself: the company started empty, this user has not hidden it, and not every step is done. For an established company it is `false`: show the card only when the user opens it from the account menu |
| `checklist.hidden` | This user hid the card (per user) |
| `all_done` | All six steps are done: say "You are all set" (the card is shown only when opened from the account menu) |

The steps are worked out from the company's own records, so they tick by themselves. Order and texts follow the prototype
(the API sends keys only; titles, sentences and buttons are in the front end):

| `key` | Step | Done when | Button opens |
| --- | --- | --- | --- |
| `vehicle` | Add your first vehicle | The company has an **own** vehicle (an operator's bus does not count; a removed one does not count) | New vehicle form |
| `pay` | Set up driver pay | The company has a pay scheme, or a driver was given a pay scheme, or it already runs trips with its own drivers and buses (own vehicle + driver + trip) | **Use the Samples** (§ 4) or Pay Schemes |
| `driver` | Invite a driver | A driver who is invited (`pending`) or joined (`active`) exists | Drivers |
| `default_driver` | Give a driver a vehicle | A vehicle has a Default Driver entry with a driver (a removal does not count) | Vehicles |
| `trip` | Create your first trip | A trip exists | Trip form |
| `trip_on_bus` | Give the trip to a bus | A run in the last 30 days or the next 60 days has a vehicle (cancelled runs do not count) | Scheduler |

The first step not done is open with its sentence and buttons; clicking another step opens it (front end only).

## 2. The tour

`POST /onboarding/tour_done` — the user finished or skipped the tour. Saved on the company (the first time only), so nobody
else in the company gets the tour by itself. Returns the same body as `GET /onboarding`.

Start it by itself when `tour_auto` is `true`. **Take the Tour** (account menu, and the checklist) starts it again whatever
the flags say; call `tour_done` again when it ends (it changes nothing the second time). Finishing it opens the Dashboard
with the checklist.

## 3. The checklist: Hide and Show

| Action | Call |
| --- | --- |
| Hide the card (this user only) | `POST /onboarding/hide` |
| Bring it back (account menu > Get Started Checklist) | `POST /onboarding/show` |

Both return the same body as `GET /onboarding`. `show` clears `hidden`; for an established company `checklist.show` is still
`false`, so the front end shows the card itself after this call (the prototype's "force").

## 4. Use the Samples (driver pay)

`POST /onboarding/pay_samples` — needs the **`hr`** permission (`403` without it). Saves the sample rate plan **Standard**
(Off Peak, Peak, Night, Weekend and PH; rates by seats for every vehicle type the company has on) and the sample pay scheme
**Basic + Trips** (basic S$500 with 1 daily trip, guarantee S$2,200, route bands, daily volume and weekly / monthly target tiers)
as the company's own. They are **not locked**; change them in HR. The scheme becomes the default only when the company has no
default scheme yet.

It is safe to call twice: a rate plan or scheme with that name (any case) is left alone and nothing is added. Answer `201`
when something was added, `200` when not. Same body as `GET /onboarding`, plus:

```json
{ "data": { "…": "…", "samples": { "created": ["rate_plan", "scheme"], "rate_plan": { "id": 3, "name": "Standard" }, "scheme": { "id": 5, "name": "Basic + Trips" } } } }
```

`created` lists what was added now (`[]` the second time). Show the flash "Sample pay scheme and rate plans added. Change them in
HR any time". The change is in the HR Audit Log ("Added from the Get Started checklist"). `422` "Add a vehicle type first" if
the company has no vehicle type.

## 5. Front-end only

The tour's stops (which menu tile, title, sentence), the dim screen and cut-out, the dots, Back / Next / Skip, the checklist
texts and buttons, the progress bar ("n of 6 done"; use `done_count` / `total`) and "which step is open" stay in the front end.
Tiles the user cannot see (no permission) are left out of the tour.

## 6. Sample company

Seed `99v_onboarding.rb`: **Harbourline Coaches** (code `HC`), made like a new company (`started_empty: true`; no vehicles,
drivers, trips or pay), Admin `ops@harbourline.sg` / `Harbour123!`. Sign in with it to see the tour and the empty checklist.
