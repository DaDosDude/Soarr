# Tankarr (/tk, its /api with X-Api-Key: k1, as Tankarr 0.24.3 answered on 2026-12-27) and AniList (/al: POST
# GraphQL, SOARR_AL_URL points here) for the tests.
import json, urllib.parse
KEY = "k1"
AOT = "d05ed5d1-edd9-4db9-a3af-de8c7270c345"

def reset():
    global SERIES, VOLS, ADDED, SEARCHED, LOG
    global TORRENTS
    TORRENTS = [{"id": 1, "title": "Tokyo Ghoul v01-14 (digital)", "manga_title": "TOKYO GHOUL", "status": "queued",
                 "qbit_state": "downloading", "progress": 0.25, "size_bytes": 5690831667, "manga_cover_url": ""},
                {"id": 4, "title": "Dragon Ball V03", "manga_title": "DRAGON BALL", "status": "completed", "qbit_state": "stalledUP", "progress": 1.0},
                {"id": 7, "title": "Dragon Ball V05", "manga_title": "DRAGON BALL", "status": "failed", "qbit_state": "error", "progress": 0,
                 "message": "qBittorrent state: error"},
                {"id": 8, "title": "Shingeki no Kyojin v01-34", "manga_title": "ATTACK ON TITAN", "status": "failed", "progress": 1.0,
                 "message": "Import refused: OCR could not confirm the pages are English; confirm the language to import them."}]
    ADDED = []; SEARCHED = []; LOG = []
    SERIES = [
        {"id": AOT, "title": "ATTACK ON TITAN", "year": 2009, "authors": ["Hajime Isayama"], "status": "ended",
         "cover_url": "http://127.0.0.1:8765/tk/img/aot.jpg", "monitored": True, "monitor_mode": "all", "source_title": "Shingeki no Kyojin", "last_library_update": "2026-12-27T12:01:00+00:00",
         "library_count": {"unit": "volume", "downloaded_count": 2, "expected_count": 34, "missing_count": 32}},
        {"id": "8878cd6e", "title": "DRAGON BALL", "year": 1984, "authors": ["Akira Toriyama"], "status": "ended",
         "cover_url": "", "monitored": True, "monitor_mode": "none", "last_check_error": "No source answered",
         "library_count": {"unit": "volume", "downloaded_count": 0, "expected_count": 42, "missing_count": 42}}]
    VOLS = {str(v): {"key": "volume:%d" % v, "volume": str(v), "owned": v <= 2, "status": "downloaded" if v <= 2 else "missing",
                     "monitored": True, "ignored": False, "volume_monitor_state": "automatic",
                     "chapter_range": {"first": str((v - 1) * 4 + 1), "last": str(v * 4)}, "chapter_count": 4} for v in range(1, 5)}
reset()

def tankarr(h, method, u, q, body):
    one = lambda k, d=None: (q.get(k) or [d])[0]
    p = u.path[len("/tk"):]
    LOG.append((method, p, u.query, body))
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body or ""})
    if h.headers.get("X-Api-Key") != KEY: return h.send(401, {"detail": "Not authenticated"})
    if p == "/api/system/status": return h.send(200, {"version": "0.24.3", "update": {"update_available": False}})
    if p == "/api/manga" and method == "GET": return h.send(200, SERIES)
    if p == "/api/manga" and method == "POST":
        b = json.loads(body or "{}"); ADDED.append(b)
        return h.send(200, {"id": "new-1", "title": "ONE PIECE", "monitor_mode": b.get("monitor_mode")})
    if p.startswith("/api/manga/"):
        parts = p.split("/"); sid = parts[3]
        m = [x for x in SERIES if x["id"] == sid]
        if not m: return h.send(404, {"detail": "Manga not found"})
        if len(parts) == 4 and method == "GET": return h.send(200, m[0])
        if len(parts) == 4 and method == "PATCH":
            m[0].update(json.loads(body or "{}")); return h.send(200, m[0])
        if len(parts) == 4 and method == "DELETE":
            SERIES[:] = [x for x in SERIES if x["id"] != sid]; return h.send(200, {"deleted": True, "files": one("delete_files")})
        if parts[4] == "units":
            return h.send(200, {"manga_id": sid, "series_unit": "volumes", "expected_book_count": 34,
                                "books": [VOLS[k] for k in sorted(VOLS, key=int)] if sid == AOT else []})
        if parts[4] == "volumes" and len(parts) == 7 and parts[6] == "monitoring":
            st = json.loads(body or "{}").get("state")
            if st not in ("automatic", "monitored", "ignored"):
                return h.send(422, {"detail": [{"loc": ["body", "state"], "msg": "Input should be 'automatic', 'monitored' or 'ignored'", "type": "enum"}]})
            v = VOLS[parts[5]]; v["volume_monitor_state"] = st; v["ignored"] = st == "ignored"
            return h.send(200, v)
        if parts[4] in ("search", "refresh"): SEARCHED.append(parts[4]); return h.send(200, {"queued": True})
    if p == "/api/wanted":
        return h.send(200, [{"manga": {"id": AOT, "title": "ATTACK ON TITAN", "cover_url": ""},
                             "chapters": [{"id": "expected:%s:volume:%d" % (AOT, v), "volume": str(v), "chapter": None} for v in (3, 4)],
                             "no_sources": False},
                            {"manga": {"id": "x", "title": "Nothing missing"}, "chapters": [], "no_sources": True}])
    if p == "/api/wanted/search" and method == "POST": SEARCHED.append("wanted"); return h.send(200, {"queued": 2})
    if p == "/api/search":
        if one("q") == "nothing": return h.send(200, {"results": [], "works": [], "errors": []})
        return h.send(200, {"results": [
            {"id": "mb:997", "provider": "catalogue", "title": "DRAGON BALL", "year": 1984, "authors": ["Akira Toriyama"],
             "work_type": "Manga", "volume_count": 42, "in_library": True, "library_manga_id": "8878cd6e", "cover_url": "",
             "external_sources": [{"source": "mangabaka", "url": "https://mangabaka.org/997"}, {"source": "anilist", "url": "https://anilist.co/manga/30042"}]},
            {"id": "mb:21481", "provider": "catalogue", "title": "Dragonball Z: Rebirth of F", "year": 2016, "in_library": False,
             "external_sources": [{"source": "anilist", "url": "https://anilist.co/manga/86000"}]}], "works": [], "errors": []})
    if p == "/api/jobs": return h.send(200, [{"id": "j1", "status": "running", "kind": "search"}, {"id": "j2", "status": "completed"}])
    if p == "/api/torrents":
        return h.send(200, TORRENTS)
    if p.startswith("/api/torrents/") and method == "POST":
        parts = p.split("/"); t = [x for x in TORRENTS if str(x["id"]) == parts[3]]
        if not t: return h.send(404, {"detail": "Download not found"})
        if parts[4] == "import":
            lang = json.loads(body or "{}").get("confirm_language")
            if t[0].get("message", "").find("confirm the language") >= 0 and not lang:
                return h.send(409, {"detail": "Import refused: OCR could not confirm the pages are English; confirm the language to import them."})
            if t[0]["status"] not in ("completed", "failed") or (t[0]["status"] == "failed" and not lang):
                return h.send(409, {"detail": "Torrent import failed: the download is not complete"})
            t[0]["status"] = "imported"; return h.send(200, {"imported": 1})
        if parts[4] == "retry": t[0]["status"] = "queued"; t[0]["qbit_state"] = "queuedDL"; return h.send(200, {"retried": True})
    return h.send(404, {"detail": "Not Found"})

def anilist(h, body):
    h.server.log.append({"method": "POST", "path": "/al", "query": "", "body": body or ""})
    b = json.loads(body or "{}"); qy = b.get("query", ""); v = b.get("variables") or {}
    def media(i, title, score=84, country="JP", year=1984, romaji=None):
        return {"id": i, "title": {"romaji": romaji or title, "english": title}, "startDate": {"year": year, "month": 11, "day": 20},
                "status": "FINISHED", "chapters": 520, "volumes": 42, "averageScore": score, "genres": ["Action"], "format": "MANGA",
                "countryOfOrigin": country, "coverImage": {"large": "http://127.0.0.1:8765/al/img/%d.jpg" % i}}
    if "Media(id" in qy:
        if v.get("id") == 999: return h.send(404, {"errors": [{"message": "Not Found.", "status": 404}], "data": {"Media": None}})
        return h.send(200, {"data": {"Media": dict(media(30042, "Dragon Ball"), native="ドラゴンボール", siteUrl="https://anilist.co/manga/30042",
                       description="Son Goku grows up.<br><br>(Source: Viz)", coverImage={"extraLarge": "http://127.0.0.1:8765/al/img/x.jpg"},
                       staff={"edges": [{"role": "Story & Art", "node": {"name": {"full": "Akira Toriyama"}}},
                                        {"role": "Translator", "node": {"name": {"full": "Someone"}}}]})}})
    if "search:" in qy.replace(" ", "") or "$search" in qy:
        return h.send(200, {"data": {"Page": {"media": [media(30042, "Dragon Ball"), media(86508, "Dragon Ball Super", year=2015)]}}})
    sort = (v.get("sort") or [""])[0]
    if v.get("genre") == "Horror": items = [media(105778, "Chainsaw Man", 85, year=2018)]
    elif sort == "SCORE_DESC": items = [media(30002, "Berserk", 92, year=1989), media(30013, "One Piece", 89, year=1997)]
    else: items = [media(178379, "Blink Master of the Magic Academy", 76, "KR", 2024, "Mabeop Hakgyo"), media(30042, "Dragon Ball")]
    return h.send(200, {"data": {"Page": {"pageInfo": {"hasNextPage": v.get("page", 1) < 2}, "media": items}}})
