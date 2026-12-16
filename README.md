# Soarr

Native Sailfish OS app to manage your self-hosted media stack: Sonarr, Radarr, Lidarr, Whisparr, Chaptarr, NZBGet,
SABnzbd and qBittorrent, Prowlarr and Bazarr. Talks only to your own servers (Discover's online lists only
when you switch them on).

- Library, details, monitoring, interactive search, add, queue, wanted, history
- Lidarr: artists, albums with covers, tracks per disc; add artists, search albums
- Whisparr v2 (sites, years, scenes) and v3 (movies and scenes); kept off the cover and out of Discover
- Chaptarr: authors and their books, each an ebook or an audiobook; add an author as ebooks, audiobooks or both
- Calendar of upcoming episodes, movie, album and book releases
- Discover (optional, off by default; each tab only when you have the service it adds to): trending, coming soon and top rated movies and series from TMDB; each
  title with summary, ratings (TMDB, plus IMDb, Rotten Tomatoes and Metacritic from your Radarr), trailers,
  cast and links; actors with everything they worked on; add to Radarr/Sonarr in a few taps; search any
  movie or series through your own Radarr/Sonarr
- Discover music (optional, off by default): trending artists, top albums, artists similar to yours and
  popular artists in the genres you pick, from ListenBrainz; pictures and adding through your Lidarr
- Discover books (optional, off by default): trending books and popular books in the genres you pick, with covers
  and descriptions, from Open Library; add a book to your Chaptarr as ebook or audiobook (a button for each kind
  your Chaptarr keeps)
- Discover starts with "Recently downloaded": what your Radarr, Sonarr, Lidarr or Chaptarr imported lately
- Downloads: one swipe from the overview, everything downloading on all your downloaders
- Server information at the bottom of the overview: free disk space and issues at a glance; a tap shows disk space per
  disk, the issues your *arr services report, and what was downloaded per day over the last two weeks
- First start: pick the Discover options, then add your server: one address, tick the services running on it,
  then each one's API key or login (with a button that opens its web interface on the key page)
- Edit server: change a whole server at once (address, outside address, add or remove services)
- NZBGet, SABnzbd and qBittorrent: queue, history, speed limits, add magnet links, `.torrent` and `.nzb` files
- Open each service's own web interface, in the browser or inside Soarr
- Other services Soarr doesn't manage (Plex, Jellyfin, Emby, Overseerr, Jellyseerr, Tautulli, Home Assistant,
  Portainer, Unraid, Synology, UGREEN or any number of web pages) on the overview: a tap opens them in the browser
  or inside Soarr, with or without remembering logins (private: nothing kept after closing)
- `.local` names over mDNS, and an outside address per server for when you are away (VPN); switching between
  Wi-Fi, mobile data and VPN is picked up by itself
- API keys and passwords stored encrypted

## Status

Version 0.5.1. Built for Sailfish OS 5.1 and later (aarch64); tested on a Jolla Phone 2026 with Sailfish OS
5.2. Passes the Harbour validator but is not in the Jolla Store yet.

| Service | State |
|---|---|
| Sonarr, Radarr | Full: library, details, search, add, queue, wanted, history, calendar, Discover |
| Lidarr | Artists, albums, tracks, search, add, queue, wanted, history, calendar, Discover music |
| Whisparr v2, v3 | Library, details, search, add, queue, wanted, history, calendar |
| Chaptarr | Authors, books (ebook / audiobook), search, add, queue, wanted, history, calendar, Discover books |
| NZBGet, SABnzbd | Queue, history (retry), speed limit, add `.nzb` |
| qBittorrent | List, start/stop, delete, speed limits, add magnet links and `.torrent` |
| Prowlarr | Indexers (status, enable/disable, test), search across all indexers and grab, statistics, history |
| Bazarr | Wanted subtitles (episodes, movies) and search, history, providers, health |
| Other services | Opened from the overview, in the browser or inside Soarr |

Planned: Tautulli,
Overseerr/Jellyseerr, Jackett/NZBHydra2, Transmission/Deluge/rTorrent, notifications. See `docs/ROADMAP.md`.

## Install

From the [releases](https://github.com/DaDosDude/Soarr/releases): `harbour-soarr-<version>.aarch64.rpm`,
install it with the file manager or `pkcon install-local`. Or add `https://github.com/DaDosDude/Soarr` in
[Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon) to install it and get updates. The Android link helper
APK is optional (below).

## Build

```sh
sfdk config --push target SailfishOS-<version>-aarch64
sfdk build
```

Optional: put a TMDB API key or read access token in `tmdb.key` to build it in (otherwise users can enter
their own in Settings).

## Android link helper (optional)

Lets magnet links, `.torrent` and `.nzb` files opened in Android apps (e.g. Firefox under Android App
Support) reach Soarr. Two parts, both outside the RPM:

1. `android/linkhelper/build.sh` builds `build/soarr-linkhelper.apk` (needs Docker). Install it like any APK,
   and remove other Android apps that claim magnet links.
2. As root: copy `android/linkhelper/30-soarr.conf` to `/etc/appsupport.conf.d/` and run
   `systemctl restart appsupport@defaultuser`.

## Development

See `docs/DEVELOPMENT.md` (rules, commands, tests) and the other files in `docs/`.

## License

GPLv3 or later, see [LICENSE](LICENSE). Copyright (C) 2026 DosDude.

This product uses the TMDB API but is not endorsed or certified by TMDB.

Service icons: [dashboard-icons](https://github.com/homarr-labs/dashboard-icons) by Homarr Labs, Apache License 2.0
(see `qml/images/services/LICENSE`), resized to 128 px; Portainer also in its dark-background variant. All product
names and logos belong to their owners and only identify the services.
