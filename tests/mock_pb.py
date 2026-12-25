# Prowlarr (/pr/api/v1) and Bazarr (/bz/api) for the tests, after Prowlarr's API and Bazarr 1.6's API code.
# API key "k1" for both (Bazarr in X-API-KEY, case-insensitive like the real one).
import json, time

def reset():
    global INDEXERS, LOG
    LOG = []
    INDEXERS = [
        {"id": 1, "name": "NZBgeek", "enable": True, "protocol": "usenet", "privacy": "private", "priority": 25,
         "implementation": "Newznab", "fields": [], "tags": [],
         # as Prowlarr 3.2 lists them: standard ones with subCategories, the indexer's own (100000+) on their own
         "capabilities": {"categories": [{"id": 2000, "name": "Movies", "subCategories": [{"id": 2040, "name": "Movies/HD", "subCategories": []}]},
                                         {"id": 101035, "name": "Console/Switch", "subCategories": []},
                                         {"id": 102040, "name": "Movies/HD", "subCategories": []}]}},
        {"id": 2, "name": "1337x", "enable": True, "protocol": "torrent", "privacy": "public", "priority": 25,
         "implementation": "Cardigann", "fields": [], "tags": [],
         "capabilities": {"categories": [{"id": 5000, "name": "TV", "subCategories": []},
                                         {"id": 100045, "name": "Movies/x264/720p", "subCategories": []}]}},
        {"id": 3, "name": "OldTracker", "enable": False, "protocol": "torrent", "privacy": "semiPrivate", "priority": 50,
         "implementation": "Cardigann", "fields": [], "tags": [],
         "capabilities": {"categories": [{"id": 3000, "name": "Audio", "subCategories": []}]}}]
reset()

def iso(sec): return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + sec))

def prowlarr(h, method, u, q, body):
    path = u.path[len("/pr/api/v1"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body})
    if h.headers.get("X-Api-Key") != "k1": return h.send(401, "")
    if method == "GET":
        if path == "/system/status": return h.send(200, {"appName": "Prowlarr", "version": "2.3.0.5236"})
        if path == "/indexer": return h.send(200, INDEXERS)
        if path == "/indexerstatus":
            return h.send(200, [{"id": 1, "indexerId": 2, "disabledTill": iso(3600), "mostRecentFailure": iso(-60)}])
        if path == "/indexerstats":
            return h.send(200, {"indexers": [{"indexerId": 1, "indexerName": "NZBgeek", "numberOfQueries": 40, "numberOfGrabs": 6,
                                              "numberOfFailedQueries": 0, "averageResponseTime": 420},
                                             {"indexerId": 2, "indexerName": "1337x", "numberOfQueries": 90, "numberOfGrabs": 2,
                                              "numberOfFailedQueries": 5, "averageResponseTime": 1300}], "userAgents": [], "hosts": []})
        if path == "/search":
            if one("query") == "nothing": return h.send(200, [])
            return h.send(200, [{"guid": "g-1", "indexerId": 1, "indexer": "NZBgeek", "title": "Ubuntu.24.04.Desktop.amd64",
                                 "size": 6 * 2**30, "ageHours": 30, "protocol": "usenet", "categories": [{"id": 4000, "name": "PC"}],
                                 "downloadUrl": "http://nas.local:9696/1/download?apikey=x&link=abc&file=Ubuntu"},
                                {"guid": "g-2", "indexerId": 2, "indexer": "1337x", "title": "ubuntu-24.04-desktop-amd64.iso",
                                 "size": 6 * 2**30, "ageHours": 400, "protocol": "torrent", "seeders": 120, "leechers": 4,
                                 "magnetUrl": "magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=ubuntu",
                                 "downloadUrl": "http://nas.local:9696/2/download?apikey=x&link=def"}])
        if path == "/history":
            return h.send(200, {"page": 1, "pageSize": 50, "totalRecords": 2, "records": [
                {"id": 2, "indexerId": 1, "date": iso(-600), "successful": True, "eventType": "releaseGrabbed",
                 "data": {"grabTitle": "Ubuntu.24.04.Desktop.amd64", "source": "Prowlarr"}},
                {"id": 1, "indexerId": 2, "date": iso(-900), "successful": False, "eventType": "indexerQuery",
                 "data": {"query": "ubuntu", "queryResults": "0", "source": "Sonarr"}}]})
        if path == "/health":
            return h.send(200, [{"source": "IndexerStatusCheck", "type": "warning", "message": "Indexers unavailable due to failures: 1337x"}])
    elif method == "PUT" and path.startswith("/indexer/"):
        b = json.loads(body)
        for x in INDEXERS:
            if x["id"] == b["id"]: x["enable"] = b["enable"]
        return h.send(202, b)
    elif method == "POST":
        if path == "/indexer/test":
            b = json.loads(body)
            if b.get("name") == "OldTracker":
                return h.send(400, [{"propertyName": "", "errorMessage": "Unable to connect to indexer"}])
            return h.send(200, {})
        if path == "/indexer/testall":
            return h.send(400, [{"id": 1, "isValid": True, "validationFailures": []},
                                {"id": 2, "isValid": False, "validationFailures": [{"errorMessage": "timeout"}]}])
        if path == "/search":
            b = json.loads(body)
            if b.get("guid") == "g-2": return h.send(500, {"message": "No download client available"})
            return h.send(200, {"guid": b.get("guid")})
    return h.send(404, {"message": "NotFound"})

def bazarr(h, method, u, q, body):
    path = u.path[len("/bz/api"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body})
    if (h.headers.get("X-API-KEY") or h.headers.get("X-Api-Key")) != "k1": return h.send(401, "")
    lang = lambda n, c, forced=False: {"name": n, "code2": c, "code3": c + "x", "forced": forced, "hi": False}
    if method == "GET":
        if path == "/system/status": return h.send(200, {"data": {"bazarr_version": "1.6.3"}})
        if path == "/badges": return h.send(200, {"episodes": 2, "movies": 1, "providers": 1, "status": 1, "announcements": 0})
        if path == "/system/health":
            return h.send(200, {"data": [{"object": "Host name checking disabled", "issue": "general.allowed_hosts is empty"}]})
        if path == "/episodes/wanted":
            return h.send(200, {"total": 2, "data": [
                {"seriesTitle": "The Expanse", "episode_number": "1x03", "episodeTitle": "Remember the Cant",
                 "missing_subtitles": [lang("English", "en"), lang("Dutch", "nl", True)], "sonarrSeriesId": 1, "sonarrEpisodeId": 103},
                {"seriesTitle": "Andor", "episode_number": "1x01", "episodeTitle": "Kassa",
                 "missing_subtitles": [lang("Dutch", "nl")], "sonarrSeriesId": 2, "sonarrEpisodeId": 201}]})
        if path == "/movies/wanted":
            return h.send(200, {"total": 1, "data": [{"title": "Arrival", "missing_subtitles": [lang("English", "en")], "radarrId": 2}]})
        if path == "/episodes/history":
            return h.send(200, {"total": 1, "data": [{"seriesTitle": "The Expanse", "episode_number": "1x02", "episodeTitle": "The Big Empty",
                                                      "timestamp": "2 hours ago", "action": 1, "language": lang("English", "en"),
                                                      "provider": "opensubtitlescom", "score": "93.3%"}]})
        if path == "/movies/history":
            return h.send(200, {"total": 0, "data": []})
        if path == "/providers":
            return h.send(200, {"data": [{"name": "opensubtitlescom", "status": "TooManyRequests", "retry": "in 2 hours"}]})
    elif method == "PATCH":
        if path in ("/series", "/movies"): return h.send(204, "")
    elif method == "POST":
        if path == "/providers" and one("action") == "reset": return h.send(204, "")
    return h.send(404, {"message": "NotFound"})
