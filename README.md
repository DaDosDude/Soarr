# Soarr

Native Sailfish OS app to manage your self-hosted media stack: Sonarr, Radarr, NZBGet and qBittorrent
(Prowlarr, Bazarr and SABnzbd: status only). Talks only to your own servers.

- Library, details, monitoring, interactive search, add, queue, wanted, history
- Calendar of upcoming episodes and movie releases
- Discover: trending, coming soon and top rated from TMDB (optional, off by default)
- NZBGet and qBittorrent: queue, history, speed limits, add magnet links, `.torrent` and `.nzb` files
- `.local` names over mDNS, and an outside address per server for when you are away (VPN)
- API keys and passwords stored encrypted

## Status

Version 0.1.0, first release. Tested on a Jolla phone (Sailfish OS 5.1, aarch64); passes the Harbour
validator but is not in the Jolla Store yet.

| Service | State |
|---|---|
| Sonarr, Radarr | Full: library, details, search, add, queue, wanted, history, calendar |
| NZBGet | Queue, history, speed limit, add `.nzb` |
| qBittorrent | List, start/stop, delete, speed limits, add magnet links and `.torrent` |
| Prowlarr, Bazarr, SABnzbd | Connection test and status on the overview only |

Planned: search and add straight from Discover, service icons, quicker setup (one server address, tick the
services on it), Lidarr, Overseerr/Jellyseerr, Transmission/Deluge, notifications. See `docs/ROADMAP.md`.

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
