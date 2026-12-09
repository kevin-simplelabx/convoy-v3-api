# Driver app — What's new

The notes Convoy writes for each version in Convoy OS › App Releases ([convoy-admin § 7](../convoy-os/convoy-admin.md#7-app-releases)).
One public call; the app does the rest (the card after an update, the page, About Convoy). Paths start with `/api/v1`.

## 1. Live releases (`GET /apps/driver/releases`)

**No sign-in** (no `Authorization` header needed): call it on launch before or after sign-in. 60 a minute per IP.
`app` in the path is `driver`. (`404` for any other app name. The Convoy App uses `consumer`: [convoy-app/whats-new.md](../convoy-app/whats-new.md).)

| Query | |
| --- | --- |
| `up_to` | The installed version, e.g. `1.0.1`. Returns the **live** releases of that version and every older one, newest first. Versions compare as numbers (`1.0.10` is newer than `1.0.9`). Leave it out for every live release. `422` when it is not three numbers |
| `lang` | `en` (default), `zh-Hans`, `zh-Hant` (App Language 中文 简体 / 繁體). Anything else answers English |

```json
{ "data": [
    { "version": "1.0.1", "build": 2, "release_date": "2026-12-07",
      "items": [ { "icon": "volume_up", "title": "Sounds for each step", "line": "A sound and a buzz when you start, arrive, leave and finish…" } ] },
    { "version": "1.0.0", "build": 1, "release_date": "2026-11-20", "items": [ … ] } ],
  "meta": { "app": "driver", "up_to": "1.0.1", "lang": "en", "count": 2 } }
```

- `items` are in the order Convoy set (1 to 5). `icon` is a Material Symbols name (`auto_awesome`, `volume_up`, `photo_camera`,
  `schedule`, `help`, `face`, `map`, `notifications`, `qr_code_scanner`, `lock`, `speed`, `build`). `title` and `line` are already in
  `lang`; **where the Chinese is missing the server sends the English**, so the app does no fallback of its own.
- Draft releases never appear. A new or edited release shows within seconds (the answer may also be cached by the app / CDN for up to a minute).

## 2. How the app uses it

| Screen | What to do |
| --- | --- |
| Launch | Read the installed version (e.g. `1.0.1`). Compare it with `last_seen_version` stored on the device. When different, call `GET /apps/driver/releases?up_to=<installed>&lang=<App Language>` |
| Drive card "What's new in Convoy Driver 1.0.1" | Show it only when `data[0].version` **equals** the installed version (that version has a live release). Text: the first two `items[].title` and "+N" for the rest. Opening or closing the card or the page stores `last_seen_version`. Not shown in Practice Mode |
| What's new page | Header "Convoy Driver {data[0].version} · Released {release_date}", one card per item of the matching release (icon, `title`, `line`), **Got It**; **Earlier versions** = the other releases in `data`, one line (`title`) per item. No live release for this version → "No notes for this version yet." |
| About Convoy › "What's new in this version" | Same call and page. The version line "v1.0.1 (2)" comes from the app itself (`build` is only for display here) |

Nothing is stored per driver on the server: `last_seen_version` lives on the device.

**Sample data (seed):** Driver `1.0.1` (5 highlights, English + 简体 + 繁體) and `1.0.0` (1 highlight) are live.

**Later (not built):** a forced update (`min_version` / `latest_version` per platform, store links) is a separate item in the backlog; it
will not change this call.
