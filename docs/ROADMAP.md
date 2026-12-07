# Roadmap

Priority (Dos, 2026-12-03): **Sonarr, Radarr, NZBGet, qBittorrent.** Prowlarr, Bazarr and SABnzbd keep
their connection test and Dashboard status line (phase 1), nothing more for now: see "Later".

## Dos's wish list (Notes app, 2026-12-06)
Recorded, not planned yet. Dos: "first get the basics to work". Where an item fits an existing
phase it says so.

**Server settings, streamlined** (fits before or with Phase 4):
- [ ] Enter the server address once, then tick the services that run on it (default ports filled in).
- [ ] Per service an "Open web UI" button during setup, to fetch the API key quickly (opens the browser).
- [ ] Per service: override the address (services spread over several servers) and the port.
- [x] Optional second address for outside the home (WAN / VPS / VPN name): "Outside address" per service;
  home first (2 s), then outside. See ARCHITECTURE "Home and outside address".
- [x] `nas.local` over the VPN (WireGuard via the VPS): falls back to the outside address (`nas.internal`).

**Wants, later phases:**
- [ ] Service icons in front of the names (own icons, bundled; no fetching).
- [ ] nzb360-style home: Movies and Series tabs with popular titles, add to Radarr/Sonarr in one tap.
  Overlaps Phase 4 "Popular / discover". Privacy rule: lists come through Dos's own Radarr/Sonarr (import
  lists, e.g. an IMDb list configured there), never from IMDb/TMDB directly on the phone.
- [ ] Home as three swipeable screens: swipe right-to-left (from inside the screen, not the edge, which
  Sailfish owns) → downloads list with remove/pause/resume, maybe tabs per downloader; swipe
  left-to-right → the services list (today's Dashboard).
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
  own key optional. TMDB is the one approved exception to the privacy rule (see DEVELOPMENT.md).
- [x] Discover detail pages (2026-12-07): a tap opens the title (backdrop, facts, genres, director/creator,
  summary, trailers that open in the browser, cast); add to Radarr/Sonarr or open the library copy from
  there. Cast members open their page (photo, biography, credits newest first with a yellow block for
  movies and a blue one for series, All/Movies/Series, library marked), and their titles open the same
  detail page. Ratings: TMDB plus IMDb / Rotten Tomatoes / Metacritic from Radarr (Sonarr: its score), none
  before release; on posters the score sits top right, next to "In library". Links to IMDb, TMDB, TVDB.
  Pull-down: Go to Radarr/Sonarr (by Movies | Series), Settings, Services, Calendar.
- [ ] Discover: search movies/series right on the Discover page and add them to Radarr/Sonarr (Dos, 2026-12-06,
  "for another time").
- [x] About page (2026-12-06): version, by DosDude, project page github.com/DaDosDude/Soarr, GPLv3, privacy,
  TMDB logo + notice (moved off Discover: too intrusive there). Overview pull-down and Settings.
- [-] Trakt (anticipated / watching now): skipped by Dos 2026-12-06 (couldn't create the API app). TMDB only.
- [x] Settings page (2026-12-06): start page (overview, Calendar, Discover or any service), online discovery,
  TMDB key. Welcome dialog on first start.
- Manual search across all indexers: Prowlarr `GET /api/v1/search?query=&type=search|tvsearch|movie`
  → results with size/age/seeders/indexer → grab (`POST /api/v1/search`) to the download client.
  Needs Prowlarr configured; without it, Phase 2 interactive search covers per-item searching.
- Poster disk cache (faster lists, less data), landscape layout, Dutch translation

## Forum requests (forum.sailfishos.org thread, 2026-12-07)
- [x] SABnzbd (2026-12-07): queue (pause/resume all or per item, move to top, delete, speed limit), history
  (failure reason, retry, delete), `.nzb` files from Sailfish and Android to SABnzbd (picker when NZBGet is
  there too). Tested against SABnzbd 5.1.3 in Docker; a forum user runs SAB and offered to test.
- [ ] Wrap services Soarr doesn't support (as nzb360 does): own entries with name, address and icon.
- [ ] Unraid Connect (and Proxmox, which nzb360 is getting).

## Phase 5: nzb360 parity
Order: cheapest first (Dos, 2026-12-07).
- Lidarr (music, `/api/v1`): first, the same API family, so the Sonarr/Radarr pages can mostly be reused
- Whisparr (adult, a Radarr fork; Dos: "Adult content should not be ignored"): reuse the Radarr pages
- Chaptarr (books and audiobooks, *arr-style; Dos, 2026-12-07). Check its API version and how close it is to
  the Sonarr/Radarr pages before building.
- Tautulli (Plex activity and statistics; Dos uses Plex, so it can be tested on a real server)
- Overseerr / Jellyseerr requests
- Jackett / NZBHydra2 (indexer search, for setups without Prowlarr)
- Transmission, Deluge, rTorrent
- Notifications via on-device polling (no push service)
- Tablet layout

## Phase 6: Release
- Device testing, Harbour validator, decide Jolla Store vs OpenRepos/Chum; licence: GPLv3 or later (Dos, 2026-12-06; LICENSE, spec, README)

## Later (on request only)
Status line + connection test exist; no feature pages planned. Dos doesn't run SABnzbd and rarely uses
Prowlarr/Bazarr, so none of these can be tested on real servers.
- Prowlarr: indexer management (status, test, enable/disable); its search is in Phase 4
- Bazarr: badges, wanted episodes/movies, search per language or all
