# Geo — postal code and place search

The map search of OneMap needs a token. The API holds it (the front-end never sees it, never sends it, never refreshes it).
Call these two endpoints instead of `onemap.gov.sg/api/...`. **Map tiles are not affected**: keep loading
`https://www.onemap.gov.sg/maps/tiles/...` straight from the browser.

Signed in with the usual Bearer token; any user of a company, and a Convoy Admin.

## GET /api/v1/geo/postal/:code

One Singapore postal code (6 digits).

```json
{ "data": { "lat": 1.3009, "lng": 103.8397, "address": "313 ORCHARD ROAD" } }
```

| Status | `error.code` | Meaning | Front-end |
| --- | --- | --- | --- |
| 404 | `not_found` | OneMap does not know the code (also for a code that is not 6 digits) | Show "postal code not found" |
| 503 | `geo_unavailable` | OneMap cannot be reached (nothing is kept, ask again later) | Place the home by its postal sector and flag it `approx`, as `postal.ts` does today |

## GET /api/v1/geo/search?q=

Places for a name or address typed by a person, up to 5, best first. `q` needs 2 or more characters (422 otherwise).

```json
{ "data": [ { "lat": 1.3009, "lng": 103.8397, "address": "313 ORCHARD ROAD" } ], "meta": { "source": "onemap" } }
```

`meta.source` is `onemap`, or `photon` when OneMap cannot be reached (then the API asks Photon, OpenStreetMap, itself).
`data` is `[]` when nothing is found. Answers from OneMap are kept for an hour per text.

## What the front-end changes

| File | Before | After |
| --- | --- | --- |
| `src/services/postal.ts` `oneMap()` | `fetch('https://www.onemap.gov.sg/api/common/elastic/search?...')` | `GET /geo/postal/:code` |
| `src/services/geo.ts` `oneMapSearch()` | OneMap, then Photon, both from the browser | `GET /geo/search?q=`, use `data[0]` |

The autocomplete list in the trip form (`searchPlaces`) still asks Photon from the browser; it can move to
`GET /geo/search` later (same shape of answer, plus `meta.source`).
