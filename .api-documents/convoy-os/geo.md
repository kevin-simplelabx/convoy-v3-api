# Geo — postal code and place search

The map search of OneMap needs a token. The API holds it (the front-end never sees it, never sends it, never refreshes it).
Call these two endpoints instead of `onemap.gov.sg/api/...`. **Map tiles are not affected**: keep loading
`https://www.onemap.gov.sg/maps/tiles/...` straight from the browser.

Signed in with the usual Bearer token; any user of a company, and a Convoy Admin.

## GET /api/v1/geo/postal/:code

One Singapore postal code (6 digits).

```json
{ "data": { "lat": 1.3009, "lng": 103.8397, "address": "313 ORCHARD ROAD", "name": null, "postal": "238801" } }
```

| Status | `error.code` | Meaning | Front-end |
| --- | --- | --- | --- |
| 404 | `not_found` | OneMap does not know the code (also for a code that is not 6 digits) | Show "postal code not found" |
| 503 | `geo_unavailable` | OneMap cannot be reached (nothing is kept, ask again later) | Place the home by its postal sector and flag it `approx`, as `postal.ts` does today |

## GET /api/v1/geo/search?q=&limit=

Places for a name or address typed by a person, best first. `q` needs 2 or more characters (422 otherwise); `limit` 1–10
(default 5). Use it for the suggestion list too (`limit=10`).

```json
{ "data": [ { "lat": 1.3040, "lng": 103.8320, "address": "2 ORCHARD TURN", "name": "ION ORCHARD", "postal": "238801" } ],
  "meta": { "source": "onemap" } }
```

`name` is the building (null when there is none) and `address` is block + road (either part left out when OneMap has none);
show `name`, then `address`, then `Singapore <postal>`. `meta.source` is `onemap`, or `photon` when OneMap cannot be reached
(then the API asks Photon, OpenStreetMap, itself; if that fails too, `data` is `[]`). OneMap answers are kept for an hour.

## GET /api/v1/geo/reverse?lat=&lng=

The building at a map position (a dragged pin): same place shape as above, or `"data": null` when none is within 40 m. 422
when `lat` / `lng` are not numbers. `meta.source` as in search; OneMap answers are kept for a day.

## What the front-end changes

| File | Before | After |
| --- | --- | --- |
| `src/services/postal.ts` `oneMap()` | `fetch('https://www.onemap.gov.sg/api/common/elastic/search?...')` | `GET /geo/postal/:code` |
| `src/services/geo.ts` `oneMapSearch()` | OneMap, then Photon, both from the browser | `GET /geo/search?q=`, use `data[0]` |

The autocomplete list in the trip form (`searchPlaces`) still asks Photon from the browser; it can move to
`GET /geo/search` later (same shape of answer, plus `meta.source`).
