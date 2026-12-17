# Transmission (/transmission/rpc) and Deluge (/json) for the tests, after the real servers (Transmission 4.1.5 and
# Deluge 2 web, probed 2026-12-16 in Docker).
# Transmission: basic auth u:p; a request without the current session code gets 409 with a new one in
# X-Transmission-Session-Id; answers {result, arguments}.
# Deluge: password "deluge" (auth.login sets the cookie _session_id=dl1); not logged in: error code 1 "Not
# authenticated"; the web interface starts unconnected to its daemon: daemon methods "Unknown method" (code 2),
# web.update_ui connected: false, until web.connect.
import base64, json, time
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape

NOW = int(time.time())

def reset():
    global TR, DL, TR_SID
    TR_SID = "sid1"
    TR = {"alt": False, "limit": 100, "limited": False, "added": [], "removed": [], "log": [],
          "torrents": [
              {"id": 1, "hashString": "aaa111", "name": "Ubuntu ISO", "status": 4, "error": 0, "errorString": "",
               "percentDone": 0.5, "metadataPercentComplete": 1, "sizeWhenDone": 4000000000, "leftUntilDone": 2000000000,
               "rateDownload": 2000000, "rateUpload": 0, "eta": 1000, "uploadRatio": 0.1, "peersSendingToUs": 12,
               "peersGettingFromUs": 1, "labels": ["linux"], "addedDate": NOW - 600, "doneDate": 0, "downloadDir": "/downloads"},
              {"id": 2, "hashString": "bbb222", "name": "Debian ISO", "status": 6, "error": 0, "errorString": "",
               "percentDone": 1, "metadataPercentComplete": 1, "sizeWhenDone": 1000000000, "leftUntilDone": 0,
               "rateDownload": 0, "rateUpload": 0, "eta": -1, "uploadRatio": 2.5, "peersSendingToUs": 0,
               "peersGettingFromUs": 0, "labels": [], "addedDate": NOW - 86400, "doneDate": NOW - 3600, "downloadDir": "/downloads"},
              {"id": 3, "hashString": "ccc333", "name": "Broken", "status": 0, "error": 3, "errorString": "No data found",
               "percentDone": 0.2, "metadataPercentComplete": 1, "sizeWhenDone": 500000000, "leftUntilDone": 400000000,
               "rateDownload": 0, "rateUpload": 0, "eta": -1, "uploadRatio": -1, "peersSendingToUs": 0,
               "peersGettingFromUs": 0, "labels": [], "addedDate": NOW - 1200, "doneDate": 0, "downloadDir": "/downloads"}]}
    DL = {"connected": False, "limit": -1, "log": [], "added": [], "removed": [],
          "torrents": {
              "ddd444": {"name": "Fedora ISO", "state": "Downloading", "progress": 25.0, "total_wanted": 2000000000,
                         "total_done": 500000000, "download_payload_rate": 1000000, "upload_payload_rate": 0, "eta": 1500,
                         "ratio": 0.0, "num_seeds": 5, "num_peers": 2, "label": "linux", "time_added": NOW - 300.5,
                         "completed_time": 0, "save_path": "/downloads", "is_finished": False, "message": "OK"},
              "eee555": {"name": "Arch ISO", "state": "Paused", "progress": 100.0, "total_wanted": 900000000,
                         "total_done": 900000000, "download_payload_rate": 0, "upload_payload_rate": 0, "eta": 0,
                         "ratio": 1.2, "num_seeds": 0, "num_peers": 0, "label": "", "time_added": NOW - 7200.2,
                         "completed_time": NOW - 3000.7, "save_path": "/downloads", "is_finished": True, "message": "OK"}}}
    global RT
    RT = {"limit": 0, "log": [], "added": [],
          "torrents": [
              # hash, name, open, active, complete, size, left, down, up, ratio (x1000), complete peers, peers,
              # custom1 (label, URL-encoded), load date, finished
              {"h": "FFF666", "name": "Mint ISO", "open": 1, "active": 1, "complete": 0, "size": 3000000000,
               "left": 1500000000, "down": 500000, "up": 0, "ratio": 0, "pc": 3, "pa": 5, "label": "linux%20isos",
               "load": NOW - 100, "fin": 0, "hashing": 0, "msg": ""},
              {"h": "GGG777", "name": "Old ISO", "open": 0, "active": 0, "complete": 1, "size": 1000000000,
               "left": 0, "down": 0, "up": 0, "ratio": 1500, "pc": 0, "pa": 0, "label": "",
               "load": NOW - 9000, "fin": NOW - 5000, "hashing": 0, "msg": ""}]}
reset()

def _xv(v):
    if isinstance(v, bool): return "<value><i8>%d</i8></value>" % int(v)
    if isinstance(v, int): return "<value><i8>%d</i8></value>" % v
    if isinstance(v, list): return "<value><array><data>" + "".join(_xv(x) for x in v) + "</data></array></value>"
    if isinstance(v, dict): return "<value><struct>" + "".join("<member><name>%s</name>%s</member>" % (k, _xv(x)) for k, x in v.items()) + "</struct></value>"
    return "<value><string>%s</string></value>" % escape(str(v))

def _xparse(v):
    c = list(v)
    if not c: return v.text or ""
    t = c[0]
    if t.tag in ("i4", "i8", "int"): return int(t.text)
    if t.tag == "string": return t.text or ""
    if t.tag == "base64": return ("b64", t.text or "")
    if t.tag == "array": return [_xparse(x) for x in t.find("data")]
    if t.tag == "struct": return {m.find("name").text: _xparse(m.find("value")) for m in t}
    return t.text

RT_FIELDS = {"d.hash=": "h", "d.name=": "name", "d.is_open=": "open", "d.is_active=": "active", "d.complete=": "complete",
             "d.size_bytes=": "size", "d.left_bytes=": "left", "d.down.rate=": "down", "d.up.rate=": "up", "d.ratio=": "ratio",
             "d.peers_complete=": "pc", "d.peers_accounted=": "pa", "d.custom1=": "label", "d.load_date=": "load",
             "d.timestamp.finished=": "fin", "d.hashing=": "hashing", "d.message=": "msg"}

def _rt_call(m, p):
    RT["log"].append(m)
    find = lambda h: [t for t in RT["torrents"] if t["h"] == h]
    if m == "system.client_version": return "0.16.28"
    if m == "d.multicall2":
        return [[t.get(RT_FIELDS.get(f), "/downloads" if f == "d.directory=" else (200000000000 if f == "d.free_diskspace=" else 0))
                 for f in p[2:]] for t in RT["torrents"]]
    if m == "throttle.global_down.rate": return sum(t["down"] for t in RT["torrents"])
    if m == "throttle.global_up.rate": return 20000
    if m == "throttle.global_down.max_rate": return RT["limit"]
    if m == "throttle.global_down.max_rate.set": RT["limit"] = p[1]; return 0
    if m in ("d.open", "d.close", "d.start", "d.stop", "d.check_hash", "d.erase", "d.custom5.set"):
        ts = find(p[0])
        if not ts: raise ValueError("Could not find info-hash.")
        for t in ts:
            if m == "d.open": t["open"] = 1
            if m == "d.close": t["open"] = 0
            if m == "d.start": t["active"] = 1
            if m == "d.stop": t["active"] = 0
            if m == "d.check_hash": t["hashing"] = 1
            if m == "d.custom5.set": t["erasedata"] = p[1]
        if m == "d.erase": RT["torrents"] = [t for t in RT["torrents"] if t["h"] != p[0]]
        return 0
    if m in ("load.start", "load.normal", "load.raw_start", "load.raw"):
        if isinstance(p[1], tuple):
            data = base64.b64decode(p[1][1])
            if not data.startswith(b"d"): raise ValueError("Could not create download: invalid torrent")
            RT["added"].append(["file", len(data), m])
        else:
            RT["added"].append(["link", p[1], m])
        return 0
    if m == "f.multicall": return [["mint/mint.iso", 3000000000, 50, 100]]
    if m == "t.multicall": return [["dht://", 1, 0, 0], ["https://tracker.linuxmint.com/announce", 1, 40, 2]]
    if m == "p.multicall": return [["10.0.0.9", "rTorrent 0.9.8", 100, 400000, 0]]
    raise KeyError("method '%s' not defined" % m)

def rtorrent(h, raw):
    root = ET.fromstring(raw)
    m = root.find("methodName").text
    p = [_xparse(x.find("value")) for x in root.find("params") or []]
    h.server.log.append({"method": "RT", "path": m, "query": "", "body": ""})
    try:
        if m == "system.multicall":
            out = []
            for c in p[0]:
                try: out.append([_rt_call(c["methodName"], c["params"])])
                except Exception as e: out.append({"faultCode": -501, "faultString": str(e).strip("'\"")})
            res = out
        else:
            res = _rt_call(m, p)
        body = '<?xml version="1.0"?><methodResponse><params><param>%s</param></params></methodResponse>' % _xv(res)
    except Exception as e:
        body = ('<?xml version="1.0"?><methodResponse><fault>%s</fault></methodResponse>'
                % _xv({"faultCode": -506, "faultString": str(e).strip("'\"")}))
    return h.send(200, body, "text/xml")

def _auth_ok(h):
    return h.headers.get("Authorization") == "Basic " + base64.b64encode(b"u:p").decode()

def transmission(h, raw):
    if not _auth_ok(h): return h.send(401, "<h1>401: Unauthorized</h1>", "text/html")
    if h.headers.get("X-Transmission-Session-Id") != TR_SID:
        return h.send(409, "<h1>409: Conflict</h1>", "text/html", {"X-Transmission-Session-Id": TR_SID})
    r = json.loads(raw.decode() or "{}")
    m, a = r.get("method"), r.get("arguments") or {}
    TR["log"].append(m)
    h.server.log.append({"method": "TR", "path": m, "query": "", "body": json.dumps(a)})
    ok = lambda args=None: h.send(200, {"result": "success", "arguments": args or {}})
    ids = a.get("ids")
    pick = [t for t in TR["torrents"] if ids is None or t["hashString"] in ids]
    if m == "session-get":
        return ok({"version": "4.1.5 (004527f8d1)", "rpc-version": 19, "speed-limit-down": TR["limit"],
                   "speed-limit-down-enabled": TR["limited"], "alt-speed-enabled": TR["alt"], "download-dir": "/downloads"})
    if m == "session-stats":
        return ok({"downloadSpeed": sum(t["rateDownload"] for t in TR["torrents"]), "uploadSpeed": 50000, "torrentCount": len(TR["torrents"])})
    if m == "session-set":
        if "alt-speed-enabled" in a: TR["alt"] = bool(a["alt-speed-enabled"])
        if "speed-limit-down" in a: TR["limit"] = a["speed-limit-down"]
        if "speed-limit-down-enabled" in a: TR["limited"] = bool(a["speed-limit-down-enabled"])
        return ok()
    if m == "torrent-get":
        f = a.get("fields") or []
        extra = {"files": [{"name": "ubuntu.iso", "length": 4000000000, "bytesCompleted": 2000000000}],
                 "fileStats": [{"bytesCompleted": 2000000000, "wanted": True, "priority": 0}],
                 "trackerStats": [{"announce": "https://torrent.ubuntu.com/announce", "host": "torrent.ubuntu.com:443",
                                   "lastAnnounceSucceeded": True, "hasAnnounced": True, "lastAnnounceResult": "Success",
                                   "seederCount": 120, "leecherCount": 4}],
                 "peers": [{"address": "10.0.0.6", "port": 51413, "clientName": "qBittorrent 5.0", "progress": 0.8,
                            "rateToClient": 300000, "rateToPeer": 1000}]}
        return ok({"torrents": [dict({k: t[k] for k in f if k in t}, **{k: extra[k] for k in f if k in extra})
                                for t in TR["torrents"] if a.get("ids") is None or t["hashString"] in a["ids"]]})
    if m == "torrent-stop":
        for t in pick: t["status"] = 0; t["rateDownload"] = 0
        return ok()
    if m == "torrent-start":
        for t in pick: t["status"] = 6 if t["percentDone"] >= 1 else 4
        return ok()
    if m == "torrent-verify":
        for t in pick: t["status"] = 2
        return ok()
    if m == "torrent-remove":
        TR["removed"].append([[t["hashString"] for t in pick], bool(a.get("delete-local-data"))])
        TR["torrents"] = [t for t in TR["torrents"] if t not in pick]
        return ok()
    if m == "torrent-add":
        if "metainfo" in a:
            data = base64.b64decode(a["metainfo"])
            if not data.startswith(b"d"): return h.send(200, {"result": "invalid or corrupt torrent file", "arguments": {}})
            TR["added"].append(["file", len(data), bool(a.get("paused"))])
        else:
            TR["added"].append(["link", a.get("filename"), bool(a.get("paused"))])
        return ok({"torrent-added": {"hashString": "new%d" % len(TR["added"]), "id": 9, "name": "new"}})
    if m == "free-space":
        return ok({"path": a.get("path"), "size-bytes": 300000000000, "totalSize": 1000000000000})
    return h.send(200, {"result": "method name not recognized", "arguments": {}})

def deluge(h, raw):
    r = json.loads(raw.decode() or "{}")
    m, p, rid = r.get("method"), r.get("params") or [], r.get("id")
    DL["log"].append(m)
    h.server.log.append({"method": "DL", "path": m, "query": "", "body": json.dumps(p)[:200]})
    res = lambda v: h.send(200, {"result": v, "error": None, "id": rid})
    err = lambda msg, code: h.send(200, {"result": None, "error": {"message": msg, "code": code}, "id": rid})
    if m == "auth.login":
        if p == ["deluge"]:
            return h.send(200, {"result": True, "error": None, "id": rid}, "application/json",
                          {"Set-Cookie": "_session_id=dl1; Path=/json"})
        return res(False)
    if "_session_id=dl1" not in (h.headers.get("Cookie") or ""): return err("Not authenticated", 1)
    if m == "web.connected": return res(DL["connected"])
    if m == "web.get_hosts": return res([["host1", "127.0.0.1", 58846, "localclient"]])
    if m == "web.connect":
        if p != ["host1"]: return err("Unknown host", 2)
        DL["connected"] = True
        return res(["core.add_torrent_file", "core.pause_torrents"])
    if m == "web.update_ui":
        if not DL["connected"]:
            return res({"connected": False, "torrents": None, "filters": None, "stats": {"max_download": None}})
        f = p[0] if p else []
        return res({"connected": True,
                    "torrents": {k: {x: t[x] for x in f if x in t} for k, t in DL["torrents"].items()},
                    "filters": {}, "stats": {"max_download": DL["limit"], "max_upload": -1.0, "upload_rate": 20000.0,
                                             "download_rate": 1000000.0, "free_space": 200000000000}})
    if not DL["connected"]: return err("Unknown method", 2)
    pick = lambda: [k for k in (p[0] if p else []) if k in DL["torrents"]]
    if m == "daemon.get_version": return res("2.2.0")
    if m == "core.get_torrent_status":
        if not p or p[0] not in DL["torrents"]: return res({})
        return res({"files": [{"index": 0, "path": "fedora/fedora.iso", "size": 2000000000}], "file_progress": [0.25],
                    "trackers": [{"url": "https://torrent.fedoraproject.org/announce", "tier": 0}],
                    "tracker_status": "Announce OK", "peers": [{"ip": "10.0.0.7:6881", "client": "Deluge 2.1", "progress": 1.0,
                                                               "down_speed": 1000000, "up_speed": 0}]})
    if m == "core.get_free_space": return res(200000000000)
    if m == "core.pause_torrents":
        for k in pick(): DL["torrents"][k]["state"] = "Paused"; DL["torrents"][k]["download_payload_rate"] = 0
        return res(None)
    if m == "core.resume_torrents":
        for k in pick(): DL["torrents"][k]["state"] = "Seeding" if DL["torrents"][k]["progress"] >= 100 else "Downloading"
        return res(None)
    if m == "core.force_recheck":
        for k in pick(): DL["torrents"][k]["state"] = "Checking"
        return res(None)
    if m == "core.remove_torrents":
        ks = pick()
        DL["removed"].append([ks, bool(p[1]) if len(p) > 1 else False])
        for k in ks: del DL["torrents"][k]
        return res([])
    if m == "core.set_config":
        if "max_download_speed" in (p[0] if p else {}): DL["limit"] = p[0]["max_download_speed"]
        return res(None)
    if m in ("core.add_torrent_magnet", "core.add_torrent_url"):
        DL["added"].append([m.split("_")[-1], p[0], bool((p[1] if len(p) > 1 else {}).get("add_paused"))])
        return res("new%d" % len(DL["added"]))
    if m == "core.add_torrent_file":
        data = base64.b64decode(p[1])
        if not data.startswith(b"d"): return err("Unable to add torrent file!", 4)
        DL["added"].append(["file", p[0], bool((p[2] if len(p) > 2 else {}).get("add_paused"))])
        return res("new%d" % len(DL["added"]))
    return err("Unknown method", 2)
