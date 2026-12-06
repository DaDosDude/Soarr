# Soarr

Native Sailfish OS app to manage your self-hosted media stack: Sonarr, Radarr, NZBGet and qBittorrent
(Prowlarr, Bazarr and SABnzbd: status only). Talks only to your own servers.

- Library, details, monitoring, interactive search, add, queue, wanted, history
- Calendar of upcoming episodes and movie releases
- Discover: trending, coming soon and top rated from TMDB (optional, off by default)
- NZBGet and qBittorrent: queue, history, speed limits, add magnet links, `.torrent` and `.nzb` files
- `.local` names over mDNS, and an outside address per server for when you are away (VPN)
- API keys and passwords stored encrypted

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
