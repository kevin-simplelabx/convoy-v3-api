# PRO load test: Driver app + Convoy App (17/12/2026)

## Test tool

| Item | Value |
|---|---|
| Tool | k6 v1.4.0 (Grafana k6), script `load-test/mixed.js` |
| Load generator | separate EC2 box `benchmark` (2 vCPU, 3.7 GB, ap-southeast-1c), same VPC as PRO |
| Target | `https://convoy-api-production.convoy.sg`, sent to PRO's private IP (`172.31.47.159`) so the TLS and Host header stay real |
| Load model | open model (`ramping-arrival-rate`): a fixed number of requests per second, not a fixed number of users |
| Modes | smoke, load, stress, soak, spike |
| Steps run | smoke (5 req/s), stress ramp, then fixed steps of 30 / 40 / 50 / 60 req/s for 2 minutes each |
| Auth | Bearer tokens minted on PRO (`bin/rails load_test:tokens`), no sign-in during the test |
| Test data | `bin/rails load_test:seed`: 6 companies, 83 trips, 14,241 occurrences |
| Switch | `LOAD_TEST=1` on PRO: no request limits (Rack::Attack), email in memory, no push |
| Monitoring | `docker stats` and load average on PRO every 10 s |

## Result

| Item | Value |
|---|---|
| Server | EC2 t3.medium, 2 vCPU, 3.7 GB (web + Postgres + Redis + routing on one box) |
| Max requests | about 50 req/s (p95 589 ms, 0% errors); 60 req/s collapses (p95 14.7 s) |
| Concurrent requests | about 30 req |

Traffic: 70% Driver app (GPS, runs, notifications), 30% Convoy App (Home, Shuttles, Activity, Alerts, School Live).

### Estimated users at 50 req/s (current server, estimate)

| Group | Estimate | Assumption |
|---|---|---|
| Drivers on trips at the same time | about 100 | GPS batch every 5 s (0.2 req/s per driver); about 21 of the 50 req/s are GPS |
| Convoy App users with the app open at the same time | about 300-900 | one request every 20-60 s per person; about 15 of the 50 req/s are Convoy App |

Drivers and app users share the same 50 req/s, so more of one means fewer of the other.

## Estimate with a bigger server

| Instance | vCPU / RAM | Max requests (est.) | Drivers on trips (est.) | Convoy App users open (est.) | Cost (approx.) |
|---|---|---|---|---|---|
| t3.medium (now) | 2 / 4 GB | about 50 req/s | about 100 | about 300-900 | about $40/mo |
| m7i.large | 2 / 8 GB | about 60-70 req/s | about 120-140 | about 360-1,260 | about $90/mo |
| m7i.xlarge | 4 / 16 GB | about 120-140 req/s | about 240-280 | about 720-2,520 | about $180/mo |
| m7i.2xlarge | 8 / 32 GB | about 240-280 req/s | about 480-560 | about 1,440-5,040 | about $360/mo |

Users are scaled from the 50 req/s estimate above (2 drivers and 6-18 app users per req/s, same assumptions). Drivers and app users share the same requests, so more of one means fewer of the other.

CPU is the bottleneck, so capacity grows roughly with vCPU. Code optimisation can add about 1.5-2.5x on top.

Note: the system is in the development and testing phase. These numbers are the baseline of the current code and server, before any performance optimisation.

---

## Solutions to raise capacity in the future (Kevin)

| Solution | How it works | Fit for this app |
|---|---|---|
| **EC2 Auto Scaling Group + Load Balancer (ALB)** | Adds or removes web servers automatically by CPU or request count | Best fit. ALB supports WebSocket (Action Cable). Kamal can also deploy to several web servers |

Needs first: Postgres and Redis off the web box (RDS and ElastiCache); check that recurring jobs (Solid Queue runs inside Puma) do not run twice on several servers. For the fixed school-bus morning peak, scheduled scaling (more servers before the peak, fewer after) is simpler and cheaper than scaling by CPU.

## What can raise the number on the BE (estimates, not tested)

Found by reading the GPS path (`POST /driver/positions`, `DriverApp::RecordPositions`, `Telematics::Ingest`).

| Option | What | Est. gain |
|---|---|---|
| Fewer writes per GPS request | `touch_session` updates `last_seen_at` on every request (write it once a minute); `device_for` loads and may save the tracking device every time (cache per driver); `Shift.remember` and the `VehicleLivePosition` upsert run once per request | +10-30% |
| Cache per-request lookups | Every request decodes the JWT, finds the allowlist row (`FindToken`), then loads the membership and company (cache 30-60 s) | +20-40% |
| Lighter GPS controller | The Driver base controller wraps every request in audit tracking, a timezone switch and a tenant switch; a slimmer controller (or Rack endpoint) cuts Ruby overhead | +30-60% on GPS |
| GPS batching via Redis | Queue points in Redis, flush every few seconds with one insert; the live map is a few seconds late (design change) | +50-100% on GPS |
| Fewer WebSocket broadcasts | `Realtime.positions` sends a message through Redis for every batch; limit to one per run every 2-3 s | +5-15% |
| Fewer requests from the phone | One batch every 10-15 s (not 3-5 s); use the existing WebSocket for GPS and polling; ETag / `304` on runs, notifications and Home | 2-3x fewer requests |
| Runtime settings | Check YJIT, jemalloc and Puma threads / workers (now 2 x 3) for the CPU count | +0-20% |

Cheap wins together (first four rows except batching, plus broadcasts and runtime): about +40-80%. All code changes: about 1.5-2.5x (roughly 75-125 req/s on the current server). The gains do not simply add up.
