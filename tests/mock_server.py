import json, http.server, urllib.parse, socket, struct, threading
import mock_arr, mock_dl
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
        if u.path.startswith("/tmdb3/"): return self.tmdb(u, q)
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "GET", u, q, None)
        if u.path == "/api": 
            if q.get("apikey")==["sab"] and q.get("output")==["json"]: return self.send(200,{"queue":{"version":"4.3.3","kbpersec":"1024","noofslots":2,"paused":False}})
            return self.send(200,{"status":False,"error":"API Key Incorrect"})
        if u.path.startswith("/api/v2/"):
            if not self.qbit_authed(): return self.send(403,"Forbidden","text/plain")
            return mock_dl.qbit(self, "GET", u.path, q, {})
        if u.path == "/__reset": mock_dl.reset(); return self.send(200, {})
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
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "POST", u, urllib.parse.parse_qs(u.query), body)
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
    def do_PUT(self):
        u = urllib.parse.urlparse(self.path)
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "PUT", u, urllib.parse.parse_qs(u.query), self.body())
        self.send(404,"")
    def do_DELETE(self):
        u = urllib.parse.urlparse(self.path); b = self.body()
        if u.path.startswith("/api/v3/"): return mock_arr.handle(self, "DELETE", u, urllib.parse.parse_qs(u.query), b)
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
