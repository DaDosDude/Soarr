import json, http.server, urllib.parse, socket, struct, threading
import mock_arr, mock_dl, mock_lidarr, mock_whisparr, mock_chaptarr, mock_pb, mock_torrent, mock_seerr, mock_tautulli, mock_servers, mock_indexers, mock_comics, mock_manga
from email.parser import BytesParser
from email.policy import HTTP
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def send(self, code, body, ctype="application/json", extra=None):
        b = body.encode() if isinstance(body,str) else json.dumps(body).encode()
        self.send_response(code); self.send_header("Content-Type",ctype)
        for k,v in (extra or {}).items(): self.send_header(k,v)
        self.send_header("Content-Length",str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = urllib.parse.parse_qs(u.query)
        if u.path == "/api/v3/system/status":
            return self.send(200,{"appName":"Sonarr","version":"4.0.9"}) if self.headers.get("X-Api-Key")=="k1" else self.send(401,"")
        if u.path == "/api/v3/queue/status" and self.headers.get("Host") == "mock.local:8765":
            return self.send(200,{"totalCount":7,"errors":False,"warnings":False})   # reached via mDNS rewrite
        if u.path == "/api/v3/queue/status": return self.send(200,{"totalCount":3-len(mock_arr.REMOVED),"errors":False,"warnings":True})
        if u.path == "/__log": return self.send(200, self.server.log)
        if u.path == "/__redir/same": return self.send(302, "", "text/plain", {"Location": "/api/v3/system/status"})
        if u.path == "/__redir/away":
            if self.headers.get("X-Api-Key"): self.server.log.append({"method": "GET", "path": "/__redir/away", "query": "", "body": ""})
            return self.send(302, "", "text/plain", {"Location": "http://elsewhere.invalid/steal"})
        if u.path == "/__slow":              # network change test: answers after 3 s, says how often it was asked
            self.server.slow = getattr(self.server, "slow", 0) + 1; n = self.server.slow
            import time; time.sleep(3)
            try: return self.send(200, {"hits": n})
            except Exception: return
        if u.path == "/__netchange":         # the phone's networks are now different (see SOARR_NET_FAKE)
            import os
            p = os.environ.get("SOARR_NET_FAKE")
            if p:
                with open(p, "a") as fh: fh.write("x")
            return self.send(200, {})
        if u.path.startswith("/tmdb3/"): return self.tmdb(u, q)
        if u.path.startswith("/lb/"): return mock_lidarr.listenbrainz(self, u, q)
        if u.path.startswith("/ol/"): return mock_chaptarr.openlibrary(self, u, q)
        if u.path == "/tt/api/v2": return mock_tautulli.handle(self, u, q)
        if u.path.startswith("/jk/"): return mock_indexers.jackett(self, "GET", u, q, None)
        if u.path.startswith("/my/"): return mock_comics.mylar(self, u, q)
        if u.path.startswith("/tk/"): return mock_manga.tankarr(self, "GET", u, q, None)
        if u.path.startswith("/cv/"): return mock_comics.comicvine(self, u, q)
        if u.path.startswith("/nz/"): return mock_indexers.newznab(self, u, q)
        if u.path.startswith("/ta/"): return mock_indexers.tracearr(self, "GET", u, q, None)
        if u.path.startswith("/px/"): return mock_servers.proxmox(self, "GET", u, None)
        if u.path.startswith("/se/"): return mock_seerr.handle(self, "GET", u, q, None)
        if u.path.startswith("/pr/"): return mock_pb.prowlarr(self, "GET", u, q, None)
        if u.path.startswith("/bz/"): return mock_pb.bazarr(self, "GET", u, q, None)
        if u.path.startswith("/ch/"): return mock_chaptarr.handle(self, "GET", u, q, None)
        if u.path[:4] in ("/w2/", "/w3/"): return mock_whisparr.handle(self, "GET", u, q, None)
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "GET", u, q, None)
        if u.path.startswith("/api/v1/"): return mock_lidarr.handle(self, "GET", u, q, None)
        if u.path == "/api": 
            if q.get("mode")==["boom"]: return self.send(500, "<html>Internal Server Error</html>", "text/html")
            if q.get("apikey")==["sab"] and q.get("output")==["json"]:
                self.server.log.append({"method": "GET", "path": "/api", "query": u.query, "body": ""})
                return self.send(200, mock_dl.sab(q, []))
            return self.send(200,{"status":False,"error":"API Key Incorrect"})
        if u.path.startswith("/api/v2/"):
            if not self.qbit_authed(): return self.send(403,"Forbidden","text/plain")
            return mock_dl.qbit(self, "GET", u.path, q, {})
        if u.path == "/__reset": mock_dl.reset(); mock_dl.sab_reset(); mock_lidarr.reset(); mock_chaptarr.reset(); mock_pb.reset(); mock_torrent.reset(); mock_seerr.reset(); mock_tautulli.reset(); mock_servers.reset(); mock_indexers.reset(); mock_comics.reset(); mock_manga.reset(); return self.send(200, {})
        self.send(404,{"message":"NotFound"})
    # TMDB (SOARR_TMDB_URL=http://127.0.0.1:8765/tmdb3): v3 key "tk" in the query, or a v4 token as Bearer
    def tmdb(self, u, q):
        self.server.log.append({"method": "GET", "path": u.path, "query": u.query, "body": ""})
        auth = self.headers.get("Authorization", "")
        if q.get("api_key") != ["tk"] and not (auth.startswith("Bearer ") and auth.count(".") == 2):
            return self.send(401, {"status_code": 7, "status_message": "Invalid API key: You must be granted a valid key.", "success": False})
        page = int(q.get("page", ["1"])[0])
        def show(i, name, date):
            return {"id": i, "name": name, "first_air_date": date, "poster_path": "/p%d.jpg" % i,
                    "overview": name + ".", "vote_average": 8.46}
        if u.path == "/tmdb3/trending/tv/week":
            res = [show(83867, "Andor", "2022-09-21"), show(1396, "Breaking Bad", "2008-01-20")] if page == 1 \
                  else [show(1396, "Breaking Bad", "2008-01-20"), show(1399, "Game of Thrones", "2011-04-17")]
            return self.send(200, {"page": page, "total_pages": 2, "results": res})
        def film(i, title, date):
            return {"id": i, "title": title, "release_date": date, "poster_path": "/m%d.jpg" % i,
                    "overview": title + ".", "vote_average": 7.0}
        if u.path == "/tmdb3/trending/movie/week":     # Dune (438631) is in the Radarr library
            return self.send(200, {"page": page, "total_pages": 1,
                                   "results": [film(438631, "Dune", "2021-09-15"), film(78, "Blade Runner", "1982-06-25")]})
        if u.path in ("/tmdb3/discover/movie", "/tmdb3/discover/tv"):     # "coming soon": needs a from-date
            key = "primary_release_date.gte" if u.path.endswith("movie") else "first_air_date.gte"
            if q.get("sort_by") != ["popularity.desc"] or not q.get(key):
                return self.send(400, {"status_code": 22, "status_message": "bad discover query"})
            res = [film(7000, "Soon Film", "2099-05-01")] if u.path.endswith("movie") \
                  else [show(7001, "Soon Show", "2099-02-01")]
            return self.send(200, {"page": page, "total_pages": 1, "results": res})
        if u.path in ("/tmdb3/movie/popular", "/tmdb3/movie/top_rated"):
            return self.send(200, {"page": page, "total_pages": 1, "results": [film(78, "Blade Runner", "1982-06-25")]})
        if u.path in ("/tmdb3/tv/popular", "/tmdb3/tv/top_rated"):
            return self.send(200, {"page": page, "total_pages": 1, "results": [show(1399, "Game of Thrones", "2011-04-17")]})
        # Details with credits + videos (append_to_response), and a person with combined credits
        if u.path in ("/tmdb3/movie/78", "/tmdb3/tv/1396"):
            if q.get("append_to_response") != ["credits,videos,external_ids"]: return self.send(400, {"status_message": "no append"})
            movie = u.path.startswith("/tmdb3/movie")
            d = {"id": 78 if movie else 1396, "overview": "Long summary.", "tagline": "More human than human." if movie else "",
                 "poster_path": "/m78.jpg", "backdrop_path": "/b78.jpg", "vote_average": 7.9, "status": "Released",
                 "genres": [{"id": 878, "name": "Science Fiction"}, {"id": 18, "name": "Drama"}],
                 "credits": {"cast": [{"id": 500, "name": "Harrison Ford", "character": "Rick Deckard", "profile_path": "/hf.jpg"},
                                      {"id": 501, "name": "Rutger Hauer", "character": "Roy Batty", "profile_path": None}],
                             "crew": [{"id": 9, "name": "Ridley Scott", "job": "Director"}, {"id": 10, "name": "X", "job": "Writer"}]},
                 "videos": {"results": [{"site": "YouTube", "key": "clip1", "type": "Clip", "official": True, "name": "A clip"},
                                        {"site": "YouTube", "key": "tease", "type": "Teaser", "official": True, "name": "Teaser"},
                                        {"site": "YouTube", "key": "trail", "type": "Trailer", "official": False, "name": "Fan trailer"},
                                        {"site": "YouTube", "key": "offi", "type": "Trailer", "official": True, "name": "Official Trailer"},
                                        {"site": "Dailymotion", "key": "dm", "type": "Trailer", "official": True, "name": "Elsewhere"}]}}
            if movie: d.update({"title": "Blade Runner", "release_date": "1982-06-25", "runtime": 117, "imdb_id": "tt0083658"})
            else: d.update({"name": "Breaking Bad", "first_air_date": "2008-01-20", "episode_run_time": [], "number_of_seasons": 5,
                            "created_by": [{"name": "Vince Gilligan"}], "external_ids": {"imdb_id": "tt0903747", "tvdb_id": 81189}})
            return self.send(200, d)
        if u.path == "/tmdb3/person/500":
            if q.get("append_to_response") != ["combined_credits"]: return self.send(400, {"status_message": "no append"})
            return self.send(200, {"id": 500, "name": "Harrison Ford", "biography": "An actor.", "profile_path": "/hf.jpg",
                "birthday": "1942-07-13", "deathday": None, "place_of_birth": "Chicago", "known_for_department": "Acting",
                "combined_credits": {
                    "cast": [{"media_type": "movie", "id": 78, "title": "Blade Runner", "release_date": "1982-06-25", "character": "Rick Deckard", "poster_path": "/m78.jpg"},
                             {"media_type": "movie", "id": 438631, "title": "Dune", "release_date": "2021-09-15", "character": "Cameo"},
                             {"media_type": "tv", "id": 83867, "name": "Andor", "first_air_date": "2022-09-21", "character": "Guest", "genre_ids": [10765]},
                             {"media_type": "tv", "id": 999, "name": "Late Show", "first_air_date": "2015-09-08", "character": "Himself", "genre_ids": [10767]},
                             {"media_type": "movie", "id": 7000, "title": "Soon Film", "release_date": "", "character": "Lead"}],
                    "crew": [{"media_type": "movie", "id": 78, "title": "Blade Runner", "release_date": "1982-06-25", "job": "Producer"}]}})
        return self.send(404, {"status_code": 34, "status_message": "The resource you requested could not be found."})

    def do_POST(self):
        n=int(self.headers.get("Content-Length",0)); raw=self.rfile.read(n); body=raw.decode("utf-8","replace")
        if self.path=="/jsonrpc":
            r=json.loads(body); self.server.log.append({"method": "RPC", "path": r["method"], "query": "", "body": body})
            res, err = mock_dl.nzbget(r["method"], r.get("params") or [])
            return self.send(200, {"version": "1.1", "error": {"name": "JSONRPCError", "code": 1, "message": err}} if err else {"version": "1.1", "result": res})
        if self.path=="/api/v2/auth/login":
            f=urllib.parse.parse_qs(body)
            if f.get("username")==["v52"]:   # qBittorrent >= 5.2: 204 / 401
                if f.get("password")==["p+ss w&rd"]: return self.send(204,"","text/plain",{"Set-Cookie":"QBT_SID_8080=abc; HttpOnly; SameSite=Strict; path=/"})
                return self.send(401,"Unauthorized","text/plain")
            if f.get("password")==["p+ss w&rd"]: return self.send(200,"Ok.","text/plain",{"Set-Cookie":"SID=abc; path=/"})
            return self.send(200,"Fails.","text/plain")
        u = urllib.parse.urlparse(self.path)
        if u.path == "/transmission/rpc": return mock_torrent.transmission(self, raw)
        if u.path == "/json": return mock_torrent.deluge(self, raw)
        if u.path == "/RPC2": return mock_torrent.rtorrent(self, raw)
        if u.path.startswith("/px/"): return mock_servers.proxmox(self, "POST", u, body)
        if u.path.startswith("/jk/"): return mock_indexers.jackett(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/tk/"): return mock_manga.tankarr(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path == "/al": return mock_manga.anilist(self, body)
        if u.path.startswith("/ta/"): return mock_indexers.tracearr(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path == "/ur/graphql": return mock_servers.unraid(self, raw)
        if u.path == "/__unraid_vms_broken": mock_servers.UNRAID_VMS_BROKEN = True; return self.send(200, {})
        if u.path == "/api":      # SABnzbd mode=addfile: the NZB as a multipart file part "name"
            q = urllib.parse.parse_qs(u.query)
            if q.get("apikey") != ["sab"]: return self.send(200, {"status": False, "error": "API Key Incorrect"})
            self.server.log.append({"method": "POST", "path": "/api", "query": u.query, "body": body})
            return self.send(200, mock_dl.sab(q, [v for v in self.form(raw).get("name", []) if isinstance(v, tuple)]))
        if u.path.startswith("/se/"): return mock_seerr.handle(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/pr/"): return mock_pb.prowlarr(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/bz/"): return mock_pb.bazarr(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/ch/"): return mock_chaptarr.handle(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path[:4] in ("/w2/", "/w3/"): return mock_whisparr.handle(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/api/v1/"): return mock_lidarr.handle(self, "POST", u, urllib.parse.parse_qs(u.query), body)
        if u.path.startswith("/api/v2/"):
            if not self.qbit_authed(): return self.send(403,"Forbidden","text/plain")
            self.server.log.append({"method": "POST", "path": u.path, "query": u.query, "body": body})
            return mock_dl.qbit(self, "POST", u.path, urllib.parse.parse_qs(u.query), self.form(raw))
        self.send(404,"")
    def qbit_authed(self):
        return "=abc" in (self.headers.get("Cookie") or "")
    def form(self, raw):
        # name -> [values]; file parts (with a filename) become (filename, bytes)
        ct = self.headers.get("Content-Type") or ""
        if ct.startswith("multipart/form-data"):
            msg = BytesParser(policy=HTTP).parsebytes(("Content-Type: %s\r\n\r\n" % ct).encode() + raw)
            out = {}
            for p in msg.iter_parts():
                fn = p.get_filename()
                v = (fn, p.get_payload(decode=True)) if fn else p.get_content()
                out.setdefault(p.get_param("name", header="content-disposition"), []).append(v)
            return out
        return urllib.parse.parse_qs(raw.decode("utf-8","replace"))
    def body(self):
        n=int(self.headers.get("Content-Length",0)); return self.rfile.read(n).decode()
    def do_PATCH(self):                 # Bazarr's search actions
        u = urllib.parse.urlparse(self.path)
        b = self.body()
        if u.path.startswith("/bz/"): return mock_pb.bazarr(self, "PATCH", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/tk/"): return mock_manga.tankarr(self, "PATCH", u, urllib.parse.parse_qs(u.query), b)
        self.send(404, {"message": "NotFound"})
    def do_PUT(self):
        u = urllib.parse.urlparse(self.path)
        if u.path.startswith("/pr/"): return mock_pb.prowlarr(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        if u.path.startswith("/bz/"): return mock_pb.bazarr(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        if u.path.startswith("/ch/"): return mock_chaptarr.handle(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        if u.path[:4] in ("/w2/", "/w3/"): return mock_whisparr.handle(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        if u.path.startswith("/api/v1/"): return mock_lidarr.handle(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        self.send(404,"")
    def do_DELETE(self):
        u = urllib.parse.urlparse(self.path); b = self.body()
        if u.path.startswith("/se/"): return mock_seerr.handle(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/tk/"): return mock_manga.tankarr(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/pr/"): return mock_pb.prowlarr(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/bz/"): return mock_pb.bazarr(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/ch/"): return mock_chaptarr.handle(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path[:4] in ("/w2/", "/w3/"): return mock_whisparr.handle(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        if u.path.startswith("/api/v1/"): return mock_lidarr.handle(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
        self.send(404,"")
# mDNS responder for tests (SOARR_MDNS_TARGET=127.0.0.1:5354): answers mock.local
# with 127.0.0.1, shaped like a real reply (question echoed, compressed answer name).
def mdns():
    u=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); u.bind(("127.0.0.1",5354))
    while True:
        d,a=u.recvfrom(2000)
        qid=d[:2]; name=d[12:d.index(b"\0",12)+1]
        if name.lower()!=b"\x04mock\x05local\x00": continue
        u.sendto(qid+b"\x84\x00\x00\x01\x00\x01\x00\x00\x00\x00"+name+b"\x00\x01\x80\x01"
                 +b"\xc0\x0c\x00\x01\x00\x01\x00\x00\x00\x0a\x00\x04"+bytes([127,0,0,1]),a)
threading.Thread(target=mdns,daemon=True).start()
srv=http.server.ThreadingHTTPServer(("127.0.0.1",8765),H); srv.log=[]; srv.serve_forever()
