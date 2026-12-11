# Whisparr for the tests, shaped after real servers (Docker, 2026-12-11): v2 2.3.0 (Sonarr-based: sites,
# years as seasons, scenes without numbers but with a releaseDate) under /w2/api/v3, and v3 3.6.5
# (Radarr-based: movies and scenes in one /movie list, itemType) under /w3/api/v3. API key "k1".
import json, datetime

def day(n):
    return (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=n)).strftime("%Y-%m-%d")

def page(recs, q):
    return {"page": int((q.get("page") or [1])[0]), "pageSize": 50, "totalRecords": len(recs), "records": recs}

def year(n, have, want, total, mon=True):
    return {"seasonNumber": n, "monitored": mon,
            "statistics": {"episodeFileCount": have, "episodeCount": want, "totalEpisodeCount": total,
                           "sizeOnDisk": have * 500000000, "percentOfEpisodes": 100.0 * have / max(want, 1)}}

SITES = [{"id": 1, "title": "Test Site", "sortTitle": "test site", "year": 2005, "status": "continuing", "tvdbId": 3127,
          "monitored": True, "added": "2026-12-01T10:00:00Z", "runtime": 0, "overview": "A test site.",
          "images": [{"coverType": "poster", "url": "/MediaCover/1/poster.jpg?h=1",
                      "remoteUrl": "http://127.0.0.1:8765/remote-image/w2site.jpg"}],
          "path": "/media/Test Site", "qualityProfileId": 1, "languageProfileId": 1, "seasonFolder": True,
          "seriesType": "standard", "seasons": [year(2005, 1, 2, 3), year(2006, 0, 0, 1, False)],
          "statistics": {"seasonCount": 2, "episodeFileCount": 1, "episodeCount": 2, "totalEpisodeCount": 4,
                         "sizeOnDisk": 500000000}}]

SCENES = [
    {"id": 11, "seriesId": 1, "tvdbId": 31, "seasonNumber": 2005, "title": "Late Scene", "releaseDate": "2005-10-20",
     "runtime": 3, "hasFile": False, "monitored": True, "episodeFileId": 0, "overview": "Second.", "actors": []},
    {"id": 10, "seriesId": 1, "tvdbId": 30, "seasonNumber": 2005, "title": "Early Scene", "releaseDate": "2005-09-04",
     "runtime": 0, "hasFile": True, "monitored": True, "episodeFileId": 5, "overview": "First.", "actors": []},
    {"id": 12, "seriesId": 1, "tvdbId": 32, "seasonNumber": 2005, "title": "Unwatched", "releaseDate": "2005-12-01",
     "runtime": 0, "hasFile": False, "monitored": False, "episodeFileId": 0, "overview": "", "actors": []},
    {"id": 13, "seriesId": 1, "tvdbId": 33, "seasonNumber": 2006, "title": "Next Year", "releaseDate": "2006-01-05",
     "runtime": 0, "hasFile": False, "monitored": False, "episodeFileId": 0, "overview": "", "actors": []}]

def upcoming():
    return [dict(SCENES[0], id=14, title="Coming Scene", releaseDate=day(2), seasonNumber=2026, series=SITES[0])]

ITEMS = [
    {"id": 1, "itemType": "movie", "title": "Test Movie", "sortTitle": "test movie", "year": 2011, "tmdbId": 681682,
     "foreignId": "681682", "releaseDate": "2011-03-28T00:00:00Z", "studioTitle": "Studio A", "monitored": True,
     "hasFile": True, "isAvailable": True, "sizeOnDisk": 4000000000, "runtime": 192, "status": "released",
     "added": "2026-12-01T10:00:00Z", "performerNames": ["Performer One", "Performer Two"], "genres": [],
     "overview": "A movie.", "path": "/media/movies/Test Movie (2011)", "qualityProfileId": 1,
     "images": [{"coverType": "poster", "url": "/MediaCover/movie/1/poster.jpg?h=1",
                 "remoteUrl": "http://127.0.0.1:8765/remote-image/w3m.jpg"}],
     "movieFile": {"id": 3, "quality": {"quality": {"name": "WEBDL-1080p"}}, "relativePath": "Test Movie.mkv"},
     "statistics": {"movieFileCount": 1, "sizeOnDisk": 4000000000}},
    {"id": 2, "itemType": "scene", "title": "Test Scene", "sortTitle": "test scene", "year": 2010,
     "foreignId": "fa79ea97", "releaseDate": "2010-09-19T00:00:00Z", "studioTitle": "Studio B", "monitored": True,
     "hasFile": False, "isAvailable": True, "sizeOnDisk": 0, "runtime": 20, "status": "released",
     "added": "2026-12-02T10:00:00Z", "performerNames": ["Performer Three"], "genres": [], "overview": "A scene.",
     "path": "/media/scenes/Test Scene", "qualityProfileId": 1,
     "images": [{"coverType": "screenshot", "url": "/MediaCover/movie/2/screenshot.jpg?h=2",
                 "remoteUrl": "http://127.0.0.1:8765/remote-image/w3s.jpg"}],
     "statistics": {"movieFileCount": 0, "sizeOnDisk": 0}}]

def coming_scene():
    return dict(ITEMS[1], id=3, title="Coming Scene", releaseDate=day(3) + "T00:00:00Z", hasFile=False, isAvailable=False)

PROFILES = [{"id": 1, "name": "Any"}, {"id": 2, "name": "HD"}]
FOLDERS = [{"id": 1, "path": "/media", "freeSpace": 900000000000}]

def handle(h, method, u, q, body):
    v3 = u.path.startswith("/w3/")
    path = u.path[len("/w2/api/v3"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body})
    if h.headers.get("X-Api-Key") != "k1" and not path.startswith("/MediaCover"):
        return h.send(401, "")
    if method == "GET":
        if path == "/system/status":
            return h.send(200, {"appName": "Whisparr", "instanceName": "Whisparr",
                                "version": "3.6.5.1886" if v3 else "2.3.0.455"})
        if path == "/queue/status": return h.send(200, {"totalCount": 1, "count": 1, "errors": False, "warnings": False})
        if path == "/qualityprofile": return h.send(200, PROFILES)
        if path == "/rootfolder": return h.send(200, FOLDERS)
        if path == "/qualitydefinition": return h.send(200, [])
        if path == "/config/indexer": return h.send(200, {"maximumSize": 0})
        if path == "/release": return h.send(200, [])
        if v3:
            if path == "/movie": return h.send(200, ITEMS)
            if path.startswith("/movie/") and path[7:].isdigit():
                m = [x for x in ITEMS if x["id"] == int(path[7:])]
                return h.send(200, m[0]) if m else h.send(404, {"message": "NotFound"})
            if path in ("/movie/lookup", "/lookup/scene") and one("term") == "odd":
                return h.send(200, {"message": "a login page"})        # a proxy's answer, not a list
            if path == "/movie/lookup":
                return h.send(200, [dict(ITEMS[0]), {"itemType": "movie", "title": "New Movie", "year": 2020,
                                    "foreignId": "555", "tmdbId": 555, "studioTitle": "Studio C", "images": [],
                                    "remotePoster": "http://127.0.0.1:8765/remote-image/w3new.jpg"}])
            if path == "/lookup/scene":
                return h.send(200, [{"foreignId": "fa79ea97", "id": 2, "isExisting": True, "movie": dict(ITEMS[1], id=0)},
                                    {"foreignId": "abc", "isExisting": False,
                                     "movie": {"title": "New Scene", "year": 2024,
                                               "studioTitle": "Studio D",
                                               "images": [{"coverType": "screenshot", "url": "/MediaCoverProxy/abc123/s.jpg",
                                                           "remoteUrl": "https://stashdb.org/images/abc"}]}}])
            if path == "/calendar":
                return h.send(200, [coming_scene()])
            if path == "/wanted/missing": return h.send(200, page([ITEMS[1]], q))
            if path == "/queue":
                return h.send(200, page([{"id": 41, "movieId": 2, "movie": ITEMS[1], "title": "Test.Scene.1080p",
                                          "status": "downloading", "trackedDownloadStatus": "ok", "size": 900000000,
                                          "sizeleft": 300000000, "timeleft": "00:02:00", "protocol": "torrent",
                                          "downloadClient": "qBittorrent", "quality": {"quality": {"name": "WEBDL-1080p"}}}], q))
            if path == "/history":
                return h.send(200, page([{"id": 1, "eventType": "downloadFolderImported", "date": day(-1) + "T10:00:00Z",
                                          "sourceTitle": "Test.Movie.2011", "movie": ITEMS[0],
                                          "quality": {"quality": {"name": "WEBDL-1080p"}}}], q))
        else:
            if path == "/series": return h.send(200, SITES)
            if path == "/series/1": return h.send(200, SITES[0])
            if path == "/episode": return h.send(200, [e for e in SCENES if e["seriesId"] == int(one("seriesId", 0))])
            if path == "/languageprofile": return h.send(200, [{"id": 1, "name": "English"}])
            if path == "/series/lookup":
                return h.send(200, [dict(SITES[0]), {"title": "New Site", "year": 2010, "tvdbId": 999, "images": [],
                                    "remotePoster": "http://127.0.0.1:8765/remote-image/w2new.jpg",
                                    "seasons": [year(2010, 0, 0, 5)]}])
            if path == "/calendar": return h.send(200, upcoming())
            if path == "/wanted/missing":
                return h.send(200, page([dict(SCENES[0], series=SITES[0])], q))
            if path == "/queue":
                return h.send(200, page([{"id": 42, "seriesId": 1, "episodeId": 11, "series": SITES[0], "episode": SCENES[0],
                                          "title": "Test.Site.Late.Scene", "status": "downloading",
                                          "trackedDownloadStatus": "ok", "size": 500000000, "sizeleft": 100000000,
                                          "timeleft": "00:01:00", "protocol": "usenet", "downloadClient": "NZBGet",
                                          "quality": {"quality": {"name": "WEBDL-720p"}}}], q))
            if path == "/history":
                return h.send(200, page([{"id": 1, "eventType": "downloadFolderImported", "date": day(-1) + "T10:00:00Z",
                                          "sourceTitle": "Test.Site.Early.Scene", "series": SITES[0], "episode": SCENES[1],
                                          "quality": {"quality": {"name": "WEBDL-720p"}}}], q))
    elif method == "PUT":
        if path.startswith("/series/") or path.startswith("/movie/"): return h.send(202, json.loads(body))
        if path == "/episode/monitor": return h.send(202, [])
    elif method == "POST":
        if path == "/command":
            b = json.loads(body); return h.send(201, {"id": 78, "name": b.get("name"), "status": "queued"})
        if path in ("/series", "/movie"):
            b = json.loads(body); b["id"] = 98; return h.send(201, b)
    elif method == "DELETE":
        if path.startswith("/series/") or path.startswith("/movie/") or path.startswith("/queue/"): return h.send(200, {})
    return h.send(404, {"message": "NotFound"})
