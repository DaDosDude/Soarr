# Development

Rules, commands and conventions for working on Soarr. Background: `ARCHITECTURE.md`, `API-NOTES.md`,
`ROADMAP.md`, and `KNOWN-PITFALLS.md` (bug classes seen in this app and in Threadfish, a Sailfish app on the
same stack: read it before changing code, and add to it when a new one turns up).

## Rules

- **Qt 5.6 / C++11 only.** No Qt ≥ 5.7 APIs:
  no `sendCustomRequest(req, verb, QByteArray)` (5.8; use the QIODevice overload),
  no `QList::swapItemsAt` (5.13; the `swap` deprecation warning on desktop Qt is expected),
  no `QOverload`, no `std::make_unique`, no structured bindings, no `QStringView`,
  no `QNetworkRequest::RedirectPolicyAttribute` (use `FollowRedirectsAttribute`),
  no `QRandomGenerator` (5.10), no `Qt::SkipEmptyParts` (5.14; use `QString::SkipEmptyParts`).
- **QML: `import QtQuick 2.0` and `import Sailfish.Silica 1.0`.** No QtQuick.Controls. Use Silica components
  (`SilicaListView`, `PullDownMenu`, `ListItem` + `ContextMenu`, `RemorsePopup`, `DetailItem`,
  `ViewPlaceholder`, `SearchField`, `Dialog` + `DialogHeader`).
- **Harbour-compatible**: only allowed QML imports/libraries (Silica, Nemo.Notifications, QtQuick, QtNetwork).
  No Sailfish Secrets, no private APIs, no extra `Requires:` in the spec.
  Exception (the maintainer, 2026-12-14): `Sailfish.WebView` (import, plus `Sailfish.WebEngine` only for its settings: no password saving, the
  browser's user agent; `Requires: sailfish-components-webview-qt5` with its
  `-popups` and `-pickers`, Sailjail permission `WebView`), only to open an "other service" inside Soarr when the user chose that for the service;
  Harbour allows it.
- **No outside connections unless manually approved by the maintainer.** Soarr connects only to the servers the user
  configured. Any other host needs the maintainer's explicit approval first, for exactly the use approved; this is about
  not connecting to things the maintainer doesn't want. No analytics, no push services. (Lookup results may show
  TVDB/TMDB poster URLs because that is what *arr returns; likewise Tankarr's cover URLs, e.g. images.mangabaka.dev,
  because that is what Tankarr returns.) Approved so far:
  - TMDB (themoviedb.org, 2026-12-06): the Discover lists for movies and series, only after the user switched on
    "Discover online" (off by default), only through `ApiClient::sendTmdb`. Soarr's own key is built in from
    `tmdb.key` (never in git); a user's own key goes first.
  - ListenBrainz (listenbrainz.org and labs.api.listenbrainz.org, no key, 2026-12-09): the Discover music lists,
    only after the user switched on "Discover music online" (off by default), only through
    `ApiClient::sendListenBrainz`, GET only. Pictures for them come from the user's Lidarr; not MusicBrainz or
    the Cover Art Archive.
  - Open Library (openlibrary.org and covers.openlibrary.org, no key, 2026-12-11): the Discover book lists, their details
    and covers (with archive.org, where many covers redirect to; approved the same day), only after the user
    switched on "Discover books online" (off by default), only through
    `ApiClient::sendOpenLibrary` (GET only) and `Api.coverBase()`. Adding goes through the user's Chaptarr.
  - ComicVine (comicvine.gamespot.com and its cover images, 2026-12-25): the Discover comics lists, their details and
    covers, only after the user switched on "Discover comics online" (off by default), only through
    `ApiClient::sendComicVine`, GET only, with the user's own key (none built in). Adding goes through the user's Mylar3.
  - AniList (graphql.anilist.co and its cover images on s4.anilist.co, no key, 2026-12-27): the Discover manga lists
    (trending, popular, top rated, genres) and details, only after the user switched on "Discover manga online" (off
    by default), only through `ApiClient::sendAniList`, reading only (GraphQL queries, no mutations). Adding goes
    through the user's Tankarr.
  Nothing else from these services, and no other outside service, unless the maintainer explicitly approves it first.
- **Secrets never in plain text on disk**: always via `ServiceManager` / `SecretStore`.
- **All HTTP through `Api.call`** (C++ `ApiClient`). No `XMLHttpRequest` in QML.
- **Sailjail**: config in `QStandardPaths::AppConfigLocation` (`~/.config/harbour-soarr/harbour-soarr/`).
  Org/app names in `main.cpp` must match `[X-Sailjail]` in `harbour-soarr.desktop`.
- Fast and responsive: never block the UI thread; poll only while visible; avoid loading huge lists twice.

## Commands

```sh
# Lint all QML/JS (syntax only; Silica imports are not resolved on desktop)
find qml -name '*.qml' -o -name '*.js' | xargs qmllint

# Desktop compile check of all C++ (uses tests/stub/sailfishapp.h)
tests/compile_check.sh

# Runtime test: ApiClient + Logic.js + Arr.js against a mock server
tests/run_api_tests.sh

# Page test: every page with stub Silica (tests/qmlstub) against the mock; fails on any QML warning
tests/run_page_tests.sh

# Same pages, read-only, against a real Sonarr/Radarr (never commit keys)
SOARR_TEST_SONARR="http://<host>:8989|<key>" SOARR_TEST_RADARR="http://<host>:7878|<key>" \
  STEP_MS=2500 STEPS=tests/page_steps_readonly.js tests/run_page_tests.sh

# A real SABnzbd in Docker with a fake news server (downloads fail fast into the history), for bug reports:
# start / stop / status / remove; SAB_VERSION=4.3.3 for an older one. Settings in ~/soarr-test/sabnzbd.
tests/sab_test_server.sh start

# Real build (Sailfish SDK)
sfdk config --push target SailfishOS-<ver>-aarch64
sfdk build
```

Desktop deps (Debian/Ubuntu): `qtbase5-dev qtdeclarative5-dev qtdeclarative5-dev-tools qml-module-qtquick2 python3`.
Arch/CachyOS: `qt5-base qt5-declarative python`.

Done means: qmllint clean, `compile_check.sh` builds, `run_api_tests.sh` reports all PASS,
`run_page_tests.sh` reports PASS.
When changing `ApiClient` or `Logic.js`, add a mock endpoint in `tests/mock_server.py` and a case in
`tests/api_test.qml`, and add its name to the expected list in `tests/run_api_tests.sh` (a case that isn't
listed there is not checked). New page or page action: add steps to `tests/page_steps.js` (and a stub in
`tests/qmlstub` for any new Silica type/property). UI itself is verified on the device (`sfdk build` → install → run from the terminal for logs, and also from
the app icon: a terminal start runs outside Sailjail and hides sandbox bugs, see `docs/KNOWN-PITFALLS.md`).

## Releasing a version

The version is in three places; change all of them together:
- `harbour-soarr.pro` `VERSION` (reaches the About page through `APP_VERSION`; `main.o` rebuilds when the .pro
  changes, see KNOWN-PITFALLS)
- `rpm/harbour-soarr.spec` `Version:`
- `README.md` "Version x.y.z"

Then: build, install, and check the version on the About page; tag `vX.Y.Z`; GitHub release with the RPM (built
from the committed tree) and the Android link helper APK. Release notes and forum posts say what is in it, never
what comes next.

## Layout

```
src/apiclient.*        All HTTP: auth per type, timeouts, SSL opt-in, qBit cookie login, home/outside address, network
                       changes (fresh manager, reading requests sent again), JSON → JS callback; TMDB, ListenBrainz and Open Library
src/servicemanager.*   Service instances (CRUD, ordering), persisted with encrypted secrets; cache files (instant start); app settings
                       (setupDone, startPage, onlineDiscover, onlineMusic, onlineBooks, music and book genres, TMDB key encrypted,
                       webUiIn and webUiLogins: where web interfaces open)
src/secretstore.*      Encrypt/decrypt secrets (random 0600 key file in AppDataLocation, CTR keystream + HMAC); backups sealed
                       with a password (PBKDF2)
src/mdnsresolver.*     *.local names via own mDNS query (Sailfish has no nss-mdns, all interfaces); remembered IPs; rewrite to IP;
                       networkGeneration() (the phone's networks changed)
src/networkfactory.*   NAM for QML Image (mDNS rewrite, honours per-host "accept invalid certificates", resets on a network change)
src/appservice.*       org.freedesktop.Application on D-Bus (magnet links from the browser, Activate)
src/linkhandler.*      Queues incoming links for QML (context property `Links`)
src/logbuffer.*        Soarr's recent log in memory, scrubbed of secrets, for "Copy log" on About (context property `Log`)
src/main.cpp           Exposes context properties `Services`, `Api`, `Links` and `Log`
qml/harbour-soarr.qml  ApplicationWindow
qml/js/Logic.js        Per-type registry: labels, categories, page routing, test(), summary(); Add/Edit server plans
qml/js/Arr.js          Sonarr/Radarr/Lidarr/Whisparr/Chaptarr API semantics + list/filter/sort/presentation helpers
qml/js/Format.js       bytes/speed/duration/timespan/date helpers
qml/js/Discover.js     Discover: TMDB lists, details, people (online, opt-in); library marking; tmdb: lookup for adding;
                       which tabs show (kinds: only for services in use)
qml/js/Music.js        Discover music: ListenBrainz lists (online, opt-in), genres, pictures and lookups through Lidarr
qml/js/Books.js        Discover books: Open Library lists, details and covers (online, opt-in), genres; adding through Chaptarr
qml/js/Downloads.js    The Downloads page: everything downloading on all downloaders
qml/js/ServerInfo.js   The overview's server bar: disk space, *arr issues, download history per day
qml/js/Summary.js      "Since you last looked": imported / failed since the last look (*arr history), message, server bar, cover
qml/js/Prowlarr.js, Bazarr.js  Prowlarr (indexers, search, stats, history) and Bazarr (wanted subtitles, history, providers)
qml/pages/prowlarr/, bazarr/   Their pages
qml/js/Seerr.js, pages/seerr/   Seerr (Overseerr, Jellyseerr): requests, approve/decline, request from Discover
qml/js/Tautulli.js, Tracearr.js, pages/tautulli/   Tautulli and Tracearr: now playing, history, most watched
qml/js/Mylar.js, Comics.js, pages/mylar/   Mylar3 (comics: library, issues, wanted, add) and Discover comics (ComicVine, opt-in)
qml/js/Tankarr.js, Manga.js, pages/tankarr/   Tankarr (manga: library, volumes, wanted, queue with import / retry, add) and
                       Discover manga (AniList, opt-in)
qml/js/Jackett.js, Newznab.js, pages/jackett/   Jackett (indexers, search) and one Newznab / Torznab indexer (search; IndexerSearchPage)
qml/js/Proxmox.js, Unraid.js, pages/server/   Proxmox VE and Unraid: state, disks, VMs and containers
qml/pages/             DashboardPage, ServerDialog (Add/Edit server), ServiceDialog, ServicePage (placeholder),
                       web/WebServicePage (an other service inside Soarr: Sailfish.WebView, private or keeping logins),
                       SettingsPage, AboutPage, WelcomeDialog (first start: Discover options, then Add server),
                       BackupDialog, RestorePage + RestoreDialog (backup and restore of all settings), ConnectionsPage (test all)
qml/pages/arr/         Sonarr, Radarr, Lidarr, Whisparr and Chaptarr pages (incl. ManualImportPage, BlocklistPage, DeleteManyDialog, LibrarySearchPage; shared, branch on Arr.isSonarr / isLidarr /
                       isChaptarr), Discover, Calendar
qml/pages/download/    NZBGet and SABnzbd (queue, history) and TorrentPage (qBittorrent, Transmission, Deluge, rTorrent),
                       AddTorrentDialog, AddNzbDialog
qml/js/Nzbget.js, Sab.js, Qbit.js  Downloader API semantics; Rows.js syncs polled ListModels in place
qml/js/Torrent.js      The torrent clients behind one set of calls; Transmission.js, Deluge.js, RTorrent.js answer in Qbit's shape
qml/components/        ArrStore (app.store: shared queue counts + libraries), Notifier (toast, via app.notify),
                       NavItem, ThinProgress, PosterImage, InfoLabel, ChoiceButton + OptionPage, DiscoverRow
qml/cover/             CoverPage (posters of the latest imports + total download speed)
android/linkhelper/    Android APK for AppSupport: passes magnet links / .torrent / .nzb files from Android apps to
                       Soarr (build.sh: Docker + Android command-line tools, no Gradle; not part of the RPM)
tests/                 Mock server (+ mock_arr.py, mock_dl.py, mock_lidarr.py, mock_whisparr.py,
                       mock_chaptarr.py), API tests, page harness + Silica stubs,
                       compile check, SABnzbd test server
docs/                  Architecture, API notes, roadmap, known pitfalls
```

## Conventions

- UI strings: English source in `qsTr()`.
- Pages take `property var service` (map from `Services.get(id)`) and pass it on when pushing.
- Callbacks are `function(ok, status, data, error)`. Always handle `!ok` visibly
  (`ViewPlaceholder` hint for load failures, `app.notify(error)` / `app.report(okText)` for actions).
  Never fail silently.
- Polling timers: `running: page.status === PageStatus.Active && Qt.application.active`
  (cover: `cover.status === Cover.Active`).
- To update a binding on a JS object/array property, assign a new copy; don't mutate in place.
- `ListModel` when `section.property` is needed; plain JS arrays (`modelData`) otherwise.
- Pickers: `ChoiceButton` + `OptionPage` (always a page), not `ComboBox`: its inline menu can open under the
  camera cutout and switches to a page only for long lists, so the look differs per list.
- Data shown on more than one screen lives in `app.store` (`components/ArrStore.qml`): pages bind to it
  and write through it, never pass copies between pages. Actions on a server end with
  `app.reportFor(service, okText)` or `app.store.touched(service)`, so counts refresh everywhere.
- Destructive actions: `RemorsePopup` or `ListItem.remorseDelete`.
- Dialogs that close on accept must not own async API calls; hand the work to the page underneath.
- Callbacks can fire after a page was popped: guard with a check on the page's state where it matters.
- One page per file; shared bits in `components/`.
