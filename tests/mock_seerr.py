# Seerr (Overseerr / Jellyseerr) for the tests under /se/api/v1, after Seerr 3.5.2 (probed 2026-12-17 in Docker,
# connected to a Jellyfin test server). Key "k1" in X-Api-Key; /status answers without it (as the real one).
import json

def reset():
    global REQS, LOG
    LOG = []
    REQS = [
        {"id": 3, "status": 1, "type": "movie", "createdAt": "2026-12-16T10:00:00.000Z", "canRemove": True,
         "media": {"tmdbId": 329865, "mediaType": "movie", "status": 2}, "requestedBy": {"id": 2, "displayName": "family"}},
        {"id": 4, "status": 1, "type": "tv", "createdAt": "2026-12-17T10:00:00.000Z", "canRemove": True,
         "seasons": [{"seasonNumber": 1}, {"seasonNumber": 2}],
         "media": {"tmdbId": 1399, "mediaType": "tv", "status": 2}, "requestedBy": {"id": 2, "displayName": "family"}},
        {"id": 1, "status": 2, "type": "movie", "createdAt": "2026-12-10T10:00:00.000Z", "canRemove": True,
         "media": {"tmdbId": 438631, "mediaType": "movie", "status": 5}, "requestedBy": {"id": 1, "displayName": "soarr"}}]
reset()

TITLES = {"movie/329865": {"title": "Arrival", "releaseDate": "2016-11-10"},
          "movie/438631": {"title": "Dune", "releaseDate": "2021-09-15"},
          "tv/1399": {"name": "Game of Thrones", "firstAirDate": "2011-04-17"}}

def handle(h, method, u, q, body):
    path = u.path[len("/se/api/v1"):]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body or ""})
    if path == "/status": return h.send(200, {"version": "3.5.2", "commitTag": "x"})
    if h.headers.get("X-Api-Key") != "k1":
        return h.send(403, {"status": 403, "error": "You do not have permission to access this endpoint"})
    one = lambda k, d=None: (q.get(k) or [d])[0]
    if method == "GET":
        if path == "/request/count":
            return h.send(200, {"total": len(REQS), "pending": len([r for r in REQS if r["status"] == 1]),
                                "approved": len([r for r in REQS if r["status"] == 2]),
                                "available": len([r for r in REQS if r["media"]["status"] == 5]), "declined": 0})
        if path == "/request":
            f = one("filter", "all")
            rs = [r for r in REQS if f == "all" or (f == "pending" and r["status"] == 1) or (f == "approved" and r["status"] == 2)
                  or (f == "available" and r["media"]["status"] == 5)]
            take, skip = int(one("take", 20)), int(one("skip", 0))
            return h.send(200, {"pageInfo": {"pages": 1, "pageSize": take, "results": len(rs), "page": 1}, "results": rs[skip:skip + take]})
        for k, v in TITLES.items():
            if path == "/" + k: return h.send(200, v)
    if method == "POST":
        if path.endswith("/approve") or path.endswith("/decline"):
            rid = int(path.split("/")[2])
            for r in REQS:
                if r["id"] == rid: r["status"] = 2 if path.endswith("/approve") else 3
            return h.send(200, {"id": rid})
        if path == "/request":
            b = json.loads(body or "{}")
            if not b.get("mediaId"): return h.send(400, {"message": "mediaId required"})
            REQS.append({"id": 10 + len(REQS), "status": 2, "type": b.get("mediaType"), "createdAt": "2026-12-17T12:00:00.000Z",
                         "media": {"tmdbId": b["mediaId"], "mediaType": b.get("mediaType"), "status": 2},
                         "requestedBy": {"id": 1, "displayName": "soarr"}, "body": b})
            return h.send(201, REQS[-1])
    if method == "DELETE" and path.startswith("/request/"):
        rid = int(path.split("/")[2])
        REQS[:] = [r for r in REQS if r["id"] != rid]
        return h.send(204, "")
    return h.send(404, {"message": "Not Found"})
