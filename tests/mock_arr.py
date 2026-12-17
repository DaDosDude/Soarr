# Mock Sonarr + Radarr (/api/v3) for the API tests and the page harness.
# Shapes follow Sonarr v4 / Radarr v5 responses (trimmed). Both apps share one
# server: /series vs /movie, and queue/history/release tell them apart by query.
import json, datetime

def iso(days):
    return (datetime.datetime.utcnow() + datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")

# remoteUrl/remotePoster point at this mock (404): an unresolvable host made image loads race page
# teardown in Qt ("QNetworkReplyImplPrivate::error: Internal problem") and the page test flaky.
def poster(kind, i):
    return [{"coverType": "poster", "url": "/MediaCover/%s/poster.jpg?lastWrite=1" % i,
             "remoteUrl": "http://127.0.0.1:8765/remote-image/%s%s.jpg" % (kind, i)}]

def season(n, have, want, total, mon=True):
    return {"seasonNumber": n, "monitored": mon,
            "statistics": {"episodeFileCount": have, "episodeCount": want, "totalEpisodeCount": total,
                           "sizeOnDisk": have * 1500000000, "percentOfEpisodes": 100.0 * have / max(want, 1)}}

SERIES = [
    {"id": 1, "title": "The Expanse", "sortTitle": "expanse", "year": 2015, "status": "ended",
     "network": "Prime Video", "monitored": True, "added": "2023-01-02T10:00:00Z", "runtime": 45,
     "overview": "Humanity has colonized the solar system.", "images": poster("series", 1),
     "path": "/tv/The Expanse", "qualityProfileId": 1, "seasonFolder": True, "seriesType": "standard",
     "seasons": [season(0, 0, 0, 2, False), season(1, 2, 3, 3)],
     "statistics": {"seasonCount": 1, "episodeFileCount": 2, "episodeCount": 3, "totalEpisodeCount": 5,
                    "sizeOnDisk": 3000000000}},
    {"id": 2, "title": "Andor", "sortTitle": "andor", "year": 2022, "tmdbId": 83867, "status": "continuing",
     "network": "Disney+", "monitored": True, "added": "2024-05-01T10:00:00Z", "nextAiring": iso(3),
     "overview": "A thief becomes a rebel.", "images": poster("series", 2), "path": "/tv/Andor",
     "qualityProfileId": 1, "seasonFolder": True, "seriesType": "standard",
     "seasons": [season(1, 1, 1, 1)],
     "statistics": {"seasonCount": 1, "episodeFileCount": 1, "episodeCount": 1, "totalEpisodeCount": 2,
                    "sizeOnDisk": 1500000000}},
]

EPISODES = [
    {"id": 101, "seriesId": 1, "seasonNumber": 1, "episodeNumber": 1, "title": "Dulcinea",
     "airDateUtc": "2015-12-14T02:00:00Z", "hasFile": True, "monitored": True, "episodeFileId": 1001},
    {"id": 102, "seriesId": 1, "seasonNumber": 1, "episodeNumber": 2, "title": "The Big Empty",
     "airDateUtc": "2015-12-15T02:00:00Z", "hasFile": True, "monitored": True, "episodeFileId": 1002},
    {"id": 103, "seriesId": 1, "seasonNumber": 1, "episodeNumber": 3, "title": "Remember the Cant",
     "airDateUtc": "2015-12-22T02:00:00Z", "hasFile": False, "monitored": True, "episodeFileId": 0},
    {"id": 104, "seriesId": 1, "seasonNumber": 0, "episodeNumber": 1, "title": "Special",
     "airDateUtc": "2016-01-01T02:00:00Z", "hasFile": False, "monitored": False, "episodeFileId": 0},
    {"id": 201, "seriesId": 2, "seasonNumber": 1, "episodeNumber": 1, "title": "Kassa",
     "airDateUtc": "2022-09-21T02:00:00Z", "hasFile": True, "monitored": True, "episodeFileId": 2001},
    {"id": 202, "seriesId": 2, "seasonNumber": 1, "episodeNumber": 2, "title": "Upcoming",
     "airDateUtc": iso(3), "hasFile": False, "monitored": True, "episodeFileId": 0},
]

MOVIES = [
    {"id": 1, "title": "Dune", "sortTitle": "dune", "year": 2021, "tmdbId": 438631, "status": "released", "monitored": True,
     "hasFile": True, "isAvailable": True, "sizeOnDisk": 9000000000, "runtime": 155, "studio": "Legendary",
     "added": "2023-03-01T10:00:00Z", "inCinemas": "2021-09-15T00:00:00Z", "digitalRelease": "2021-10-21T00:00:00Z",
     "genres": ["Science Fiction", "Adventure"], "overview": "Paul Atreides travels to Arrakis.",
     "images": poster("movie", 1), "path": "/movies/Dune (2021)", "qualityProfileId": 1,
     "movieFile": {"id": 11, "quality": {"quality": {"name": "Bluray-1080p"}}, "size": 9000000000,
                   "relativePath": "Dune (2021).mkv"}},
    {"id": 2, "title": "Arrival", "sortTitle": "arrival", "year": 2016, "status": "released", "monitored": True,
     "hasFile": False, "isAvailable": True, "sizeOnDisk": 0, "runtime": 116, "added": "2024-01-01T10:00:00Z",
     "images": poster("movie", 2), "qualityProfileId": 1, "overview": "Linguist meets aliens."},
    {"id": 3, "title": "Future Film", "sortTitle": "future film", "year": 2027, "status": "announced",
     "monitored": True, "hasFile": False, "isAvailable": False, "sizeOnDisk": 0, "runtime": 0,
     "added": "2025-01-01T10:00:00Z", "digitalRelease": iso(200), "images": [], "qualityProfileId": 1},
]

# /calendar: what airs / comes out soon (not in the library lists, so their counts stay as they are)
def calendar_episodes():
    andor = dict(SERIES[1])
    return [dict(EPISODES[5], series=andor),
            {"id": 203, "seriesId": 2, "seasonNumber": 1, "episodeNumber": 3, "title": "Yesterday's",
             "airDateUtc": iso(-1), "hasFile": True, "monitored": True, "episodeFileId": 2003, "series": andor},
            {"id": 204, "seriesId": 2, "seasonNumber": 1, "episodeNumber": 4, "title": "Far away",
             "airDateUtc": iso(45), "hasFile": False, "monitored": True, "episodeFileId": 0, "series": andor}]

def calendar_movies():
    day = lambda n: iso(n)[:10] + "T00:00:00Z"
    return [dict(MOVIES[2], inCinemas=day(2), digitalRelease=day(20), physicalRelease=day(40))]

def in_range(dates, q):
    start, end = q.get("start", [""])[0], q.get("end", ["9"])[0]
    return any(d and start <= d <= end for d in dates)

# Radarr Discover (/importlist/movie): recommendations, trending, popular in one answer
def discover_movies():
    def m(tmdb, title, year, **flags):
        d = {"tmdbId": tmdb, "title": title, "year": year, "overview": title + ".", "status": "released",
             "images": [{"coverType": "poster", "remoteUrl": "https://image.tmdb.org/t/p/original/%d.jpg" % tmdb}],
             "isExcluded": False, "isExisting": False, "isRecommendation": False, "isTrending": False,
             "isPopular": False, "lists": [], "popularity": 1.0, "ratings": {"tmdb": {"value": 7.25}}}
        d.update(flags); return d
    return [m(120, "The Two Towers", 2002, isRecommendation=True),
            m(438631, "Dune", 2021, isRecommendation=True, isExisting=True),
            m(999, "Excluded One", 2020, isRecommendation=True, isExcluded=True),
            m(500, "Trend A", 2026, isTrending=True, isPopular=True, popularity=5.0),
            m(501, "Pop B", 2025, isPopular=True, popularity=9.0)]

# Sonarr lookup "tmdb:<id>": Andor is in the library (id), 1396 isn't
def tmdb_lookup(term):
    if term == "tmdb:83867": return [dict(SERIES[1])]
    if term == "tmdb:1396": return [{"title": "Breaking Bad", "year": 2008, "tvdbId": 81189, "tmdbId": 1396,
                                     "imdbId": "tt0903747", "ratings": {"votes": 2712658, "value": 9.5},
                                     "status": "ended", "images": [], "seasons": [season(1, 0, 7, 7)]}]
    return []

REMOVED = set()      # queue ids removed via DELETE /queue/{id} (page test: counts follow)
UNBLOCKED = set()    # blocklist ids removed via DELETE /blocklist/{id}

RELEASES = [
    {"guid": "g1", "indexerId": 4, "indexer": "NZBgeek", "title": "The.Expanse.S01E03.1080p.WEB.h264",
     "size": 1400000000, "ageHours": 30.5, "age": 1, "protocol": "usenet", "approved": True, "rejected": False,
     "rejections": [], "quality": {"quality": {"id": 3, "name": "WEBDL-1080p"}}, "customFormatScore": 0,
     "episodeNumbers": [3], "fullSeason": False},
    {"guid": "g2", "indexerId": 5, "indexer": "TorrentLeech", "title": "The.Expanse.S01E03.720p.HDTV",
     "size": 700000000, "ageHours": 9000, "age": 375, "protocol": "torrent", "seeders": 12, "leechers": 3,
     "approved": False, "rejected": True, "rejections": ["Quality not wanted", {"reason": "Too old"}],
     "quality": {"quality": {"id": 4, "name": "HDTV-720p"}}, "episodeNumbers": [3], "fullSeason": False},
]
# MiB per minute; maxSize None = no limit (shape of Sonarr 4 / Radarr 7)
QUALITY_DEFS = [{"id": 1, "quality": {"id": 3, "name": "WEBDL-1080p"}, "minSize": 1, "maxSize": 20, "preferredSize": 15},
                {"id": 2, "quality": {"id": 4, "name": "HDTV-720p"}, "minSize": 1, "maxSize": 30, "preferredSize": 20},
                {"id": 3, "quality": {"id": 19, "name": "Bluray-2160p"}, "minSize": 35, "maxSize": None, "preferredSize": None}]

def handle(h, method, u, q, body):
    path = u.path[len("/api/v3"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body})
    if h.headers.get("X-Api-Key") != "k1":
        return h.send(401, "")
    if path in ("/series/editor", "/movie/editor") and method in ("PUT", "DELETE"):   # several at once (logged)
        b = json.loads(body or "{}")
        if not (b.get("seriesIds") or b.get("movieIds")): return h.send(400, {"message": "no ids"})
        return h.send(202, [])
    radarr = "includeMovie" in q or one("movieId")

    if method == "GET":
        if path == "/series": return h.send(200, SERIES)
        if path == "/movie": return h.send(200, MOVIES)
        for kind, data in (("/series/", SERIES), ("/movie/", MOVIES)):
            if path.startswith(kind) and path[len(kind):].isdigit():
                m = [x for x in data if x["id"] == int(path[len(kind):])]
                return h.send(200, m[0]) if m else h.send(404, {"message": "NotFound"})
        if path == "/episode":
            return h.send(200, [e for e in EPISODES if e["seriesId"] == int(one("seriesId", 0))])
        if path == "/calendar" and "includeSeries" in q:
            return h.send(200, [e for e in calendar_episodes() if in_range([e["airDateUtc"]], q)])
        if path == "/calendar":
            return h.send(200, [m for m in calendar_movies()
                                if in_range([m.get("inCinemas"), m.get("digitalRelease"), m.get("physicalRelease")], q)])
        if path == "/diskspace":
            return h.send(200, [{"path": "/", "label": "", "freeSpace": 200 * 2**30, "totalSpace": 500 * 2**30},
                                {"path": "/tv", "label": "", "freeSpace": 200 * 2**30, "totalSpace": 500 * 2**30},
                                {"path": "/movies", "label": "", "freeSpace": 4 * 2**40, "totalSpace": 10 * 2**40}])
        if path == "/health":
            return h.send(200, [{"type": "warning", "message": "Indexers unavailable due to failures: Foo",
                                 "source": "IndexerStatusCheck"}])
        if path == "/release":
            return h.send(200, RELEASES)
        if path == "/queue":
            if radarr:
                recs = [{"id": 31, "movieId": 2, "movie": MOVIES[1], "title": "Arrival.2016.1080p",
                         "status": "downloading", "trackedDownloadStatus": "ok", "size": 8000000000,
                         "sizeleft": 2000000000, "timeleft": "00:10:00", "protocol": "usenet",
                         "downloadClient": "NZBGet", "quality": {"quality": {"name": "Bluray-1080p"}}}]
            else:
                recs = [{"id": 21, "seriesId": 1, "episodeId": 103, "series": SERIES[0], "episode": EPISODES[2],
                         "title": "The.Expanse.S01E03.1080p", "status": "downloading",
                         "trackedDownloadStatus": "warning", "size": 1400000000, "sizeleft": 700000000,
                         "timeleft": "1.02:03:04", "protocol": "torrent", "downloadClient": "qBittorrent",
                         "statusMessages": [{"title": "x", "messages": ["Not enough seeders"]}],
                         "quality": {"quality": {"name": "WEBDL-1080p"}}}]
            recs = [r for r in recs if r["id"] not in REMOVED]
            return h.send(200, {"page": 1, "pageSize": 100, "totalRecords": len(recs), "records": recs})
        if path == "/wanted/missing" and one("sortKey") == "movieMetadata.sortTitle":   # Radarr
            return h.send(200, {"page": 1, "pageSize": 50, "totalRecords": 1, "records": [MOVIES[1]]})
        if path == "/wanted/missing":
            page = int(one("page", 1))
            recs = [dict(EPISODES[2], series=SERIES[0])] if page == 1 else []
            return h.send(200, {"page": page, "pageSize": 50, "totalRecords": 1, "records": recs})
        if path == "/blocklist":
            recs = [r for r in ([{"id": 501, "date": iso(-1), "sourceTitle": "The.Expanse.S01E03.1080p-BAD", "indexer": "NZBgeek (Prowlarr)",
                                  "quality": {"quality": {"name": "WEBDL-1080p"}}, "seriesId": 1, "episodeIds": [103], "series": SERIES[0],
                                  "message": "PAR Status: FAILURE - Unpack Status: NONE - Move Status: NONE - Script Status: {scriptStatus} - Delete Status: HEALTH - Mark Status: NONE"},
                                 {"id": 502, "date": iso(-2), "sourceTitle": "The.Expanse.S01E01.720p-OLD", "indexer": "NZBFinder",
                                  "quality": {"quality": {"name": "HDTV-720p"}}, "seriesId": 1, "episodeIds": [101], "series": SERIES[0],
                                  "message": "Manually marked as failed"}]) if r["id"] not in UNBLOCKED]
            return h.send(200, {"page": int(one("page", 1)), "pageSize": 50, "totalRecords": len(recs),
                                "records": recs if one("page", "1") == "1" else []})
        if path == "/manualimport":         # a stuck download's files (downloadId "dl-tv" Sonarr, "dl-movie" Radarr)
            q_ = {"quality": {"id": 3, "name": "WEBDL-1080p"}, "revision": {"version": 1}}
            if one("downloadId") == "dl-tv":
                return h.send(200, [
                    {"id": 1, "path": "/downloads/tv/Expanse.S01E03/ep.mkv", "relativePath": "Expanse.S01E03/ep.mkv",
                     "size": 1500000000, "series": SERIES[0], "seasonNumber": 1, "episodes": [EPISODES[2]], "quality": q_,
                     "languages": [{"id": 1, "name": "English"}], "releaseGroup": "GRP", "downloadId": "dl-tv",
                     "indexerFlags": 0, "releaseType": "singleEpisode",
                     "rejections": [{"reason": "Not an upgrade for existing episode file(s)", "type": "permanent"}]},
                    {"id": 2, "path": "/downloads/tv/Expanse.S01E03/unknown.mkv", "relativePath": "Expanse.S01E03/unknown.mkv",
                     "size": 900000000, "episodes": [], "quality": q_, "languages": [], "downloadId": "dl-tv",
                     "rejections": [{"reason": "Unknown Series", "type": "permanent"}]}])
            if one("downloadId") == "dl-movie":
                return h.send(200, [
                    {"id": 3, "path": "/downloads/movies/Arrival/arrival.mkv", "relativePath": "Arrival/arrival.mkv",
                     "size": 8000000000, "movie": MOVIES[1], "quality": q_, "languages": [], "downloadId": "dl-movie",
                     "rejections": []}])
            return h.send(200, [])
        if path == "/history/since":      # "Since you last looked": Sonarr records carry episodeId, Radarr's movieId
            if not one("date"): return h.send(400, {"message": "date is required"})
            return h.send(200, [
                {"id": 11, "eventType": "downloadFolderImported", "date": iso(-5), "episodeId": 11, "seriesId": 1},
                {"id": 12, "eventType": "downloadFailed", "date": iso(-4), "episodeId": 12, "seriesId": 1},
                {"id": 13, "eventType": "downloadFolderImported", "date": iso(-3), "episodeId": 12, "seriesId": 1},
                {"id": 14, "eventType": "downloadFailed", "date": iso(-2), "episodeId": 13, "seriesId": 1},
                {"id": 15, "eventType": "downloadFolderImported", "date": iso(-1), "episodeId": 11, "seriesId": 1},
                {"id": 16, "eventType": "grabbed", "date": iso(-1), "episodeId": 14, "seriesId": 1},
                {"id": 21, "eventType": "downloadFolderImported", "date": iso(-2), "movieId": 1},
                {"id": 22, "eventType": "downloadFailed", "date": iso(-1), "movieId": 2}])
        if path == "/history":
            if radarr:
                recs = [{"id": 1, "eventType": "grabbed", "date": iso(-1), "sourceTitle": "Arrival.2016.1080p",
                         "movie": MOVIES[1], "quality": {"quality": {"name": "Bluray-1080p"}}}]
            else:
                recs = [{"id": 1, "eventType": "downloadFolderImported", "date": iso(-1),
                         "sourceTitle": "The.Expanse.S01E02.1080p", "series": SERIES[0], "episode": EPISODES[1],
                         "quality": {"quality": {"name": "WEBDL-1080p"}}},
                        {"id": 2, "eventType": "downloadFailed", "date": iso(-2),
                         "sourceTitle": "The.Expanse.S01E03.720p", "series": SERIES[0], "episode": EPISODES[2],
                         "quality": {"quality": {"name": "HDTV-720p"}}}]
            if one("eventType") == "3":      # downloadFolderImported only (cover)
                extra = ([{"id": 2, "eventType": "downloadFolderImported", "date": iso(-3), "movie": MOVIES[0]}]
                         if radarr else
                         [{"id": 3, "eventType": "downloadFolderImported", "date": iso(-5), "series": SERIES[1]},
                          {"id": 4, "eventType": "downloadFolderImported", "date": iso(-6), "series": SERIES[0]}])
                recs = [r for r in recs + extra if r["eventType"] == "downloadFolderImported"]
            return h.send(200, {"page": 1, "pageSize": 50, "totalRecords": len(recs), "records": recs})
        if path == "/series/lookup" and one("term", "").startswith("tmdb:"):
            return h.send(200, tmdb_lookup(one("term")))
        if path == "/movie/lookup" and one("term", "").startswith("tmdb:"):
            t = one("term")[5:]
            if t == "438631": return h.send(200, [dict(MOVIES[0])])
            if t == "5": return h.send(200, [])
            names = {"78": ("Blade Runner", 1982)}
            title, year = names.get(t, ("Movie " + t, 2024))
            return h.send(200, [{"title": title, "year": year, "tmdbId": int(t), "images": [], "imdbId": "tt0083658",
                                 "ratings": {"imdb": {"votes": 800000, "value": 8.1, "type": "user"},
                                             "tmdb": {"votes": 14000, "value": 7.9, "type": "user"},
                                             "metacritic": {"votes": 0, "value": 84, "type": "user"},
                                             "rottenTomatoes": {"votes": 0, "value": 89, "type": "user"}}}])
        if path == "/importlist/movie" and one("includeRecommendations") == "true":
            return h.send(200, discover_movies())
        if path == "/series/lookup":
            return h.send(200, [dict(SERIES[0]),
                                {"title": "Severance", "year": 2022, "tvdbId": 371980, "status": "continuing",
                                 "overview": "Work-life balance.", "remotePoster": "http://127.0.0.1:8765/remote-image/sev.jpg",
                                 "images": [], "seasons": [season(1, 0, 9, 9)]}])
        if path == "/movie/lookup":
            return h.send(200, [dict(MOVIES[0]),
                                {"title": "Blade Runner", "year": 1982, "tmdbId": 78, "overview": "Replicants.",
                                 "remotePoster": "http://127.0.0.1:8765/remote-image/br.jpg", "images": []}])
        if path == "/qualitydefinition": return h.send(200, QUALITY_DEFS)
        if path == "/config/indexer": return h.send(200, {"minimumAge": 0, "retention": 0, "maximumSize": 5000, "rssSyncInterval": 15, "id": 1})
        if path == "/qualityprofile": return h.send(200, [{"id": 1, "name": "HD-1080p"}, {"id": 2, "name": "Any"}])
        if path == "/rootfolder": return h.send(200, [{"id": 1, "path": "/data/media", "freeSpace": 500000000000}])
        if path == "/languageprofile": return h.send(200, [{"id": 1, "name": "Deprecated"}])   # what Sonarr v4 really returns
    elif method == "PUT":
        if path.startswith("/series/") or path.startswith("/movie/"):
            return h.send(202, json.loads(body))
        if path == "/episode/monitor":
            return h.send(202, [])
    elif method == "POST":
        if path == "/command":
            b = json.loads(body); return h.send(201, {"id": 77, "name": b.get("name"), "status": "queued"})
        if path == "/release":
            return h.send(200, {"guid": json.loads(body).get("guid")})
        if path in ("/series", "/movie"):
            b = json.loads(body); b["id"] = 99; return h.send(201, b)
    elif method == "DELETE":
        if path.startswith("/blocklist/") and path[11:].isdigit():
            UNBLOCKED.add(int(path[11:]))
            return h.send(200, {})
        if path.startswith("/queue/") and path[7:].isdigit():
            REMOVED.add(int(path[7:]))
            return h.send(200, {})
        if path.startswith("/series/") or path.startswith("/movie/"):
            return h.send(200, {})
    return h.send(404, {"message": "NotFound"})
