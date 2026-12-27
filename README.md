# Soarr

Native Sailfish OS app to manage your self-hosted media stack: Sonarr, Radarr, Lidarr, Whisparr, Chaptarr, Mylar3, Tankarr, NZBGet,
SABnzbd, qBittorrent, Transmission, Deluge and rTorrent, Prowlarr, Jackett and Newznab / Torznab indexers, Bazarr, Seerr, Tautulli
and Tracearr, Proxmox and Unraid. Talks only to your own servers (Discover's online lists only
when you switch them on).

- Library, details, monitoring, interactive search, add, queue, wanted, history
- Lidarr: artists, albums with covers, tracks per disc; add artists, search albums
- Whisparr v2 (sites, years, scenes) and v3 (movies and scenes); kept off the cover and out of Discover
- Chaptarr: authors and their books, each an ebook or an audiobook; add an author as ebooks, audiobooks or both
- Mylar3: your comics and their issues (want and search, skip), pause, refresh or delete a comic, wanted, this
  week's issues, history, and adding a comic (Mylar3 finds it on ComicVine)
- Tankarr: your manga and their volumes (monitor, ignore), monitoring per series, search missing, refresh, delete,
  wanted (search all), the queue with import and retry, and adding a series (Tankarr finds it in its catalogue)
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
- Discover comics (optional, off by default, with your own free ComicVine key): new issues this week, new series and
  new issues from the publishers you pick, with covers and descriptions, from ComicVine; add a series to your Mylar3
- Discover manga (optional, off by default): trending, popular and top rated manga and manhwa and popular ones in the
  genres you pick, with covers and descriptions, from AniList; add a series to your Tankarr
- Discover starts with "Recently downloaded": what your Radarr, Sonarr, Lidarr, Chaptarr, Mylar3 or Tankarr got lately
- Downloads: one swipe from the overview, everything downloading on all your downloaders
- Server information at the bottom of the overview: free disk space and issues at a glance; a tap shows disk space per
  disk, the issues your *arr services report, and what was downloaded per day over the last two weeks
- First start: pick the Discover options, then add your server: one address, tick the services running on it,
  then each one's API key or login (with a button that opens its web interface on the key page); or restore a
  backup
- Edit server: change a whole server at once (address, outside address, add or remove services)
- NZBGet, SABnzbd, qBittorrent, Transmission, Deluge and rTorrent: queue, history, speed limits, add magnet links, `.torrent`
  and `.nzb` files; details per download (a torrent's files, trackers and peers; NZBGet's log of why post-processing
  failed)
- Seerr (Overseerr, Jellyseerr): the requests, approve or decline them; request a title from Discover
- Tautulli and Tracearr: what is playing on Plex (Tracearr: also Jellyfin and Emby) now (stop a stream), the watch
  history and the most watched
- Jackett: its indexers (test them) and a search across all of them; a Newznab or Torznab indexer of its own (or one
  of Prowlarr's or Jackett's as a feed) searched from Soarr; results sent straight to your downloader
- Proxmox VE and Unraid: the server's state, its disks, and its VMs and containers, started and stopped from the phone
- Manual import of a download stuck in the queue (Sonarr, Radarr, Whisparr, Lidarr, Chaptarr): pick the series and
  episodes, the movie, the album and track, or the book
- Search all libraries at once (series, movies, artists, authors) from the overview's pull-down menu
- Blocklist per *arr service: see why a release was blocked, take it off the list
- Select several series, movies, artists or authors at once: monitor, unmonitor, search or delete them
- "Since you last looked": what was imported or failed since you last opened Soarr, on opening, in the server bar
  and as icons on the cover
- Pause or resume every download on all downloaders from the cover
- Opens at once with what it knew last time, then refreshes
- Backup and restore of all settings (servers with their keys and logins included) in one password-protected file;
  a new phone can start from it
- Wake-on-LAN for servers that sleep: by hand, or automatically when switched on
- Test all connections at once; "Copy log" for bug reports (keys and passwords left out)
- Open each service's own web interface, in the browser or inside Soarr
- Other services Soarr doesn't manage (Plex, Jellyfin, Emby, Overseerr, Jellyseerr, Tautulli, Home Assistant,
  Portainer, Unraid, Synology, UGREEN or any number of web pages) on the overview: a tap opens them in the browser
  or inside Soarr, with or without remembering logins (private: nothing kept after closing)
- `.local` names over mDNS, and an outside address per server for when you are away (VPN); switching between
  Wi-Fi, mobile data and VPN is picked up by itself
- API keys and passwords stored encrypted

## Status

Version 0.7.1. Built for Sailfish OS 5.1 and later (aarch64); tested on a Jolla Phone 2026 with Sailfish OS
5.2. Passes the Harbour validator but is not in the Jolla Store yet.

| Service | State |
|---|---|
| Sonarr, Radarr | Full: library, details, search, add, queue, wanted, history, calendar, Discover |
| Lidarr | Artists, albums, tracks, search, add, queue, wanted, history, calendar, Discover music |
| Whisparr v2, v3 | Library, details, search, add, queue, wanted, history, calendar |
| Chaptarr | Authors, books (ebook / audiobook), search, add, queue, wanted, history, calendar, Discover books |
| Mylar3 | Comics and their issues (want, skip, search), pause, refresh, delete, wanted, this week, history, add, Discover comics |
| Tankarr | Manga and their volumes (monitor, ignore), search missing, refresh, delete, wanted, queue (import, retry), add, Discover manga |
| NZBGet, SABnzbd | Queue, history (retry), speed limit, add `.nzb` |
| qBittorrent, Transmission, Deluge, rTorrent | List, start/stop, recheck, delete, speed limits, add magnet links and `.torrent` |
| Prowlarr | Indexers (status, enable/disable, test), search across all indexers and grab or send to your downloader, statistics, history |
| Jackett | Indexers (last error, test one or all), search across all indexers and send to your downloader |
| Newznab / Torznab indexer | Search one indexer (its categories), send to your downloader |
| Bazarr | Wanted subtitles (episodes, movies) and search, history, providers, health |
| Seerr (Overseerr, Jellyseerr) | Requests (approve, decline, delete), request from Discover |
| Tautulli, Tracearr | Now playing (stop a stream), history, most watched |
| Proxmox VE, Unraid | Nodes / array and disks, VMs and containers (start, stop); built from their API docs: please report issues |
| Other services | Opened from the overview, in the browser or inside Soarr |

See `docs/ROADMAP.md` for what is done and planned.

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
(see `qml/images/services/LICENSE`), resized to 128 px; Portainer also in its dark-background variant. Tankarr's icon
is drawn from its own logo ([Tankarr](https://github.com/Renzodef/tankarr), GPL-3.0). All product
names and logos belong to their owners and only identify the services.
