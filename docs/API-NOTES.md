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

## Whisparr (`/api/v3`), checked against 2.3.0 and 3.6.5

Both versions answer `/api/v3/system/status` with `appName` "Whisparr"; the major `version` tells them apart
(`Logic.test` says which type to add instead).

- **v2** (Sonarr-based): `/series` are sites, seasons are years (2005…), `/episode?seriesId=` are scenes with
  `releaseDate` ("2005-09-04", a calendar date) and **no** `episodeNumber` / `airDateUtc`. Hundreds of scenes per
  year are normal. Wanted: `sortKey=episodes.releaseDate`. Calendar rows carry `releaseDate` only.
  Lookup `/series/lookup?term=`, add like Sonarr (`languageProfileId` exists).
- **v3** (Radarr-based): `/movie` holds movies **and** scenes (`itemType` "movie" / "scene", `studioTitle`,
  `performerNames`, one `releaseDate`). Lookup: `/movie/lookup?term=` (movies) and `/lookup/scene?term=`
  (`[{foreignId, id, isExisting, movie}]`); matched by `foreignId`. Add, commands (`MoviesSearch`, `RefreshMovie`)
  and delete like Radarr.
- **v3 pictures**: scenes have a `screenshot` (sizes `-360`, `-180`), not a poster. The API route
  `/api/v3/mediacover/<id>/…` answers 404 in 3.6.5 (it looks in `MediaCover/<id>`, the files are in
  `MediaCover/movie/<id>`), so Soarr uses the static `/MediaCover/movie/<id>/…` path with `apikey`. That works
  when the server doesn't ask local addresses to log in (Authentication Required: "Disabled for local addresses");
  otherwise it redirects to the login page and the picture stays empty (no remote fallback: not approved).
- Root folders: `POST /rootfolder {path}` on both.
- **Search-result pictures** (Whisparr and Chaptarr): `images[].url` `/MediaCoverProxy/…` is the server's own proxy
  (same login rule as above); Soarr uses it instead of `remoteUrl`, which points at adult sites, StashDB,
  Hardcover or Goodreads (not approved). A remote picture is only used from TMDB / TVDB (`Arr.remoteOk`).

## Chaptarr (`/api/v1`, a Readarr fork), checked against 0.9.1000

Readarr itself is not supported (retired upstream, its metadata server is gone; Dos, 2026-12-11).

- `system/status` `appName` "Chaptarr". Library `/author` (title from `authorName`, `sortName` "pratchett, terry"),
  `/author/{id}`, `/book?authorId=` (hundreds per author: editions, translations). Every book is **one kind**:
  `mediaType` "ebook" or "audiobook" (plus `ebookMonitored` / `audiobookMonitored`); `seriesTitle` like
  "Discworld #1; Rincewind #1"; `releaseDate` can be null.
- Authors carry a flag per kind: `ebookMonitored` / `audiobookMonitored` (null: not kept as that kind), with
  `ebookRootFolderPath`, `…QualityProfileId`, `…MetadataProfileId` and `ebookStatistics` / `audiobookStatistics`.
  Setting only `monitored` in `PUT /author/{id}` changes nothing: set the per-kind flags.
- Quality profiles have `profileType` "ebook" / "audiobook"; metadata profiles `profileType` 1 (audiobook),
  2 (ebook), 0 ("None"). Root folders: `folderType` 0 (both), 1 (audiobooks), 2 (ebooks), with default profiles
  per kind; creating one needs the per-kind profile ids.
- **Add**: the web interface posts `/author/import` `{foreignAuthorId, authorName, mediaType: ebook|audiobook|both,
  manualFlag, searchForMissingBooks, <kind>MonitorExistingMode, <kind>Monitored, <kind>MonitorNewItems}` plus,
  for one kind, `rootFolder`, `qualityProfileId`, `metadataProfileId`, `monitor`, `tags`, for both
  `<kind>RootFolderPath`, `<kind>QualityProfileId`, `<kind>MetadataProfileId`, `<kind>Tags`. Answer 201 (the
  author; its `foreignAuthorId` can differ from the lookup's) or 202 `{pendingId, message}` (queued).
  Lookup `/author/lookup?term=`: no library `id`, even for authors already added, and Goodreads ids ("gr:1654")
  where the library keeps Hardcover ones ("hc:227859"). Library authors carry `links` with their Goodreads page
  (`…/author/show/1654.Name`): Soarr matches on that, and by name only when there is no Goodreads id and the name is
  unique (`Arr.markKnownAuthors`).
- **Delete** an author kept as both kinds needs `applyToBothFormats=true` (all of it) or `mediaType=ebook|audiobook`
  (only that kind: the author stays with the other, the removed kind's flag, folder and profiles turn null), else 409.
- **Edit** `PUT /author/{id}` with the per-kind fields; a profile of the other kind is refused (400 "incompatible
  with Audiobook").
- Monitor books `PUT /book/monitor {bookIds, monitored}`; commands `BookSearch {bookIds}`, `AuthorSearch {authorId}`,
  `RefreshAuthor {authorId}`, `MissingBookSearch`. Wanted `sortKey=releaseDate&includeAuthor=true` (books without a
  date are never wanted). Queue/history `includeAuthor`, `includeBook`; history `bookFileImported` = eventType 3.
- **Interactive search** `GET /release?bookId=` answers an **object** `{releases: […], hiddenReleases, indexersQueried…}`.
- Pictures like Lidarr: `/api/v1/mediacover/author/<id>/poster-250.jpg` (authors only have the `-250` / `-500` files;
  their image `url` already names `poster-250.jpg`), `/api/v1/mediacover/book/<id>/cover(-250|-500).jpg`.

## Prowlarr (`/api/v1`)

- `GET /api/v1/system/status`, `GET /api/v1/indexer`, `GET /api/v1/indexerstatus` (`disabledTill`)
- Test: `POST /api/v1/indexer/test` (full indexer object); `POST /api/v1/indexer/testall`
- Enable/disable: `PUT /api/v1/indexer/{id}` with full object
- Search: `GET /api/v1/search?query=…&type=search&limit=100` (slow, long timeout)
- Grab: `POST /api/v1/search` `{guid, indexerId}` → sent to Prowlarr's download client (an error when Prowlarr has
  none: "No download client available")
- `testall` answers 400 with the per-indexer results `[{id, isValid, validationFailures}]` when one fails
- Statistics `GET /api/v1/indexerstats` → `{indexers: [{indexerId, indexerName, numberOfQueries, numberOfGrabs,
  numberOfFailedQueries, averageResponseTime}], userAgents, hosts}`; history `GET /api/v1/history?page=&pageSize=`
  (`eventType` indexerQuery / indexerRss / releaseGrabbed / indexerAuth, `data.query`, `data.queryResults`,
  `data.grabTitle`, `data.source`, `successful`); `/health` like the other *arrs

## Bazarr (`/api`, header `X-API-KEY`, case-insensitive)

- `GET /api/system/status` → `data.bazarr_version`
- `GET /api/badges` → `episodes`, `movies`, `providers`
- Wanted: `GET /api/episodes/wanted?start=0&length=50`, `GET /api/movies/wanted?start=0&length=50` → `{data, total}`
- Wanted records (1.6, from its API code): episodes `{seriesTitle, episode_number "1x03", episodeTitle,
  missing_subtitles: [{name, code2, code3, forced, hi}], sonarrSeriesId, sonarrEpisodeId}`, movies `{title,
  missing_subtitles, radarrId}`
- Search: `PATCH /api/series?seriesid=…&action=search-missing`, `PATCH /api/movies?radarrid=…&action=search-missing`
  (one series or movie); all wanted: `PATCH /api/series?action=search-wanted` and `PATCH /api/movies?action=search-wanted`
  (there is no PATCH on `/…/wanted`)
- History `GET /api/episodes/history|/api/movies/history?start=&length=` → `{data: [{…, timestamp (text), action,
  language, provider, score}], total}`; `action` as Bazarr's web UI names it: 0 deleted, 1 downloaded, 2 manual,
  3 upgraded, 4 uploaded, 5 synced, 6 translated, 7 extracted
- Providers `GET /api/providers` → `{data: [{name, status, retry}]}`: only providers with trouble (throttled);
  reset `POST /api/providers?action=reset`
- Health `GET /api/system/health` → `{data: [{object, issue}]}`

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

## Editor endpoints (several at once)

- Sonarr `PUT /api/v3/series/editor {seriesIds, monitored}`, `DELETE /api/v3/series/editor {seriesIds, deleteFiles}`
  (a body on DELETE: ApiClient sends it through `sendCustomRequest` with a QIODevice). Radarr the same with
  `/movie/editor` and `movieIds` (also `addImportExclusion`); Lidarr `/api/v1/artist/editor` (`artistIds`),
  Chaptarr/Readarr `/api/v1/author/editor` (`authorIds`). Search: Radarr `MoviesSearch {movieIds: [...]}`; Sonarr
  `SeriesSearch` takes one `seriesId` (one command each), Lidarr `ArtistSearch`, Chaptarr `AuthorSearch` likewise.
- Checked against the mock only (writes to the library).

## Download details

- NZBGet `loadlog [NZBID, 0, count]` → `[{ID, Kind (INFO/WARNING/ERROR/DETAIL), Time (s), Text}]`, for queue and
  history items (checked on the NZBGet test server: "Post-process-script … failed"); `listfiles [0, 0, NZBID]`
  (queue only; empty for history).
- SABnzbd `mode=get_files&value=<nzo_id>` → `{files: [{filename, mb, mbleft, status}]}`; history slots carry
  `stage_log: [{name, actions: [text]}]` and `fail_message`.
- qBittorrent `GET /api/v2/torrents/files?hash=`, `/torrents/trackers?hash=` (status 0 disabled … 4 not working;
  pseudo-trackers "** [DHT] **" etc.), `/sync/torrentPeers?hash=&rid=0` → `peers: {"ip:port": {client, progress,
  dl_speed, up_speed}}`.
- Transmission `torrent-get {ids: [hash], fields: [files, fileStats, trackerStats, peers]}`; Deluge
  `core.get_torrent_status [id, [files, file_progress, trackers, tracker_status, peers]]` (checked on both).

## Manual import (Sonarr v4, Radarr v5, Whisparr, Lidarr 3.1, Chaptarr 0.9)

- `GET /api/v3/manualimport?downloadId=<queue record's downloadId>&filterExistingFiles=true` → files:
  `path`, `relativePath`, `size`, `series` + `seasonNumber` + `episodes` (Sonarr) or `movie` (Radarr), `quality`,
  `languages`, `releaseGroup`, `downloadId`, `indexerFlags`, `releaseType` (Sonarr), `rejections: [{reason, type}]`
  (`permanent` / `temporary`). Read-only: it only looks at the download's folder.
- Import: `POST /api/v3/command {name: "ManualImport", importMode: "auto"|"move"|"copy", files: [{path, seriesId,
  episodeIds, quality, languages, releaseGroup, downloadId, indexerFlags, releaseType} | {path, movieId, …}]}`.
- Lidarr (`/api/v1/manualimport`, same parameters): files with `artist`, `album`, `albumReleaseId`, `tracks`,
  `quality`, `rejections`, `disableReleaseSwitching`. Import files: `{path, artistId, albumId, albumReleaseId, trackIds,
  quality, downloadId, indexerFlags, disableReleaseSwitching}`; true when the user picked the release (Lidarr then
  keeps it). An album has several releases (`album.releases`, one `monitored`); `GET /track?albumReleaseId=` gives
  one release's tracks (`?albumId=` those of the monitored one). A rejection like "Album match is not close enough"
  is `permanent` but a manual import still goes through.
- Chaptarr (`/api/v1/manualimport`): files with `author`, `book`, `editionId`, `edition` (`isEbook`,
  `foreignEditionId`), `quality`. Import files: `{path, authorId, bookId, editionId, foreignEditionId, quality,
  downloadId, indexerFlags, disableReleaseSwitching}`. Books are per kind (`mediaType` ebook / audiobook);
  `GET /edition?bookId=` gives a book's editions (`isEbook`, `monitored`).
- Sonarr/Radarr: checked against the documented API only (Dos's queues were empty on 2026-12-17; importing writes to
  the library). Lidarr 3.1.6 and Chaptarr 0.9.1000 checked in Docker (2026-12-24) by folder
  (`?folder=`) with test files: both imported with these fields ("Manually imported 2 files").

## Transmission (RPC; checked against 4.1.5 in Docker, 2026-12-16)

- `POST /transmission/rpc` `{method, arguments}` → `{result: "success" | what went wrong, arguments}`. An unknown
  method answers 200 with `result` "no method name" / "method name not recognized".
- **Session code**: a request without the current `X-Transmission-Session-Id` gets `409` with a new one in that
  header; send again with it (ApiClient keeps it per address). Basic auth when set; wrong login `401`.
- `torrent-get {fields}` → `torrents`: `hashString`, `status` (0 stopped, 1 check wait, 2 checking, 3 download wait,
  4 downloading, 5 seed wait, 6 seeding), `error` (3 = local error, 1/2 tracker), `percentDone`, `sizeWhenDone`,
  `leftUntilDone`, `rateDownload/Upload`, `eta` (−1/−2 unknown), `uploadRatio` (−1 none), `labels`, `addedDate`,
  `doneDate`, `metadataPercentComplete` (magnet still fetching).
- `ids` takes hash strings; leaving `ids` out means every torrent. `torrent-start/stop/verify`,
  `torrent-remove {delete-local-data}`. Changes show up a moment later (stop: status still 4 right after).
- `torrent-add {filename: magnet or URL | metainfo: base64, paused}` → `torrent-added` / `torrent-duplicate`; a bad
  file: `result` "invalid or corrupt torrent file".
- `session-get {fields}`: `version` ("4.1.5 (hash)"), `speed-limit-down` (kB/s, 1000 bytes) +
  `speed-limit-down-enabled`, `alt-speed-enabled`, `download-dir`. `session-set` changes them.
  `session-stats` → `downloadSpeed`, `uploadSpeed`.
- `free-space {path}` → `size-bytes` and `totalSize` (−1 and an error `result` when the folder doesn't exist).

## Tautulli (checked against Tautulli 2.19.2 connected to Dos's Plex, 2026-12-17: read-only, with a real stream)

- `GET /api/v2?apikey=…&cmd=…` → `{response: {result: "success"|"error", message, data}}` (a wrong key: result
  "error", message "Invalid apikey", HTTP 200). `get_tautulli_info` (`tautulli_version`), `get_activity`
  (`stream_count`, `total_bandwidth` kbit/s, `sessions: [{session_key, session_id, media_type, title,
  grandparent_title, parent_media_index, media_index, friendly_name, player, state, progress_percent,
  transcode_decision, stream_video_full_resolution, bandwidth, location (lan|wan), thumb, grandparent_thumb}]`),
  `get_history` (`start`, `length` → `{recordsFiltered, data}`), `get_home_stats` (`time_range`, `stats_count` →
  `[{stat_id, stat_title, rows}]`), `terminate_session` (`session_id`, `message`; Plex Pass), `pms_image_proxy`
  (`img`, `width`, `fallback`) for pictures.

## Tracearr (checked against Tracearr 3.4.0 in Docker, supervised image, with the Jellyfin test server, 2026-12-24)

- Public API, key `trr_pub_…` (Settings → Data & API → API) as `Authorization: Bearer`. A wrong key: 401 with
  `{message: "Invalid API key format"}` (or "Missing or invalid Authorization header").
- `GET /api/v1/public/health` → `{status: "ok", version: "v3.4.0", servers: [{name, type, online, activeStreams}]}`
  (the connection test).
- `GET /api/v2/public/streams` → `{data: [{id (uuid), username, media_type (movie | episode | track …), media_title,
  show_title, season_number, episode_number, year, state (playing | paused), progress_ms, duration_ms, player,
  product, platform, is_transcode, video_decision (directplay | copy | transcode), bitrate (kbit/s), resolution
  ("720p"), poster_url (proxied, may be null)}], summary: {total, transcodes, total_bitrate}}`.
- `GET /api/v2/public/history?pageSize=&cursor=` → `{data: [... + user {username}, started_at, stopped_at,
  percent_complete, watched], meta: {nextCursor}}`: pages by cursor (no total).
- `GET /api/v2/public/top-media?media_type=movie|show&days=30&pageSize=5` → `{data: [{title, year, plays,
  watch_time_ms, unique_users}]}`.
- Stop a stream: `POST /api/v1/public/streams/<id>/terminate {reason}` → `{success, message}`; 404 "Session not
  found"; 500 with the reason when the player can't be controlled ("Client does not support remote control").
- The OpenAPI description is embedded in docs.tracearr.com/api (v1 and v2); each install serves it at
  `/api/v1/public/docs` (with the key). Posters were null on the test server (no metadata): not checked.
- Test setup (owner by Better Auth `POST /api/v1/auth/sign-up/email`, Jellyfin by
  `POST /api/v1/auth/jellyfin/connect-api-key`, key by `POST /api/v1/settings/api-key/regenerate` with `{}`): only
  for the test container.

## Jackett (checked against Jackett v0.25.257 in Docker, linuxserver image, without trackers, 2026-12-24)

- Search: `GET /api/v2.0/indexers/all/results?apikey=&Query=` → `{Results: [{Title, Tracker, TrackerId,
  CategoryDesc, Size, PublishDate, Seeders, Peers, Grabs, Link, MagnetUri, Details, Guid}], Indexers: [{ID, Name,
  Results, Error}]}` (the trackers that failed). A wrong key: 401.
- The rest (`/api/v2.0/indexers?configured=true`, `/indexers/<id>/test` POST, `/server/config`) wants the web
  interface's session: without it 302 to `/UI/Login`. Login: `POST /UI/Dashboard` form `password=` (empty when no
  admin password is set) → 302 to `/UI/Dashboard` and a cookie. A wrong password gets the same 302, then 401 on the
  next call (so ApiClient reports a login failure for a 401 after logging in). `/server/config` holds `app_version`
  and the real `api_key` (the connection test compares it: Jackett's own caps don't check the key).
- Indexers: `{id, name, type (public | private | semi-private), configured, last_error, site_link}`.

## Newznab / Torznab (checked against Dos's Prowlarr 3.2.1 feeds, NZBgeek and YTS, read-only, 2026-12-24)

- `<address>/api?t=caps|search&apikey=&q=&cat=&limit=&extended=1`; Prowlarr's feed for indexer N:
  `http://nas:9696/N` (Prowlarr's key), Jackett's: `…/api/v2.0/indexers/<id>/results/torznab`.
- XML: RSS `<item>` with `title`, `guid`, `link`, `comments`, `pubDate`, `size`, `category`, `enclosure url length
  type` (application/x-nzb or application/x-bittorrent), `newznab:attr` / `torznab:attr` (`grabs`, `seeders`,
  `peers`, `infohash`, `magneturl`, `category`…), `prowlarrindexer`. Caps: `server title`, `limits`, `categories`
  with `subcat`. ApiClient turns both into JSON (`newznabAnswer`).
- Errors: `<error code description/>` (100 wrong key, 429 limit reached…) with HTTP 200 or 4xx; Prowlarr answers a
  wrong key with 401, also for `t=caps` (so the test uses caps and costs no search).
- Usenet indexers count API calls per day: the overview makes no request for this type; searches only when asked.

## Mylar3 (checked against Mylar3 0dcf7c2 in Docker, linuxserver image, and on Dos's NAS, 2026-12-25)

- Headphones' API: `GET /api?apikey=&cmd=` (ApiClient adds /api and the key). Its API must be switched on (Settings →
  Web Interface: Enable API, then generate a key); off: `{success: false, error: {code: 460, message: "API not
  enabled"}}` with HTTP 200, a wrong key "Incorrect API key". The reference in its repository is Headphones'
  (artists, albums): the real fields are in `mylar/api.py`.
- Reading: `getVersion` → `{success, data: {current_version (git hash), install_type}}`; `getIndex` → `data: [{id
  (= ComicVine volume id), name, imageURL (ComicVine), status (Active, Paused, Loading, Error), publisher, year,
  latestIssue, totalIssues}]`; `getComic&id` → `data: {comic: [..], issues: [{id, name, number, releaseDate,
  issueDate, status (Wanted, Skipped, Downloaded, Snatched, Archived, Ignored)}], annuals}`; `getWanted` → `{issues:
  [{ComicName, Issue_Number, IssueName, IssueDate, Status, ComicID, IssueID}]}` (no success wrapper);
  `getUpcoming&include_downloaded_issues=Y` → a plain list (this week, library comics only); `getHistory` → `data`:
  rows of its snatched table (ComicName, Issue_Number, Size, DateAdded "yyyy-MM-dd HH:mm:ss", Status, Provider,
  ComicID, IssueID).
- `findComic&name` asks ComicVine with Mylar3's own key: without one HTTP 500 with an HTML error page.
- Actions answer `"OK"` (plain): `addComic&id`, `queueIssue&id` (wanted + search), `unqueueIssue&id` (skipped),
  `pauseComic`, `resumeComic`, `refreshComic`, `forceSearch` (waits until done), `delComic&id&directory=true|false`
  (with or without its files). They are GETs too: not repeated after a network change (safeToRepeat).
- `refreshComic` (0dcf7c2) starts the refresh, then fails building its answer (a format string bug in `_refreshComic`):
  HTTP 500 with a traceback naming it; Soarr counts that as submitted. Its 500 pages name the failing function
  (`_findComic` without a ComicVine key), so the hint can say which.
- `getArt&id` serves a comic's cover from Mylar3's cache (it fetches it from ComicVine itself): Soarr's covers, so
  the phone only talks to Mylar3. No weekly pull list in the API (only its web page).

## ComicVine (Discover → Comics, opt-in only, the user's own key; approved by Dos 2026-12-25)

- Only through `ApiClient::sendComicVine` (`Api.call({type: "comicvine"}, "GET", "/issues/?…")`): refused unless
  "Discover comics online" is on and a key is set; GET only; the key (`api_key=`) and `format=json` added there; a
  User-Agent is needed. Base `https://comicvine.gamespot.com/api` (`SOARR_CV_URL` for tests).
- Answers `{error: "OK", status_code: 1, results}`; errors with another `status_code` (100 "Invalid API Key" with
  HTTP 401, 101 "Object Not Found", 107 rate limit). About 200 requests per resource per hour per key.
- Lists: `/issues/?filter=store_date:<from>|<to>&sort=store_date:desc&field_list=…` (new this week);
  `filter=issue_number:1,store_date:…` (new series); `start_year` filters on volumes are ignored.
- No future issues at all (no store dates for coming weeks, no cover dates months ahead; checked 2026-12-25), no
  ratings, no popularity: no "coming soon", "popular" or "top rated" rows.
- Issues can't be filtered by publisher: the publisher rows take the last two weeks' issues (up to 3 × 100) and look
  their series up 100 at a time (`/volumes/?filter=id:1|2|3&field_list=id,publisher`), kept 30 minutes.
- `/volume/4050-<id>/` (details: name, start_year, publisher, count_of_issues, deck, description HTML, image,
  last_issue), `/search/?query=&resources=volume`. Covers: `image.medium_url` / `super_url` on
  comicvine.gamespot.com (the image loader lets them through only while the switch is on).

## Tankarr (checked against Tankarr 0.24.3 on Dos's NAS, 2026-12-27)

- FastAPI under `/api`, the key in `X-Api-Key` (Settings → Security → API key; a key in the query gets 401). Errors
  `{detail: "…"}`, on invalid input (422) `{detail: [{loc, msg, type}]}` (`extractError` reads both). Any other
  path than the front page answers `{"detail":"Authentication required"}` until logged in, so the service dialog's
  key button opens the front page (no `keyPage`).
- `GET /api/system/status` → `{version}`; `GET /api/manga` (the library: id (uuid), title, year, authors, status,
  cover_url (its metadata source's, e.g. images.mangabaka.dev; Dos allowed them 2026-12-27), monitor_mode,
  `library_count {unit, downloaded_count, expected_count, missing_count}`, `last_library_update`, last_check_error);
  `GET|PATCH|DELETE(?delete_files=)` `/api/manga/{id}` (PATCH: monitor_mode all|future|existing|none|on_completion).
- `GET /api/manga/{id}/units` → `{series_unit, books: [{key "volume:1", volume, owned, status, ignored,
  volume_monitor_state automatic|monitored|ignored, chapter_range {first, last}}]}`;
  `PATCH /api/manga/{id}/volumes/{v}/monitoring {state}`; `POST /api/manga/{id}/search`, `/refresh`.
- `GET /api/wanted` → per series `{manga, chapters: [{volume, chapter}], no_sources}` (series with nothing missing
  too: left out); `POST /api/wanted/search`.
- `GET /api/search?q=` (its catalogue; slow, up to a minute) → `{results: [{id "mb:997", provider "catalogue", title,
  in_library, library_manga_id, external_sources [{source "anilist", url ".../manga/30042"}]}]}`;
  `POST /api/manga {manga_id, provider, language, monitor_mode, series_unit automatic|chapters|volumes, search_now}`.
- Queue: `GET /api/jobs`, `GET /api/torrents` (status queued|downloading|completed|importing|imported|failed, qbit_state,
  progress 0..1, size_bytes, manga_title, manga_cover_url, message); `POST /api/torrents/{id}/import
  {confirm_language}` (a 34-volume pack took over 5 minutes and goes on after the request timed out; scans its text
  recognition can't read are refused: "confirm the language to import them"), `POST /api/torrents/{id}/retry`.
- Setup gotchas (not settings in its web interface, only environment variables): `TANKARR_QBITTORRENT_SAVE_PATH`
  (default `/data/downloads/tankarr`, given to its qBittorrent category; must be the folder as qBittorrent sees it)
  and `TANKARR_TORRENT_DOWNLOAD_DIR` (the same folder as Tankarr sees it; without it no import: "torrent download
  mount is not configured").

## AniList (Discover → Manga, opt-in only, no key; approved by Dos 2026-12-27)

- Only through `ApiClient::sendAniList` (`Api.call({type: "anilist"}, "POST", "", {query, variables})`): refused
  unless "Discover manga online" is on, and for any query with "mutation"; base `https://graphql.anilist.co`
  (`SOARR_AL_URL` for tests). Answers `{data}` (unwrapped) or `{errors: [{message, status}]}` ("AniList: …").
- `Page(page, perPage) { pageInfo { hasNextPage } media(type: MANGA, sort: TRENDING_DESC | POPULARITY_DESC |
  SCORE_DESC, isAdult: false, genre) {…} }`, `search:` with `SEARCH_MATCH`, `Media(id)` with description and staff
  (story / art roles are the authors). Covers on s4.anilist.co (the image loader lets them through only while the
  switch is on). About 90 requests a minute.

## Proxmox VE (from its API docs; not checked against a real server)

- `https://host:8006/api2/json`, `Authorization: PVEAPIToken=user@realm!tokenid=secret` (Datacenter → Permissions
  → API Tokens; a token without "privilege separation" has the user's rights). Answers `{data: …}`; 401 text
  "authentication failure". `GET /version`, `GET /cluster/resources` (nodes, qemu, lxc, storage: `type`, `node`,
  `vmid`, `name`, `status`, `cpu` 0..1, `maxcpu`, `mem`, `maxmem`, `disk`, `maxdisk`, `uptime`, `template`),
  `POST /nodes/{node}/{qemu|lxc}/{vmid}/status/{start|shutdown|stop|reboot}` → a task id (UPID).
- Usually a self-signed certificate: "Accept invalid certificates" in the service.

## Unraid 7 API (GraphQL; from its docs, not checked against a real server)

- `POST /graphql {query, variables}`, key in `x-api-key` (Settings → Management Access → API Keys). Errors:
  `{errors: [{message}]}` (also with HTTP 200). Queries used: `info { os { hostname release } versions { core {
  unraid } } }`, `array { state capacity { kilobytes { free used total } } disks/parities/caches { name size temp
  status fsSize fsFree fsUsed } }`, `docker { containers { id names image state status autoStart } }`, `vms {
  domains { id name state } }`; mutations `docker { start(id:) / stop(id:) { id state } }`, `vm { start(id:) /
  stop(id:) }`. Field names may differ between versions: each part is its own query.

## Seerr (Overseerr / Jellyseerr; checked against Seerr 3.5.2 in Docker with a Jellyfin 12.4 test server, 2026-12-17)

- `/api/v1`, key in `X-Api-Key` (Settings → General). `/status` (`{version}`) answers without the key; everything else
  without it or with a wrong one: 403 `{"error": "You do not have permission to access this endpoint"}`. Before
  setup (no media server connected) even the right key gets 403.
- `GET /request/count` → `{total, movie, tv, pending, approved, declined, processing, available, completed}`.
- `GET /request?take=&skip=&filter=all|pending|approved|processing|available|declined&sort=added` →
  `{pageInfo: {pages, pageSize, results (total), page}, results: [{id, status (1 pending, 2 approved, 3 declined,
  4 failed, 5 completed), type (movie|tv), createdAt, canRemove, seasons: [{seasonNumber, status}], media: {tmdbId,
  mediaType, status (1 unknown, 2 pending, 3 processing, 4 partly available, 5 available)}, requestedBy:
  {displayName, jellyfinUsername, …}}]}`. No title: `GET /movie/{tmdbId}` (`title`, `releaseDate`) and
  `/tv/{tmdbId}` (`name`, `firstAirDate`), which Seerr looks up on TMDB itself.
- `POST /request/{id}/approve` and `/decline` (200), `DELETE /request/{id}` (204), `POST /request {mediaType,
  mediaId, seasons: "all"|[n]}` (201). An admin's (and the API key's) requests are approved at once.
- Jellyfin 12 for the test chain: `Authorization: MediaBrowser Client=…, Token=…` (not X-Emby-Authorization); the
  old Jellyseerr 2.7.3 image could no longer log in to it.

## rTorrent (XML-RPC; checked against rTorrent 0.16.28 in Docker, crazymax/rtorrent-rutorrent, 2026-12-17)

- `POST <address>/RPC2` (ruTorrent's web server or rTorrent's own port; Soarr adds `/RPC2` when the address doesn't
  end with it), `text/xml` methodCall; basic auth when the web server asks. Answers `<i8>` for numbers; a fault:
  `<fault>` with `faultCode` / `faultString` ("method 'x' not defined", "Could not find info-hash.").
- List: `d.multicall2 ["", "main", "d.hash=", "d.name=", …]` → one array per torrent in the fields' order.
  `d.is_open` / `d.is_active` / `d.complete` / `d.hashing`; `d.ratio` in thousandths; `d.custom1` = ruTorrent's
  label, URL-encoded; `d.load_date`, `d.timestamp.finished`; a magnet still fetching is named "<HASH>.meta".
- Start: `d.open` + `d.start`; stop (as ruTorrent): `d.stop` + `d.close`; `d.check_hash`; `d.erase` (files stay,
  unless ruTorrent's erasedata plugin sees `d.custom5` = "1" first). Several at once: `system.multicall
  [[{methodName, params}]]` → `[[value] | {faultCode, faultString}]`.
- Add: `load.start` / `load.normal` (paused) `["", url]`, `load.raw_start` / `load.raw` `["", <base64>]`.
- Speeds: `throttle.global_down.rate`, `throttle.global_up.rate`; limit `throttle.global_down.max_rate` (bytes/s,
  0 = none) and `….set ["", bytes]`. No alternative speed. `d.free_diskspace` per torrent.
- Details: `f.multicall [hash, "", "f.path=", "f.size_bytes=", "f.completed_chunks=", "f.size_chunks="]`,
  `t.multicall` (`t.url=`, …; "dht://" left out), `p.multicall` (`p.address=`, `p.client_version=`, …).
- The test container's DHT was "auto": switched off (`dht.mode.set disable`, `protocol.pex.set 0`).

## Deluge (web JSON-RPC; checked against Deluge 2.2.0 in Docker, 2026-12-16)

- `POST /json` `{method, params, id}` → `{result, error: null | {message, code}, id}`, always HTTP 200.
- **Login**: `auth.login [password]` → `result` true (cookie `_session_id`) / false. Without it every call answers
  error code 1 "Not authenticated". No username.
- **The web interface talks to a separate daemon** and may not be connected to it (after a restart): then
  `web.update_ui` says `connected: false` and daemon methods (`core.*`, `daemon.*`) answer code 2 "Unknown method".
  `web.get_hosts` → `[[id, host, port, status]]`, `web.connect [id]` → the daemon's method list. Soarr connects to
  the first host (Deluge.js `daemon()`).
- `web.update_ui [fields, {}]` → `{connected, torrents: {id: {…}}, stats: {download_rate, upload_rate,
  max_download (KiB/s, −1 none), free_space}}`. Fields: `name`, `state` (Downloading, Seeding, Paused, Checking,
  Queued, Error, Moving, Allocating), `progress` (0–100), `total_wanted`, `total_done`,
  `download/upload_payload_rate`, `eta` (0 = none), `ratio` (−1 none), `num_seeds`, `num_peers`, `label`,
  `time_added`, `completed_time` (floats), `is_finished`, `message`.
- `core.pause_torrents [ids]`, `core.resume_torrents [ids]`, `core.force_recheck [ids]`,
  `core.remove_torrents [ids, remove_data]` (→ list of [id, error] that failed), `core.set_config
  [{max_download_speed}]`, `core.get_free_space` (−1 when the folder is missing), `daemon.get_version` ("2.2.0";
  `daemon.info` doesn't exist in 2.x).
- Add: `core.add_torrent_magnet [uri, {add_paused}]`, `core.add_torrent_url [url, opts]`,
  `core.add_torrent_file [filename, base64, opts]` (bad file: error "Unable to add torrent file!").
- No alternative speed (only through its scheduler plugin).
- The test container joins the public DHT by default: switched off there (dht, lsd, utpex, upnp, natpmp) so test
  servers don't reach out either. Same for Transmission (dht, pex, lpd, port forwarding).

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

## Open Library (Discover → Books, opt-in only; no key)

Approved by Dos (2026-12-11) for the book lists, covers included, through `ApiClient::sendOpenLibrary` (GET only,
refused while "Discover books online" is off; `User-Agent: Soarr (Sailfish OS app)`, Open Library asks clients to
name themselves). Base `https://openlibrary.org` (tests: `SOARR_OL_URL`); covers `https://covers.openlibrary.org`
via `Api.coverBase()` ("" while off; tests: `SOARR_OL_COVERS`), and the image loader refuses its hosts while off.

- Trending: `/trending/weekly.json?limit=20&page=N` and `/trending/yearly.json` → `{works: [{key: "/works/OL…W",
  title, author_name[], first_publish_year, cover_i}]}`.
- Genres: `/subjects/<key>.json?limit=20&offset=N` → `{works: [{key, title, authors: [{name}], first_publish_year,
  cover_id}]}` (note `cover_id` here, `cover_i` above).
- Work: `/works/OL…W.json` → `description` (a string or `{type, value}`), `subjects[]`, `first_publish_date`.
  Old work ids answer a redirect stub (`{location}` only).
- ISBNs of all editions: `/search.json?q=key:/works/OL…W&fields=key,isbn,author_name&limit=1` (hundreds; Soarr tries
  ISBN-13s first, at most 4).
- Covers: `/b/id/<cover id>-M.jpg` (rows), `-L.jpg` (book page). About half of them answer 302 to archive.org
  (`/download/m_covers_…zip/…`), where Open Library keeps them. archive.org is approved with the covers (Dos,
  2026-12-11): the image loader lets it through only while book discovery is on, like Open Library itself.

### Adding a book in Chaptarr

- `GET /api/v1/book/lookup?term=isbn:<isbn>` finds the edition's book exactly (Open Library work ids are not
  accepted: `ol:`, `olid:` find nothing). Results carry `localEbookBooks` / `localAudiobookBooks`: what the library
  already has of it per kind (`monitored`, `hasFiles`). The title can be from a foreign edition ("Der Hobbit");
  `foreignBookId` is the work.
- `POST /api/v1/book` with the lookup result, as the web interface sends it: `id: 0`, `mediaType` and only that
  kind's `<kind>Monitored`, `monitored: true`, an edition monitored, `addOptions.searchForNewBook`, and `author` with
  that kind's root folder and profiles, `<kind>Monitored`, `<kind>MonitorNewItems: "none"`,
  `addOptions: {monitor: "specificBook", booksToMonitor: [foreignBookId]}` (a new author gets only this book
  monitored). Answer 201 (the book; an existing one is monitored) or 202 `{pendingId, message}` (queued).
  For an author already in the library the posted author settings are ignored (checked: new-items, profiles and
  folder stayed as they were).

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
- At times every app gets a browser check instead (HTML, HTTP 200; seen 2026-12-12, gone by 2026-12-24): ApiClient
  turns a non-JSON answer from ListenBrainz or Open Library into an error that says so, shown under the row.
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

