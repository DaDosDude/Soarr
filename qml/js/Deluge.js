.pragma library

// Deluge's web JSON-RPC (POST /json, {method, params, id}). ApiClient adds the address, logs in with the password
// (auth.login, a cookie) when Deluge answers "Not authenticated", turns {result, error} into the callback (error:
// its message; data: result) and puts a file's content (base64) in place of {__upload: file}.
// The web interface talks to a separate daemon and may not be connected to it (after either restarts): then the
// daemon's methods are unknown and web.update_ui says connected: false. Such a call connects to the first daemon
// the web interface knows (as its connection manager would) and is sent once more.
// Torrents come out in qBittorrent's shape (Qbit.js states and field names). Deluge has no alternative speed, and
// says "Pause"/"Resume". Its speed limits are in KiB/s, -1 = none.

function call(api, svc, method, params, cb, timeoutMs) {
    api.call(svc, "POST", "", { method: method, params: params || [] }, cb, timeoutMs)
}

function notConnected(ok, d, err) {
    return (!ok && /Unknown method/i.test(String(err || ""))) || (ok && d && d.connected === false)
}

// Connects the web interface to its first daemon. cb(ok, error)
function connect(api, svc, cb) {
    call(api, svc, "web.get_hosts", [], function(ok, st, hosts, err) {
        if (!ok) return cb(false, err)
        if (!Array.isArray(hosts) || !hosts.length || !Array.isArray(hosts[0]))
            return cb(false, qsTr("Deluge has no daemon to connect to (add one in its web interface)"))
        call(api, svc, "web.connect", [hosts[0][0]], function(ok2, st2, d2, err2) {
            cb(ok2, ok2 ? "" : err2)
        }, 20000)
    })
}

// A daemon call; not connected: connect, then once more
function daemon(api, svc, method, params, cb, timeoutMs) {
    call(api, svc, method, params, function(ok, st, d, err) {
        if (!notConnected(ok, d, err)) return cb(ok, st, d, err)
        connect(api, svc, function(cok, cerr) {
            if (!cok) return cb(false, st, null, cerr)
            call(api, svc, method, params, function(ok2, st2, d2, err2) {
                if (notConnected(ok2, d2, err2))
                    return cb(false, st2, null, qsTr("Deluge's web interface isn't connected to its daemon"))
                cb(ok2, st2, d2, err2)
            }, timeoutMs)
        })
    }, timeoutMs)
}

var FIELDS = ["name", "state", "progress", "total_wanted", "total_done", "download_payload_rate",
              "upload_payload_rate", "eta", "ratio", "num_seeds", "num_peers", "label", "time_added",
              "completed_time", "save_path", "is_finished", "message"]

// Deluge's states: Downloading, Seeding, Paused, Checking, Queued, Error, Moving, Allocating
function stateOf(t) {
    var done = !!t.is_finished || (t.progress || 0) >= 100
    switch (t.state) {
    case "Downloading": return t.download_payload_rate > 0 ? "downloading" : "stalledDL"
    case "Seeding": return t.upload_payload_rate > 0 ? "uploading" : "stalledUP"
    case "Paused": return done ? "pausedUP" : "pausedDL"
    case "Checking": return done ? "checkingUP" : "checkingDL"
    case "Queued": return done ? "queuedUP" : "queuedDL"
    case "Error": return "error"
    case "Moving": return "moving"
    case "Allocating": return "allocating"
    default: return ""
    }
}

function normalize(id, t) {
    var size = t.total_wanted || 0
    var done = (t.progress || 0) >= 100
    return { hash: id, name: t.name || "", state: stateOf(t), progress: (t.progress || 0) / 100,
             size: size, amount_left: Math.max(0, size - (t.total_done || 0)),
             dlspeed: t.download_payload_rate || 0, upspeed: t.upload_payload_rate || 0,
             eta: t.eta > 0 ? t.eta : (done ? 0 : 8640000), ratio: t.ratio > 0 ? t.ratio : 0,
             num_seeds: t.num_seeds || 0, num_leechs: t.num_peers || 0, category: t.label || "",
             added_on: Math.round(t.time_added || 0), completion_on: Math.round(t.completed_time || 0),
             save_path: t.save_path || "", message: t.state === "Error" ? (t.message || "") : "" }
}

// One web.update_ui: the torrents (newest first) and the session's speeds and limit
function update(api, svc, fields, cb) {
    daemon(api, svc, "web.update_ui", [fields, {}], function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || typeof d !== "object") return cb(true, st, null, "")
        var list = []
        var tor = d.torrents || {}
        for (var id in tor) list.push(normalize(id, tor[id]))
        list.sort(function(a, b) { return b.added_on - a.added_on })
        var s = d.stats || {}
        cb(true, st, { torrents: list,
                       transfer: { dl_info_speed: s.download_rate || 0, up_info_speed: s.upload_rate || 0,
                                   dl_rate_limit: s.max_download > 0 ? s.max_download * 1024 : 0, alt: false },
                       freeSpace: s.free_space > 0 ? s.free_space : 0 }, "")
    })
}

function torrents(api, svc, cb) {
    update(api, svc, FIELDS, function(ok, st, d, err) { cb(ok, st, ok && d ? d.torrents : null, err) })
}
function transfer(api, svc, cb) {
    update(api, svc, ["name"], function(ok, st, d, err) { cb(ok, st, ok && d ? d.transfer : null, err) })
}

function setLimit(api, svc, limitBps, cb) {
    daemon(api, svc, "core.set_config", [{ max_download_speed: limitBps > 0 ? Math.max(1, Math.round(limitBps / 1024)) : -1 }], cb)
}

// hashes: torrent ids, or ["all"] (every torrent: their ids first)
function withIds(api, svc, hashes, then) {
    if (!(hashes.length === 1 && hashes[0] === "all")) return then(hashes)
    update(api, svc, ["name"], function(ok, st, d, err) {
        if (!ok) return then(null, st, err)
        then(d && d.torrents ? d.torrents.map(function(t) { return t.hash }) : [])
    })
}
function onIds(method, extra) {
    return function(api, svc, hashes, cb) {
        withIds(api, svc, hashes, function(list, st, err) {
            if (!list) return cb(false, st, null, err)
            if (!list.length) return cb(true, 200, null, "")
            daemon(api, svc, method, [list].concat(extra || []), cb)
        })
    }
}
var start = onIds("core.resume_torrents")
var stop = onIds("core.pause_torrents")
var recheck = onIds("core.force_recheck")
function remove(api, svc, hashes, withFiles, cb) {
    // remove_torrents answers a list of [id, error] for the ones it couldn't remove
    onIds("core.remove_torrents", [!!withFiles])(api, svc, hashes, function(ok, st, d, err) {
        if (ok && Array.isArray(d) && d.length) return cb(false, st, d, String((d[0] && d[0][1]) || qsTr("Deluge could not remove it")))
        cb(ok, st, d, err)
    })
}

// urls: magnet links / URLs, one per line; files: Qbit.sortLinks files. One call each; the first error is reported
// after all were tried. Deluge answers the new torrent's id, or null when it already has it or couldn't add it.
function add(api, svc, urls, files, stopped, cb) {
    var opts = { add_paused: !!stopped }
    var jobs = []
    String(urls || "").split("\n").forEach(function(u) {
        u = u.trim()
        if (!u) return
        jobs.push(/^magnet:/i.test(u) ? ["core.add_torrent_magnet", [u, opts]] : ["core.add_torrent_url", [u, opts]])
    })
    ;(files || []).forEach(function(f) {
        jobs.push(["core.add_torrent_file", [f.name, { __upload: { name: f.name, path: f.path || "", data: f.data || "" } }, opts]])
    })
    if (!jobs.length) return cb(false, 0, null, qsTr("Nothing to add"))
    var left = jobs.length, firstError = "", lastStatus = 0
    jobs.forEach(function(j) {
        daemon(api, svc, j[0], j[1], function(ok, st, d, err) {
            lastStatus = st
            if (!ok && !firstError) firstError = err || qsTr("Deluge could not add it")
            if (--left === 0) cb(!firstError, lastStatus, null, firstError)
        }, 60000)
    })
}

// "Deluge 2.2.0"
function version(api, svc, cb) {
    daemon(api, svc, "daemon.get_version", [], function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || typeof d !== "string") return cb(false, st, null, qsTr("Unexpected response — wrong URL?"))
        cb(true, st, "Deluge " + d, "")
    })
}

function freeSpace(api, svc, cb) {
    daemon(api, svc, "core.get_free_space", [], function(ok, st, d) { cb(ok && d > 0 ? d : 0, 0) })
}

// Details of one torrent (Torrent.details' shape)
function details(api, svc, id, cb) {
    daemon(api, svc, "core.get_torrent_status", [id, ["files", "file_progress", "trackers", "tracker_status", "peers"]], function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        if (!d || !d.files) return cb(false, null, qsTr("This torrent is gone"))
        var progress = d.file_progress || []
        cb(true, {
            files: d.files.map(function(f, i) { return { name: f.path, size: f.size || 0, progress: progress[i] || 0 } }),
            trackers: (d.trackers || []).map(function(t, i) {
                // Deluge reports one status for the tracker in use ("Announce OK", "Error: …")
                return { url: t.url, status: i === 0 ? String(d.tracker_status || "") : "", message: "", seeds: -1, peers: -1 }
            }),
            peers: (d.peers || []).map(function(p) {
                return { address: p.ip, client: p.client || "", progress: p.progress || 0, down: p.down_speed || 0, up: p.up_speed || 0 }
            })
        }, "")
    })
}
