# Convoy App — What's new

The notes Convoy writes for each version in Convoy OS › App Releases ([convoy-admin § 7](../convoy-os/convoy-admin.md#7-app-releases)).
The same public call as the Driver app, with `consumer` as the app. Paths start with `/api/v1`.

## `GET /apps/consumer/releases?up_to=&lang=`

**No sign-in** (callable before Log In). 60 a minute per IP. Full description, query rules, language fallback and JSON:
[driver/whats-new.md § 1](../driver/whats-new.md#1-live-releases-get-appsdriverreleases) (only `app` in the path and `meta.app` differ).

- `up_to`: the installed version (three numbers, compared numerically); `lang`: `en`, `zh-Hans`, `zh-Hant`.
- Only **live** releases; a missing Chinese title / line comes back in English.
- Keep `last_seen_version` on the device and show the notes once after an update, as the Driver app does.

**Not drawn in Convoy App.dc.html yet:** there is no What's new screen in the Convoy App HTML (the Convoy App 1.0.1 notes are
seeded as a **draft**, so the call returns none until Convoy sets it Live). The call is ready for when the screen is added.
