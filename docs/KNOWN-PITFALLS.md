# Known pitfalls

Bug classes found in Soarr or in Threadfish (`harbour-threadfish`, `~/threadfish`) that apply to this
codebase. Keep this up to date whenever a new bug class is found in either app.

Format per entry:

```
## <short title>
- Seen in: Soarr | Threadfish (<commit>)
- Symptom:
- Cause:
- Fix / rule:
- Applies in Soarr: <files/pages> — status: fixed / checked (n/a yet) / rule for later
```

Threadfish history reviewed: all 37 commits up to `a48e766` (2026-12-03). Lemmy/PieFed-specific fixes
(API field names, forum bump order, PieFed `max_depth` errors, etc.) are left out.

---

## Sandbox, storage, secrets

## /etc/machine-id is hidden by Sailjail
- Seen in: Threadfish (`9210df5`)
- Symptom: inside the sandbox the secret key derived from machine-id was a constant (the file reads as
  empty), so "encrypted" secrets could be decrypted by anyone who knew the salt; secrets written while
  running outside the sandbox (started from a terminal) didn't decrypt when started from the launcher.
- Cause: Sailjail doesn't expose `/etc/machine-id` (or `/var/lib/dbus/machine-id`).
- Fix / rule: never derive keys from machine-id or other host files. Use 32 random bytes from
  `/dev/urandom` in a 0600 key file under `AppDataLocation`, kept apart from the config file.
  Keep reading blobs written with the old key and re-encrypt them.
- Applies in Soarr: `SecretStore` keyed on machine-id exactly like this — **fixed**: key file
  `~/.local/share/harbour-soarr/harbour-soarr/secret.key`, legacy keys (machine-id and empty seed) still
  decrypt and `ServiceManager::load()` re-persists them. Tests: `secret-keyfile`, `secret-legacy`.

## A failed decrypt silently wiped the stored secret
- Seen in: Soarr (found while fixing the above; Threadfish handles it as "needs a new login")
- Symptom: after a restore to another device or a lost key file, the API key loads as empty, and the next
  save of *any* service writes the empty value over the stored ciphertext.
- Cause: `load()` turned an undecryptable blob into `""`; `persist()` rewrites the whole array.
- Fix / rule: keep undecryptable ciphertexts (`ServiceManager::m_keepCipher`) and write them back
  unchanged until the user saves that service; log a warning. If no key file can be created, `encrypt()`
  returns empty and a warning says the secret lives only for this session; never fall back to a weaker key.
- Applies in Soarr: `ServiceManager` — **fixed**.

## MAC compared with `!=`
- Seen in: Threadfish (`c6aaa7c`, uses `sameBytes`)
- Cause: `QByteArray::operator!=` returns at the first differing byte (timing leak).
- Fix / rule: constant-time comparison for MAC tags.
- Applies in Soarr: `SecretStore` — **fixed** (`sameBytes`).

## QSettings path outside the Sailjail sandbox
- Seen in: Threadfish (`1bc6f85`: accounts lost on every launcher start), Soarr (during design)
- Cause: default `QSettings(org, app)` writes `~/.config/<org>/<app>.conf`, *next to* the allowed
  `~/.config/<org>/<app>/` directory. Outside the sandbox (terminal start) it works, so it looks fine.
- Fix / rule: `QStandardPaths::AppConfigLocation` + explicit file. Org/app names in `main.cpp` must match
  `[X-Sailjail]` in the `.desktop` file.
- Applies in Soarr: `ServiceManager` — fixed (design). `QSettings()` with no path must never be used.

## Testing from the terminal hides sandbox bugs
- Seen in: Threadfish (`1bc6f85`)
- Symptom: everything persists when started via ssh/terminal, but settings or secrets vanish when started
  from the app icon.
- Cause: a terminal start runs outside Sailjail (other paths, machine-id readable, more permissions).
- Fix / rule: test persistence and secrets by starting from the icon. Use the terminal only to read logs.
- Applies in Soarr: device testing procedure — rule.

## QSettings write errors ignored
- Seen in: Threadfish (checks `s.status()` after `sync()`)
- Symptom: a sandbox or permission problem makes saving fail with no sign of it.
- Fix / rule: check `QSettings::status()` after `sync()` and report it.
- Applies in Soarr: `ServiceManager::persist()` — **fixed** (logs a warning).

## QJSValue stored in QSettings doesn't persist
- Seen in: Threadfish (`fc046e3`: favourites/recent failed to persist)
- Cause: JS objects/arrays passed from QML into a `QVariant` arrive as `QJSValue`, which QSettings can't
  serialise.
- Fix / rule: convert with `QJSValue::toVariant()` before storing or serialising.
- Applies in Soarr: `ApiClient::normalize()` already does this for request bodies; `ServiceManager::save`
  takes a typed `QVariantMap` with flat values — checked. Applies to any future settings API.

## `.local` host names don't resolve on Sailfish OS
- Seen in: Soarr (device test: `nas.local:8989` "not found", browser could open it)
- Symptom: Host not found for `*.local`; `getent`/`curl` on the phone fail too. The browser works
  because Gecko resolves it on its own.
- Cause: Sailfish ships no nss-mdns/avahi (`hosts: files dns`), so getaddrinfo, and with it Qt, can't do
  mDNS. Not a Sailjail issue: it fails outside the sandbox as well.
- Fix / rule: `MdnsResolver` sends a one-shot query to 224.0.0.251:5353 (answered by unicast, so no
  multicast group join), caches the A record for its TTL (10–300 s), and requests are rewritten to the IP
  with the original `Host` header. HTTPS: SNI carries the IP (Qt 5.6 can't override it); a hostname
  mismatch is accepted only if the certificate is valid for the `.local` name. Both `ApiClient` (async)
  and the image NAM (blocking, image thread only) use it. Every new request path must go through
  `MdnsResolver::rewrite()`.
- Limits: IPv4 only; redirects to a `.local` name aren't rewritten. Desktop tests can't use real mDNS
  through a firewall (ufw drops the unicast reply), so tests use `SOARR_MDNS_TARGET` + the mock responder.
- Applies in Soarr: `src/mdnsresolver.*`, `ApiClient::send/qbitLogin`, `NetworkFactory` — **fixed**.
  Tests: `mdns-*`.

---

## C++ / build on the SDK's Qt 5.6

## Missing includes compile on desktop, fail in the SDK
- Seen in: Threadfish (`14d3e4d`: `QQuickItem` for `rootObject()`)
- Cause: newer desktop Qt pulls headers in transitively; Qt 5.6 doesn't.
- Fix / rule: include every Qt class you use, even if desktop compiles without it.
- Applies in Soarr: added `QSslError` (apiclient, networkfactory), `QStringList`/`QDir`/`QStandardPaths`
  (secretstore), `QHash` (servicemanager) — **fixed**. `compile_check.sh` can't catch this.

## Qt ≥ 5.7 APIs and properties
- Seen in: Threadfish (`bf87138` `Text.linkColor` is 5.10; `TextInput.preeditText` 5.7;
  `QNetworkRequest` transfer timeout 5.15)
- Fix / rule: links in `StyledText` are coloured inline (`<a style="color:…">` / `<font color>`);
  timeouts with our own `QTimer` (`ApiClient::prepare` already does). Also no ES6 in QML (no arrow
  functions, `let`, `const`, template strings). See DEVELOPMENT.md for the C++ list.
- Applies in Soarr: checked, none in use.

## Extra libraries drop sailfishapp from PKGCONFIG
- Seen in: Threadfish (`8808d89`)
- Cause: `PKGCONFIG = foo` (assignment) instead of `+=` replaces `sailfishapp`.
- Fix / rule: always `PKGCONFIG += …`.
- Applies in Soarr: no PKGCONFIG yet — rule for later.

## Runtime QML modules not installed on every image
- Seen in: Threadfish (`9210df5`: in-app browser failed without WebView popups/pickers packages)
- Fix / rule: every QML import must come from a package that is on every device or is in `Requires:`.
  For Harbour, stick to the allowed list (Silica, Nemo.Notifications, QtQuick, QtNetwork).
- Applies in Soarr: `Notifier` uses Nemo.Notifications (always installed, Harbour-allowed) — checked.

---

## Text input

## Last typed word is uncommitted pre-edit text
- Seen in: Threadfish (`7ee565d`)
- Symptom: Save/Log in stays greyed out after typing, or the saved value misses its last word.
- Cause: the keyboard holds the last word as pre-edit text, which isn't in `TextField.text` yet.
- Fix / rule: don't disable buttons on `text.length`. Call `Qt.inputMethod.commit()` before reading fields,
  then validate and focus the empty field. Dialogs: `onAcceptBlocked: { Qt.inputMethod.commit(); if (canAccept) accept() }`.
- Applies in Soarr: `ServiceDialog` — **fixed** (`collect()` commits first, accept retry, Test button no
  longer disabled on URL length). Every future form/search field.

---

## Async callbacks and page lifetime

## Callback acts on a page the user already left
- Seen in: Threadfish (`649b956`: sending/purging popped whatever page was on top)
- Symptom: wrong page popped, or `TypeError` on a destroyed page when a slow reply lands.
- Fix / rule: pop only `if (pageStack.currentPage === page)`. In callbacks check the page still exists
  (`typeof page !== "undefined" && page`) and that the answer belongs to the current request.
- Applies in Soarr: `ServiceDialog` test callback, `ServicePage.refresh()` — **fixed**.

## Stale answers overwrite newer ones
- Seen in: Threadfish (`d727bbf`, `8b887e7`, `b330b52`: superseded reloads, mode/listing switches, stale
  instance detection; `b4a8b86`: replies from a previous account)
- Symptom: an older, slower response replaces fresh data, or lands in a list for a different mode/account.
- Fix / rule: a generation counter (`loadGen`) bumped per reload/switch, captured in the callback and
  compared on arrival; also drop answers whose service changed (edited URL/key) meanwhile.
- Applies in Soarr: `DashboardPage` (generation per rebuild), `ServicePage`, `ServiceDialog` (testGen),
  `CoverPage` (drops answers for removed/re-pointed services) — **fixed**. Every future paged list.

## Request floods from polling and lookups
- Seen in: Threadfish (`cb3ec53`, `debe4d1`: two requests per community up front; lookups capped at 6)
- Symptom: with a slow or down server, timer ticks shorter than the timeout pile up requests.
- Fix / rule: skip a poll while that target's previous request is still out; dedupe lookups; cap
  concurrency; look up per-row data when the row comes into view, not all up front.
- Applies in Soarr: `DashboardPage` (15 s tick, 30 s timeout) and `CoverPage` (5 s tick) — **fixed** with a
  per-service `pending` map.

## Page holds a stale copy of an edited or removed item
- Seen in: Threadfish (`bf87138`: removing the active account; `fe9a3a8`: login state changed after start)
- Symptom: after editing a service from its page, the page keeps showing and calling the old URL/key; after
  removal it keeps a dead service.
- Fix / rule: pages that hold a copy listen for the model's change signal, refresh their copy, and close
  themselves if the item is gone.
- Applies in Soarr: `ServicePage` — **fixed** (`Connections` on `Services`). Every future service page.

## Aggregates keep entries for removed items
- Seen in: Soarr (found during this review; same class as Threadfish's "kept seen ids" in `cb3ec53`)
- Symptom: the cover total kept a deleted downloader's last speed forever.
- Fix / rule: rebuild aggregate maps from the current list instead of only adding to them; reset dedupe /
  "seen" state on refresh.
- Applies in Soarr: `CoverPage.prune()` — **fixed**.

## Paging that never ends
- Seen in: Threadfish (`cb3ec53`: stop when the server cursor doesn't move; at most 5 filtered-out retries)
- Fix / rule: stop paging when `nextPage`/offset doesn't change or a page is empty; cap automatic retries.
- Applies in Soarr: WantedPage, HistoryPage — **checked**: `Arr.hasMore` stops on a short page or when
  `totalRecords` is reached. Queue loads one page of 100. Phase 3 history lists: same rule.

---

## QML / Silica

## Silica clears effective visibility on covered pages
- Seen in: Threadfish (`9210df5`)
- Symptom: images and text unload on a page when another page is pushed on top, and reload on return.
- Cause: bindings conditioned on `visible` of an ancestor; Silica hides covered pages.
- Fix / rule: bind on your own condition (e.g. `loaded && url !== ""`), never on inherited visibility.
- Applies in Soarr: checked (`ServicePage` uses its own condition). Watch in poster/list pages.

## Per-row ContextMenu created up front
- Seen in: Threadfish (`8e988d8`)
- Fix / rule: `menu: Component { ContextMenu { … } }` so it's created when opened. Optional row parts in
  `Loader`s.
- Applies in Soarr: `DashboardPage` delegate — **fixed**. Every future list delegate.

## Delegate id `item` clashes with `Loader.item`
- Seen in: Threadfish (`8e988d8`: CommentItem root id)
- Fix / rule: don't name ids `item`, `model`, `parent`, `data`. Use `row`, `delegateRoot`, …
- Applies in Soarr: `DashboardPage` delegate was `id: item` — **fixed** (`row`).

## Loader rows stuck at zero height
- Seen in: Threadfish (`fc046e3`: comment rows after collapse)
- Cause: Loader height not bound to its item (or bound to `item.height` while `item` is null).
- Fix / rule: `height: active && item ? item.implicitHeight : 0`; set `contentHeight` from it.
- Applies in Soarr: no Loaders yet — rule for later.

## Tap on a button inside a swipeable/clickable row also triggers the row
- Seen in: Threadfish (`fc046e3`, `9210df5`)
- Fix / rule: inner MouseAreas/buttons must accept the event; don't put actionable controls under a
  row-wide MouseArea without `preventStealing`/accepting.
- Applies in Soarr: none yet (queue rows with pause/resume buttons will) — rule for later.

## Sizes assigned once before the page has its size
- Seen in: Threadfish (`da54d27`: image viewer off-centre, tap area too small)
- Cause: `contentWidth = width` in `Component.onCompleted` runs before the page is laid out and on
  orientation change never runs again.
- Fix / rule: sizes are bindings, not one-off assignments.
- Applies in Soarr: checked — rule for poster viewer / detail pages.

## Images: decode cost and formats
- Seen in: Threadfish (`d727bbf`, `9210df5`)
- Fix / rule: `AnimatedImage` only for GIFs; stills get `sourceSize` near display size and
  `asynchronous: true`; WebP needs a plugin on older images. Disk cache via the NAM factory.
- Applies in Soarr: `PosterImage` — **checked** (`asynchronous`, `sourceSize.width` = display width).
  Disk cache in `NetworkFactory` still open (phase 4).

## Immediate page transitions for full-screen viewers
- Seen in: Threadfish (`da54d27`)
- Fix / rule: `pageStack.push(page, props, PageStackAction.Immediate)` for viewers that should open
  instantly. Not a bug, a UX note.
- Applies in Soarr: rule for later.

---

## Tests

## `pkill -x harbour-soarr` doesn't stop the app on the device
- Seen in: Soarr (2026-12-04: after every install the old instance kept running old code)
- Cause: launched through invoker/booster, the process name isn't `harbour-soarr` (only its args are),
  so `pkill -x` matches nothing. `pkill -f harbour-soarr` is worse: it also matches the ssh command line.
- Fix / rule: `pkill -f "^/usr/bin/harbour-soarr$"`, then check `ps -eo args | grep -c "^/usr/bin/harbour-soarr$"`
  is 0. After installing, a running Soarr must be restarted before testing.
- Applies in Soarr: device install procedure (memory / test notes).

## Links from other apps need D-Bus, not the command line
- Seen in: Soarr (magnet links, 2026-12-04)
- Cause: in Sailjail a URL on the command line isn't a reliable route, and a running app never sees a
  second launch's arguments.
- The system link handler (libcontentaction, used by the browser) does **not** call
  org.freedesktop.Application.Open. Without `X-Maemo-*` keys it runs `Exec` with the URL; Sailjail
  refuses that, so the tap does nothing. Triggering that path from ssh (`lca-tool --triggerdefault`)
  even restarted the whole user session (lipstick) once: don't use it for testing.
- Fix / rule: [Desktop Entry]: `MimeType=x-scheme-handler/magnet;`, `X-DBusActivatable=true`,
  `X-Maemo-Service=harbour-soarr.harbour-soarr`, `X-Maemo-Object-Path=/harbour_soarr/harbour_soarr`,
  `X-Maemo-Method=harbour.soarr.openUrl`; [X-Sailjail]: `ExecDBus=harbour-soarr` (Sailjail generates the
  .service file in /run/user/*/dbus-1/services and lets the app own `OrganizationName.ApplicationName`).
  The app exports `harbour.soarr.openUrl(as)` / `openUrl(s)` and `org.freedesktop.Application`.
  Test with `gdbus call --session --dest harbour-soarr.harbour-soarr --object-path /harbour_soarr/harbour_soarr --method harbour.soarr.openUrl "['magnet:?xt=urn:btih:…']"`
  (cold start and running instance verified on the device); `lca-tool --scheme --print <magnet>` must
  print `harbour-soarr`.
- Applies in Soarr: `src/appservice.*`, `src/linkhandler.*`, `harbour-soarr.qml` (openLinks). Don't rename
  OrganizationName/ApplicationName: the bus name, object path and config dir all hang on them.

## Test output goes to journald, tests "fail" with no output
- Seen in: Soarr (found in this session)
- Symptom: `run_api_tests.sh` reported every case as `got nothing` although the binary ran fine.
- Cause: Qt built with journald support logs there when stderr is not a tty (output redirected to a file).
- Fix / rule: run test binaries with `QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_TO_CONSOLE=1`. Build errors are
  printed, not discarded.
- Applies in Soarr: `tests/run_api_tests.sh` — **fixed**.

## Qt-internal "QNetworkReplyImplPrivate::error: Internal problem" in the page test
- Seen in: Soarr (2026-12-04, about 1 run in 5, in the "service gone while its pages are open" step)
- Cause: Qt's image loader cancelling replies that are already failing (mock serves no images) while the
  pages are destroyed. Not app code; no effect besides the warning. Not caused by an unresolvable host:
  it stayed after pointing the mock poster URLs at the mock.
- Fix / rule: `page_harness.cpp` ignores this one message. Don't widen it to other network warnings.
- Applies in Soarr: tests only.

## QML warnings must fail the run
- Seen in: Threadfish (harness fails on any QML warning, `TypeError` or `EXPECT FAILED`)
- Fix / rule: the test script greps for `TypeError`, `ReferenceError`, `callback error` and `file.qml:N`
  warnings and fails.
- Applies in Soarr: `tests/run_api_tests.sh` — **fixed** (`qml-warnings` check).

---

## JavaScript ASI: a line starting with "(" continues the previous line
- Seen in: Soarr (DashboardPage refresh, caught by the page test)
- Symptom: `TypeError: true is not a function`; Dashboard rows stayed on "Connecting…".
- Cause: `pending[sid] = true` followed by `(function(…) {…})(…)` on the next line parses as
  `true(function…)`. No semicolon insertion happens before `(` or `[`.
- Fix / rule: end the previous statement with `;` (or avoid IIFEs) whenever a line starts with `(` or `[`.
  `qmllint` doesn't catch it; the page test does.
- Applies in Soarr: `DashboardPage.refresh()` — **fixed**; regression step in `page_steps.js`.

## A Page property named `status` hides PageStatus
- Seen in: Soarr (NzbgetPage draft: `property var status` for NZBGet's status(); caught in review)
- Cause: `Page.status` is the page's PageStatus. Redeclaring it breaks every
  `page.status === PageStatus.Active` check (poll timers, reload on return).
- Fix / rule: never declare `status`, `orientation`, `allowedOrientations`, `canNavigateForward`… on a
  Page; name server state `srv`, `serverStatus`.
- Applies in Soarr: NzbgetPage (`srv`) — fixed before it shipped.

## Delegate property names that shadow Item properties
- Seen in: Soarr (SeasonPage: `property string state` in a delegate)
- Cause: `state`, `data`, `children`, `parent`, `enabled`, `visible`… are Item properties; redeclaring
  one changes Item behaviour (`state` drives States) or fails.
- Fix / rule: prefix delegate-local properties (`epState`, `rowData`).
- Applies in Soarr: SeasonPage — **fixed**.

## `modelData` from a JS array model is a copy
- Seen in: Soarr (AddMediaPage: marking an added result by identity never matched)
- Cause: a JS array given to a view is converted to a QVariantList; `modelData` objects are new copies,
  so `r === modelData` is false.
- Fix / rule: compare by an id (`id`, `guid`, `tvdbId`/`tmdbId`), never by object identity.
- Applies in Soarr: AddMediaPage — **fixed**; ReleasesPage uses `guid`.

## Reload while a paged load is in flight got stuck
- Seen in: Soarr (Wanted/History, found while writing them)
- Cause: a `loading` guard plus a generation bump: the stale answer is dropped before it resets
  `loading`, so later loads never start.
- Fix / rule: reset `loading` when bumping the generation.
- Applies in Soarr: WantedPage, HistoryPage — **fixed**.

## Text padding properties are newer than they look
- Seen in: Soarr (ArrHomePage, `bottomPadding` on a Label)
- Fix / rule: don't use `Text.padding/topPadding/bottomPadding`; space items with Column `spacing` or
  spacer Items. Not worth the risk on the device's Qt.
- Applies in Soarr: removed.

## Posters missing when the server requires login
- Seen in: Soarr (Radarr posters blank on the device; Sonarr fine)
- Symptom: images don't load; no error in the UI.
- Cause: with "Authentication required: Enabled" (forms login, also for local addresses),
  `/MediaCover/…` answers 302 to `/login` and ignores `apikey=`. Sonarr had
  "disabled for local addresses", so the same URL worked there.
- Fix / rule: load *arr images through `/api/v3/mediacover/…` with the API key (`Arr.poster`).
- Applies in Soarr: `Arr.poster` — **fixed**; test `arr poster`.

## Camera cutout covers content at the top of the screen
- Seen in: Soarr (library filters on Dos's phone)
- Symptom: a ComboBox's inline menu opened at the top of the screen, under the camera cutout; with
  more items (Sonarr's 7 filters) ComboBox opened a page instead, so the same control looked different.
- Rule: nothing at y = 0. Every page starts with a `PageHeader` (Silica leaves room for the cutout,
  as do PullDownMenu items); no custom top bars or overlays. Pick values with `ChoiceButton` →
  `OptionPage` (a page with a PageHeader, always), not `ComboBox`.
- Applies in Soarr: MediaListPage, MediaOptionsDialog, ServiceDialog — **fixed**: no ComboBox left
  (`grep -rn ComboBox qml` should only find comments).

## Keyboard closes after every keystroke in a search field inside a view header
- Seen in: Soarr (library search on the device; desktop Qt 5.15 didn't show it)
- Cause: filtering assigned a new JS array as the view's model on every keystroke. Qt 5.6 views rebuild
  their header on a model reset and can move focus to the current item, so the SearchField lost focus.
- Fix / rule: keep one `ListModel` (indexes into the filtered array) and update its rows; `currentIndex: -1`;
  the field restores its text on creation and takes focus back after an update.
- Applies in Soarr: MediaListPage — **fixed**, regression step in `page_steps.js`. AddMediaPage only
  updates after a 700 ms pause; give it the same treatment if Dos sees it there.
  Same cause for controls you drag: the "Max size" Slider in the ReleasesPage header only filters when
  the finger lifts (`onDownChanged`), otherwise the header (and the slider being dragged) would be rebuilt
  mid-drag.

## Polling that replaces the model kills remorse timers and open menus
- Seen in: Soarr (Radarr queue: "Remove" did nothing, no error)
- Cause: the queue refreshes every 5 s by assigning a new array as the model. That destroys every
  delegate, including one running `remorseAction` (~5 s), so the action never fires; an open
  ContextMenu also vanishes.
- Fix / rule: on polled pages keep a `ListModel` of ids and sync it in place (remove/move/insert);
  delegates read their data from an id map. Never reassign the model on a timer.
  `ListModel.setProperty` (Dashboard) is fine too.
- Applies in Soarr: QueuePage — **fixed**, step "queue row survives a refresh". NzbgetPage,
  NzbgetHistoryPage, TorrentPage (was QbittorrentPage) use `js/Rows.js` (`Rows.sync`) from the start; their page steps
  delete through the row menu with a refresh during the countdown.

## Remorse callback from a ContextMenu loses its context (`page` is undefined)
- Seen in: Soarr (Radarr queue "Remove": journal showed `TypeError: Cannot call method 'remove' of undefined`)
- Cause: `menu: Component { ContextMenu { MenuItem { onClicked: row.remorseAction(…, function() { page.remove(rid) }) } } }`.
  Silica destroys the menu when it closes; the callback runs ~5 s later and, on Qt 5.6, ids and roles
  from the menu's context (`page`, `row`, `rid`, `modelData`) are undefined. Desktop Qt 5.15 still resolves
  them, so the page test can't reproduce it.
- Fix / rule: capture into locals at click time: `var p = page, id = rid; row.remorseAction(t, function() { p.remove(id) })`.
  `run_page_tests.sh` greps for remorse callbacks that use those names and fails.
- Applies in Soarr: QueuePage — **fixed**; DashboardPage already captured `id` and uses the global `Services`.

## Found in Soarr before the Threadfish review

## '+' in passwords/forms decoded as space
- Seen in: Soarr (found during design)
- Cause: `QUrlQuery::toString()` does not encode `+`
- Fix / rule: form bodies go through `formEncode()` in `apiclient.cpp` (`QUrl::toPercentEncoding`)
- Applies in Soarr: `ApiClient` qBit login + forms (covered by `tests/run_api_tests.sh`)

## Binding not updating after mutating a JS object
- Seen in: Soarr (found during design)
- Cause: QML doesn't see in-place changes to `property var` objects/arrays
- Fix / rule: assign a new copy (in-place is fine only for bookkeeping that nothing binds to, like the
  `pending` maps)
- Applies in Soarr: `CoverPage.speeds` — fixed

## Links from Android apps (AppSupport) don't reach Sailfish apps by scheme
- Symptom: a magnet link opens Soarr from the native browser, but tapping it in Android Firefox does nothing
  (or opens another Android app: with nzb360 installed, its black UploadTorrentLauncher screen).
- Cause: Android resolves the link inside AppSupport first. Native apps are only reachable through Jolla's
  stub APKs (`com.jolla.nativeapp.email|messages|browser|…`, each with intent filters for its schemes),
  which call the Sailfish side using the `NativeCalls=` table
  (/opt/appsupport/etc/appsupport.conf.d/10-hybris.conf, `scheme;service;path;interface;method`; `*` → native
  browser). No stub claims `magnet:`, so Firefox finds no handler. A `NativeCalls=magnet;…` line alone
  changes nothing (tried 2026-12-06).
- Fix, both parts needed (verified 2026-12-06 with Firefox, magnet and .torrent):
  `android/linkhelper` claims `magnet:` + `application/x-bittorrent` and forwards to the browser stub by
  explicit component (the stub accepts any URL); and `android/linkhelper/30-soarr.conf`
  (`NativeCalls=magnet;harbour-soarr.harbour-soarr;/harbour_soarr/harbour_soarr;harbour.soarr;openUrl`) in
  /etc/appsupport.conf.d + AppSupport restart. Without the conf the stub's `*` entry sends the link to the
  native browser's D-Bus openUrl, which drops magnet links (it doesn't pass them to the link handler).
- Debugging: Android's log is separate from the journal:
  `devel-su lxc-attach -P /tmp/appsupport -n defaultuser -- /system/bin/logcat -d`; which app claims a link:
  `… /system/bin/cmd package query-activities --brief -a android.intent.action.VIEW -d 'magnet:?xt=x'`.
  Install an APK: `cat x.apk | devel-su lxc-attach -P /tmp/appsupport -n defaultuser -- /system/bin/pm install -r -S <size>`
  (`apkd-install` refuses from ssh).
- Phone tooling: busybox grep has no `--line-buffered`; busybox ps has no `etime`; no `strings`
  (copy binaries to the desktop).

## A magnet link loses the private flag
- Symptom (would be): a private-tracker torrent added from a converted magnet link gets announced on DHT/PEX,
  which private trackers punish.
- Rule: `.torrent` files are uploaded as files (multipart `torrents`), also when they come from Android: the
  helper embeds the file in the link (`x.soarr.torrent`) instead of only converting it. Too large to embed
  and private → the helper refuses with a toast instead of sending a plain magnet link.

## An Android intent carries about 1 MB
- Symptom (would be): a large file passed in a link from the Android helper fails (TransactionTooLarge) and
  nothing opens. NZBs of big releases are 10–20 MB (one XML entry per ~700 KB article), still >1 MB zipped.
- Rule: the helper embeds files only up to 512 KB (torrent) / ~700 KB compressed (NZB); larger ones go by their
  shared-storage path (`x.soarr.android`), which Soarr maps to `~/android_storage` and reads itself. Soarr
  only accepts paths under /storage/emulated/0/ without `..`, ending in .torrent / .nzb.

---

## mDNS and a VPN default route
- Seen in: Soarr (device: WireGuard `wg0` on, still on home Wi-Fi: "nas.local not found")
- Symptom: `.local` names stop resolving as soon as a full-tunnel VPN is on, even at home.
- Cause: a query to 224.0.0.251 follows the default route, which is now the tunnel (a /32 without MULTICAST),
  so it never reaches the LAN. Away from home mDNS can't work at all: it doesn't cross a tunnel.
- Fix / rule: `MdnsResolver` sends the query on every up, multicast-capable IPv4 interface
  (`setMulticastInterface`). Away from home: the per-service outside address (ARCHITECTURE "Home and outside
  address"). Don't fall back to the remembered LAN IP: with a full tunnel that doesn't route the home LAN it is a
  black hole (requests hang until their timeout). The remembered IP is only used while a network the phone is
  on contains it, and it is forgotten when it refuses.
- Applies in Soarr: `src/mdnsresolver.*`, `ApiClient::route()`, `ServiceManager::outsideBase()` — **fixed**.
  Tests: `mdns *`, `away *`, `home ip`.

---

## Deciding "home or away" from address ranges
- Seen in: Soarr (design review, before release)
- Symptom (would be): a server on another home VLAN/subnet treated as away; a VPN that routes the home LAN
  sent to the outside address needlessly.
- Rule: decide by reachability (short connect to the home address), not by "private range not on my subnet".
  The subnet test is only a shortcut to skip the check when it clearly is home.

## Opening a page from an OptionPage's `picked` gets it closed again

- Symptom: two servers of one kind (e.g. two qBittorrents), open a magnet link, pick one: the add dialog
  flashes and is gone (or the wrong page closes).
- Cause: `OptionPage` emits `picked` and then calls `pageStack.pop()`. A handler that pushes a page from
  `picked` pushes it on top of the picker, and that pop then removes the new page instead of the picker.
  Pushing from `onCurrentPageChanged` while the stack is changing also gave binding loops on `currentPage`.
- Fix: remember the choice (`app.pendingAdd`) and act once the picker is gone and the stack is idle
  (`pageStack.busy` / `currentPage` changes, checked from a 1 ms Timer).
- Where: `qml/harbour-soarr.qml` `handOver`. Pickers whose handler only sets a value (speed limit, start page)
  are fine.

## `parent` inside a BackgroundItem / ListItem is not the item

- Symptom: a selected tab, a highlight or a custom flag never shows on the device (Movies | Series in
  Discover looked the same whichever was selected); desktop tests passed.
- Cause: Silica puts the children of a `BackgroundItem` (and `ListItem`) into an inner content item.
  `parent.highlighted`, `parent.current` or any own property read through `parent` is undefined there.
  `parent.width` happens to work, which hides the problem.
- Fix: give the item an `id` and use that (`kindButton.current`). The test stub `BackgroundItem.qml` now
  reparents the same way, so `parent.<property>` gives "Unable to assign [undefined]" and fails the page test.
- Where: DiscoverPage (Movies | Series), TmdbPersonPage (filter, biography), TmdbDetailPage (trailers, cast).

## A remorse callback from a context menu must not use names from the menu

- Symptom: Delete on a service (overview row menu): the countdown runs, the service stays.
- Cause: the `ContextMenu` is created from a Component when opened and destroyed when it closes. The remorse
  callback runs seconds later; names it looks up through the menu's context (`Services`, model roles) no longer
  resolve there, and nothing is reported. The desktop stub destroys the menu later than Silica, so the page test
  passed anyway.
- Fix: capture the page and the values before starting the countdown and call a page function
  (`var p = page, id = sid; row.remorseDelete(function() { p.removeService(id) })`), as the downloader and
  queue pages already did.
- Where: DashboardPage (fixed 2026-12-07); every `remorseAction`/`remorseDelete` started from a menu.


## A network callback into a destroyed Repeater delegate fails with "invalid context"

- Symptom: `QQmlVMEMetaObject: Internal error - attempted to evaluate a function in an invalid context` and
  `Property 'alive' of object … is not a function` when a reply arrives.
- Cause: the delegate (a Discover row, a tile) was destroyed while its request was running (the Repeater's model
  changed: genres picked, Music switched off, the Lidarr library arriving). The usual
  `typeof page !== "undefined" && page && gen === page.generation` guard calls into the dead object, which
  itself fails; `try/catch` doesn't help.
- Fix: before the request, take a plain JS object owned by the item (`property var life: ({ dead: false, gen: 0 })`,
  `Component.onDestruction: life.dead = true`) into a local and check only that in the callback, before touching
  the item. Also: don't rebuild a Repeater's model when only one row needs new data (the "similar" row reloads
  itself once the library is there, `needsLibrary`).
- Where: DiscoverRow (rows and tiles, fixed 2026-12-09). Any delegate that starts its own requests.

## NZBGet's delete does nothing for a download in post-processing, and refusals come back as `false`

- Symptom: Delete on an NZBGet download says "Deleted", and the download is still there.
- Cause: the download was in post-processing (unpacking, repair, a script). NZBGet answers `GroupDelete` for it
  with `true` and leaves it running; only `PostDelete` cancels a post-job. Also: `editqueue` reports a refusal as
  `false` with HTTP 200 and no text, which Soarr counted as success.
- Fix: `Nzbget.remove` looks the download up first (`listgroups`) and sends `PostDelete` when its status is a
  post-processing one, else `GroupDelete` (and `PostDelete` after all if that is refused); `Nzbget.edit` turns
  `false` into an error ("NZBGet refused this"). Checked on a real NZBGet 26.3 with a download held in
  post-processing by a slow script.
- Where: Nzbget.js (fixed 2026-12-10). The same goes for any API that reports failure in the body with HTTP 200
  (check SABnzbd's `status: false` too).


## A callback that reads a page property after the page was popped stops halfway

- Symptom: a movie deleted (or added, or a release grabbed) and the page left before the answer: no "Deleted"
  toast, and the item stays in the library list until the next full reload.
- Cause: the callback used `service` / `page.service` after the server answered; with the page gone that name
  no longer resolves, the callback throws there, and the store update after it never runs.
- Fix: take everything the callback needs into locals before the request (`var svc = service`) and use only
  those for the app-wide work (`app.store.touched(svc)`, `putItem(svc.id, …)`); touch the page only after an
  `alive()` check.
- Where: Series/MovieDetailPage remove, AddMediaPage add, QueuePage remove, ReleasesPage grab (fixed
  2026-12-10). Every page action whose answer updates `app.store`.


## One shared callback list: a waiter that throws drops the rest

- Symptom: the busy indicator after tapping a Discover music tile spins forever; tile pictures stop loading.
- Cause: Music.lookup shares one Lidarr lookup between everyone waiting for it and called the waiters in a loop,
  then started the next queued lookup. A waiter from a destroyed tile threw ("invalid context"), which ended
  the loop and skipped the queue.
- Fix: each waiter in its own `try/catch`, the queue started in `finally`; the tile's wrapper checks its row's
  `life` object too.
- Where: Music.js lookup (fixed 2026-12-10). Any shared queue or waiter list.


## Retries that share one flag block each other

- Symptom: the first qBittorrent request after leaving home fails with "Unauthorized"; the next one works.
- Cause: the retry to the outside address and the qBittorrent re-login used the same `retried` flag. The rerouted
  request reached the outside host without a session cookie (403), and the login was skipped because the
  request counted as retried already.
- Fix: one bit per kind of retry (`Rerouted`, `LoggedIn`); each happens at most once, independently.
- Where: ApiClient::send / handleFinished (fixed 2026-12-10).


## Locals in main() are destroyed before the view that uses them

- Symptom: a possible crash on exit (QML still evaluating bindings or timers on `Services` / `Api`).
- Cause: `ServiceManager`, `ApiClient` and `LinkHandler` are locals declared after the `QQuickView`, so C++ destroys
  them first while the view's QML can still reach them as context properties.
- Fix: `view.reset()` after `app->exec()`, before returning.
- Where: main.cpp (fixed 2026-12-10).


## A page's copy of a service goes stale when the service is edited

- Symptom: after Edit server moved a NAS to a new address, Discover still searched and added on the old one, and
  the library of that server could show a spinner for the rest of the session.
- Cause: `Services.get(id)` in a binding only re-runs when the id changes; editing keeps the id. The store then got
  the old copy, dropped the answer as "re-pointed" and left `loading: true`, so every later load was skipped.
- Fix: bindings that hold a service also read `Services.services`; `ArrStore.loadLibrary` takes the current
  service by id and clears `loading` when it drops an answer.
- Where: DiscoverPage, ArrStore (fixed 2026-12-10).


## Switching networks (Wi-Fi → mobile data + VPN) left Soarr not working until a restart

- Symptom: Dos left home Wi-Fi with the VPN on: requests kept failing; only restarting Soarr helped.
- Cause: nothing reacted to a network change. Qt 5.6's QNetworkAccessManager ties itself to the network that was up
  at the first request and can stay "not accessible" when it goes; kept-alive connections and looked-up names
  pointed at the old network; and home/away answers from the old network (up to 60 s "home") were still used.
- Fix: detect the change from the interface addresses before each request; then a fresh manager, all home/away
  and mDNS answers forgotten, requests still out aborted and sent again once, old checks ignored. A
  "network session failed" error also gets a fresh manager and one retry; a "not accessible" without a change
  only switches access back on (no aborts). The image loader drops its connections and switches access back on.
- Where: ApiClient::followNetwork, MdnsResolver::networkGeneration, NetworkFactory (fixed 2026-12-10). Test:
  "network change" in api_test.qml. Confirmed on the phone by Dos (Wi-Fi → outside network). Only requests that
  read are repeated; a change (add, grab, delete) cut off by the switch is reported ("check whether it went
  through"), never sent twice. mDNS answers and home checks from the old network are ignored. Threadfish uses the
  same Qt and likely has the same problem.


## A new version in the .pro didn't reach the About page

- Symptom: after the bump to 0.3.1 the package was 0.3.1, but About still said 0.3.0.
- Cause: the version reaches the code as a define (`APP_VERSION`); make doesn't rebuild an object when only a
  define changed, so the old `main.o` was linked again. Same for the built-in TMDB key (`tmdb.key`).
- Fix: `main.o` depends on `harbour-soarr.pro` and `servicemanager.o` on `tmdb.key` (QMAKE_EXTRA_TARGETS).
  Check About after a version bump.
- Where: harbour-soarr.pro (fixed 2026-12-10).


## Logging in to qBittorrent without a username can get the phone banned

- Symptom: right after Add server, qBittorrent answers "IP banned" before its login was even entered.
- Cause: Add server saves all services at once; every save makes the overview poll every row, and each
  qBittorrent poll (403) triggered a login with an empty username. qBittorrent bans after 5 failures (1 h).
- Fix: no login attempt while the username is empty; "qBittorrent needs a username and password" instead.
  (A qBittorrent that skips logins for the local network never answers 403, so it still works without one.)
  A wrong password: one login at a time per service (the other requests wait for it), and after a refused login
  no new attempt with the same login for 10 minutes; a changed username/password tries at once.
- Where: ApiClient::handleFinished, qbitLoginShared (fixed 2026-12-10). Any service that counts failed logins.


## Qt's redirect following takes the API key to any host

- Symptom: none visible; a reverse proxy answering 302 to another host (an SSO page) got the API key and the
  Basic-auth password, and Soarr connected to a host the user never set up.
- Cause: `FollowRedirectsAttribute` in Qt 5.6 follows any redirect and copies the raw headers (`X-Api-Key`,
  `Authorization`, the rewritten `Host`).
- Fix: no automatic following; handleFinished follows a redirect only on the same server (by name or its mDNS IP;
  http → https allowed, never back), at most 3 times, and only for requests without a body. Otherwise:
  "The server sends Soarr on to …: enter that address in the service instead". Test: "redirects".
- Where: ApiClient (fixed 2026-12-10), also for TMDB and ListenBrainz (same host only).


## A timeout is not "never arrived"

- Symptom: a delete through a slow home address could be sent again to the outside address (twice on the server,
  or an error although it worked).
- Cause: the reroute to the outside address treated timeouts and dropped networks like a refused connection.
- Fix: refused / host not found / no session: rerouted as before. Timeouts and dropped networks: rerouted only
  for requests that just read (`safeToRepeat`); a change reports the error.
  The same for the retry that forgets a remembered `.local` address.
- Where: ApiClient::handleFinished (fixed 2026-12-10).


## An answer of the wrong shape left a row at "Connecting…" for good

- Symptom: a downloader behind a proxy login page (HTTP 200, HTML) stayed "Connecting…" on the overview and was
  never polled again; on Downloads it never loaded again.
- Cause: the summary read `d.queue.kbpersec` etc. without a check; the throw skipped the callback, and the page
  kept the service marked as in flight.
- Fix: `Logic.summary` and `Downloads.load` check the shape and always answer exactly once ("Unexpected answer
  (is this address the service's own?)"); a non-JSON answer is an error before any field is read. Test: "odd
  answers".
- Where: Logic.js, Downloads.js (fixed 2026-12-10). Any callback that reads fields of a server answer.

## Embedded WebView: the "Save this password?" prompt crashes the app

- Symptom: logging in to a site in Soarr's WebView (Home Assistant) crashes Soarr (exit 139, segfault) as soon as the
  engine's "Save this password?" prompt is answered, whatever the button. Same inside and outside the sandbox; the
  Sailfish browser itself is fine.
- Cause: Gecko's login manager offers to save the password; an embedded `Sailfish.WebView` has no password storage set
  up, and answering the prompt crashes it.
- Fix: `WebEngineSettings.setPreference("signon.rememberSignons", false)` (and `signon.autofillForms`) before the
  WebView loads (`pages/web/WebServicePage.qml`). Logins are kept through cookies ("Remember logins"), not passwords.
- Found with: Soarr started outside the sandbox over SSH with `EMBED_CONSOLE=1` (needs `devel-su -p` for the display
  and `QT_IM_MODULE=Maliit` for the keyboard); the engine console showed `promptToSavePassword` right before the crash.
- Applies to: every use of the WebView in Soarr.

## `padding` properties need a newer QtQuick import than 2.0

- Symptom: a page or component doesn't load at all ("Type … unavailable … "Column.bottomPadding" is not available in
  QtQuick 2.0"); on the device that means a blank page or a missing overview.
- Cause: `topPadding`/`bottomPadding`/`padding` on Column/Row/Text came with QtQuick 2.6; Soarr imports QtQuick 2.0.
  `qmllint` (syntax only) doesn't notice; the page test does.
- Fix: spacer `Item`s, or `height: implicitHeight + …` on a Label.
- Applies to: all QML in Soarr (found in `components/ServerPanel.qml`).

## Desktop Qt hides a missing `#include` that the Sailfish build needs

- Symptom: `tests/compile_check.sh` builds, but `sfdk build` stops with "has initializer but incomplete type"
  (here `QRegularExpression` in `src/apiclient.cpp`, for Wake-on-LAN).
- Cause: newer desktop Qt headers pull in other headers along the way; Sailfish's Qt 5.6 doesn't, so a class used
  without its own `#include` is only declared there.
- Fix: include every Qt class a file uses itself; and always run the real `sfdk build` before calling a change done.
- Applies to: all C++ in Soarr.

## Qt's network error text contains the address, with SABnzbd's API key

- Symptom: a failed request (server error, dropped connection) shows "Error transferring
  http://nas:8080/api?apikey=…&mode=queue - server replied: …" in a placeholder or message; a screenshot for support
  shows the API key.
- Cause: `QNetworkReply::errorString()` names the full URL; SABnzbd takes its key in the query.
- Fix: `safeError()` in `src/apiclient.cpp` drops the query and any login in an address before an error is shown;
  "Copy log" scrubs the same (`LogBuffer::scrub`). Test: "no key in errors" in `run_api_tests.sh`.
- Applies to: every error text that comes from Qt's network layer.

## A page property named like one every QML Item has (`data`, `states`)

- Symptom: the property never takes the value it is given; bindings on it are `undefined` ("Cannot read property
  'length' of undefined"). Found in the Proxmox page (`property var data`).
- Cause: `data` (an Item's children) and `states` (its visual states) already exist on every Item; a page property
  with that name clashes with them.
- Fix: other names (`res`, `chaptarrStates`); the page test fails on the warnings it causes.
- Applies to: every page and component.

## A service's own error text is in a field Soarr doesn't read (FastAPI's `detail`)

- Symptom: an action fails with only a generic "HTTP 409" / "HTTP 500", although the server said why. Found with
  Tankarr: "Import refused: OCR could not confirm the pages are English…" never reached the screen.
- Cause: `extractError` knew `message`, `error`, `errorMessage` and `title`; FastAPI servers answer
  `{"detail": "…"}`, and on invalid input (422) `{"detail": [{"loc": […], "msg": "…"}]}`.
- Fix: `extractError` reads `detail` as text and as a list (its first `msg`). Where the server's text says less than
  Soarr's own (Tankarr's 401 "Not authenticated"), Soarr's text stays. Test: `errors=` in the "tankarr" API case.
- Applies to: every new service type: check what its errors look like (a wrong key, invalid input, a refused action)
  before relying on the fallback.
