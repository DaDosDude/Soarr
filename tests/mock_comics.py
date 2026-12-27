# Mylar3 (/my, its /api?apikey=k1&cmd=…, as Mylar3 0dcf7c2 answered on 2026-12-25) and ComicVine (/cv, as its API
# answered the same day; SOARR_CV_URL points here) for the tests.
import json
KEY = "k1"

def reset():
    global COMICS, ISSUES, LOG, ADDED
    LOG = []
    ADDED = []
    COMICS = [
        {"id": "160511", "name": "Absolute Wonder Woman", "imageURL": "https://comicvine.gamespot.com/a/uploads/x.jpg",
         "status": "Active", "publisher": "DC Comics", "year": "2024", "latestIssue": "27", "totalIssues": 27, "detailsURL": ""},
        {"id": "49901", "name": "Saga", "imageURL": "", "status": "Paused", "publisher": "Image", "year": "2012",
         "latestIssue": "72", "totalIssues": 72, "detailsURL": ""}]
    ISSUES = [
        {"id": "1205937", "name": "Heretic, Part 5 of 5", "imageURL": "", "number": "27", "releaseDate": "2026-12-23",
         "issueDate": "2027-02-01", "status": "Wanted", "comicName": "Absolute Wonder Woman"},
        {"id": "1190001", "name": "Heretic, Part 4 of 5", "imageURL": "", "number": "26", "releaseDate": "2026-11-25",
         "issueDate": "2027-01-01", "status": "Downloaded", "comicName": "Absolute Wonder Woman"},
        {"id": "1180002", "name": "Heretic, Part 3 of 5", "imageURL": "", "number": "25", "releaseDate": "2026-10-28",
         "issueDate": "2026-12-01", "status": "Skipped", "comicName": "Absolute Wonder Woman"},
        {"id": "1170003", "name": "Heretic, Part 2 of 5", "imageURL": "", "number": "24", "releaseDate": "2026-09-30",
         "issueDate": "2026-11-01", "status": "Skipped", "comicName": "Absolute Wonder Woman"}]
reset()

def ok(h, data): return h.send(200, {"success": True, "data": data})
def fail(h, msg): return h.send(200, {"success": False, "error": {"code": 460, "message": msg}})

def mylar(h, u, q):
    one = lambda k, d=None: (q.get(k) or [d])[0]
    LOG.append(u.query)
    h.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
    if u.path != "/my/api": return h.send(404, "")
    if one("apikey") != KEY: return fail(h, "Incorrect API key")
    c = one("cmd")
    if c == "getVersion": return ok(h, {"git_path": None, "install_type": "docker", "current_version": "0dcf7c265b343be8b24cde96d17c3086488ed975"})
    if c == "getIndex": return ok(h, COMICS)
    if c == "getComic":
        m = [x for x in COMICS if x["id"] == one("id")]
        if not m: return ok(h, {"comic": [], "issues": [], "annuals": []})
        return ok(h, {"comic": m, "issues": ISSUES if m[0]["id"] == "160511" else [], "annuals": []})
    if c == "getWanted":
        return h.send(200, {"issues": [{"ComicName": "Absolute Wonder Woman", "ComicYear": "2024", "Issue_Number": "27",
                                        "IssueName": "Heretic, Part 5 of 5", "IssueDate": "2027-02-01", "ReleaseDate": "2026-12-23",
                                        "Status": "Wanted", "ComicID": "160511", "IssueID": "1205937"}
                                       for i in ISSUES if i["status"] == "Wanted"]})
    if c == "getUpcoming":
        return h.send(200, [{"ComicName": "Absolute Wonder Woman", "DisplayComicName": "Absolute Wonder Woman", "IssueNumber": "27",
                             "ComicID": "160511", "IssueID": "1205937", "IssueDate": "2026-12-23", "Status": "Wanted"}])
    if c == "getHistory":
        return ok(h, [{"IssueID": "1190001", "ComicName": "Absolute Wonder Woman", "Issue_Number": "26", "Size": "52428800",
                       "DateAdded": "2026-12-20 10:00:00", "Status": "Downloaded", "Provider": "NZBgeek", "ComicID": "160511"}])
    if c == "findComic":
        if one("name") == "nokey":                  # as Mylar3 without a ComicVine key: its HTML error page
            return h.send(500, '<!DOCTYPE html><html><head><title>500 Internal Server Error</title></head><body><pre id="traceback">'
                               '  File "/app/mylar3/mylar/api.py", line 1086, in _findComic\n    searchresults = mb.findComic(name, mode, issue=issue)\n'
                               "TypeError: 'NoneType' object is not iterable</pre></body></html>", "text/html")
        return h.send(200, [{"name": "Saga", "comicid": "49901", "comicyear": "2012", "issues": "72", "publisher": "Image"},
                            {"name": "Paper Girls", "comicid": "83140", "comicyear": "2015", "issues": "30", "publisher": "Image"}])
    if c == "addComic" and one("id") == "busy":      # Mylar3's web server with no free thread: 408
        return h.send(408, "Request Timeout", "text/plain")
    if c == "addComic":
        ADDED.append(one("id")); return ok(h, "Successfully queued up addding id: %s" % one("id"))
    if c in ("queueIssue", "unqueueIssue"):
        for i in ISSUES:
            if i["id"] == one("id"): i["status"] = "Wanted" if c == "queueIssue" else "Skipped"
        return h.send(200, "OK", "text/html")
    if c == "changeStatus":
        if not one("status_from") or not one("status_to"): return fail(h, "Missing Status")
        n = 0
        for i in ISSUES:
            if i["status"] == one("status_from"): i["status"] = one("status_to"); n += 1
        return ok(h, "Changed %d" % n)
    if c == "refreshComic":     # as Mylar3 0dcf7c2: submitted, then a traceback while answering
        return h.send(500, '<html><pre id="traceback">  File "/app/mylar3/mylar/api.py", line 641, in _refreshComic\n'
                           "    self.data = self._successResponse('Refresh successfully submitted %s.' % (self.id, ref_line))\n"
                           "TypeError: not all arguments converted during string formatting</pre></html>", "text/html")
    if c in ("pauseComic", "resumeComic", "forceSearch"):
        for x in COMICS:
            if x["id"] == one("id") and c != "refreshComic": x["status"] = "Paused" if c == "pauseComic" else "Active"
        return h.send(200, "OK", "text/html")
    if c == "delComic":
        if one("directory") not in ("true", "false", None): return fail(h, "directory value incorrect (valid: true / false)")
        COMICS[:] = [x for x in COMICS if x["id"] != one("id")]
        return ok(h, "Successfully deleted")
    if c == "getArt": return h.send(200, b"\xff\xd8\xff\xe0", "image/jpeg") if False else h.send(404, "")
    return fail(h, "Unknown command: %s" % c)

def comicvine(h, u, q):
    one = lambda k, d=None: (q.get(k) or [d])[0]
    h.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
    res = lambda results, total=None: h.send(200, {"error": "OK", "limit": 30, "offset": int(one("offset", 0) or 0),
                                                  "number_of_page_results": len(results) if isinstance(results, list) else 1,
                                                  "number_of_total_results": total if total is not None else (len(results) if isinstance(results, list) else 1),
                                                  "status_code": 1, "results": results})
    if one("api_key") != "cvkey" or one("format") != "json":
        return h.send(401, {"error": "Invalid API Key", "limit": 0, "offset": 0, "status_code": 100, "results": []})
    img = lambda n: {"medium_url": "http://127.0.0.1:8765/cv/img/%s-medium.jpg" % n, "super_url": "http://127.0.0.1:8765/cv/img/%s-super.jpg" % n}
    p = u.path[len("/cv"):]
    if p == "/issues/":
        f = one("filter", "")
        if "issue_number:1" in f:
            return res([{"id": 3, "name": None, "issue_number": "1", "store_date": "2026-12-23", "image": img(3),
                         "volume": {"id": 700, "name": "Jessica Jones: Alias"}}])
        return res([{"id": 1, "name": "Heretic, Part 5 of 5", "issue_number": "27", "store_date": "2026-12-23", "image": img(1),
                     "volume": {"id": 160511, "name": "Absolute Wonder Woman"}},
                    {"id": 2, "name": "Endless Balls", "issue_number": "6", "store_date": "2026-12-23", "image": img(2),
                     "volume": {"id": 173733, "name": "100 Bullets: The US of Anger"}},
                    {"id": 9, "name": "Variant", "issue_number": "6", "store_date": "2026-12-23", "image": img(9),
                     "volume": {"id": 173733, "name": "100 Bullets: The US of Anger"}}])
    if p == "/volumes/":            # series by id (id:1|2|3), with their publisher
        names = {"160511": "DC Comics", "173733": "DC Comics", "700": "Marvel"}
        ids = one("filter", "").replace("id:", "").split("|")
        return res([{"id": int(i), "publisher": {"name": names.get(i, "Image")}} for i in ids if i])
    if p == "/search/":
        return res([{"id": 49901, "name": "Saga", "start_year": "2012", "publisher": {"name": "Image"}, "count_of_issues": 72, "image": img(4)}])
    if p.startswith("/volume/4050-"):
        vid = p[len("/volume/4050-"):].strip("/")
        if vid == "999": return h.send(200, {"error": "Object Not Found", "status_code": 101, "results": []})
        return res({"id": int(vid), "name": "Absolute Wonder Woman", "start_year": "2024", "publisher": {"name": "DC Comics"},
                    "count_of_issues": 27, "deck": None, "description": "<p>Diana in a <em>new</em> world.</p><p>Second &amp; last.</p>",
                    "image": img(5), "site_detail_url": "https://comicvine.gamespot.com/absolute-wonder-woman/4050-160511/",
                    "last_issue": {"id": 1, "issue_number": "27"}})
    return h.send(404, {"error": "Not found", "status_code": 101, "results": []})
