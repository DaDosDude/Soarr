# Jackett (/jk), one Newznab / Torznab feed (/nz) and Tracearr (/ta) for the tests, in the shapes Jackett 0.25,
# Prowlarr 3.2's feeds and Tracearr 3.4 answered on 2026-12-24.
import json, urllib.parse
KEY = "k1"

def reset():
    global LOGGED_IN, STREAMS, TESTED
    LOGGED_IN = False
    TESTED = []
    STREAMS = [
        {"id": "280ee5d5-1841-4817-bf37-c9422f65c12e", "server_name": "Jellyfin test", "server_type": "jellyfin",
         "username": "soarr", "media_type": "movie", "media_title": "Soarr Test Movie (2024)", "show_title": None,
         "year": 2024, "state": "playing", "progress_ms": 41000, "duration_ms": 150023, "player": "Test phone",
         "product": "Soarr Player", "platform": "Soarr Player", "is_transcode": False, "video_decision": "directplay",
         "bitrate": 69, "resolution": "720p", "poster_url": None},
        {"id": "9b1c", "server_name": "Plex", "server_type": "plex", "username": "family", "media_type": "episode",
         "media_title": "Remember the Cant", "show_title": "The Expanse", "season_number": 1, "episode_number": 3,
         "state": "paused", "progress_ms": 600000, "duration_ms": 2400000, "player": "Plex for Android",
         "is_transcode": True, "video_decision": "transcode", "bitrate": 4000, "resolution": "1080p",
         "poster_url": "/api/v1/images/proxy?server=1&url=/library/metadata/5/thumb"}]
reset()

def jackett(h, method, u, q, body):
    p = u.path[len("/jk"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body or ""})
    global LOGGED_IN
    if p == "/UI/Dashboard" and method == "POST":
        pw = urllib.parse.parse_qs(body or "", keep_blank_values=True).get("password", [""])[0]
        if pw != "jpw": return h.send(302, "", "text/html", {"Location": "/UI/Login?ReturnUrl=%2FUI%2FDashboard"})
        LOGGED_IN = True
        return h.send(302, "", "text/html", {"Location": "/UI/Dashboard", "Set-Cookie": "Jackett=abc; path=/; HttpOnly"})
    if p.startswith("/api/v2.0/indexers/all/results"):
        if one("apikey") != KEY: return h.send(401, "")
        if p.endswith("/torznab/api"):
            return h.send(200, '<?xml version="1.0"?><caps><server title="Jackett" /><searching /><categories /></caps>',
                          "application/rss+xml")
        if one("Query") == "none": return h.send(200, {"Results": [], "Indexers": []})
        return h.send(200, {"Results": [
            {"Title": "Debian 12 amd64 DVD", "Tracker": "LinuxTracker", "TrackerId": "linuxtracker", "TrackerType": "public",
             "CategoryDesc": "PC", "Size": 3900000000, "PublishDate": "2026-12-20T10:00:00+01:00", "Seeders": 40, "Peers": 45,
             "Link": "http://nas.local:9117/dl/linuxtracker/?jackett_apikey=k1&path=abc&file=Debian",
             "MagnetUri": None, "Details": "https://linuxtracker.example/t/1", "Guid": "https://linuxtracker.example/t/1"},
            {"Title": "Ubuntu 24.04 desktop", "Tracker": "LinuxTracker", "TrackerId": "linuxtracker", "Size": 6100000000,
             "PublishDate": "2026-12-22T10:00:00Z", "Seeders": 1, "Peers": 2, "Link": None,
             "MagnetUri": "magnet:?xt=urn:btih:ABC&dn=Ubuntu", "Guid": "g2"}],
            "Indexers": [{"ID": "linuxtracker", "Name": "LinuxTracker", "Status": 2, "Results": 2, "Error": None},
                         {"ID": "slow", "Name": "SlowTracker", "Status": 3, "Results": 0, "Error": "Request timed out"}]})
    if "Jackett=abc" not in (h.headers.get("Cookie") or ""):
        return h.send(302, "", "text/html", {"Location": "/UI/Login?ReturnUrl=" + urllib.parse.quote(p)})
    if p == "/api/v2.0/server/config": return h.send(200, {"app_version": "v0.25.257", "port": 9117, "api_key": KEY})
    if p == "/api/v2.0/indexers" and method == "GET":
        return h.send(200, [
            {"id": "slow", "name": "SlowTracker", "type": "public", "configured": True, "last_error": "Request timed out"},
            {"id": "linuxtracker", "name": "LinuxTracker", "type": "public", "configured": True, "last_error": ""},
            {"id": "other", "name": "Not set up", "type": "private", "configured": False, "last_error": ""}])
    if p.startswith("/api/v2.0/indexers/") and p.endswith("/test") and method == "POST":
        iid = p.split("/")[4]; TESTED.append(iid)
        if iid == "slow": return h.send(500, {"error": "Request timed out"})
        return h.send(204, "")
    if p == "/__tested": return h.send(200, TESTED)
    return h.send(404, {"error": "Not found"})

FEED = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="1.0" xmlns:atom="http://www.w3.org/2005/Atom" xmlns:newznab="http://www.newznab.com/DTD/2010/feeds/attributes/" xmlns:torznab="http://torznab.com/schemas/2015/feed">
  <channel>
    <title>Prowlarr</title>
    <item>
      <title>Debian.Handbook.2024.EPUB</title>
      <guid>https://indexer.example/details/1</guid>
      <prowlarrindexer id="2" type="private">NZBgeek</prowlarrindexer>
      <comments>https://indexer.example/details/1</comments>
      <pubDate>Wed, 09 Jul 2025 16:47:00 +0000</pubDate>
      <size>4797060</size>
      <link>http://127.0.0.1:8765/nz/2/download?apikey=k1&amp;link=abc&amp;file=Debian</link>
      <category>7000</category>
      <enclosure url="http://127.0.0.1:8765/nz/2/download?apikey=k1&amp;link=abc&amp;file=Debian" length="4797060" type="application/x-nzb" />
      <newznab:attr name="category" value="7000" />
      <newznab:attr name="category" value="7020" />
      <newznab:attr name="grabs" value="22" />
    </item>
    <item>
      <title>Matrix Generation (2024) 1080p WEBRip x264 -YTS</title>
      <guid>https://yts.example/t/47C3</guid>
      <prowlarrindexer id="3" type="public">YTS</prowlarrindexer>
      <pubDate>Mon, 22 Jan 2024 23:19:09 +0100</pubDate>
      <size>948174848</size>
      <link>https://yts.example/torrent/download/47C3</link>
      <enclosure url="https://yts.example/torrent/download/47C3" length="948174848" type="application/x-bittorrent" />
      <torznab:attr name="seeders" value="9" />
      <torznab:attr name="peers" value="14" />
      <torznab:attr name="infohash" value="47C3A66A" />
      <torznab:attr name="magneturl" value="magnet:?xt=urn:btih:47C3A66A" />
    </item>
  </channel>
</rss>'''

CAPS = '''<?xml version="1.0" encoding="UTF-8"?>
<caps><server title="Prowlarr" /><limits default="100" max="100" />
  <categories>
    <category id="2000" name="Movies"><subcat id="2040" name="Movies/HD" /></category>
    <category id="7000" name="Books"><subcat id="7020" name="EBook" /></category>
  </categories>
</caps>'''

def newznab(h, u, q):
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
    if u.path != "/nz/api": return h.send(404, "")
    if one("apikey") != KEY:     # as Prowlarr; an indexer of its own sends this error with HTTP 200
        return h.send(200, '<?xml version="1.0"?><error code="100" description="Incorrect user credentials" />', "application/xml")
    t = one("t")
    if t == "caps": return h.send(200, CAPS, "application/rss+xml")
    if t == "search":
        if one("q") == "limit": return h.send(429, '<?xml version="1.0"?><error code="429" description="Request limit reached" />', "application/xml")
        if one("q") == "html": return h.send(200, "<html><body>Login</body></html>", "text/html")
        return h.send(200, FEED, "application/rss+xml")
    return h.send(200, '<?xml version="1.0"?><error code="202" description="No such function" />', "application/xml")

def tracearr(h, method, u, q, body):
    global STREAMS
    p = u.path[len("/ta"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body or ""})
    if h.headers.get("Authorization") != "Bearer trr_pub_k1":
        return h.send(401, {"statusCode": 401, "error": "UnauthorizedError", "message": "Invalid API key format"})
    if p == "/api/v1/public/health": return h.send(200, {"status": "ok", "version": "v3.4.0", "servers": []})
    if p == "/api/v2/public/streams": return h.send(200, {"data": STREAMS, "summary": {"total": len(STREAMS), "transcodes": 1}})
    if p == "/api/v2/public/history":
        rec = lambda i, title: {"id": "h%d" % i, "media_type": "movie", "media_title": title, "year": 2024,
                                "user": {"id": "u1", "username": "soarr"}, "player": "Test phone",
                                "started_at": "2026-12-24T08:31:54.787Z", "percent_complete": 86.7}
        if one("cursor") == "page2": return h.send(200, {"data": [rec(3, "Third")], "meta": {"nextCursor": None, "pageSize": 25}})
        return h.send(200, {"data": [rec(1, "Soarr Test Movie (2024)"), rec(2, "Second")], "meta": {"nextCursor": "page2", "pageSize": 25}})
    if p == "/api/v2/public/top-media":
        if one("media_type") == "show": return h.send(200, {"data": [], "meta": {"nextCursor": None}})
        return h.send(200, {"data": [{"media_id": "m1", "media_type": "movie", "title": "Dune", "year": 2021, "plays": 4},
                                     {"media_id": "m2", "media_type": "movie", "title": "Arrival (2016)", "year": 2016, "plays": 1}],
                            "meta": {"nextCursor": None}})
    if method == "POST" and p.startswith("/api/v1/public/streams/") and p.endswith("/terminate"):
        sid = p.split("/")[5]
        if not [s for s in STREAMS if s["id"] == sid]: return h.send(404, {"statusCode": 404, "error": "NotFoundError", "message": "Session not found"})
        STREAMS = [s for s in STREAMS if s["id"] != sid]
        return h.send(200, {"success": True, "terminationLogId": "t1", "message": json.loads(body or "{}").get("reason", "")})
    return h.send(404, {"statusCode": 404, "error": "Not Found"})
