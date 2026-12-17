.pragma library

// Transmission RPC (POST /transmission/rpc, {method, arguments}). ApiClient adds the address, the login (basic
// auth) and the session code (X-Transmission-Session-Id: a 409 answer hands out a new one, the request goes again),
// turns {result, arguments} into the callback (result other than "success": an error with that text; data:
// arguments) and puts a file's content (base64) in place of {__upload: file}.
// Torrents come out in qBittorrent's shape (Qbit.js states and field names), so the torrent page, Downloads, the
// server bar and the cover treat every client alike. Speeds and sizes in bytes; Transmission's speed limits are in
// kB/s (1000 bytes, its "speed-bytes" unit).

function rpc(api, svc, method, args, cb, timeoutMs) {
    api.call(svc, "POST", "", { method: method, arguments: args || {} }, cb, timeoutMs)
}

var FIELDS = ["hashString", "name", "status", "error", "errorString", "percentDone", "metadataPercentComplete",
              "sizeWhenDone", "leftUntilDone", "rateDownload", "rateUpload", "eta", "uploadRatio",
              "peersSendingToUs", "peersGettingFromUs", "labels", "addedDate", "doneDate", "downloadDir"]

// Transmission's status: 0 stopped, 1 waiting to check, 2 checking, 3 waiting to download, 4 downloading,
// 5 waiting to seed, 6 seeding. error 3: a local error (files gone, disk full); 1 and 2 are tracker messages.
function stateOf(t) {
    var done = (t.percentDone || 0) >= 1
    if (t.error === 3) return "error"
    switch (t.status) {
    case 0: return done ? "stoppedUP" : "stoppedDL"
    case 1: case 2: return done ? "checkingUP" : "checkingDL"
    case 3: return "queuedDL"
    case 4: return (t.metadataPercentComplete !== undefined && t.metadataPercentComplete < 1) ? "metaDL"
                 : (t.rateDownload > 0 ? "downloading" : "stalledDL")
    case 5: return "queuedUP"
    case 6: return t.rateUpload > 0 ? "uploading" : "stalledUP"
    default: return ""
    }
}

function normalize(t) {
    return { hash: t.hashString, name: t.name || "", state: stateOf(t), progress: t.percentDone || 0,
             size: t.sizeWhenDone || 0, amount_left: t.leftUntilDone || 0,
             dlspeed: t.rateDownload || 0, upspeed: t.rateUpload || 0,
             eta: t.eta >= 0 ? t.eta : 8640000, ratio: t.uploadRatio > 0 ? t.uploadRatio : 0,
             num_seeds: t.peersSendingToUs || 0, num_leechs: t.peersGettingFromUs || 0,
             category: (t.labels && t.labels.length) ? t.labels[0] : "",
             added_on: t.addedDate || 0, completion_on: t.doneDate || 0, save_path: t.downloadDir || "",
             message: t.error === 3 ? (t.errorString || "") : "" }
}

function torrents(api, svc, cb) {
    rpc(api, svc, "torrent-get", { fields: FIELDS }, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !Array.isArray(d.torrents)) return cb(true, st, null, "")
        cb(true, st, d.torrents.map(normalize).sort(function(a, b) { return b.added_on - a.added_on }), "")
    })
}

// {dl_info_speed, up_info_speed, dl_rate_limit (bytes/s, 0 = none), alt}
function transfer(api, svc, cb) {
    var stats = null, session = null, failed = "", left = 2
    function done(st) {
        if (--left > 0) return
        if (failed) return cb(false, st, null, failed)
        cb(true, st, { dl_info_speed: stats.downloadSpeed || 0, up_info_speed: stats.uploadSpeed || 0,
                       dl_rate_limit: session["speed-limit-down-enabled"] ? (session["speed-limit-down"] || 0) * 1000 : 0,
                       alt: !!session["alt-speed-enabled"] }, "")
    }
    rpc(api, svc, "session-stats", {}, function(ok, st, d, err) {
        if (ok && d) stats = d; else failed = failed || err || qsTr("Unexpected answer")
        done(st)
    })
    rpc(api, svc, "session-get", { fields: ["speed-limit-down", "speed-limit-down-enabled", "alt-speed-enabled"] },
        function(ok, st, d, err) {
            if (ok && d) session = d; else failed = failed || err || qsTr("Unexpected answer")
            done(st)
        })
}

function altSpeed(api, svc, cb) {
    rpc(api, svc, "session-get", { fields: ["alt-speed-enabled"] }, function(ok, st, d, err) {
        cb(ok, st, ok && d && d["alt-speed-enabled"] ? 1 : 0, err)
    })
}
function toggleAltSpeed(api, svc, cb) {
    altSpeed(api, svc, function(ok, st, on, err) {
        if (!ok) return cb(false, st, null, err)
        rpc(api, svc, "session-set", { "alt-speed-enabled": !on }, cb)
    })
}
function setLimit(api, svc, limitBps, cb) {
    var kb = Math.round((limitBps || 0) / 1000)
    rpc(api, svc, "session-set", limitBps > 0 ? { "speed-limit-down": Math.max(1, kb), "speed-limit-down-enabled": true }
                                              : { "speed-limit-down-enabled": false }, cb)
}

// hashes: hash strings, or ["all"] (no ids: every torrent)
function ids(hashes) { return hashes.length === 1 && hashes[0] === "all" ? {} : { ids: hashes } }
function start(api, svc, hashes, cb) { rpc(api, svc, "torrent-start", ids(hashes), cb) }
function stop(api, svc, hashes, cb) { rpc(api, svc, "torrent-stop", ids(hashes), cb) }
function recheck(api, svc, hashes, cb) { rpc(api, svc, "torrent-verify", ids(hashes), cb) }
function remove(api, svc, hashes, withFiles, cb) {
    var a = ids(hashes)
    a["delete-local-data"] = !!withFiles
    rpc(api, svc, "torrent-remove", a, cb)
}

// urls: magnet links / URLs, one per line; files: Qbit.sortLinks files ({name, path} or {name, data}). One
// torrent-add each; the first error is reported, after all of them were tried.
function add(api, svc, urls, files, stopped, cb) {
    var jobs = []
    String(urls || "").split("\n").forEach(function(u) {
        u = u.trim()
        if (u) jobs.push({ filename: u, paused: !!stopped })
    })
    ;(files || []).forEach(function(f) {
        jobs.push({ metainfo: { __upload: { name: f.name, path: f.path || "", data: f.data || "" } }, paused: !!stopped })
    })
    if (!jobs.length) return cb(false, 0, null, qsTr("Nothing to add"))
    var left = jobs.length, firstError = "", lastStatus = 0
    jobs.forEach(function(args) {
        rpc(api, svc, "torrent-add", args, function(ok, st, d, err) {
            lastStatus = st
            if (!ok && !firstError) firstError = err || qsTr("Transmission could not add it")
            if (--left === 0) cb(!firstError, lastStatus, null, firstError)
        }, 60000)
    })
}

// "Transmission 4.1.5"
function version(api, svc, cb) {
    rpc(api, svc, "session-get", { fields: ["version"] }, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !d.version) return cb(false, st, null, qsTr("Unexpected response — wrong URL?"))
        cb(true, st, "Transmission " + String(d.version).split(" ")[0], "")
    })
}

// Free space on the download folder, and the disk's size (Transmission ≥ 4.0): cb(free bytes, total bytes)
function freeSpace(api, svc, cb) {
    rpc(api, svc, "session-get", { fields: ["download-dir"] }, function(ok, st, d) {
        if (!ok || !d || !d["download-dir"]) return cb(0, 0)
        rpc(api, svc, "free-space", { path: d["download-dir"] }, function(ok2, st2, f) {
            var free = ok2 && f && f["size-bytes"] > 0 ? f["size-bytes"] : 0
            cb(free, free && f.totalSize > 0 ? f.totalSize : 0)
        })
    })
}

// Details of one torrent (Torrent.details' shape)
function details(api, svc, hash, cb) {
    rpc(api, svc, "torrent-get", { ids: [hash], fields: ["files", "fileStats", "trackerStats", "peers"] }, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        var t = d && d.torrents && d.torrents[0]
        if (!t) return cb(false, null, qsTr("This torrent is gone"))
        cb(true, {
            files: (t.files || []).map(function(f) { return { name: f.name, size: f.length || 0, progress: f.length > 0 ? (f.bytesCompleted || 0) / f.length : 0 } }),
            trackers: (t.trackerStats || []).map(function(x) {
                return { url: x.announce || x.host || "", status: x.lastAnnounceSucceeded ? qsTr("Working") : (x.hasAnnounced ? qsTr("Not working") : qsTr("Not contacted yet")),
                         message: x.lastAnnounceSucceeded ? "" : (x.lastAnnounceResult || ""), seeds: x.seederCount, peers: x.leecherCount }
            }),
            peers: (t.peers || []).map(function(p) {
                return { address: p.address + (p.port ? ":" + p.port : ""), client: p.clientName || "", progress: p.progress || 0,
                         down: p.rateToClient || 0, up: p.rateToPeer || 0 }
            })
        }, "")
    })
}
