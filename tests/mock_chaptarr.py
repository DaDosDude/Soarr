# Chaptarr (/api/v1, a Readarr fork) for the tests, under /ch/api/v1 (the plain /api/v1 is the Lidarr mock).
# Shaped after a real Chaptarr 0.9.1000 (Docker, 2026-12-11): authors with per-kind flags, books that are each an
# ebook or an audiobook, /author/import to add, /release answering an object. API key "k1".
import json, datetime

def day(n):
    return (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=n)).strftime("%Y-%m-%dT00:00:00Z")

def stats(have, want, total):
    return {"bookFileCount": have, "bookCount": want, "availableBookCount": have, "totalBookCount": total,
            "sizeOnDisk": have * 2000000, "percentOfBooks": 100.0 * have / max(want, 1)}

def reset():
    global AUTHORS, BOOKS, ALL_BOOKS, LOG
    LOG = []
    AUTHORS = [
        {"id": 1, "authorName": "Terry Pratchett", "sortName": "pratchett, terry", "foreignAuthorId": "hc:227859",
         "status": "ended", "overview": "Discworld.", "genres": ["Fantasy", "Humour"], "monitored": True,
         "ebookMonitored": True, "audiobookMonitored": True, "ebookRootFolderPath": "/books", "audiobookRootFolderPath": "/books",
         "ebookQualityProfileId": 1, "ebookMetadataProfileId": 2, "audiobookQualityProfileId": 2, "audiobookMetadataProfileId": 1,
         "links": [{"url": "https://www.goodreads.com/author/show/1654.Terry_Pratchett", "name": "goodreads"}],
         "path": "/books/Terry Pratchett", "added": "2026-12-01T10:00:00Z", "statistics": stats(1, 3, 4),
         "images": [{"coverType": "poster", "url": "/MediaCover/1/poster-250.jpg?v=1",
                     "remoteUrl": "http://127.0.0.1:8765/remote-image/tp.jpg"}],
         "nextBook": {"title": "New Book", "releaseDate": day(10)}},
        {"id": 2, "authorName": "Ursula K. Le Guin", "sortName": "le guin, ursula k.", "foreignAuthorId": "hc:1",
         "status": "ended", "overview": "", "genres": ["Science Fiction"], "monitored": False,
         "ebookMonitored": False, "audiobookMonitored": None, "ebookRootFolderPath": "/books", "audiobookRootFolderPath": None,
         "path": "/books/Ursula K. Le Guin", "added": "2026-12-02T10:00:00Z", "statistics": stats(0, 0, 2), "images": []}]
    def b(i, author, title, date, kind, mon, files, series=""):
        return {"id": i, "authorId": author, "title": title, "releaseDate": date, "mediaType": kind, "monitored": mon,
                "ebookMonitored": mon and kind == "ebook", "audiobookMonitored": mon and kind == "audiobook",
                "hasFiles": files, "seriesTitle": series, "foreignBookId": "hc:%d" % i, "anyEditionOk": True,
                "statistics": stats(1 if files else 0, 1 if mon else 0, 1),
                "images": [{"coverType": "cover", "url": "/MediaCover/Books/%d/cover.jpg?v=1" % i,
                            "remoteUrl": "http://127.0.0.1:8765/remote-image/b%d.jpg" % i}]}
    BOOKS = [b(11, 1, "The Colour of Magic", "1983-11-24T00:00:00Z", "ebook", True, True, "Discworld #1; Rincewind #1"),
             b(12, 1, "The Colour of Magic", "2006-01-01T00:00:00Z", "audiobook", True, False, "Discworld #1"),
             b(13, 1, "Mort", None, "ebook", False, False, "Discworld #4"),
             b(14, 1, "New Book", day(10), "ebook", True, False),
             b(21, 2, "The Dispossessed", "1974-05-01T00:00:00Z", "ebook", False, False)]
    ALL_BOOKS = list(BOOKS)          # for the queue/history/wanted records, also after a kind is deleted
reset()

def page(recs, q):
    return {"page": int((q.get("page") or [1])[0]), "pageSize": 50, "totalRecords": len(recs), "records": recs}

def book(i):
    return next(x for x in ALL_BOOKS if x["id"] == i)

def with_author(x):
    return dict(x, author=next(a for a in AUTHORS if a["id"] == x["authorId"]))

PROFILES = [{"id": 1, "name": "E-Book", "profileType": "ebook"}, {"id": 2, "name": "Audiobook", "profileType": "audiobook"}]
METAS = [{"id": 1, "name": "Audiobook Default", "profileType": 1}, {"id": 2, "name": "Ebook Default", "profileType": 2},
         {"id": 3, "name": "None", "profileType": 0}]
FOLDERS = [{"id": 1, "path": "/books", "folderType": 0, "freeSpace": 800000000000, "ebookQualityProfileId": 1,
            "ebookMetadataProfileId": 2, "audiobookQualityProfileId": 2, "audiobookMetadataProfileId": 1},
           {"id": 2, "path": "/audio", "folderType": 1, "freeSpace": 100000000000, "audiobookQualityProfileId": 2,
            "audiobookMetadataProfileId": 1}]

def handle(h, method, u, q, body):
    path = u.path[len("/ch/api/v1"):]
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body})
    if h.headers.get("X-Api-Key") != "k1":
        return h.send(401, "")
    if method == "GET":
        if path == "/system/status": return h.send(200, {"appName": "Chaptarr", "instanceName": "Chaptarr", "version": "0.9.1000.0"})
        if path == "/queue/status": return h.send(200, {"totalCount": 1, "count": 1, "errors": False, "warnings": False})
        if path == "/author": return h.send(200, AUTHORS)
        if path == "/manualimport":         # a stuck download's files (downloadId "dl-book"), as Chaptarr 0.9 answers
            if one("downloadId") != "dl-book": return h.send(200, [])
            return h.send(200, [
                {"id": 1, "path": "/dl/Terry Pratchett - The Colour of Magic.epub", "name": "The Colour of Magic", "size": 847000,
                 "author": AUTHORS[0], "book": BOOKS[0], "editionId": 110,
                 "edition": {"id": 110, "bookId": 11, "foreignEditionId": "gr:1-ebook", "isEbook": True, "monitored": True},
                 "quality": {"quality": {"id": 3, "name": "EPUB"}, "revision": {"version": 1}}, "indexerFlags": 0,
                 "downloadId": "dl-book", "rejections": []},
                {"id": 2, "path": "/dl/Mort (unabridged).m4b", "name": "Mort", "size": 90000000,
                 "quality": {"quality": {"id": 13, "name": "M4B"}, "revision": {"version": 1}}, "downloadId": "dl-book",
                 "rejections": [{"reason": "Unknown Author", "type": "permanent"}]}])
        if path == "/edition":
            if one("bookId") != "12": return h.send(200, [])
            return h.send(200, [{"id": 120, "bookId": 12, "foreignEditionId": "gr:2-ebook", "isEbook": True, "monitored": True},
                                {"id": 121, "bookId": 12, "foreignEditionId": "gr:2-audio", "isEbook": False, "monitored": False},
                                {"id": 122, "bookId": 12, "foreignEditionId": "gr:3-audio", "isEbook": False, "monitored": True}])
        if path.startswith("/author/") and path[8:].isdigit():
            m = [a for a in AUTHORS if a["id"] == int(path[8:])]
            return h.send(200, m[0]) if m else h.send(404, {"message": "NotFound"})
        if path == "/book": return h.send(200, [x for x in BOOKS if x["authorId"] == int(one("authorId", 0))])
        if path == "/book/lookup":
            found = book_lookup(one("term", ""))
            return h.send(500, {"message": "lookup failed"}) if found is None else h.send(200, found)
        if path == "/author/lookup" and one("term") == "queued":
            return h.send(200, [{"authorName": "Queued Author", "foreignAuthorId": "gr:5", "images": [], "genres": []}])
        if path == "/author/lookup":
            # like the real one: no library id, and Goodreads ids where the library keeps Hardcover ones
            return h.send(200, [{"authorName": "Terry Pratchett", "foreignAuthorId": "gr:1654", "overview": "", "images": [],
                                 "genres": [], "monitored": False}, {"authorName": "Neil Gaiman", "foreignAuthorId": "gr:1221698",
                                "overview": "Sandman.", "images": [], "genres": [],
                                "remotePoster": "http://127.0.0.1:8765/remote-image/ng.jpg"}])
        if path == "/qualityprofile": return h.send(200, PROFILES)
        if path == "/metadataprofile": return h.send(200, METAS)
        if path == "/rootfolder": return h.send(200, FOLDERS)
        if path == "/qualitydefinition": return h.send(200, [])
        if path == "/config/indexer": return h.send(200, {"maximumSize": 0})
        if path == "/release":
            return h.send(200, {"indexersQueried": 1, "indexersFailed": 0, "hiddenReleases": [],
                                "releases": [{"guid": "cg1", "indexerId": 7, "indexer": "Books", "title": "Terry.Pratchett.Mort.epub",
                                              "size": 2000000, "ageHours": 5, "protocol": "usenet", "approved": True,
                                              "rejections": [], "quality": {"quality": {"id": 3, "name": "EPUB"}}}]})
        if path == "/calendar": return h.send(200, [with_author(book(14))])
        if path == "/wanted/missing": return h.send(200, page([with_author(book(12))], q))
        if path == "/queue":
            return h.send(200, page([{"id": 51, "authorId": 1, "bookId": 12, "author": AUTHORS[0], "book": book(12),
                                      "title": "Pratchett.Colour.of.Magic.m4b", "status": "downloading",
                                      "trackedDownloadStatus": "ok", "size": 300000000, "sizeleft": 100000000,
                                      "timeleft": "00:03:00", "protocol": "torrent", "downloadClient": "qBittorrent",
                                      "quality": {"quality": {"name": "M4B"}}}], q))
        if path == "/history":
            recs = [{"id": 1, "eventType": "bookFileImported", "date": day(-1), "sourceTitle": "Colour.of.Magic.epub",
                     "author": AUTHORS[0], "book": book(11), "quality": {"quality": {"name": "EPUB"}}}]
            return h.send(200, page(recs, q))
    elif method == "PUT":
        if path.startswith("/author/"):
            b = json.loads(body)
            if b.get("audiobookQualityProfileId") == 1:      # an ebook profile for audiobooks
                return h.send(400, [{"propertyName": "AudiobookQualityProfileId",
                                     "errorMessage": "Quality profile does not exist or is incompatible with Audiobook"}])
            return h.send(202, b)
        if path == "/book/monitor":
            b = json.loads(body)
            for x in BOOKS:
                if x["id"] in b["bookIds"]: x["monitored"] = b["monitored"]
            return h.send(202, [x for x in BOOKS if x["id"] in b["bookIds"]])
    elif method == "POST":
        if path == "/command":
            b = json.loads(body); return h.send(201, {"id": 79, "name": b.get("name"), "status": "queued"})
        if path == "/release": return h.send(200, {"guid": json.loads(body).get("guid")})
        if path == "/book":
            b = json.loads(body)
            if b.get("title") == "Atomic Habits" and b.get("mediaType") == "audiobook":
                return h.send(202, {"pendingId": "p2", "message": "The author and requested book are being prepared"})
            ok = (b.get("id") == 0 and b.get("monitored") and b["author"]["addOptions"]["monitor"] == "specificBook"
                  and b["author"]["addOptions"]["booksToMonitor"] == [b["foreignBookId"]]
                  and b["author"].get(b["mediaType"] + "RootFolderPath") and any(e["monitored"] for e in b["editions"]))
            if not ok: return h.send(400, [{"errorMessage": "bad book payload"}])
            return h.send(201, dict(b, id=301, authorId=1))
        if path == "/author/import":
            b = json.loads(body)
            if b.get("authorName") == "Queued Author":
                return h.send(202, {"pendingId": "p1", "message": "Author queued for import"})
            a = {"id": 97, "authorName": b.get("authorName"), "sortName": b.get("authorName", "").lower(),
                 "foreignAuthorId": "hc:new", "monitored": True, "images": [], "statistics": stats(0, 0, 0)}
            return h.send(201, a)
    elif method == "DELETE":
        if path.startswith("/author/"):
            kind = one("mediaType")
            if kind in ("ebook", "audiobook"):          # only that kind goes; the author stays with the other
                for a in AUTHORS:
                    if a["id"] == int(path[8:]):
                        for f in ("Monitored", "RootFolderPath", "QualityProfileId", "MetadataProfileId"): a[kind + f] = None
                BOOKS[:] = [x for x in BOOKS if not (x["authorId"] == int(path[8:]) and x["mediaType"] == kind)]
                return h.send(200, {})
            if one("applyToBothFormats") != "true":
                return h.send(409, {"message": "Specify mediaType=audiobook or ebook, use a scoped base URL, or explicitly set applyToBothFormats=true."})
            return h.send(200, {})
    return h.send(404, {"message": "NotFound"})

# Open Library (SOARR_OL_URL=http://127.0.0.1:8765/ol) for Discover → Books, shaped after the real answers
# (2026-12-11): trending lists, subjects, a work, the search used for ISBNs. Covers: /olc/b/id/<id>-M.jpg (404 here).
def ol_work(key, title, author, year, cover):
    return {"key": "/works/" + key, "title": title, "author_name": [author], "first_publish_year": year, "cover_i": cover}

def openlibrary(h, u, q):
    h.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
    one = lambda k, d=None: (q.get(k) or [d])[0]
    path = u.path[len("/ol"):]
    if path in ("/trending/weekly.json", "/trending/yearly.json"):
        works = [ol_work("OL27482W", "The Hobbit", "J.R.R. Tolkien", 1937, 14627509),
                 ol_work("OL17930368W", "Atomic Habits", "James Clear", 2016, 12539702),
                 ol_work("OL1W", "Mort", "Terry Pratchett", 1987, 0)]
        if path == "/trending/yearly.json": works = works[1:]
        return h.send(200, {"query": path, "days": 7, "works": works if one("page", "1") == "1" else []})
    if path.startswith("/subjects/"):
        return h.send(200, {"key": path[:-5], "name": path[10:-5], "work_count": 2,
                            "works": [{"key": "/works/OL138052W", "title": "Alice's Adventures in Wonderland",
                                       "authors": [{"key": "/authors/OL22098A", "name": "Lewis Carroll"}],
                                       "first_publish_year": 1865, "cover_id": 10527843}]})
    if path == "/works/OL27482W.json":
        return h.send(200, {"key": "/works/OL27482W", "title": "The Hobbit", "first_publish_date": "January 1938",
                            "description": {"type": "/type/text", "value": "A hobbit goes on an adventure."},
                            "subjects": ["Fantasy", "hobbits", "dragons"], "covers": [14627509]})
    if path.startswith("/works/"):
        return h.send(200, {"key": path[:-5], "title": "?", "description": "Plain text description."})
    if path == "/search.json":
        if one("q", "").startswith("key:/works/OL27482W"):
            return h.send(200, {"numFound": 1, "docs": [{"key": "/works/OL27482W", "author_name": ["J.R.R. Tolkien"],
                                                          "isbn": ["0000000000000", "9780547928227", "0547928220"]}]})
        return h.send(200, {"numFound": 0, "docs": []})
    return h.send(404, {"error": "notfound"})

def ch_book(title, author, fid, local_e=None, local_a=None):
    return {"title": title, "foreignBookId": fid, "author": {"authorName": author, "foreignAuthorId": "gr:9"},
            "editions": [{"foreignEditionId": fid + "e", "monitored": False}], "mediaType": "ebook", "id": None,
            "overview": title + " overview.", "localEbookBooks": local_e or [], "localAudiobookBooks": local_a or [],
            "images": [{"coverType": "cover", "url": "/MediaCoverProxy/x" + fid + "/c.jpg"}]}

def book_lookup(term):
    if term == "isbn:1111111111111": return None              # the server fails on this one (500)
    if term.lower() == "it stephen king":
        return [{"title": "It Ends with Us", "authorTitle": "hoover, colleen It Ends with Us", "foreignBookId": "gr:5"},
                dict(ch_book("It", "Stephen King", "gr:830502"), title="It: A Novel")]
    if term == "isbn:9780547928227":
        return [ch_book("The Hobbit", "J.R.R. Tolkien", "gr:1540236", [], [{"id": 2, "monitored": True, "hasFiles": False}])]
    if term.startswith("isbn:"): return []
    if "habits" in term.lower(): return [ch_book("Atomic Habits", "James Clear", "gr:40121378")]
    if "mort" in term.lower():
        return [dict(ch_book("Mort", "Sir Terry Pratchett", "gr:3", [{"id": 13, "monitored": True, "hasFiles": False}]),
                     author={"authorName": "Sir Terry Pratchett", "foreignAuthorId": "gr:1654"})]
    if "hobbit" in term.lower(): return [ch_book("The Hobbit", "J.R.R. Tolkien", "gr:1540236")]
    return []
