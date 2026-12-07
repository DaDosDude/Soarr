# Soarr

Native Sailfish OS app to manage your self-hosted media stack: Sonarr, Radarr, NZBGet, SABnzbd and
qBittorrent (Prowlarr and Bazarr: status only). Talks only to your own servers.

- Library, details, monitoring, interactive search, add, queue, wanted, history
- Calendar of upcoming episodes and movie releases
- Discover (optional, off by default): trending, coming soon and top rated movies and series from TMDB; each
  title with summary, ratings (TMDB, plus IMDb, Rotten Tomatoes and Metacritic from your Radarr), trailers,
  cast and links; actors with everything they worked on; add to Radarr/Sonarr in a few taps
- NZBGet, SABnzbd and qBittorrent: queue, history, speed limits, add magnet links, `.torrent` and `.nzb` files
- Open each service's own web interface from the app
- `.local` names over mDNS, and an outside address per server for when you are away (VPN)
- API keys and passwords stored encrypted

## Status

Version 0.2.0. Built for Sailfish OS 5.1 and later (aarch64); tested on a Jolla Phone 2026 with Sailfish OS
5.2. Passes the Harbour validator but is not in the Jolla Store yet.

| Service | State |
|---|---|
| Sonarr, Radarr | Full: library, details, search, add, queue, wanted, history, calendar, Discover |
| NZBGet, SABnzbd | Queue, history (retry), speed limit, add `.nzb` |
| qBittorrent | List, start/stop, delete, speed limits, add magnet links and `.torrent` |
| Prowlarr, Bazarr | Connection test and status on the overview only |

Planned: search and add straight from Discover, service icons, quicker setup (one server address, tick the
services on it), shortcuts to services Soarr doesn't support, Unraid, Lidarr, Whisparr, Chaptarr, Tautulli,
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
