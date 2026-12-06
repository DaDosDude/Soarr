# Mock NZBGet (JSON-RPC /jsonrpc) and qBittorrent (WebUI API v2) for the API and page tests.
# State is mutable so actions show up in the next poll. Shapes follow NZBGet 24 and qBittorrent 5.x.
import base64, hashlib, json, time

MB = 1024 * 1024

def _nzb_group(i, name, size_mb, left_mb, status="QUEUED", cat="tv"):
    return {"NZBID": i, "NZBName": name, "Status": status, "Category": cat, "Kind": "NZB",
            "FileSizeMB": size_mb, "RemainingSizeMB": left_mb, "DownloadedSizeMB": size_mb - left_mb,
            "PausedSizeMB": left_mb if status == "PAUSED" else 0, "Health": 1000, "CriticalHealth": 900,
            "MaxPriority": 0, "ActiveDownloads": 4 if status == "DOWNLOADING" else 0, "DupeKey": "", "Parameters": []}

def reset():
    NZB["groups"] = [_nzb_group(11, "The.Expanse.S01E03.1080p.WEB-DL", 2000, 500, "DOWNLOADING"),
                     _nzb_group(12, "Andor.S01E01.720p.HDTV", 1000, 1000),
                     _nzb_group(13, "Dune.2021.2160p.UHD.BluRay", 40000, 40000, "PAUSED", "movies")]
    NZB["history"] = [{"NZBID": 9, "Name": "Arrival.2016.1080p.BluRay", "Status": "SUCCESS/ALL", "Kind": "NZB",
                       "Category": "movies", "FileSizeMB": 8000, "HistoryTime": int(time.time()) - 3600},
                      {"NZBID": 8, "Name": "Broken.Release.S01E01", "Status": "FAILURE/PAR", "Kind": "NZB",
                       "Category": "tv", "FileSizeMB": 700, "HistoryTime": int(time.time()) - 86400}]
    NZB["paused"] = False
    NZB["limit"] = 0          # bytes/s
    QB["torrents"] = [
        {"hash": "aaa", "name": "ubuntu-24.04-desktop-amd64.iso", "size": 6 * 1024 * MB, "progress": 0.42,
         "dlspeed": 3 * MB, "upspeed": 50000, "eta": 1200, "state": "downloading", "num_seeds": 80, "num_leechs": 5,
         "ratio": 0.1, "category": "", "added_on": 1700000300, "amount_left": int(3.5 * 1024 * MB)},
        {"hash": "bbb", "name": "debian-12.iso", "size": 650 * MB, "progress": 1.0, "dlspeed": 0, "upspeed": 120000,
         "eta": 8640000, "state": "uploading", "num_seeds": 2, "num_leechs": 3, "ratio": 2.5, "category": "linux",
         "added_on": 1700000200, "amount_left": 0},
        {"hash": "ccc", "name": "Big.Buck.Bunny.1080p", "size": 900 * MB, "progress": 0.1, "dlspeed": 0, "upspeed": 0,
         "eta": 8640000, "state": "stoppedDL", "num_seeds": 0, "num_leechs": 0, "ratio": 0, "category": "",
         "added_on": 1700000100, "amount_left": 810 * MB}]
    QB["alt"] = False
    QB["limit"] = 0

NZB = {}
QB = {}
reset()

def _status():
    rate = 0 if NZB["paused"] else 5 * MB
    left = sum(g["RemainingSizeMB"] for g in NZB["groups"])
    return {"DownloadRate": rate, "DownloadLimit": NZB["limit"], "DownloadPaused": NZB["paused"],
            "RemainingSizeMB": left, "FreeDiskSpaceMB": 500000, "ServerStandBy": NZB["paused"],
            "PostPaused": False, "ScanPaused": False, "UpTimeSec": 1000}

def nzbget(method, params):
    """Returns (result, error)."""
    g = NZB["groups"]
    if method == "version": return "24.3", None
    if method == "status": return _status(), None
    if method == "listgroups": return g, None
    if method == "history": return NZB["history"], None
    if method == "pausedownload": NZB["paused"] = True; return True, None
    if method == "resumedownload": NZB["paused"] = False; return True, None
    if method == "rate": NZB["limit"] = int(params[0]) * 1024; return True, None
    if method == "config":
        return [{"Name": "MainDir", "Value": "/downloads"}, {"Name": "Category2.Name", "Value": "Series"},
                {"Name": "Category1.Name", "Value": "Movies"}, {"Name": "Category3.Name", "Value": ""}], None
    if method == "append":
        # (NZBFilename, Content base64, Category, Priority, AddToTop, AddPaused, DupeKey, DupeScore, DupeMode, PPParameters)
        name, content, cat, prio, top, paused = params[:6]
        data = base64.b64decode(content)
        if b"<nzb" not in data: return 0, None              # NZBGet answers 0 for a file it can't parse
        i = max([x["NZBID"] for x in g] + [100]) + 1
        grp = _nzb_group(i, name[:-4] if name.lower().endswith(".nzb") else name, 1, 1, "PAUSED" if paused else "QUEUED", cat)
        grp["DupeKey"] = "md5:" + hashlib.md5(data).hexdigest()[:8]     # tests check the content arrived intact
        g.append(grp)
        return i, None
    if method == "editqueue":
        cmd, param, ids = params
        if not isinstance(ids, list): return None, "Invalid parameter (IDs)"
        if cmd == "GroupPause":
            for x in g:
                if x["NZBID"] in ids: x["Status"] = "PAUSED"
        elif cmd == "GroupResume":
            for x in g:
                if x["NZBID"] in ids: x["Status"] = "QUEUED"
        elif cmd == "GroupMoveTop":
            NZB["groups"] = [x for x in g if x["NZBID"] in ids] + [x for x in g if x["NZBID"] not in ids]
        elif cmd == "GroupDelete":
            NZB["groups"] = [x for x in g if x["NZBID"] not in ids]
        elif cmd in ("HistoryRedownload", "HistoryRetryFailed"):
            for h in NZB["history"]:
                if h["NZBID"] in ids:
                    NZB["groups"].append(_nzb_group(h["NZBID"], h["Name"], h["FileSizeMB"], h["FileSizeMB"]))
            NZB["history"] = [h for h in NZB["history"] if h["NZBID"] not in ids]
        elif cmd == "HistoryDelete":
            NZB["history"] = [h for h in NZB["history"] if h["NZBID"] not in ids]
        else:
            return False, None
        return True, None
    return None, "Method not found"

QB_STOP_STATE = {"downloading": "stoppedDL", "stalledDL": "stoppedDL", "uploading": "stoppedUP", "stalledUP": "stoppedUP"}

def qbit(h, method, path, q, form):
    """qBittorrent 5 API (WebAPI 2.11): stop/start, not pause/resume."""
    t = QB["torrents"]
    one = lambda k, d=None: (q.get(k) or form.get(k) or [d])[0]
    if method == "GET":
        if path == "/api/v2/app/version": return h.send(200, "v5.1.0", "text/plain")
        if path == "/api/v2/app/webapiVersion": return h.send(200, "2.11.4", "text/plain")
        if path == "/api/v2/torrents/info":
            out = list(t)
            out.sort(key=lambda x: x.get(one("sort", "added_on")), reverse=one("reverse") == "true")
            return h.send(200, out)
        if path == "/api/v2/transfer/info":
            dl = sum(x["dlspeed"] for x in t)
            return h.send(200, {"dl_info_speed": dl, "up_info_speed": sum(x["upspeed"] for x in t),
                                "dl_rate_limit": QB["limit"], "up_rate_limit": 0, "connection_status": "connected"})
        if path == "/api/v2/transfer/speedLimitsMode": return h.send(200, "1" if QB["alt"] else "0", "text/plain")
    if method == "POST":
        hashes = (one("hashes", "") or "").split("|")
        sel = [x for x in t if "all" in hashes or x["hash"] in hashes]
        if path == "/api/v2/torrents/stop":
            for x in sel: x["state"] = QB_STOP_STATE.get(x["state"], x["state"]); x["dlspeed"] = x["upspeed"] = 0
            return h.send(200, "", "text/plain")
        if path == "/api/v2/torrents/start":
            for x in sel: x["state"] = "stalledUP" if x["progress"] >= 1 else "stalledDL"
            return h.send(200, "", "text/plain")
        if path in ("/api/v2/torrents/pause", "/api/v2/torrents/resume"):
            return h.send(404, "Not Found", "text/plain")       # renamed in qBittorrent 5
        if path == "/api/v2/torrents/recheck":
            for x in sel: x["state"] = "checkingDL"
            return h.send(200, "", "text/plain")
        if path == "/api/v2/torrents/delete":
            QB["torrents"] = [x for x in t if x not in sel]
            QB["deletedFiles"] = one("deleteFiles")
            return h.send(200, "", "text/plain")
        if path == "/api/v2/transfer/toggleSpeedLimitsMode":
            QB["alt"] = not QB["alt"]; return h.send(200, "", "text/plain")
        if path == "/api/v2/transfer/setDownloadLimit":
            QB["limit"] = int(one("limit", "0")); return h.send(200, "", "text/plain")
        if path == "/api/v2/torrents/add":
            urls = [u for u in (one("urls", "") or "").split("\n") if u.strip()]
            # torrent files: named after the file, hash "f" + md5 of the content (tests check both)
            files = [(fn, "f" + hashlib.md5(data).hexdigest()[:8]) for fn, data in form.get("torrents", [])]
            if not urls and not files: return h.send(415, "Fails.", "text/plain")
            for name, hsh in [(u[:40], None) for u in urls] + files:
                t.append({"hash": hsh or "new%d" % len(t), "name": name, "size": 0, "progress": 0, "dlspeed": 0, "upspeed": 0,
                          "eta": 8640000, "state": "stoppedDL" if one("stopped") == "true" else "metaDL",
                          "num_seeds": 0, "num_leechs": 0, "ratio": 0, "category": "", "added_on": int(time.time()),
                          "amount_left": 0})
            return h.send(200, "Ok.", "text/plain")
    return h.send(404, "Not Found", "text/plain")
