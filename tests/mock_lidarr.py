# Lidarr (/api/v1) for the tests, shaped after a real Lidarr 3.1: artists, albums, tracks, queue, wanted,
# history, calendar, lookup/add, metadata profiles. API key "k1", like the other *arr mocks.
import json, datetime

def iso(days):
    return (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=days)).strftime("%Y-%m-%dT00:00:00Z")

def stats(have, want, total, size=0):
    return {"trackFileCount": have, "trackCount": want, "totalTrackCount": total, "sizeOnDisk": size,
            "percentOfTracks": 100.0 * have / want if want else 0}

def images(kind, i):
    if kind == "artist":
        return [{"coverType": "poster", "url": "/MediaCover/%d/poster.jpg?lastWrite=1" % i,
                 "remoteUrl": "http://127.0.0.1:8765/remote-image/a%d.jpg" % i, "extension": ".jpg"}]
    return [{"coverType": "cover", "url": "/MediaCover/Albums/%d/cover.jpg?lastWrite=1" % i,
             "remoteUrl": "http://127.0.0.1:8765/remote-image/c%d.jpg" % i, "extension": ".jpg"}]

def reset():
    global ARTISTS, ALBUMS, TRACKS
    ARTISTS = [
        {"id": 1, "artistName": "Radiohead", "sortName": "radiohead", "foreignArtistId": "a74b1b7f", "status": "continuing",
         "artistType": "Group", "disambiguation": "", "overview": "English rock band.", "genres": ["Alternative Rock", "Rock"],
         "monitored": True, "qualityProfileId": 1, "metadataProfileId": 1, "path": "/music/Radiohead",
         "rootFolderPath": "/music", "added": "2026-12-01T10:00:00Z", "images": images("artist", 1),
         "ratings": {"votes": 80, "value": 9.0}, "statistics": stats(10, 33, 33, 500000000),
         "nextAlbum": {"title": "New One", "releaseDate": iso(20)}, "lastAlbum": {"title": "A Moon Shaped Pool"}},
        {"id": 2, "artistName": "The Beatles", "sortName": "beatles", "foreignArtistId": "b10bbbfc", "status": "ended",
         "artistType": "Group", "disambiguation": "", "overview": "", "genres": ["Rock"], "monitored": False,
         "qualityProfileId": 1, "metadataProfileId": 1, "path": "/music/The Beatles", "rootFolderPath": "/music",
         "added": "2026-12-02T10:00:00Z", "images": images("artist", 2), "ratings": {"votes": 9, "value": 8.5},
         "statistics": stats(0, 0, 14, 0)}]
    ALBUMS = [
        {"id": 11, "artistId": 1, "title": "Kid A", "albumType": "Album", "releaseDate": "2000-10-02T00:00:00Z",
         "monitored": True, "duration": 2995000, "images": images("album", 11), "statistics": stats(10, 10, 10, 500000000)},
        {"id": 12, "artistId": 1, "title": "A Moon Shaped Pool", "albumType": "Album", "releaseDate": "2016-05-08T00:00:00Z",
         "monitored": True, "duration": 3150000, "images": images("album", 12), "statistics": stats(0, 11, 11)},
        {"id": 13, "artistId": 1, "title": "New One", "albumType": "EP", "releaseDate": iso(20),
         "monitored": True, "duration": 0, "images": images("album", 13), "statistics": stats(0, 12, 12)},
        {"id": 21, "artistId": 2, "title": "Abbey Road", "albumType": "Album", "releaseDate": "1969-09-26T00:00:00Z",
         "monitored": False, "duration": 2840000, "images": images("album", 21), "statistics": stats(0, 0, 14),
         "releases": [{"id": 210, "albumId": 21, "monitored": False, "title": "Abbey Road", "trackCount": 17},
                      {"id": 211, "albumId": 21, "monitored": True, "title": "Abbey Road", "trackCount": 17}]}]
    TRACKS = [{"id": 100 + n, "albumId": 11, "artistId": 1, "trackNumber": str(n), "absoluteTrackNumber": n,
               "mediumNumber": 1 if n <= 5 else 2, "title": "Track %d" % n, "duration": 200000 + n * 1000,
               "hasFile": n <= 3, "explicit": False} for n in range(1, 11)]
reset()

def album_with_artist(a):
    c = dict(a)
    c["artist"] = next(x for x in ARTISTS if x["id"] == a["artistId"])
    return c

QUEUE = [{"id": 501, "artistId": 1, "albumId": 12, "title": "Radiohead-A.Moon.Shaped.Pool-FLAC", "status": "downloading",
          "trackedDownloadStatus": "ok", "trackedDownloadState": "downloading", "size": 400000000, "sizeleft": 100000000,
          "timeleft": "00:05:00", "protocol": "usenet", "downloadClient": "NZBGet", "quality": {"quality": {"name": "FLAC"}},
          "statusMessages": []}]

# ListenBrainz (SOARR_LB_URL=http://127.0.0.1:8765/lb): /lb/1/... and /lb/labs/... for Discover → Music
def listenbrainz(h, u, q):
    h.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
    one = lambda k, d=None: (q.get(k) or [d])[0]
    p = u.path[len("/lb"):]
    if p == "/1/__browser_check":       # what ListenBrainz at times sends every app instead of data
        return h.send(200, "<!DOCTYPE html><html><body>Verifying your browser</body></html>", "text/html")
    if p == "/1/stats/sitewide/artists":
        if one("offset") != "0": return h.send(200, {"payload": {"artists": [], "count": 0, "offset": int(one("offset"))}})
        return h.send(200, {"payload": {"count": 3, "offset": 0, "range": "week", "artists": [
            {"artist_mbid": "a74b1b7f", "artist_name": "Radiohead", "listen_count": 900},
            {"artist_mbid": None, "artist_name": "A, B", "listen_count": 800},
            {"artist_mbid": "8f6bd1e4", "artist_name": "Portishead", "listen_count": 700}]}})
    if p == "/1/stats/sitewide/release-groups":
        if one("offset") != "0": return h.send(200, {"payload": {"release_groups": []}})
        return h.send(200, {"payload": {"release_groups": [
            {"release_group_mbid": "rg1", "release_group_name": "Dummy", "artist_name": "Portishead", "artist_mbids": ["8f6bd1e4"],
             "caa_id": 1, "caa_release_mbid": "r1", "listen_count": 50}]}})
    if p == "/labs/similar-artists/json":
        if "," in one("artist_mbids", ""): return h.send(400, "bad")       # like the real one: one artist at a time
        return h.send(200, [{"artist_mbid": "a74b1b7f", "name": "Radiohead", "score": 9},
                            {"artist_mbid": "5b11f4ce", "name": "Nirvana", "score": 8},
                            {"artist_mbid": "8f6bd1e4", "name": "Portishead", "score": 7}])
    if p == "/1/lb-radio/tags":
        if one("tag") != "jazz": return h.send(200, [])
        return h.send(200, [{"recording_mbid": "rec1"}, {"recording_mbid": "rec2"}, {"recording_mbid": "rec3"}])
    if p == "/1/metadata/recording/":
        names = {"rec1": ("1ba1d493", "Chet Baker"), "rec2": ("1ba1d493", "Chet Baker"), "rec3": ("54799c0e", "Ella Fitzgerald")}
        out = {}
        for r in one("recording_mbids", "").split(","):
            if r in names:
                m, n = names[r]
                out[r] = {"artist": {"name": n, "artists": [{"artist_mbid": m, "name": n}]}}
        return h.send(200, out)
    h.send(404, {"code": 404, "error": "Not found"})

def page(records, q):
    return {"page": 1, "pageSize": int((q.get("pageSize") or ["10"])[0]), "totalRecords": len(records), "records": records}

def handle(h, method, u, q, body):
    path = u.path[len("/api/v1"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body})
    if h.headers.get("X-Api-Key") != "k1" and "apikey=k1" not in (u.query or ""):
        return h.send(401, "")
    if method == "GET":
        if path == "/system/status": return h.send(200, {"appName": "Lidarr", "version": "3.1.6.5079"})
        if path == "/health": return h.send(200, [])
        if path == "/queue/status": return h.send(200, {"totalCount": len(QUEUE), "errors": False, "warnings": False})
        if path == "/artist": return h.send(200, ARTISTS)
        if path.startswith("/artist/") and path[8:].isdigit():
            m = [x for x in ARTISTS if x["id"] == int(path[8:])]
            return h.send(200, m[0]) if m else h.send(404, {"message": "NotFound"})
        if path == "/artist/lookup" and one("term", "").startswith("lidarr:"):
            m = one("term")[7:]
            lib = [a for a in ARTISTS if a["foreignArtistId"] == m]
            if lib: return h.send(200, lib)
            name = {"8f6bd1e4": "Portishead", "5b11f4ce": "Nirvana"}.get(m)
            return h.send(200, [{"artistName": name, "foreignArtistId": m, "status": "ended", "genres": [],
                                 "remotePoster": "http://127.0.0.1:8765/remote-image/assets.fanart.tv/fanart/%s.jpg" % m,
                                 "images": []}] if name else [])
        if path == "/album/lookup":
            if one("term") != "lidarr:rg1": return h.send(200, [])
            return h.send(200, [{"title": "Dummy", "foreignAlbumId": "rg1",
                                 "remoteCover": "http://127.0.0.1:8765/remote-image/caa/1-1200.jpg", "images": [],
                                 "artist": {"artistName": "Portishead", "sortName": "portishead", "foreignArtistId": "8f6bd1e4",
                                            "images": [], "genres": []}}])
        if path == "/artist/lookup":
            return h.send(200, [dict(ARTISTS[0]), {"artistName": "Portishead", "foreignArtistId": "8f6bd1e4", "status": "ended",
                                                   "artistType": "Group", "overview": "Bristol trio.", "genres": ["Trip Hop"],
                                                   "remotePoster": "http://127.0.0.1:8765/remote-image/p.jpg",
                                                   "images": [], "ratings": {"votes": 5, "value": 8.8}}])
        if path == "/album":
            aid = int(one("artistId", 0))
            return h.send(200, [a for a in ALBUMS if not aid or a["artistId"] == aid])
        if path == "/track" and one("albumReleaseId"):      # one release's tracks (manual import)
            if one("albumReleaseId") != "211": return h.send(200, [])
            return h.send(200, [{"id": 2112, "albumId": 21, "mediumNumber": 1, "absoluteTrackNumber": 2, "trackNumber": "2",
                                 "title": "Something"},
                                {"id": 2111, "albumId": 21, "mediumNumber": 1, "absoluteTrackNumber": 1, "trackNumber": "1",
                                 "title": "Come Together"}])
        if path == "/track": return h.send(200, [t for t in TRACKS if t["albumId"] == int(one("albumId", 0))])
        if path == "/manualimport":         # a stuck download's files (downloadId "dl-music"), as Lidarr 3.1 answers
            if one("downloadId") != "dl-music": return h.send(200, [])
            beatles = dict(ARTISTS[1]); road = {"id": 21, "artistId": 2, "title": "Abbey Road"}
            q = {"quality": {"id": 6, "name": "FLAC"}, "revision": {"version": 1, "real": 0}}
            return h.send(200, [
                {"id": 1, "path": "/dl/Abbey Road/01 Come Together.flac", "name": "01 Come Together", "size": 30000000,
                 "artist": beatles, "album": road, "albumReleaseId": 211, "quality": q, "releaseGroup": "", "indexerFlags": 0,
                 "downloadId": "dl-music", "disableReleaseSwitching": False,
                 "tracks": [{"id": 2111, "albumId": 21, "trackNumber": "1", "title": "Come Together"}],
                 "rejections": [{"reason": "Album match is not close enough: 79.1 % vs 80 %", "type": "permanent"}]},
                {"id": 2, "path": "/dl/Abbey Road/02 track.flac", "name": "02 track", "size": 20000000, "quality": q,
                 "downloadId": "dl-music", "tracks": [], "rejections": [{"reason": "Unknown Artist", "type": "permanent"}]}])
        if path == "/queue":
            recs = [dict(r) for r in QUEUE]
            if one("includeArtist") == "true":
                for r in recs:
                    r["artist"] = ARTISTS[0]; r["album"] = next(a for a in ALBUMS if a["id"] == r["albumId"])
            return h.send(200, page(recs, q))
        if path == "/wanted/missing":
            recs = [album_with_artist(a) for a in ALBUMS if a["monitored"] and a["statistics"]["trackFileCount"] < a["statistics"]["trackCount"]
                    and a["releaseDate"] < iso(0)]
            return h.send(200, page(recs, q))
        if path == "/history":
            recs = [{"id": 1, "eventType": "trackFileImported", "date": iso(-1), "sourceTitle": "Radiohead-Kid.A-FLAC",
                     "artistId": 1, "albumId": 11, "artist": ARTISTS[0], "album": ALBUMS[0],
                     "quality": {"quality": {"name": "FLAC"}}},
                    {"id": 2, "eventType": "grabbed", "date": iso(-2), "sourceTitle": "Radiohead-Kid.A-FLAC",
                     "artistId": 1, "albumId": 11, "artist": ARTISTS[0], "album": ALBUMS[0],
                     "quality": {"quality": {"name": "FLAC"}}}]
            if one("eventType") == "3": recs = [r for r in recs if r["eventType"] == "trackFileImported"]
            return h.send(200, page(recs, q))
        if path == "/calendar":
            s, e = one("start", ""), one("end", "")
            return h.send(200, [album_with_artist(a) if one("includeArtist") == "true" else a
                                for a in ALBUMS if s <= a["releaseDate"] <= e])
        if path == "/qualityprofile": return h.send(200, [{"id": 1, "name": "Any"}, {"id": 2, "name": "Lossless"}])
        if path == "/metadataprofile": return h.send(200, [{"id": 2, "name": "None"}, {"id": 1, "name": "Standard"}])
        if path == "/rootfolder": return h.send(200, [{"id": 1, "path": "/music", "freeSpace": 800000000000}])
        if path == "/qualitydefinition": return h.send(200, [])
        if path == "/config/indexer": return h.send(200, {"maximumSize": 0})
        if path == "/release":
            return h.send(200, [{"guid": "l1", "indexerId": 1, "indexer": "NZBgeek", "title": "Radiohead-A.Moon.Shaped.Pool-FLAC",
                                 "size": 400000000, "ageHours": 5, "protocol": "usenet", "approved": True, "rejections": [],
                                 "quality": {"quality": {"id": 6, "name": "FLAC"}}}] if one("albumId") else [])
    elif method == "PUT":
        if path.startswith("/artist/"):
            b = json.loads(body)
            for i, a in enumerate(ARTISTS):
                if a["id"] == b["id"]: ARTISTS[i] = b
            return h.send(202, b)
        if path == "/album/monitor":
            b = json.loads(body)
            for a in ALBUMS:
                if a["id"] in b["albumIds"]: a["monitored"] = b["monitored"]
            return h.send(202, [a for a in ALBUMS if a["id"] in b["albumIds"]])
    elif method == "POST":
        if path == "/command":
            b = json.loads(body); return h.send(201, {"id": 88, "name": b.get("name"), "status": "queued"})
        if path == "/release": return h.send(200, {"guid": json.loads(body).get("guid")})
        if path == "/artist":
            b = json.loads(body); b["id"] = max(a["id"] for a in ARTISTS) + 1; b["sortName"] = b.get("artistName", "").lower()
            b["statistics"] = stats(0, 0, 0); ARTISTS.append(b); return h.send(201, b)
    elif method == "DELETE":
        if path.startswith("/artist/"):
            aid = int(path[8:])
            ARTISTS[:] = [a for a in ARTISTS if a["id"] != aid]
            return h.send(200, {})
        if path.startswith("/queue/"):
            QUEUE[:] = [r for r in QUEUE if r["id"] != int(path[7:])]
            return h.send(200, {})
    h.send(404, {"message": "NotFound"})
