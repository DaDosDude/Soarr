.pragma library

// rTorrent's XML-RPC (usually behind ruTorrent: the address with /RPC2, which ApiClient adds unless it is there).
// ApiClient turns {method, params} into the XML call and its answer into plain lists, maps and numbers (a fault:
// an error with its text); basic auth when set. A file {__upload: file} goes as <base64>.
// Torrents come out in qBittorrent's shape (Qbit.js states and field names). rTorrent has no alternative speed;
// "Stop" closes a torrent (as ruTorrent does), "Start" opens and starts it. Its ratio comes in thousandths, and
// ruTorrent keeps its label in custom1, URL-encoded.

function call(api, svc, method, params, cb, timeoutMs) {
    api.call(svc, "POST", "", { method: method, params: params || [] }, cb, timeoutMs)
}

var FIELDS = ["d.hash=", "d.name=", "d.is_open=", "d.is_active=", "d.complete=", "d.size_bytes=", "d.left_bytes=",
              "d.down.rate=", "d.up.rate=", "d.ratio=", "d.peers_complete=", "d.peers_accounted=", "d.custom1=",
              "d.load_date=", "d.timestamp.finished=", "d.hashing=", "d.message=", "d.directory="]

function label(raw) {
    try { return decodeURIComponent(String(raw || "")) } catch (e) { return String(raw || "") }
}

// One d.multicall2 row (FIELDS' order) → qBittorrent's shape
function normalize(r) {
    var open = r[2] > 0, active = r[3] > 0, done = r[4] > 0, size = r[5] || 0, left = r[6] || 0
    var down = r[7] || 0, up = r[8] || 0, hashing = r[15] > 0, message = String(r[16] || "")
    var failed = !active && /error|failed/i.test(message)
    // A magnet link still fetching its torrent: rTorrent names it "<HASH>.meta"
    var meta = /^[0-9A-F]{40}\.meta$/i.test(String(r[1] || ""))
    var state = hashing ? (done ? "checkingUP" : "checkingDL")
              : meta ? "metaDL"
              : failed ? "error"
              : !open || !active ? (done ? "stoppedUP" : "stoppedDL")
              : done ? (up > 0 ? "uploading" : "stalledUP")
              : (down > 0 ? "downloading" : "stalledDL")
    return { hash: String(r[0] || ""), name: String(r[1] || ""), state: state,
             progress: done ? 1 : (size > 0 ? (size - left) / size : 0), size: size, amount_left: done ? 0 : left,
             dlspeed: down, upspeed: up, eta: !done && down > 0 ? Math.round(left / down) : (done ? 0 : 8640000),
             ratio: (r[9] || 0) / 1000, num_seeds: r[10] || 0, num_leechs: Math.max(0, (r[11] || 0) - (r[10] || 0)),
             category: label(r[12]), added_on: r[13] || 0, completion_on: r[14] || 0, save_path: String(r[17] || ""),
             message: failed ? message : "" }
}

function torrents(api, svc, cb) {
    call(api, svc, "d.multicall2", ["", "main"].concat(FIELDS), function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(true, st, null, "")
        cb(true, st, d.map(normalize).sort(function(a, b) { return b.added_on - a.added_on }), "")
    }, 30000)
}

// {dl_info_speed, up_info_speed, dl_rate_limit (bytes/s, 0 = none)}
function transfer(api, svc, cb) {
    var out = { dl_info_speed: 0, up_info_speed: 0, dl_rate_limit: 0, alt: false }, left = 3, failed = ""
    function one(method, key) {
        call(api, svc, method, [], function(ok, st, d, err) {
            if (ok) out[key] = Number(d) || 0; else failed = failed || err
            if (--left === 0) cb(!failed, st, failed ? null : out, failed)
        })
    }
    one("throttle.global_down.rate", "dl_info_speed")
    one("throttle.global_up.rate", "up_info_speed")
    one("throttle.global_down.max_rate", "dl_rate_limit")
}

function setLimit(api, svc, limitBps, cb) {
    call(api, svc, "throttle.global_down.max_rate.set", ["", Math.max(0, Math.round(limitBps || 0))], cb)
}

// hashes: torrent hashes, or ["all"] (every torrent: their hashes first). Several calls per torrent go in one
// system.multicall.
function onHashes(api, svc, hashes, methods, cb) {
    function run(list) {
        if (!list.length) return cb(true, 200, null, "")
        var calls = []
        list.forEach(function(h) { methods.forEach(function(m) { calls.push({ methodName: m[0], params: [h].concat(m.slice(1)) }) }) })
        call(api, svc, "system.multicall", [calls], function(ok, st, d, err) {
            if (!ok) return cb(false, st, null, err)
            // each answer: [value], or a fault {faultString}
            var fault = (Array.isArray(d) ? d : []).filter(function(x) { return x && !Array.isArray(x) && x.faultString })[0]
            cb(!fault, st, d, fault ? fault.faultString : "")
        }, 60000)
    }
    if (!(hashes.length === 1 && hashes[0] === "all")) return run(hashes)
    call(api, svc, "d.multicall2", ["", "main", "d.hash="], function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        run((Array.isArray(d) ? d : []).map(function(r) { return String(r[0]) }))
    })
}
function start(api, svc, hashes, cb) { onHashes(api, svc, hashes, [["d.open"], ["d.start"]], cb) }
function stop(api, svc, hashes, cb) { onHashes(api, svc, hashes, [["d.stop"], ["d.close"]], cb) }
function recheck(api, svc, hashes, cb) { onHashes(api, svc, hashes, [["d.check_hash"]], cb) }
// With files: ruTorrent's erasedata plugin deletes them when custom5 is "1" at erase (as ruTorrent's own "Delete
// with data" does); without that plugin rTorrent keeps the files.
function remove(api, svc, hashes, withFiles, cb) {
    onHashes(api, svc, hashes, withFiles ? [["d.custom5.set", "1"], ["d.erase"]] : [["d.erase"]], cb)
}

// urls: magnet links / URLs, one per line; files: Qbit.sortLinks files. One call each; the first error after all.
function add(api, svc, urls, files, stopped, cb) {
    var jobs = []
    String(urls || "").split("\n").forEach(function(u) {
        u = u.trim()
        if (u) jobs.push([stopped ? "load.normal" : "load.start", ["", u]])
    })
    ;(files || []).forEach(function(f) {
        jobs.push([stopped ? "load.raw" : "load.raw_start", ["", { __upload: { name: f.name, path: f.path || "", data: f.data || "" } }]])
    })
    if (!jobs.length) return cb(false, 0, null, qsTr("Nothing to add"))
    var left = jobs.length, firstError = "", lastStatus = 0
    jobs.forEach(function(j) {
        call(api, svc, j[0], j[1], function(ok, st, d, err) {
            lastStatus = st
            if (!ok && !firstError) firstError = err || qsTr("rTorrent could not add it")
            if (--left === 0) cb(!firstError, lastStatus, null, firstError)
        }, 60000)
    })
}

// "rTorrent 0.16.28"
function version(api, svc, cb) {
    call(api, svc, "system.client_version", [], function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || typeof d !== "string") return cb(false, st, null, qsTr("Unexpected response — wrong URL?"))
        cb(true, st, "rTorrent " + d, "")
    })
}

// Free space where the torrents are (rTorrent tells it per torrent): cb(free, 0)
function freeSpace(api, svc, cb) {
    call(api, svc, "d.multicall2", ["", "main", "d.free_diskspace="], function(ok, st, d) {
        var free = 0
        ;(ok && Array.isArray(d) ? d : []).forEach(function(r) { if (r[0] > free) free = r[0] })
        cb(free, 0)
    })
}

// Details of one torrent (Torrent.details' shape)
function details(api, svc, hash, cb) {
    var out = { files: [], trackers: [], peers: [] }, left = 3, failed = ""
    function done() { if (--left === 0) cb(!failed, out, failed) }
    call(api, svc, "f.multicall", [hash, "", "f.path=", "f.size_bytes=", "f.completed_chunks=", "f.size_chunks="], function(ok, st, d, err) {
        if (ok && Array.isArray(d)) out.files = d.map(function(f) { return { name: String(f[0]), size: f[1] || 0, progress: f[3] > 0 ? (f[2] || 0) / f[3] : 0 } })
        else if (!ok) failed = failed || err
        done()
    })
    call(api, svc, "t.multicall", [hash, "", "t.url=", "t.is_enabled=", "t.scrape_complete=", "t.scrape_incomplete="], function(ok, st, d, err) {
        if (ok && Array.isArray(d))
            out.trackers = d.filter(function(t) { return /^(https?|udp):/i.test(String(t[0])) }).map(function(t) {
                return { url: String(t[0]), status: t[1] > 0 ? "" : qsTr("Disabled"), message: "", seeds: t[2], peers: t[3] }
            })
        else if (!ok) failed = failed || err
        done()
    })
    call(api, svc, "p.multicall", [hash, "", "p.address=", "p.client_version=", "p.completed_percent=", "p.down_rate=", "p.up_rate="], function(ok, st, d, err) {
        if (ok && Array.isArray(d))
            out.peers = d.map(function(p) { return { address: String(p[0]), client: String(p[1] || ""), progress: (p[2] || 0) / 100, down: p[3] || 0, up: p[4] || 0 } })
        else if (!ok) failed = failed || err
        done()
    })
}
