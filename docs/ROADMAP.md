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
- [x] nzb360-style home: Movies and Series tabs with popular titles, add to Radarr/Sonarr in one tap (done through
  Discover, Dos 2026-12-16): Movies and Series tabs (Trending, Coming soon, Top rated) from TMDB, approved 2026-12-06,
  opt-in; details and adding through Radarr/Sonarr; a swipe from the overview.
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
- [x] Unraid Connect (and Proxmox): built 2026-12-17, see "More services" below (Unraid through the server's own API).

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

## More services (Dos, 2026-12-16: nzb360's list compared; order by Dos)
nzb360 lists 21 services (nzb360.com, 2026-12-16); these are the ones worth adding. Order (Dos): people's own
downloaders first, then Seerr and Tautulli, then the server systems. Skipped: Sick Beard, µTorrent, Newznab (hardly
used any more); NZBHydra2, Jackett, Tracearr, Synology Download Station, Flood, Aria2, JDownloader not now; debrid left
out (Dos, 2026-12-17). Each new type: the full checklist in ARCHITECTURE.md
"Adding a service type"; test servers in Docker on this machine.
1. [x] Transmission (2026-12-16): the torrent page shared with qBittorrent and Deluge (`TorrentPage`, `Torrent.js`):
   list, filter, sort, start/stop, recheck, delete (± files), speed limit, alternative speed, add magnet links and
   .torrent files; in Downloads, the cover, the server bar (free and total space), link hand-over and Prowlarr's
   "Send to". Session code handled in ApiClient.
2. [x] Deluge (2026-12-16): as Transmission, without alternative speed; password-only login (ApiClient), the web
   interface connected to its daemon when it isn't (Deluge.js).
3. [x] rTorrent / ruTorrent (Dos, 2026-12-17; built 2026-12-17): the fourth client on the shared torrent page
   (`RTorrent.js`, XML-RPC in ApiClient); no alternative speed; "Delete with files" needs ruTorrent's erasedata
   plugin (as ruTorrent's own does).
4. [x] Seerr (Overseerr / Jellyseerr) (built 2026-12-17; tested against Seerr 3.5.2 with a Jellyfin test server, which
   may look titles up on TMDB: allowed by Dos for the test containers): a "Seerr" type under "Requests" (the "other"
   Overseerr/Jellyseerr entries still only open); requests with titles from Seerr, approve, decline, delete; counts
   on the overview; "Request in Seerr" on Discover's detail page. No posters (would come from TMDB's image server).
5. [x] Tautulli (built 2026-12-17; the "tautulli" type became managed: with an API key its page, without one it still
   only opens, as before): now playing (stop a stream), history, most watched; pictures through Tautulli's own image
   proxy. Checked against Tautulli 2.19.2 on Dos's Plex (a real stream; bit rates in Mbps, as Plex shows them).
6. [x] Unraid (asked on the forum; built 2026-12-17, the "unraid" type managed with an API key, opening without):
   array, disks, Docker containers and VMs (start, stop) through the Unraid 7 API (GraphQL), each part asked on its
   own. From the API docs only: users' reports are the test (Dos).
7. [x] Proxmox VE (asked on the forum; built 2026-12-17): nodes, VMs and containers (start, shut down, reboot, stop)
   with an API token. From the API docs only: users' reports are the test (Dos).

## Usability (Dos, 2026-12-17)
1. [x] Instant start (built 2026-12-17: `Services.cacheRead/Write`, ArrStore, overview lines, server bar): the last known data (libraries, queue counts, the overview's lines, server bar) kept on the
   phone and shown at once, refreshed in the background; also helps on a slow connection or a VPN still coming up.
   No passwords, keys or other secrets in it.
2. [x] Backup and restore of all settings (built 2026-12-17: Settings → Backup, first start, `RestorePage`; Dos: all
   settings, restoring overwrites everything; works across versions, what a backup lacks gets its default): an export file protected by a password the user picks (secrets
   encrypted with it, not with the phone's own key), restored on a new phone or after a reinstall.
3. [x] Manual import (built 2026-12-17 for Sonarr, Radarr, Whisparr: queue → "Manual import…", `ManualImportPage`;
   Lidarr and Chaptarr 2026-12-24, Dos: artist → album → track, author → book with its edition of the file's kind): an import stuck in the *arr queue (no eligible files, wrong episode or movie guessed) fixed
   from the phone: pick the right series/episode, movie, album or book and import.
4. [x] "Since you last looked" (built 2026-12-17: `js/Summary.js`, app.lookCheck, server bar, cover): on opening Soarr (or when the server is reachable again), a short summary of what
   happened since then ("3 imported · 1 failed since yesterday"), from the *arrs' and downloaders' own history, so
   nothing is missed while the phone was offline or away. No background checking.
   On the cover as pictograms (Dos, 2026-12-17): under the posters a row of theme icons with counts (imported,
   failed/stuck in red only when there is one, downloading with the speed); a cover action "Seen" clears the
   counts (opening Soarr too). The full sentence on the overview (server bar). Updates while Soarr runs.
5. [x] Copy log (Dos, 2026-12-17; built 2026-12-17: `src/logbuffer.*`, About → "Copy log"): Soarr keeps its own recent log (no passwords, keys or other secrets), and a
   button copies it for a bug report on the forum or GitHub (under Sailjail users can't easily get the logs).
6. [x] Download details (Dos, 2026-12-17; built 2026-12-17: "Details" in every downloader's row menu): per download, what the line doesn't show: a torrent's files, trackers
   and peers; NZBGet's and SABnzbd's log/messages for one item (why it is stuck in post-processing).
7. [x] Wake-on-LAN (Dos, 2026-12-17; built 2026-12-17: MAC in Add/Edit server, row menu and server bar, Settings switch): wake a sleeping server (its MAC address per server, a magic packet on the home
   network only; nothing outside). Not on start by default: a "Wake server" button (in the server bar and/or the
   server's menu on the overview). Automatic waking only when the user switches it on in Settings.
8. [x] Where Soarr connects, and a hint when it can't (Dos, 2026-12-17; built 2026-12-17: "outside" on the
   overview row, `Api.isAway`): the overview shows per server whether it is
   reached at home or through its outside address (VPN); when neither answers, a plain message ("Not reachable at
   home or outside: is your VPN on?") instead of a network error.
9. [x] "Test all connections" (Dos, 2026-12-17; built 2026-12-17: Settings → Connections): one screen testing every service: home or away, how fast it
   answers, the last error. For support ("send a screenshot of this").
10. [x] Select several at once (Dos, 2026-12-17; built 2026-12-17: library pull-down "Select several"): monitor/unmonitor, search or delete several series, movies,
   artists or books together.
11. [x] Blocklist (Dos, 2026-12-17; built 2026-12-17: *arr page → Blocklist): per *arr, what is blocklisted, and remove an entry.
12. [x] Hide a service from the overview without removing it (Dos, 2026-12-17; built 2026-12-17: Edit service
   "Show on the overview", Settings lists the hidden ones); it still counts for the server bar
   and Prowlarr's "Send to".
- Not a priority (Dos): live notifications (Sailfish can't wake an app; the server isn't always reachable).
- [x] Cover action: pause or resume all downloads (Dos, 2026-12-24; `Downloads.overview` / `setAll`): resumes when
  something is paused and nothing runs, else pauses. Two actions fit: with "Seen" it takes refresh's place.
- [x] One search over all libraries (Dos, 2026-12-24; overview pull-down "Search libraries", `arr/LibrarySearchPage`):
  titles from the libraries Soarr holds, under their service; typing sends no requests.
- [x] First start: the music and book genres and the comic publishers under their Discover switches (Dos, 2026-12-25).
- [x] Discover rows say why they are empty (Dos, 2026-12-24): a list without entries, and a web page (ListenBrainz's
  browser check) instead of data, show a line instead of an empty row.

## Phase 6: Release
- Device testing, Harbour validator, decide Jolla Store vs OpenRepos/Chum; licence: GPLv3 or later (Dos, 2026-12-06; LICENSE, spec, README)

## Services nzb360 has (Dos, 2026-12-24: "do the popular services")
- [x] Jackett (2026-12-24): indexers with their last error, test one or all, search across all and send to a
  downloader (the search page shared with Prowlarr); the admin password for its web interface's API.
- [x] Newznab / Torznab indexer (2026-12-24, Dos: "and newznab"): one indexer (its own API, or a feed of Prowlarr or
  Jackett) searched with its categories, send to a downloader; no requests from the overview (API limits).
- [x] Tracearr (2026-12-24): now playing (stop a stream), history, most watched; the Tautulli page.
- Not built: µTorrent (hardly used), Readarr (retired), SickBeard/SickRage (dead), Trakt (outside service, not
  approved), Docker hosts; custom headers per service (on request).

## Comics (Dos, 2026-12-25: "Add both")
- [x] Mylar3 (2026-12-25; Dos runs it on his NAS): library, a comic's issues (want and search, skip), pause / resume,
  refresh, delete (with or without files), wanted (search all), this week, history, add (Mylar3's own ComicVine
  search). Covers through Mylar3 (getArt), not ComicVine.
- [x] Discover → Comics (2026-12-25, ComicVine approved by Dos that day): new this week, new series (issue #1, last
  4 weeks), a row per publisher the user picks (Settings, first start, the tab; Dos: "do publisher instead": ComicVine
  has no upcoming issues, ratings or popularity), series details, search, add to Mylar3; "Recently downloaded" from Mylar3's history. Off by
  default, the user's own ComicVine key (stored encrypted, in the backup).
- [ ] Kapowarr: the newer comic manager in the *arr style (a closer fit to the *arr pages); a smaller project.

## Manga (Dos, 2026-12-27: "Build for soarr. Don't forget discovery")
- [x] Tankarr (2026-12-27; Dos runs it on his NAS): library, a series' volumes (monitor, ignore, as the series),
  monitoring, search missing, refresh, delete (with or without files), wanted (search all), the queue (jobs and
  torrents; import now, import confirming the pages are English, retry), add (Tankarr's catalogue, monitoring and
  units). Covers as Tankarr gives them.
- [x] Discover → Manga (2026-12-27, AniList approved by Dos that day): trending, popular, top rated, a row per genre
  the user picks (Settings, first start, the tab), details, search, add to Tankarr (matched by AniList id);
  "Recently downloaded" from Tankarr (Dos asked). Off by default.

## Later (on request only)
- [x] Prowlarr (2026-12-14, Dos asked 2026-12-12): indexers with status (failing until …, disabled), enable/disable,
  test one or all, search across all indexers with grab (Prowlarr's download client), statistics, history.
- [x] Bazarr (2026-12-14): wanted episodes/movies with the missing languages and search per series/movie or all,
  history, providers with trouble (reset), its health issues on its page and in the server bar.
