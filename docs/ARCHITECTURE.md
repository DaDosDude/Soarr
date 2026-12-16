# Architecture

## Layers

```
QML pages ──► Logic.js (per-type knowledge) ──► Api.call()  [C++ ApiClient] ──► HTTP
    │                                                  ▲
    └──► Services (C++ ServiceManager) ── SecretStore ─┘ (service map incl. decrypted secrets)
```

- **C++ owns transport and storage**: auth, cookies, SSL, timeouts, JSON parsing, encrypted settings.
- **QML/JS owns API semantics**: which endpoint, which fields, how to render. Endpoints live in the page
  that uses them, or in `Logic.js` when shared (connection test, dashboard summary).

## Service map

`Services.get(id)` returns:

```js
{ id, type, name, url, apiKey, username, password, insecure, outside }
```

`type` ∈ `sonarr radarr lidarr prowlarr bazarr sabnzbd nzbget qbittorrent`.
`url` is normalised on save (scheme added, trailing slash removed) and includes any URL base
(`https://host/sonarr`).

Type metadata exists in two places on purpose; keep them in sync:
- C++ `ServiceManager::serviceTypes()`: label, category, auth kind (`apikey`/`userpass`), example URL (dialog)
- `Logic.js types`: label, category, API prefix, entry page

## ApiClient

`Api.call(service, method, path, body, callback, timeoutMs = 30000)`

| type | URL | auth | body |
|---|---|---|---|
| sonarr, radarr, lidarr, prowlarr, bazarr | `url + path` | `X-Api-Key`; optional `Authorization: Basic` (proxy) | Map/List → JSON |
| sabnzbd | `url/api?<path>&apikey=..&output=json` | apikey query; optional Basic | none, all in query |
| nzbget | `url/jsonrpc`, always POST | Basic (username/password) | `{method, params}`; callback `data` = `result` |
| qbittorrent | `url + path` | Cookie `SID`; on 401/403 logs in at `/api/v2/auth/login` (one login at a time per service; none without a username; after a refusal none with that login for 10 min), retries once | Map → form-urlencoded; `{__multipart: true, …}` → multipart |

Callback `(ok, status, data, error)`:
- `ok`: network OK and HTTP 2xx; additionally no NZBGet `error` and no SABnzbd `status:false`
- `data`: parsed JSON (JS object/array) or raw string when not JSON (qBit often returns plain text)
- `error`: readable message (server `message`/`error`, or mapped network error); empty when ok

Redirects are followed by ApiClient itself, only on the same server (http → https allowed), at most 3, and only
for requests without a body; anything else is reported (Qt would send the API key along to any host).
Form keys starting with `__` are control flags and never sent.
Form values are strictly percent-encoded (QUrlQuery would leave `+`, which servers decode as a space).

`Api.imageUrl(service, path)`: absolute URL with `apikey=` appended; handles *arr image paths that already
contain the URL base; absolute `http(s)` URLs pass through unchanged.

## Storage

`~/.config/harbour-soarr/harbour-soarr/services.conf` (INI array `services`).
`apiKey` and `password` stored as `v1:<base64(nonce|ciphertext|hmac)>`, key = 32 random bytes in `~/.local/share/harbour-soarr/harbour-soarr/secret.key` (0600, outside the config dir). Not machine-id: Sailjail hides it (see KNOWN-PITFALLS). Blobs from the old machine-id key are still read and re-encrypted on load.
Tampered, copied to another device or key file lost → decrypt returns empty, a warning is logged, the stored ciphertext is kept as-is until the user re-enters the secret (a failed decrypt never wipes it).
Protects against casual reads and backups, not against root on the same device.

## SSL

Per-service `insecure` flag:
- `ApiClient` ignores SSL errors for that service's replies
- `NetworkFactory` (QML images) ignores SSL errors for hosts in `ServiceManager::isInsecureHost()`

## Home and outside address

Per-service optional `outside` address: a host (`nas.internal`, `host:port`: same scheme, port and URL base as
`url`) or a full URL (`ServiceManager::outsideBase()`). Without one, nothing below happens.
With one, `ApiClient::route()` picks per request, by reachability (never by guessing from address ranges, so it
works for `.local` names, DNS names and IPs, servers on other VLANs, VPNs that do or don't route the home LAN):
- `.local` name known (looked up, or remembered in `network.conf`) on a network the phone is on now: home, no wait.
- otherwise a check: mDNS lookup (2 s), then a TCP connect to the home address (2 s). Answers: home for 60 s
  (then checked again, milliseconds at home). Nothing: away.
- away: straight to the outside address; home is re-checked in the background every 30 s.
- a request to the home address that can't connect (refused, unreachable, timeout ≤ 30 s): away, resent outside.
State is per `host:port` of the home URL (`m_reach`), so services on one server share the check.
Network changes (Wi-Fi ↔ mobile data, a VPN coming or going): `MdnsResolver::networkGeneration()` compares the
phone's interface addresses (at most once a second, before each request). On a change `ApiClient::followNetwork`
starts a fresh `QNetworkAccessManager` (the cookie jar is kept), forgets every home/away decision and looked-up
name, and aborts requests still out on the old network: those that only read are sent again once
(`safeToRepeat`), a change (add, grab, delete) is reported as "check whether it went through", never sent twice.
mDNS answers and home checks that ran on the old network decide nothing. The poster loader drops its connections
and switches access back on. Tests: `SOARR_NET_FAKE` (a file stands for the phone's networks).

## First start, Add server and Edit server

- First start (`Services.setupDone` false): `WelcomeDialog` with the three Discover switches (TMDB; ListenBrainz; Open Library),
  off unless switched on. Without services it goes on to Add server (`app.goAddServer` → `DashboardPage.goOn`).
- Add server (`ServerDialog`, pull-down on the overview): one address (and an outside address behind a tick),
  tick the services on it with their usual ports (`Logic.serverServices`); the overview saves them and opens each
  one's `ServiceDialog` in turn (`setupQueue`: "1 of 3") for its API key or login.
- Edit server (row menu): the same dialog filled from `Logic.serverState`; `Logic.serverPlan` gives updates
  (new host and port; scheme, outside address and certificate setting only where the user changed them), new
  services, and removals (after a `RemorsePopup`; cancelled: they stay, with the new address). A type the new host
  already has blocks saving. "Go through the API keys" opens every service's dialog afterwards.
- "Other web page" is no tick: any number per server ("Add a web page"), each with a name and a port
  (`ServerDialog.webPages`, picks with type `web`, `name` and, when editing, the saved `id`). `serverState` lists
  them in `webPages`; `serverPlan` matches them by id (update name and port, no id: added, missing: removed).
- Add single service: `ServiceDialog` alone; a bare address gets the type's usual port (`Logic.withDefaultPort`).

`imageUrl()` builds poster URLs on the outside address while away. The outside host also counts for `insecure`.

## Discover and navigation

- `DashboardPage` (services overview) is always the first page. With Discover on (`app.discoverOn`: a switch on
  and a service to add to), it attaches `arr/DiscoverPage.qml` to its right (`syncDiscover()` on Active and on `Services.prefsChanged`); off: detached.
  Pushing a service page drops the attached page; it is attached again when the overview is active.
- `download/DownloadsPage.qml` (all downloaders in one list, `js/Downloads.js`) hangs off Discover
  (`DiscoverPage.syncDownloads()`), or off the overview when Discover is off (`DashboardPage.attached` is
  "discover", "downloads" or ""). `app.openDownloads()` sets `app.goDownloads`; the overview and Discover each
  go forward in `goOn()` until Downloads is reached.
- Start page (`Services.startPage`): "dashboard", "calendar", "discover", "service:<id>". `app.openStart()`
  pushes it on top of the overview; "discover" goes forward to the attached page (`app.goDiscover` /
  `app.showDiscover()`, also after the welcome dialog). Switching Discover on makes it the start page if the
  start page was the overview; off moves it back.
- `DiscoverPage`: Movies | Series | Music | Books (only the tabs in `app.discoverKinds`), one
  `components/DiscoverRow.qml` per list (`Discover.ROWS`; music: `Music.rows`, ListenBrainz lists, pictures and
  adding through Lidarr, `Music.lookup` shared and at most 3 at a time; books: `Books.rows`, Open Library lists
  and covers, marked by author name against the Chaptarr library). A row
  keeps its items in a JS array and appends `{idx}` rows to its own ListModel (a new model would jump the
  sideways row back to the start); it loads the next TMDB page near the end. Marking: `Discover.markOwned` against
  `app.store.library(...)`; an add goes through `app.store.putItem`, which marks it in every row.
- A tap opens `arr/TmdbDetailPage.qml` (kind + tmdbId; `seed` shows what the row knew while details load);
  it owns the add flow (lookup → `MediaOptionsDialog` → `Arr.add` → `app.store.putItem`). Cast →
  `arr/TmdbPersonPage.qml` (`Discover.tmdbPerson`, marked against the first Radarr and Sonarr library) →
  `TmdbDetailPage` again.
- "Recently downloaded": the first row of every tab (`recentRepeater`, rebuilt per tab and server):
  `Discover.recentItems` → `Arr.recentImports` (the server's history, as the cover uses it). Items carry `recent` and
  `libraryItem` (an album's artist, a book's author); `open()` sends them to the library page (`openArr`). Its own
  `mark` (none) and `source` (one page). Hidden while empty.
- Books: a tap opens `arr/BookDetailPage.qml` (`Books.details`: description, subjects, ISBNs). Per Chaptarr it
  loads the add options and the book as Chaptarr knows it (`Books.chaptarrBook`: by ISBN, else title and author),
  then shows a button per kind that Chaptarr has a root folder for (`Books.kindsOf`): "Add as ebook" / "Add as
  audiobook", or what Chaptarr already has ("Ebook wanted: open author"). No Chaptarr, or no folder for a kind:
  no button. Adding: `AuthorOptionsDialog` in book mode (`fixedKind`) → `Books.bookPayload` → `POST /book`.
  The search on the Books tab goes through Chaptarr (`Books.search`), like the other tabs through their service.
- Discover tabs: `app.discoverKinds` (Discover.kinds: a switch on and a service to add to); none: no Discover.
- TMDB requests only via `ApiClient::sendTmdb`, ListenBrainz only via `ApiClient::sendListenBrainz`, Open Library
  only via `ApiClient::sendOpenLibrary`; covers only from `Api.coverBase()`, and the image loader refuses
  openlibrary.org hosts while book discovery is off (see API-NOTES, DEVELOPMENT.md: no outside connections unless
  approved).

## Adding a service type

A new type ripples through more than its own pages (Dos, 2026-12-11: "the waterfall effect"). All of these:

1. `ServiceManager::serviceTypes()`: add entry (label, category, auth, example URL; Add server and the service
   dialog list it from here, with its usual port from `Logic.defaultPort`)
2. `Logic.js types`: add entry (API prefix, page, default port, key page); implement `test()` and `summary()`
   (with shape checks: it must always answer)
3. New auth pattern → branch in `ApiClient::send()`; `safeToRepeat()` if its reads aren't plain GETs
4. Mock endpoints in `tests/mock_server.py`, cases in `tests/api_test.qml` **and** their names in the expected
   list of `tests/run_api_tests.sh`; page steps in `tests/page_steps.js`
5. Pages in `qml/pages/<type>/`; point `Logic.js types[type].page` at the entry page
   (relative to `qml/pages/`, e.g. `"arr/ArrHomePage.qml"`)
6. First start: both texts in `WelcomeDialog.qml` that name the services ("Soarr talks to…", "Next: your server…")
7. About page: general on purpose ("your own media servers and downloaders"); only check it still fits
8. `rpm/harbour-soarr.spec` `%description`; README (intro, feature list, status table)
9. Its icon in `qml/images/services/` (see "Service icons"); the page test checks it loads
10. An *arr type: `Arr.js` branches (`isSonarr`/`isLidarr`/`counted`), the cover's recent imports
   (`CoverPage.qml`), the calendar, `app.store`. A downloader: `Downloads.js` (the Downloads page), the cover's
   speed, link hand-over (`app.handOver`). Adds to Discover: `Discover.kinds` and the Settings/welcome switch text
11. Docs: API-NOTES section, ROADMAP item, this file

## Other services (opened, not managed)

- Types with category `"other"` and auth `"none"` (`ServiceManager::serviceTypes`, `Logic.types`: Plex, Jellyfin,
  Emby, Overseerr, Jellyseerr, Tautulli, Home Assistant, Portainer, Unraid, Synology, UGREEN, "Other web page").
  `Logic.isOther`, `Logic.webPath` (Plex starts at `web/`), Portainer defaults to `https://` (`info.https`).
- Stored per other service: `openIn` ("browser" | "app") and `keepLogins`; `ServiceDialog` shows them instead of key
  and login fields. Managed services' web interfaces (their pages' "Open web interface", `app.openWebUi`): the
  service's own `webUi` ("browser" | "app", with its `keepLogins`) if set in `ServiceDialog`, else the app setting
  `webUiIn` and `webUiLogins` (Settings → Web interfaces, and the first-start dialog); passed to
  `app.openOther(service, how)`. `webUi` is a field of its own: 0.5.0 saved `openIn` "browser" for every service.
  `ServiceDialog.openWeb` (the API-key page, to copy the key) follows the same choice, including an unsaved change
  in the dialog: inside Soarr it pushes `WebServicePage` with `path` (the type's `keyPage`) over the dialog. The overview shows no status for them (Dos), only where they open (`Logic.openLabel`,
  `Logic.summary` without a request); `Logic.test` only checks that something answers.
- A tap: `app.openOther` → the browser (`Api.webUrl` + `webPath`) or `pages/web/WebServicePage.qml`. A `.local`
  name or an outside address is tried first (`Logic.test`), so `webUrl` knows the route.
- `WebServicePage`: `Sailfish.WebView` (`WebViewPage` + `WebViewFlickable`), `privateMode` = not `keepLogins`
  (private: history, cookies, logins gone when it closes). The only use of WebView (exception in docs/DEVELOPMENT.md);
  package `Requires:` the WebView and its popups/pickers, Sailjail permission `WebView`.

## Server information (bottom of the overview)

`js/ServerInfo.js` `load(api, services, cb)` answers once with `{disks, issues, history, failed}`: the *arrs'
`/diskspace` (folders with the same free/total space merged into one disk), NZBGet `status` / SABnzbd queue / qBittorrent
`sync/maindata` download disks, the *arrs' and Prowlarr's `/health`, and per-day bytes (`DAYS` = 14) from NZBGet's
history, SABnzbd's history and qBittorrent's completed torrents. `components/ServerPanel.qml` shows it: a bar
(`ServerInfo.summary`), opening upwards to 70 % of the page. `DashboardPage.loadServer` (when active, max once a minute;
every 5 minutes while open); the list's footer leaves room for the bar.

## Service icons

`components/ServiceIcon.qml` (`type`, `size`): bundled PNGs in `qml/images/services/<type>.png` (dashboard-icons,
Apache-2.0, `LICENSE` next to them). Whisparr v3 uses Whisparr's, "Other web page" the theme's website icon, and a type
listed in `onLight` has an `-onlight` file for light ambiences (Portainer). A new service type needs its icon there;
the page test checks every type's icon loads.

## Adding a page

- `Page { property var service; allowedOrientations: Orientation.All }`
- Load in `Component.onCompleted`; poll with a `Timer` gated on page and app being active
- Load errors → `ViewPlaceholder`; action results → `app.notify(text)`, or pass `app.report(okText)`
  as the callback of a fire-and-forget action (shows okText or the error)
- Push children with `pageStack.push(Qt.resolvedUrl("X.qml"), { service: page.service, … })`
- Data shown on more than one page lives in `app.store` (see below): pages bind to it and write through
  it. `needsReload` on a parent page (reload in `onStatusChanged` when it becomes active again) is only
  left for SeasonPage → SeriesDetailPage

## Sonarr / Radarr / Lidarr / Whisparr pages (`qml/pages/arr/`)

One set of pages for all of them, branching on `Arr.isSonarr(service)` / `Arr.isLidarr(service)`; endpoints and
payloads live in `Arr.js`. Lidarr's detail pages are `ArtistDetailPage` → `AlbumPage` (`Arr.detailPage`).
Whisparr v2 (`whisparr`) counts as Sonarr (`isSonarr` is true: sites, years as seasons, scenes), Whisparr v3
(`whisparr3`) as Radarr (movies and scenes); `isWhisparr` / `isWhisparr3` only change labels (`Arr.words`,
`seasonLabel`, `episodeLabel`, `kindLine`), the v3 lookup (movies + scenes) and pictures. Whisparr stays off the
cover and out of Discover.
Chaptarr (`isChaptarr`) is shaped like Lidarr (`/api/v1`, `counted`, title from `authorName`): `AuthorDetailPage`
(books, each an ebook or an audiobook), its own add dialog `AuthorOptionsDialog` (kind, then folder and
profiles per kind; `Arr.importPayload` → `POST /author/import`) and `AuthorEditDialog` (profiles and monitored per
kind, `Arr.authorEditPayload`). `DeleteMediaDialog` asks which kind (`kinds`) for an author kept as both.

```
Dashboard ─► MediaListPage (gallery/list) ─► SeriesDetailPage ─► SeasonPage ─► ReleasesPage
               │  ⇢ ArrHomePage           └─► MovieDetailPage ─────────────► ReleasesPage
               │    (attached: swipe left)  ├─► QueuePage (5 s poll)  ├─► WantedPage (paged)
               │                            ├─► HistoryPage (paged)   └─► AddMediaPage
               └─► AddMediaPage ─► MediaOptionsDialog (also Edit… on detail pages)
```

- Tapping Sonarr/Radarr opens the library directly. `ArrHomePage` (version, health, queue count,
  queue/wanted/history/add, search all missing, edit service) is `pushAttached` on first activation.
  On service removal MediaListPage pops back to the page below it (the Dashboard).
- MediaListPage shows a poster gallery (`SilicaGridView`, 3+ columns, badge from `Arr.badge`) or, with one
  column, a list; the choice is stored via `Services.setting("arrLibraryView")`.
- Shared state: `app.store` (`components/ArrStore.qml`) holds per service the queue count and the
  library. Dashboard, overview, library and queue page bind to it; detail/add pages `putItem`/`removeItem`;
  every action calls `touched(service)` (queue count refreshed now, after 3 s and after 10 s; Dashboard row
  refreshed). Reopening a library shows the cached list and reloads it quietly if older than 30 s.
  Data of removed or re-pointed services is dropped (`prune`).
- Delete and add use a Dialog for the options only; the page underneath sends the request.
- Interactive search (`ReleasesPage`) uses a 180 s timeout: the server asks every indexer.

## Prowlarr and Bazarr pages (`qml/pages/prowlarr/`, `qml/pages/bazarr/`)

- `ProwlarrPage`: indexers (`Prowlarr.indexers` merges `/indexerstatus`: `failing` while `disabledTill` is ahead),
  row menu enable/disable (PUT the whole indexer) and test; pull-down search (`ProwlarrSearchPage`, grab through
  Prowlarr), statistics, history, test all, web UI.
- `BazarrPage`: counts from `/badges`, its `/system/health` issues; `BazarrWantedPage` (kind episodes|movies, paged,
  search per series/movie), `BazarrHistoryPage`, `BazarrProvidersPage` (only providers with trouble; reset). Pull-down
  "Search all wanted" (series and movies) behind a RemorsePopup.

## Magnet links, torrent and NZB files from other apps

Sailfish: browser tap on a magnet link, or a `.torrent` / `.nzb` opened from the downloads (MimeType
`application/x-bittorrent`, `application/x-nzb`) → libcontentaction → D-Bus `harbour.soarr.openUrl(uris)` (X-Maemo-* keys in the
.desktop) on `harbour-soarr.harbour-soarr` `/harbour_soarr/harbour_soarr` (`src/appservice.*`; Sailjail starts
Soarr via `ExecDBus` if needed; `org.freedesktop.Application` is served there too) →
`LinkHandler` (context property `Links`) keeps magnet links and `.torrent` / `.nzb` paths (file:// URLs become
paths) → `app.openLinks()` in `harbour-soarr.qml` splits them (`Qbit.isNzb`): torrents to qBittorrent, NZBs to
NZBGet. An open add dialog of that kind (`downloader`) takes them (`addLinks`); else that downloader's page
(picker if several services, a notice if none) opens with `AddTorrentDialog` / `AddNzbDialog` prefilled. A second start
from the command line forwards its links to the running instance and exits.

Android apps (AppSupport, e.g. Firefox): Android only hands a link to an app inside AppSupport that claims it.
`android/linkhelper` (Android APK, installed by hand, not part of the RPM) claims `magnet:` and
`application/x-bittorrent` / `application/x-nzb` and passes the link explicitly to Jolla's browser stub
`com.jolla.nativeapp.browser/com.jolla.nativeapp.NativeAppLauncher`; with `android/linkhelper/30-soarr.conf`
(`NativeCalls=magnet;…`) in /etc/appsupport.conf.d the stub calls `harbour.soarr.openUrl` directly → the
path above. A `.torrent` travels as a magnet link that also carries the file
(`x.soarr.torrent=<base64url>`, up to 512 KB), an `.nzb` likewise compressed (`x.soarr.nzb`, qCompress format:
4-byte big-endian size + zlib, up to ~700 KB packed). Larger files (an intent carries ~1 MB) go by their Android
path (`x.soarr.android=/storage/emulated/0/…`); `LinkHandler` maps that to `~/android_storage/…` (Downloads
permission); a larger public torrent without a path goes as a plain magnet link.

`Qbit.sortLinks()` splits what arrives into links (magnet / URL, into the text field), torrent files
(`{name, path}` or `{name, data}`) and NZBs (`{name, path}` or `{name, zdata}`); `Qbit.add` sends torrent files as
multipart `torrents` parts, `Nzbget.append` puts `{__upload: file}` in its params; `ApiClient` reads the file from
disk or decodes it (64 MB cap) and sends the bytes (NZBGet: base64 in the JSON). Uploading the file, not a magnet link, keeps private torrents
private (a magnet link has no private flag, so qBittorrent would use DHT).

## Downloader pages (`qml/pages/download/`)

- `NzbgetPage` / `SabnzbdPage` (queue, 3 s poll) → `NzbgetHistoryPage` / `SabnzbdHistoryPage`, both →
  `AddNzbDialog` (`downloader` says which); `QbittorrentPage` (3 s poll) → `AddTorrentDialog`.
  API semantics in `js/Nzbget.js`, `js/Sab.js` and `js/Qbit.js`; speed-limit choices in `Format.speedLimitChoices()`,
  picked on an `OptionPage`.
- Polled lists keep a `ListModel` of ids synced in place with `js/Rows.js` (`Rows.sync(model, ids)`);
  delegates read their data from a `byId`/`byHash` map. Never reassign the model on a timer.
- Actions end with `app.store.touched(service)`: for downloaders that only refreshes the Dashboard row.
- Links: `.nzb` to NZBGet or SABnzbd, torrents to qBittorrent (`app.handOver`); with several candidates an
  `OptionPage` asks, and the downloader page opens only after that picker has closed (`app.pendingAdd`):
  opening it from `picked` would get it closed by the picker's own pop.
- qBittorrent: `webapiVersion` once per page → `v5` (stop/start) or v4 (pause/resume); labels follow.

## Tests

- `tests/run_api_tests.sh`: ApiClient, SecretStore, mDNS, Logic.js, Arr.js, Music.js and the downloaders against
  `tests/mock_server.py` (+ `mock_arr.py`, `mock_dl.py`, `mock_lidarr.py`; shapes copied from real Sonarr 4 /
  Radarr 7 / Lidarr 3 responses). Each case must also be in the script's expected list. `GET /__log` returns the
  requests the mock received, to check query strings and bodies.
- `tests/run_page_tests.sh`: `page_harness.cpp` loads `harbour-soarr.qml` with stub Silica modules
  (`tests/qmlstub`) and runs `page_steps.js`; any QML warning, JS error or `EXPECT FAILED` fails.
  `STEPS=tests/page_steps_readonly.js` with `SOARR_TEST_SONARR/RADARR="url|key"` walks real servers.
- `tests/sab_test_server.sh`: a real SABnzbd (any version) in Docker with a fake news server that answers
  "article not found", so failures, history and retry can be tried against the real API.

## Planned page structure (phases 3–4)

```
qml/pages/arr/        ArrHomePage, MediaListPage, SeriesDetailPage, SeasonPage, MovieDetailPage,
                      ArtistDetailPage, AlbumPage (Lidarr), AuthorDetailPage, AuthorOptionsDialog, AuthorEditDialog (Chaptarr), BookDetailPage (Discover → Books),
                      ReleasesPage, QueuePage, CalendarPage, WantedPage, HistoryPage, AddMediaPage, MediaOptionsDialog
                      (shared by Sonarr, Radarr, Lidarr, Whisparr and Chaptarr via `Arr.isSonarr` / `isLidarr` /
                      `isChaptarr` / `counted`;
                      the detail page per type: `Arr.detailPage`)
qml/pages/download/   NzbgetPage, NzbgetHistoryPage, SabnzbdPage, SabnzbdHistoryPage, QbittorrentPage,
                      AddTorrentDialog, AddNzbDialog, DownloadsPage (done)
qml/pages/prowlarr/   ProwlarrPage, ProwlarrSearchPage
qml/pages/bazarr/     BazarrPage
```
