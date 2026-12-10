# API notes per service

Verify against the real server before relying on a field; versions differ. Dos's stack: NZBGet, qBittorrent (≥ 5.2),
Sonarr, Radarr, Prowlarr, Bazarr on a Ugreen NAS.

After a network change ApiClient sends a request again only if it just reads (GET; SABnzbd modes that report;
NZBGet's reporting methods: `safeToRepeat`). Anything that changes something is reported to the user instead.

## Sonarr (v3 and v4: `/api/v3`)

| Purpose | Call |
|---|---|
| Status / version | `GET /api/v3/system/status` (`appName`, `version`) |
| Health | `GET /api/v3/health` → `[{type: warning|error, message}]` |
| Queue count | `GET /api/v3/queue/status` → `totalCount`, `errors`, `warnings` |
| Queue | `GET /api/v3/queue?page=1&pageSize=100&includeSeries=true&includeEpisode=true` → `records[]` |
| Remove from queue | `DELETE /api/v3/queue/{id}?removeFromClient=true&blocklist=false` |
| Series list | `GET /api/v3/series` (can be large: pass a 60 s timeout) |
| Series detail | `GET /api/v3/series/{id}`; update `PUT /api/v3/series/{id}` with the full object |
| Episodes | `GET /api/v3/episode?seriesId={id}` |
| Monitor episodes | `PUT /api/v3/episode/monitor` `{episodeIds:[…], monitored}` |
| Calendar | `GET /api/v3/calendar?start=ISO&end=ISO&includeSeries=true` |
| Wanted | `GET /api/v3/wanted/missing?page=1&pageSize=100&sortKey=airDateUtc&sortDirection=descending&includeSeries=true&monitored=true` |
| History | `GET /api/v3/history?page=1&pageSize=50&sortKey=date&sortDirection=descending&includeSeries=true&includeEpisode=true` |
| Lookup | `GET /api/v3/series/lookup?term=` (existing series have `id > 0`) |
| Add | `POST /api/v3/series` (lookup object + `qualityProfileId`, `rootFolderPath`, `monitored`, `seasonFolder`, `seriesType`, `addOptions{monitor, searchForMissingEpisodes}`) |
| Profiles / folders | `GET /api/v3/qualityprofile`, `GET /api/v3/rootfolder` |
| Releases (interactive) | `GET /api/v3/release?episodeId=` or `?seriesId=&seasonNumber=` (slow: 120–180 s timeout) |
| Grab release | `POST /api/v3/release` `{guid, indexerId}` |
| Commands | `POST /api/v3/command` `{name: SeriesSearch|SeasonSearch|EpisodeSearch|RefreshSeries|MissingEpisodeSearch, …}` |
| Delete | `DELETE /api/v3/series/{id}?deleteFiles=false` |

Gotchas:
- **Sonarr v3 requires `languageProfileId` on add**; v4 dropped language profiles. Fetch
  `GET /api/v3/languageprofile`; if it returns items, send the first id. Harmless on v4.
- Images: `images[].url` is local (`/MediaCover/{id}/poster.jpg?lastWrite=…`, Radarr 7: `?h=…`).
  **Fetch it as `/api/v3/mediacover/{id}/poster.jpg?…&apikey=`**: when the server has
  "Authentication required: Enabled" (Dos's Radarr), the static `/MediaCover/` path redirects to the
  login page and ignores `apikey=`; the API route always accepts the key (Sonarr 4 and Radarr 7 checked).
  Smaller variants: `poster-250.jpg`, `poster-500.jpg`. With a URL base, the path already includes it
  (`Api.imageUrl` handles that). Lookup results only have `remoteUrl`/`remotePoster`.
- Release `rejections` are strings in v3; treat objects (`{reason}`) defensively too.
- Timespans (`timeleft`) look like `"02:03:04"` or `"1.02:03:04"`: `Format.timespan()`.

## Radarr (v3–v5: `/api/v3`)

Same patterns as Sonarr with `movie` instead of `series`:
- `GET /api/v3/movie`, `/movie/{id}`, `PUT /movie/{id}`, `/movie/lookup?term=`, `POST /movie`
  (`qualityProfileId`, `rootFolderPath`, `monitored`, `minimumAvailability`, `addOptions{searchForMovie}`)
- Queue: `includeMovie=true`. Calendar returns movies that have any of `inCinemas`, `digitalRelease`,
  `physicalRelease` in range; Soarr lists each date in range as its own row. These are calendar dates sent as
  UTC midnight: use the date part as it is (converting to local time moves them a day west of UTC), and ask the
  server one day wider on both sides (`Arr.calendar`).
- Commands: `MoviesSearch {movieIds}`, `RefreshMovie {movieIds}`.
- Releases: `GET /api/v3/release?movieId=`.
- `/wanted/missing` exists only in newer Radarr; for "missing", filter the movie list on
  `monitored && !hasFile && isAvailable`.

## Lidarr (`/api/v1`), checked against 3.1.6

- Same patterns as Sonarr, other nouns: `/artist` (library; `artistName`, `sortName` — Soarr copies them to
  `title`/`sortTitle` in `Arr.withTitles`), `/album?artistId=` (newest first is Soarr's sort), `/track?albumId=`
  (`mediumNumber`, `absoluteTrackNumber`, `duration` in ms, `hasFile`). Statistics: `trackFileCount`,
  `trackCount` (monitored), `totalTrackCount`, `sizeOnDisk` (artist and album).
- Monitor albums: `PUT /album/monitor {albumIds, monitored}`. Commands: `ArtistSearch {artistId}`,
  `AlbumSearch {albumIds}`, `RefreshArtist {artistId}`, `MissingAlbumSearch`. Interactive search:
  `GET /release?albumId=`.
- Queue/history: `includeArtist=true&includeAlbum=true`. History `eventType=3` is `trackFileImported` (one per
  track). Wanted: `/wanted/missing` returns albums (`includeArtist=true`, `sortKey=releaseDate`).
  Calendar: albums by `releaseDate` (`includeArtist=true`).
- Add: `GET /artist/lookup?term=`, `POST /artist` with `qualityProfileId`, `metadataProfileId` (required;
  `GET /metadataprofile`, "None" exists too), `rootFolderPath`, `monitored`, `monitorNewItems`,
  `addOptions {monitor: all|future|missing|existing|latest|first|none, searchForMissingAlbums}`.
  Delete: `addImportListExclusion` like Sonarr.
- Covers: the API route is `/api/v1/mediacover/artist/<id>/poster-250.jpg` and
  `/api/v1/mediacover/album/<id>/cover-250.jpg`; the `/MediaCover/<id>/…` and `/MediaCover/Albums/<id>/…`
  paths from `images[].url` don't map 1:1 like in Sonarr/Radarr (`/api/v1/mediacover/1/…` is a 404).

## Prowlarr (`/api/v1`)

- `GET /api/v1/system/status`, `GET /api/v1/indexer`, `GET /api/v1/indexerstatus` (`disabledTill`)
- Test: `POST /api/v1/indexer/test` (full indexer object); `POST /api/v1/indexer/testall`
- Enable/disable: `PUT /api/v1/indexer/{id}` with full object
- Search: `GET /api/v1/search?query=…&type=search&limit=100` (slow, long timeout)
- Grab: `POST /api/v1/search` `{guid, indexerId}` → sent to Prowlarr's download client

## Bazarr (`/api`, header `X-API-KEY`, case-insensitive)

- `GET /api/system/status` → `data.bazarr_version`
- `GET /api/badges` → `episodes`, `movies`, `providers`
- Wanted: `GET /api/episodes/wanted?start=0&length=50`, `GET /api/movies/wanted?start=0&length=50` → `{data, total}`
- Search all wanted: `PATCH /api/episodes/wanted`, `PATCH /api/movies/wanted`
- Search one: `PATCH /api/episodes/subtitles?seriesid=&episodeid=&language=&hi=&forced=`,
  `PATCH /api/movies/subtitles?radarrid=&language=&hi=&forced=`

## SABnzbd (`/api?mode=…`), checked against 5.1.3

`path` passed to `Api.call` is the query string; `apikey` and `output=json` are added. Numbers come as strings.
- Queue: `mode=queue&start=0&limit=500` → `queue.{paused, kbpersec, mbleft, timeleft "H:MM:SS" (or "D:HH:MM:SS"),
  speedlimit_abs (bytes/s, "0" = none), slots[{nzo_id, filename, status, mb, mbleft, percentage, timeleft, cat}]}`.
  `noofslots_total` can lag behind `slots`: count the slots.
- Pause/resume all: `mode=pause`, `mode=resume`
- Item: `mode=queue&name=pause|resume|delete&value=<nzo_id>` (`&del_files=1` on delete; no history entry)
- Move top: `mode=switch&value=<nzo_id>&value2=0` → `{result: {position, priority}}` (no `status` field)
- Speed limit: `mode=config&name=speedlimit&value=500K`; `value=0` clears it
- History: `mode=history&start=0&limit=200` → `history.slots[{nzo_id, name, status (Completed/Failed/…),
  fail_message, bytes, category, completed (unix time)}]`; retry `mode=retry&value=<nzo_id>`;
  delete `mode=history&name=delete&value=<nzo_id>` (answers `status: true` even for an unknown id)
- Categories: `mode=get_cats` → `["*", …]` ("*" = default)
- Add NZB: POST `mode=addfile&cat=…&priority=-2` (paused; -100 = default) with the file as multipart part `name`.
  Refused (not an NZB, empty NZB): `{status: false, nzo_ids: []}` without `error`.
- Errors come as HTTP 200 with `{status:false, error}`: ApiClient turns that into `ok=false`.

## NZBGet (JSON-RPC `/jsonrpc`, Basic auth)

`Api.call(svc, "POST", "", {method, params}, cb)`; `data` is the `result`.
- `version`, `status` (`DownloadRate` B/s, `RemainingSizeMB`, `DownloadPaused`, `DownloadLimit`)
- `listgroups` → `NZBID, NZBName, Status, FileSizeMB, RemainingSizeMB, DownloadedSizeMB, Category, Health`
- `pausedownload`, `resumedownload`, `rate(limitKB)` (0 = unlimited)
- `editqueue(Command, Param, IDs)` (v18+ signature): `GroupPause`, `GroupResume`, `GroupMoveTop`,
  `GroupDelete`, `HistoryRedownload`, `HistoryRetryFailed`, `HistoryDelete`. Answers `false` (not an
  error) for an unknown command.
- `listgroups(0)`: `Health`/`CriticalHealth` in per mille; ETA per item = remaining in queue order ÷
  `DownloadRate` (Soarr computes it, NZBGet doesn't send one). History entries of `Kind: "DUP"` are hidden.
- `history(false)` → `NZBID, Name, Status ("SUCCESS/ALL", "FAILURE/PAR"…), FileSizeMB, HistoryTime`
- Errors come as HTTP 200 with `{error:{message}}`: ApiClient turns that into `ok=false`.
- `editqueue` returns `false` (HTTP 200, no message) when it refuses (unknown id or command).
- A download in post-processing (status `PP_QUEUED`, `LOADING_PARS`, `VERIFYING_SOURCES`, `REPAIRING`,
  `VERIFYING_REPAIRED`, `RENAMING`, `UNPACKING`, `MOVING`, `EXECUTING_SCRIPT`, `PP_FINISHED`): `GroupDelete`
  answers `true` and does nothing; `PostDelete` (by NZBID) cancels it, and it goes to the history. Checked on
  NZBGet 26.3 (a script held the download in `EXECUTING_SCRIPT`). `Nzbget.remove` looks the state up first
  (a failed lookup is reported, not guessed) and tries the other command when one answers `false`.
- Only the reporting methods (`list…`, `status`, `history`, `version`, `config`, `log`) are sent again after a
  network change; `append`, `editqueue` and the like are reported instead (they may have arrived already).

## qBittorrent (WebUI API v2)

- Login handled by ApiClient (cookie, `Referer` header set to the base URL for CSRF checks).
  LAN-whitelisted setups work without login.
- **Login reply changed in 5.2.0**: up to 5.1 `200 "Ok."` / `200 "Fails."`; from 5.2 `204` (empty body)
  on success and `401 "Unauthorized"` on bad credentials. `403` = IP banned after too many failures.
  Session cookie may be named `QBT_SID_<port>` (the cookie jar doesn't care). ApiClient accepts both.
  5.2 also adds API keys (not supported yet).
- `GET /api/v2/app/version` (plain text), `GET /api/v2/app/webapiVersion` (plain text)
- `GET /api/v2/torrents/info?filter=all&sort=added_on&reverse=true`
- `GET /api/v2/transfer/info` → `dl_info_speed`, `up_info_speed`
- **qBittorrent 5 (WebAPI ≥ 2.11) renamed pause/resume to stop/start**
  (`/torrents/stop`, `/torrents/start`; filter `stopped` instead of `paused`; states `stoppedDL/UP`).
  Detect via `webapiVersion`.
- `POST /api/v2/torrents/delete` `{hashes, deleteFiles: "true"|"false"}`, `/torrents/recheck`
- `hashes=all` targets every torrent
- Alt speed: `POST /api/v2/transfer/toggleSpeedLimitsMode`, state `GET /api/v2/transfer/speedLimitsMode`
- Add: `POST /api/v2/torrents/add` as **multipart** (`{__multipart: true, urls: magnet}`)
- Download limit: `POST /api/v2/transfer/setDownloadLimit` `{limit: bytesPerSec}` (0 = unlimited);
  the current one is `dl_rate_limit` in `/transfer/info`.
- `speedLimitsMode` answers plain `1`/`0` (ApiClient parses it as a JSON number).
- `/torrents/add` answers `200 "Fails."` when nothing was added; Soarr treats that as an error.
  v5 option `stopped=true`, v4 `paused=true`. `urls` takes several links separated by newlines.
- `eta` 8640000 = unknown/infinite.

### Cover / interactive search (Sonarr 4, Radarr 7)
- Latest imports: `GET /api/v3/history?eventType=3&sortKey=date&sortDirection=descending&includeSeries=true`
  (Radarr: `includeMovie=true`); 3 = downloadFolderImported in both. Records carry the series/movie with images.
- `/api/v3/release` returns everything at once; filtering (approved, quality, size, protocol, indexer) and
  sorting are done on the device (`Arr.filterReleases/sortReleases`).
- Size limits (interactive search switch "Quality settings", next to the "Max size" slider; sizes in
  GB = 1024³ bytes, like `Format.bytes`). The server applies two checks, Soarr uses the lower:
  - `GET /qualitydefinition` → `minSize/maxSize/preferredSize` in MiB per minute of runtime
    (`maxSize: null` = no limit). Limit = maxSize × 1048576 × runtime × episodes (season pack: episodes
    in the season; Radarr: 1). Runtime 0 → no limit from this check. Server rejection: "too large".
  - `GET /config/indexer` → `maximumSize` in MiB for the whole release, 0 = none (Settings → Indexers →
    Maximum Size; Dos: Sonarr 5000, Radarr 8000). Rejection: "6.7 GB is too big, maximum size is 4.9 GB".
  The release line shows "server max X" only with the switch on or when the release is over it.
- Edit: `PUT /series/{id}` / `PUT /movie/{id}` with the full object; `?moveFiles=true` when `path` changed.

## ListenBrainz (Discover → Music, opt-in only; no key)

Approved by Dos (2026-12-09) for the music lists only, through `ApiClient::sendListenBrainz` (GET only, refused
while "Discover music online" is off). Base `https://api.listenbrainz.org/1`; paths starting `labs:` go to
`https://labs.api.listenbrainz.org` (tests: `SOARR_LB_URL`, `/1` and `/labs` under it).
- Trending: `/stats/sitewide/artists?range=week&count=&offset=` (some entries have `artist_mbid: null`: skipped).
- Top albums: `/stats/sitewide/release-groups?range=week` (`release_group_mbid`, `artist_mbids`).
- Similar: `labs:/similar-artists/json?artist_mbids=<one mbid>&algorithm=session_based_days_7500_session_300_contribution_5_threshold_10_limit_100_filter_True_skip_30`.
  Only one artist per request (a comma list gives an empty reply).
- Genre: `/lb-radio/tags?tag=&operator=or&count=60&pop_begin=70&pop_end=100` gives recording ids only, then
  `/metadata/recording/?inc=artist&recording_mbids=a,b,…` for their artists.
- No pictures: covers are on the Cover Art Archive (not approved). Pictures come from the user's Lidarr:
  `/artist/lookup?term=lidarr:<mbid>`, `/album/lookup?term=lidarr:<release-group mbid>` (`remotePoster` /
  `remoteCover` via images.lidarr.audio; `assets.fanart.tv/fanart/` → `/preview/` is ~7 KB instead of ~500 KB,
  Cover Art Archive `-1200.jpg` → `-250.jpg`).

## TMDB (Discover, opt-in only)

- Only via `ApiClient::sendTmdb` (`Api.call({type: "tmdb"}, "GET", path)`), refused unless Settings →
  "Discover online" is on and a key is there (Soarr's built-in key from `tmdb.key`, or the user's own). GET only. Base `https://api.themoviedb.org/3`
  (`SOARR_TMDB_URL` overrides it for tests).
- Key: a v3 API key goes in `api_key=`; a v4 read access token (JWT, three dot-separated parts) as
  `Authorization: Bearer`. Errors: `{status_code, status_message}`, shown as "TMDB: <status_message>".
- Lists: `/trending/{movie|tv}/week`, `/{movie|tv}/popular`, `/{movie|tv}/top_rated`; coming soon:
  `/discover/movie?sort_by=popularity.desc&primary_release_date.gte=<today>` (tv: `first_air_date.gte`).
  `page` (20 per page, `total_pages`), `language=en-US` from the phone's locale.
  Posters: `https://image.tmdb.org/t/p/w342<poster_path>` (grid size).
- Details (one request): `/{movie|tv}/<id>?append_to_response=credits,videos,external_ids&language=…&include_video_language=<lang>,en,null`
  (without `include_video_language` the videos are only those in `language`). Movie: `runtime`, crew `job:
  "Director"`; tv: `number_of_seasons`, `created_by`, `episode_run_time` (often empty). Videos: keep
  `site` YouTube/Vimeo, `type` Trailer/Teaser (the rest are clips and featurettes); opened in the browser
  (`https://www.youtube.com/watch?v=<key>`), Soarr itself never contacts YouTube.
- Ids for links: movie `imdb_id`; tv `external_ids.{imdb_id, tvdb_id}`. More ratings come from the user's own
  server: Radarr lookup `ratings.{imdb, tmdb, metacritic, rottenTomatoes, trakt}.value`; Sonarr lookup
  `ratings.{votes, value}` (one score). No ratings shown before the release date.
- Person: `/person/<id>?append_to_response=combined_credits` → `combined_credits.{cast, crew}` with
  `media_type` movie/tv; the same title can be in both (actor + producer): merge. Talk shows (genre 10767)
  and news (10763) are left out. Photos `w185`, backdrops `w780`.
- Adding goes through the user's server: Radarr `/movie/lookup?term=tmdb:<id>`, Sonarr 4
  `/series/lookup?term=tmdb:<id>` (verified on Dos's Sonarr 4.0.20); a result with `id` is in the library.
  Library items carry `tmdbId` (Radarr always; Sonarr 4 for most series) for marking.

