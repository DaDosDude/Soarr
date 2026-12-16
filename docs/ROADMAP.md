# Roadmap

Priority (Dos, 2026-12-03): **Sonarr, Radarr, NZBGet, qBittorrent**; SABnzbd pages since 2026-12-07 (forum
request), Lidarr since 2026-12-09. Prowlarr and Bazarr: pages since 2026-12-14 (Dos, 2026-12-12: "should get some love").

## Dos's wish list (Notes app, 2026-12-06)
Recorded, not planned yet. Dos: "first get the basics to work". Where an item fits an existing
phase it says so.

**Server settings, streamlined** (fits before or with Phase 4):
- [x] Enter the server address once, then tick the services that run on it (default ports filled in): overview
  pull-down "Add server" (2026-12-07); then each new service's dialog in turn for its API key or login.
- [x] Per service an "Open web UI" button in its dialog (on the page with the API key), plus "Paste API key"
  while the clipboard holds one; where the key is, under the field.
- [x] Per service: override the address and the port (its own dialog; Add server only fills them in).
- [x] Optional second address for outside the home (WAN / VPS / VPN name): "Outside address" per service;
  home first (2 s), then outside. See ARCHITECTURE "Home and outside address".
- [x] `nas.local` over the VPN (WireGuard via the VPS): falls back to the outside address (`nas.internal`).

**Wants, later phases:**
- [x] Several "Other web page" entries per server, each with its name and port (Dos, 2026-12-14; built 2026-12-16 for
  0.5.1): "Add a web page" in Add/Edit server.
- [x] A managed service's web interface inside Soarr (Dos, 2026-12-15; built 2026-12-16 for 0.5.1): one setting for
  all of them (Dos: in Settings and at first start), "Open web interfaces in" Browser or Soarr, with "Remember logins";
  per service it can differ (Edit service: "As in Settings" by default, Browser or Soarr).
- [x] "Recently downloaded" on Discover (Dos, 2026-12-13; built 2026-12-14): the first row of each tab is what the
  tab's own server (Radarr, Sonarr, Lidarr, Chaptarr) imported lately, from its history like the cover; a tap opens the
  library page (an album its artist, a book its author); hidden when empty. No outside service.
- [x] Server information (Dos, 2026-12-11/14; nzb360's Server page as the example): a bar at the bottom of the
  overview (the fullest disk's free space, number of issues); a tap opens it upwards: disk space per disk (the *arrs'
  folders merged by disk, the downloaders' download disks), the *arrs' and Prowlarr's health messages, and the GB
  downloaded per day over two weeks per downloader (NZBGet, SABnzbd, qBittorrent). Every 5 minutes while open.
- [x] Service icons in front of the names (own icons, bundled; no fetching) (2026-12-14): dashboard-icons by Homarr
  Labs (Apache-2.0, license next to them, credited on About and in the README), 128 px, on the overview, in the type
  picker, in Add server and in each service page's header (`components/ServiceIcon.qml`).
- [ ] nzb360-style home: Movies and Series tabs with popular titles, add to Radarr/Sonarr in one tap.
  Overlaps Phase 4 "Popular / discover". Privacy rule: lists come through Dos's own Radarr/Sonarr (import
  lists, e.g. an IMDb list configured there), never from IMDb/TMDB directly on the phone.
- [x] Home as swipeable screens (2026-12-07): overview ← Discover → Downloads (without Discover: overview →
  Downloads). Downloads: every downloader in one list (a section each; qBittorrent: unfinished torrents only),
  pause/resume/delete per item, pause/resume all; a status line per downloader on top opens its page.
  Pull-down "Downloads" on the overview and Discover.
- [x] Calendar view of what airs when (Phase 4, done 2026-12-06).

## Phase 1: Foundation ✅
- ApiClient (auth for all 7 types, proxy basic auth, self-signed opt-in, timeouts, qBit re-login)
- ServiceManager + SecretStore (multiple instances, encrypted secrets)
- Dashboard (grouped, live status, add/edit/move/delete, test connection), cover (total speed)
- Packaging: .pro, .spec, .desktop (Sailjail), icons
- Tests: mock server + QML API tests, desktop compile check

## Phase 2: Sonarr / Radarr ✅ (2026-12-03, device test pending)
- ArrHomePage (nav + health), library list (search/filter/sort), series → seasons → episodes, movie detail
- Monitor toggles, automatic + interactive search, refresh, delete
- Add via lookup (root folder, quality profile, monitor options, search on add)
- Queue (remove/blocklist), wanted, history
- Interactive search per episode/movie: release list via Sonarr/Radarr (`/api/v3/release`) → grab

## Next session (left off 2026-12-03)

1. ✅ (2026-12-04, device test pending) **Interactive search: size slider** instead of the fixed
   "Max size" picks. 0.5 → 80 GB in 21 log-ish steps, last position = Any; filters when the finger lifts;
   hidden and not applied while the server-limit switch is on.
   "Quality settings" (server limit) is a separate switch; both remembered per type
   (`releases.<type>.maxGb`, `releases.<type>.limits`; an old `maxGb = -1` turns the switch on).
2. Results of Dos's device test of the 2026-12-03 build (see the test list in the last session):
   edit dialog, server size limits, shared queue counts/library, queue remove.
3. ✅ (2026-12-04) ServiceDialog type picker is a ChoiceButton → OptionPage; no ComboBox left in the app.
4. ✅ Phase 3 built (2026-12-04), device test pending.

## Phase 3: Downloaders ✅ (2026-12-04, device test pending)
- NZBGet: queue with ETA per item, pause/resume (all/item), move top, delete, speed limit,
  history: download again, retry failed parts, delete
- qBittorrent: list + filters + sort (remembered), start/stop (v4 + v5 API), recheck, delete (± files),
  alternative speed, speed limit, add magnet links (one or more; prefilled from the clipboard)
- Magnet links tapped in the browser open Soarr's add dialog (D-Bus activation; verified on the device)
- Torrent files (2026-12-06): `.torrent` opened from the downloads (Sailfish) opens the add dialog (verified
  on the device); uploaded as a file (keeps private torrents private). Downloads permission added.
- Magnet links and torrent files from Android apps (2026-12-06, verified with Firefox): `android/linkhelper`
  APK + `30-soarr.conf` in /etc/appsupport.conf.d, both installed by hand (README, KNOWN-PITFALLS).
- NZB files (2026-12-06): `.nzb` from the downloads (Sailfish) or Android apps (helper 1.2) → NZBGet add
  dialog (category from the server config, add paused) → `append`. Sailfish dialog verified on the device;
  Firefox and a real add pending. Large files from Android go by path.
- Not yet: NZBGet priority/category edit, qBittorrent categories/tags, torrent detail page (files,
  trackers), upload limit. Add when Dos asks.

## Phase 4: Polish and usability
The core four work after phase 3; this makes Soarr pleasant for daily use.
- [x] Calendar (2026-12-06): upcoming episodes + movie releases, Sonarr and Radarr merged (`/api/v3/calendar`),
  day sections, yesterday to 4 weeks ahead, "Load 4 more weeks". Dashboard pull-down (all servers) and a
  Calendar row on each overview (that server). Tap opens the series/movie; menu: Search. Verified read-only
  against Dos's servers; works on the device (Dos, 2026-12-06: "functional").
  A page inside Soarr only: never write to the device calendar (Dos, 2026-12-06).
- [x] Discover (2026-12-06), only when "Discover online (TMDB)" is on (welcome dialog / Settings); off: nothing
  of it is shown. Attached to the right of the services overview (swipe right-to-left; back = overview), and
  the start page while on (unless another start page is picked). Movies | Series switch (one tap); rows that
  scroll sideways and load more: Trending, Coming soon (upcoming by popularity, with the date), Top rated.
  Titles in the library stay, marked "In library", open their page; others the add dialog (Radarr/Sonarr
  lookup `tmdb:<id>`). TMDB logo + notice on the page. Soarr's own TMDB key built in (`tmdb.key`); a user's
  own key optional. TMDB is an approved outside connection (see DEVELOPMENT.md).
- [x] Discover detail pages (2026-12-07): a tap opens the title (backdrop, facts, genres, director/creator,
  summary, trailers that open in the browser, cast); add to Radarr/Sonarr or open the library copy from
  there. Cast members open their page (photo, biography, credits newest first with a yellow block for
  movies and a blue one for series, All/Movies/Series, library marked), and their titles open the same
  detail page. Ratings: TMDB plus IMDb / Rotten Tomatoes / Metacritic from Radarr (Sonarr: its score), none
  before release; on posters the score sits top right, next to "In library". Links to IMDb, TMDB, TVDB.
  Pull-down: Go to Radarr/Sonarr (by Movies | Series), Settings, Services, Calendar.
- [x] Discover search (2026-12-07): a search field under Movies | Series finds any movie/series through the
  user's own Radarr/Sonarr lookup (search terms never go to TMDB); results as a poster grid in place of the rows,
  library titles marked. A tap opens the TMDB detail page (add from there); Sonarr results without a TMDB id
  open the add dialog (or the library page) straight away.
- [x] About page (2026-12-06): version, by DosDude, project page github.com/DaDosDude/Soarr, GPLv3, privacy,
  TMDB logo + notice (moved off Discover: too intrusive there). Overview pull-down and Settings.
- [-] Trakt (anticipated / watching now): skipped by Dos 2026-12-06 (couldn't create the API app). TMDB only.
- [x] Settings page (2026-12-06): start page (overview, Calendar, Discover or any service), online discovery,
  TMDB key. Welcome dialog on first start.
- [x] Manual search across all indexers (2026-12-14, on the Prowlarr page): Prowlarr `GET /api/v1/search?query=&type=search|tvsearch|movie`
  → results with size/age/seeders/indexer → grab (`POST /api/v1/search`) to the download client.
  Needs Prowlarr configured; without it, Phase 2 interactive search covers per-item searching.
- Poster disk cache (faster lists, less data), landscape layout

## Forum requests (forum.sailfishos.org thread, 2026-12-07)
- [x] SABnzbd (2026-12-07): queue (pause/resume all or per item, move to top, delete, speed limit), history
  (failure reason, retry, delete), `.nzb` files from Sailfish and Android to SABnzbd (picker when NZBGet is
  there too). Tested against SABnzbd 5.1.3 in Docker; a forum user runs SAB and offered to test.
- [x] Wrap services Soarr doesn't support (as nzb360 does) (2026-12-14): "Other services" on the overview, picked
  from a list (Plex, Jellyfin, Emby, Overseerr, Jellyseerr, Tautulli, Home Assistant, Portainer, Unraid, Synology,
  UGREEN) or "Other web page", also in Add server. Per service: open in the browser or inside Soarr (Sailfish
  WebView, exception in docs/DEVELOPMENT.md), and in Soarr "Remember logins" or private (nothing kept after closing). No
  reachability status on the overview (Dos). Icons: with "service icons".
- [ ] Unraid Connect (and Proxmox, which nzb360 is getting).

## Phase 5: nzb360 parity
Order: cheapest first (Dos, 2026-12-07).
- [x] Lidarr (music, `/api/v1`, 2026-12-09): artists in the shared library page (list/gallery, filters, sort),
  artist page with albums (covers, monitor, search, interactive search), album page with tracks (per disc),
  overview, queue, wanted (albums), history, calendar (album releases), add artist (metadata profile, which
  albums to monitor), edit/delete. Checked against a real Lidarr 3.1.6 in Docker.
- [x] Discover → Music (2026-12-09, Dos asked; ListenBrainz approved): trending artists, top albums, similar to
  your artists, popular per picked genre; pictures and adding through Lidarr; opt-in switch in Settings.
- [x] From Dos's notes (2026-12-10): Discover tabs only for services in use (movies: Radarr, series: Sonarr,
  music: Lidarr); first start asks for both Discover switches; Add server is the default, Edit server changes a
  whole server (address, outside address behind a tick, add/remove services, optionally going through each
  service's key again); a single service typed without a port gets the usual one; NZBGet delete in post-processing.
- [x] Network changes picked up without a restart (2026-12-10, Dos asked): Wi-Fi ↔ mobile data, VPN on/off.
- [x] Whisparr v2 and v3 (2026-12-11, Dos: "Add the remaining Arr services"; earlier: "Adult content should not be
  ignored"): two service types. v2 takes the Sonarr pages (sites, years as seasons, scenes by release date), v3 the
  Radarr pages (movies and scenes in one list, scene/movie and studio shown, lookup searches both). The test tells
  a v2 from a v3 server. Not on the cover (home screen) and not in Discover. Checked against 2.3.0 and 3.6.5 in Docker.
- [x] Chaptarr (Dos, 2026-12-07; "Add the remaining Arr services", 2026-12-11): authors (library, Lidarr-shaped),
  author page with books (each an ebook or an audiobook; filter by kind, monitored, missing), monitor / search /
  interactive search per book, add an author as ebooks, audiobooks or both (each with its own root folder and
  profiles, through `/author/import` like its web interface), queue, wanted, history, calendar, cover.
  Edit… per kind (quality and metadata profile, monitored; root folders stay in Chaptarr's web interface) and
  Delete… asks which kind for an author kept as both (Dos, 2026-12-11). Checked against 0.9.1000 in Docker.
- [-] Readarr: not supported (Dos, 2026-12-11: retired upstream, its metadata server is gone; Chaptarr replaces it).
- [x] Discover → Books (Dos, 2026-12-10/11; Open Library approved 2026-12-11, covers included): trending this
  week, popular this year, popular per picked genre; book page with description and subjects; separate buttons
  to add a book to the right service, audiobook or ebook (Dos: "multiple buttons to add to the right service"); a
  button (and the Books tab) disappears when its service is not there (Dos: "make it disappear if a service is not there").
  Chaptarr finds the book by ISBN (from Open Library) and adds just that book (`POST /book`). Opt-in switch in
  Settings and on the first start. Search on the tab goes through Chaptarr.
- Tautulli (Plex activity and statistics; Dos uses Plex, so it can be tested on a real server)
- Overseerr / Jellyseerr requests
- Jackett / NZBHydra2 (indexer search, for setups without Prowlarr)
- Transmission, Deluge, rTorrent
- Notifications via on-device polling (no push service)
- Tablet layout

## Phase 6: Release
- Device testing, Harbour validator, decide Jolla Store vs OpenRepos/Chum; licence: GPLv3 or later (Dos, 2026-12-06; LICENSE, spec, README)

## Later (on request only)
- [x] Prowlarr (2026-12-14, Dos asked 2026-12-12): indexers with status (failing until …, disabled), enable/disable,
  test one or all, search across all indexers with grab (Prowlarr's download client), statistics, history.
- [x] Bazarr (2026-12-14): wanted episodes/movies with the missing languages and search per series/movie or all,
  history, providers with trouble (reset), its health issues on its page and in the server bar.
