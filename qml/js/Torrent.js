.pragma library
.import "Qbit.js" as Qbit
.import "Transmission.js" as Transmission
.import "Deluge.js" as Deluge
.import "RTorrent.js" as RTorrent

// The torrent clients behind one set of calls: qBittorrent, Transmission, Deluge, rTorrent. Torrents always come in
// qBittorrent's shape (Qbit.js: hash, name, state, progress, size, amount_left, dlspeed, upspeed, eta, ratio,
// num_seeds, num_leechs, category, added_on, completion_on), so the torrent page, Downloads, the server bar, the cover
// and Prowlarr's "Send to" work for all of them; Qbit.js's lists, filters, sorting and lines apply to all.
// v5: says "Stop"/"Start" (qBittorrent ≥ 5, Transmission, rTorrent) or "Pause"/"Resume" (older qBittorrent, Deluge).

var TYPES = ["qbittorrent", "transmission", "deluge", "rtorrent"]
function isTorrent(type) { return TYPES.indexOf(type) >= 0 }

function lib(svc) {
    return svc.type === "transmission" ? Transmission : svc.type === "deluge" ? Deluge : svc.type === "rtorrent" ? RTorrent : null
}

// What the client can do: alternative speed (not Deluge, not rTorrent)
function hasAltSpeed(type) { return type !== "deluge" && type !== "rtorrent" }

// cb(v5); qBittorrent asks its WebAPI version (Qbit.isV5), the others answer at once
function wording(api, svc, cb) {
    if (svc.type === "transmission" || svc.type === "rtorrent") return cb(true)
    if (svc.type === "deluge") return cb(false)
    Qbit.webapiVersion(api, svc, function(ok, st, d) { if (ok) cb(Qbit.isV5(d)) })
}

// cb(ok, st, [torrents], error)
function torrents(api, svc, cb) {
    var l = lib(svc)
    if (l) return l.torrents(api, svc, cb)
    Qbit.torrents(api, svc, function(ok, st, d, err) {
        cb(ok, st, ok ? (Array.isArray(d) ? d : null) : null, err)
    })
}

// cb(ok, st, {dl_info_speed, up_info_speed, dl_rate_limit}, error)
function transfer(api, svc, cb) {
    var l = lib(svc)
    if (l) return l.transfer(api, svc, cb)
    Qbit.transfer(api, svc, cb)
}

// cb(ok, st, 1 when the alternative speed is on)
function altSpeed(api, svc, cb) {
    if (svc.type === "transmission") return Transmission.altSpeed(api, svc, cb)
    if (svc.type === "deluge" || svc.type === "rtorrent") return cb(true, 200, 0, "")
    Qbit.altSpeed(api, svc, cb)
}
function toggleAltSpeed(api, svc, cb) {
    if (svc.type === "transmission") return Transmission.toggleAltSpeed(api, svc, cb)
    Qbit.toggleAltSpeed(api, svc, cb)
}
function setLimit(api, svc, limitBps, cb) {
    var l = lib(svc)
    if (l) return l.setLimit(api, svc, limitBps, cb)
    Qbit.setLimit(api, svc, limitBps, cb)
}

// hashes: torrent hashes / ids, or ["all"]
function start(api, svc, v5, hashes, cb) {
    var l = lib(svc)
    if (l) return l.start(api, svc, hashes, cb)
    Qbit.start(api, svc, v5, hashes, cb)
}
function stop(api, svc, v5, hashes, cb) {
    var l = lib(svc)
    if (l) return l.stop(api, svc, hashes, cb)
    Qbit.stop(api, svc, v5, hashes, cb)
}
function recheck(api, svc, hashes, cb) {
    var l = lib(svc)
    if (l) return l.recheck(api, svc, hashes, cb)
    Qbit.recheck(api, svc, hashes, cb)
}
function remove(api, svc, hashes, withFiles, cb) {
    var l = lib(svc)
    if (l) return l.remove(api, svc, hashes, withFiles, cb)
    Qbit.remove(api, svc, hashes, withFiles, cb)
}
// urls: magnet links / URLs, one per line; files: Qbit.sortLinks files
function add(api, svc, v5, urls, files, stopped, cb) {
    var l = lib(svc)
    if (l) return l.add(api, svc, urls, files, stopped, cb)
    Qbit.add(api, svc, v5, urls, files, stopped, cb)
}

// Connection test: cb(ok, "Transmission 4.1.5" or the error)
function test(api, svc, cb) {
    var l = lib(svc)
    if (l) return l.version(api, svc, function(ok, st, d, err) { cb(ok, ok ? d : (err || qsTr("HTTP %1").arg(st))) })
    api.call(svc, "GET", "/api/v2/app/version", null, function(ok, st, d, err) {
        cb(ok, ok ? "qBittorrent " + d : (err || qsTr("HTTP %1").arg(st)))
    })
}

// Free space on the download disk (bytes; 0 when it can't tell), and its size when the client tells (Transmission;
// else 0): cb(free, total)
function freeSpace(api, svc, cb) {
    var l = lib(svc)
    if (l) return l.freeSpace(api, svc, cb)
    api.call(svc, "GET", "/api/v2/sync/maindata", null, function(ok, st, d) {
        var s = ok && d && d.server_state
        cb(s && s.free_space_on_disk > 0 ? s.free_space_on_disk : 0, 0)
    })
}

// Finished torrents (completion_on set), for the downloads per day: cb([torrents])
function completed(api, svc, cb) {
    if (lib(svc)) return torrents(api, svc, function(ok, st, list) {
        cb((ok && list ? list : []).filter(function(t) { return t.progress >= 1 && t.completion_on > 0 }))
    })
    api.call(svc, "GET", "/api/v2/torrents/info?filter=completed", null, function(ok, st, d) {
        cb((ok && Array.isArray(d) ? d : []).map(function(x) {
            return { completion_on: x.completion_on, size: x.size || x.total_size, progress: 1 }
        }))
    })
}

// --- Details of one torrent: cb(ok, {files: [{name, size, progress}], trackers: [{url, status, message, seeds,
// peers}], peers: [{address, client, progress, down, up}]}, error)
var TRACKER_STATES = ["Disabled", "Not contacted yet", "Working", "Updating", "Not working"]
function details(api, svc, hash, cb) {
    if (svc.type === "transmission") return Transmission.details(api, svc, hash, cb)
    if (svc.type === "deluge") return Deluge.details(api, svc, hash, cb)
    if (svc.type === "rtorrent") return RTorrent.details(api, svc, hash, cb)
    var out = { files: [], trackers: [], peers: [] }, left = 3, failed = ""
    function done() { if (--left === 0) cb(!failed, out, failed) }
    var q = "?hash=" + encodeURIComponent(hash)
    api.call(svc, "GET", "/api/v2/torrents/files" + q, null, function(ok, st, d, err) {
        if (!ok) failed = failed || err
        out.files = (Array.isArray(d) ? d : []).map(function(f) { return { name: f.name, size: f.size || 0, progress: f.progress || 0 } })
        done()
    })
    api.call(svc, "GET", "/api/v2/torrents/trackers" + q, null, function(ok, st, d, err) {
        if (!ok) failed = failed || err
        out.trackers = (Array.isArray(d) ? d : []).filter(function(t) { return !/^\*\*/.test(t.url) }).map(function(t) {
            return { url: t.url, status: TRACKER_STATES[t.status] || "", message: t.msg || "",
                     seeds: t.num_seeds >= 0 ? t.num_seeds : -1, peers: t.num_leeches >= 0 ? t.num_leeches : -1 }
        })
        done()
    })
    api.call(svc, "GET", "/api/v2/sync/torrentPeers" + q + "&rid=0", null, function(ok, st, d, err) {
        if (!ok) failed = failed || err
        var p = (d && d.peers) || {}
        for (var k in p) out.peers.push({ address: k, client: p[k].client || "", progress: p[k].progress || 0,
                                          down: p[k].dl_speed || 0, up: p[k].up_speed || 0 })
        done()
    })
}
