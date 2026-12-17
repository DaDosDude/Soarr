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

def _sab_slot(i, name, mb, left, status="Queued", cat="tv"):
    return {"nzo_id": "SABnzbd_nzo_%s" % i, "filename": name, "status": status, "cat": cat, "mb": "%.2f" % mb,
            "mbleft": "%.2f" % left, "percentage": str(int(100 * (1 - left / mb))) if mb else "0",
            "timeleft": "0:10:00" if status != "Paused" else "0:00:00", "priority": "Normal", "index": 0}

def sab_reset():
    SAB["slots"] = [_sab_slot("a", "The.Expanse.S01E03.1080p", 2000, 500, "Downloading"),
                    _sab_slot("b", "Andor.S01E01.720p", 1000, 1000),
                    _sab_slot("c", "Dune.2021.2160p", 40000, 40000, "Paused", "movies")]
    SAB["history"] = [{"nzo_id": "SABnzbd_nzo_h1", "name": "Arrival.2016.1080p", "status": "Completed", "fail_message": "",
                       "bytes": 8 * 1024 * MB, "category": "movies", "completed": int(time.time()) - 3600},
                      {"nzo_id": "SABnzbd_nzo_h2", "name": "Broken.Release.S01E01", "status": "Failed",
                       "fail_message": "Download failed - Not on your server(s)", "bytes": 0, "category": "tv",
                       "completed": int(time.time()) - 86400}]
    SAB["paused"] = False
    SAB["limit"] = 0
    SAB["n"] = 0

def sab(q, files):
    """SABnzbd /api (shapes from 5.1). q: parsed query; files: [(filename, bytes)] for mode=addfile. Returns JSON."""
    mode = (q.get("mode") or [""])[0]; name = (q.get("name") or [""])[0]; value = (q.get("value") or [""])[0]
    slots = SAB["slots"]
    def find(i): return [x for x in slots if x["nzo_id"] == i]
    if mode == "get_files":
        return {"files": [{"filename": "show.part01.rar", "mb": "100.00", "mbleft": "50.00", "status": "active"}]}
    if mode == "queue" and not name:
        left = sum(float(x["mbleft"]) for x in slots)
        for i, x in enumerate(slots): x["index"] = i
        return {"queue": {"version": "5.1.3", "paused": SAB["paused"], "diskspace1": "120.50", "diskspacetotal1": "1000.00", "status": "Paused" if SAB["paused"] else "Downloading",
                          "kbpersec": "0.00" if SAB["paused"] else "5120.00", "mbleft": "%.2f" % left,
                          "timeleft": "0:00:00" if SAB["paused"] else "1:02:03", "speedlimit_abs": str(SAB["limit"]),
                          "noofslots_total": len(slots), "slots": slots}}
    if mode == "queue" and name in ("pause", "resume"):
        for x in find(value): x["status"] = "Paused" if name == "pause" else "Queued"
        return {"status": True, "nzo_ids": [value]}
    if mode == "queue" and name == "delete":
        SAB["slots"] = [x for x in slots if x["nzo_id"] != value]; return {"status": True, "nzo_ids": [value]}
    if mode == "switch":
        x = find(value); SAB["slots"] = x + [y for y in slots if y["nzo_id"] != value]
        return {"result": {"position": 0, "priority": 0}}
    if mode == "pause": SAB["paused"] = True; return {"status": True}
    if mode == "resume": SAB["paused"] = False; return {"status": True}
    if mode == "config" and name == "speedlimit":
        SAB["limit"] = int(value[:-1]) * 1024 if value.endswith("K") else 0; return {"status": True}
    if mode == "history" and not name: return {"history": {"noofslots": len(SAB["history"]), "slots": SAB["history"]}}
    if mode == "history" and name == "delete":
        SAB["history"] = [h for h in SAB["history"] if h["nzo_id"] != value]; return {"status": True}
    if mode == "retry":
        h = [x for x in SAB["history"] if x["nzo_id"] == value]
        if not h: return {"status": False, "error": "not found"}
        SAB["history"].remove(h[0]); slots.append(_sab_slot(value[-2:], h[0]["name"], 700, 700, cat=h[0]["category"]))
        return {"status": True}
    if mode == "get_cats": return {"categories": ["*", "movies", "tv"]}
    if mode == "addurl":
        url = (q.get("name") or [""])[0]
        if not url.startswith("http"): return {"status": False, "error": "bad url"}
        return {"status": True, "nzo_ids": ["SABnzbd_nzo_url"]}      # not queued: other tests count the queue
    if mode == "addfile":
        added = []
        for fn, data in files:
            if b"<nzb" not in data: continue
            SAB["n"] += 1
            slots.append(_sab_slot("n%d" % SAB["n"], fn[:-4] if fn.endswith(".nzb") else fn, 1, 1,
                                   "Paused" if (q.get("priority") or [""])[0] == "-2" else "Queued",
                                   (q.get("cat") or ["*"])[0]))
            added.append(slots[-1]["nzo_id"])
        return {"status": bool(added), "nzo_ids": added}
    return {"status": False, "error": "not implemented: " + mode}

NZB = {}
QB = {}
SAB = {}
reset()
sab_reset()

def _status():
    rate = 0 if NZB["paused"] else 5 * MB
    left = sum(g["RemainingSizeMB"] for g in NZB["groups"])
    return {"DownloadRate": rate, "DownloadLimit": NZB["limit"], "DownloadPaused": NZB["paused"],
            "RemainingSizeMB": left, "FreeDiskSpaceMB": 500000, "TotalDiskSpaceMB": 1000000, "ServerStandBy": NZB["paused"],
            "PostPaused": False, "ScanPaused": False, "UpTimeSec": 1000}

def nzbget(method, params):
    """Returns (result, error)."""
    g = NZB["groups"]
    if method == "version": return "24.3", None
    if method == "status": return _status(), None
    if method == "listgroups": return g, None
    if method == "listfiles":
        return [{"ID": 1, "NZBID": params[2], "Filename": "show.part01.rar", "FileSizeMB": 100, "RemainingSizeMB": 25}], None
    if method == "loadlog":
        return [{"ID": 1, "Kind": "INFO", "Time": 1796924151, "Text": "Unpack successful"},
                {"ID": 2, "Kind": "ERROR", "Time": 1796924220, "Text": "Post-process-script SlowPP failed (terminated with unknown status)"}], None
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
        if str(content).startswith("http://") or str(content).startswith("https://"):     # an NZB by link
            i = max([x["NZBID"] for x in g] + [100]) + 1
            grp = _nzb_group(i, name[:-4] if name.lower().endswith(".nzb") else name, 1, 1, "QUEUED", cat)
            grp["URL"] = content
            g.append(grp)
            return i, None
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
        # Like NZBGet: false (no error) when nothing in the queue/history has those ids
        pool = NZB["history"] if cmd.startswith("History") else g
        if not any(x["NZBID"] in ids for x in pool): return False, None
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
        if path == "/api/v2/torrents/files":
            return h.send(200, [{"index": 0, "name": "ubuntu/ubuntu.iso", "size": 6 * 1024 * MB, "progress": 0.42},
                                {"index": 1, "name": "ubuntu/readme.txt", "size": 2048, "progress": 1}])
        if path == "/api/v2/torrents/trackers":
            return h.send(200, [{"url": "** [DHT] **", "status": 2, "msg": "", "num_seeds": 0, "num_leeches": 0},
                                {"url": "https://torrent.ubuntu.com/announce", "status": 2, "msg": "", "num_seeds": 120, "num_leeches": 4},
                                {"url": "udp://dead.example:6969", "status": 4, "msg": "Connection timed out", "num_seeds": -1, "num_leeches": -1}])
        if path == "/api/v2/sync/torrentPeers":
            return h.send(200, {"rid": 1, "peers": {"10.0.0.5:51413": {"client": "Transmission 4.0", "progress": 1,
                                                                         "dl_speed": 500000, "up_speed": 0}}})
        if path == "/api/v2/sync/maindata":
            return h.send(200, {"rid": 1, "server_state": {"free_space_on_disk": 300 * 1024 * MB}})
        if path == "/api/v2/torrents/info":
            out = list(t)
            if one("filter") == "completed":
                out = [dict(x, completion_on=int(time.time()) - 7200) for x in out if x["progress"] >= 1]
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
            for x in sel:      # as qBittorrent: everything but an error stops (unfinished: stoppedDL)
                if x["state"] not in ("error", "missingFiles"):
                    x["state"] = QB_STOP_STATE.get(x["state"], "stoppedDL" if x["progress"] < 1 else "stoppedUP")
                x["dlspeed"] = x["upspeed"] = 0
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
