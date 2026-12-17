.pragma library
.import "Format.js" as Format

// qBittorrent WebUI API v2. ApiClient handles the cookie login and form encoding.
// Its torrent shape, states, filters, sorting and lines are used for every torrent client (Torrent.js).
// qBittorrent 5 (WebAPI >= 2.11) renamed pause/resume to stop/start, and the
// paused* states to stopped*: detect via webapiVersion once per page (isV5).

var API = "/api/v2"

function webapiVersion(api, svc, cb) { api.call(svc, "GET", API + "/app/webapiVersion", null, cb) }

// "2.11.4" → true. Unknown → true: current servers are v5, and a 404 on the v5 name tells.
function isV5(version) {
    var p = String(version || "").split(".")
    if (p.length < 2 || isNaN(parseInt(p[0], 10))) return true
    var major = parseInt(p[0], 10), minor = parseInt(p[1], 10)
    return major > 2 || (major === 2 && minor >= 11)
}

// --- reads
function torrents(api, svc, cb) {
    api.call(svc, "GET", API + "/torrents/info?filter=all&sort=added_on&reverse=true", null, cb)
}
function transfer(api, svc, cb) { api.call(svc, "GET", API + "/transfer/info", null, cb) }
// cb(ok, st, data): data 1 = alternative limits on (plain-text body, parsed as a number)
function altSpeed(api, svc, cb) { api.call(svc, "GET", API + "/transfer/speedLimitsMode", null, cb) }

// --- actions; hashes: array of hashes, or ["all"]
function post(api, svc, path, form, cb) { api.call(svc, "POST", API + path, form || {}, cb) }
function start(api, svc, v5, hashes, cb) { post(api, svc, v5 ? "/torrents/start" : "/torrents/resume", { hashes: hashes.join("|") }, cb) }
function stop(api, svc, v5, hashes, cb) { post(api, svc, v5 ? "/torrents/stop" : "/torrents/pause", { hashes: hashes.join("|") }, cb) }
function recheck(api, svc, hashes, cb) { post(api, svc, "/torrents/recheck", { hashes: hashes.join("|") }, cb) }
function remove(api, svc, hashes, withFiles, cb) {
    post(api, svc, "/torrents/delete", { hashes: hashes.join("|"), deleteFiles: withFiles ? "true" : "false" }, cb)
}
function toggleAltSpeed(api, svc, cb) { post(api, svc, "/transfer/toggleSpeedLimitsMode", {}, cb) }
// bytes/s, 0 = unlimited
function setLimit(api, svc, limitBps, cb) { post(api, svc, "/transfer/setDownloadLimit", { limit: "" + Math.round(limitBps || 0) }, cb) }
// urls: magnet links / URLs, one per line. Multipart, as the WebUI sends it.
// urls: magnet links / URLs, one per line; files: torrent files from sortLinks() (uploaded by ApiClient)
function add(api, svc, v5, urls, files, stopped, cb) {
    var form = { __multipart: true }
    if (urls) form.urls = urls
    if (files && files.length) form.torrents = files.map(function(f) { return { name: f.name, path: f.path || "", data: f.data || "" } })
    if (stopped) form[v5 ? "stopped" : "paused"] = "true"
    api.call(svc, "POST", API + "/torrents/add", form, function(ok, st, d, err) {
        // qBittorrent answers 200 "Fails." when nothing could be added
        if (ok && String(d).indexOf("Fails") === 0) return cb(false, st, d, qsTr("qBittorrent could not add it"))
        cb(ok, st, d, err)
    })
}

// Links from the browser, other apps or the add field → { links: [magnet links / URLs], files: [torrent files],
// nzbs: [NZB files] }. A file is { name, path } (opened on Sailfish; LinkHandler passes its path) or, from an
// Android app through the link helper, a magnet link carrying it: x.soarr.torrent = the .torrent as base64url
// → { name, data } (uploading the file keeps private torrents private); x.soarr.nzb = the NZB compressed
// (qCompress format) as base64url → { name, zdata }.
function sortLinks(list) {
    var links = [], files = [], nzbs = [], seen = {}
    list.forEach(function(raw) {
        var l = String(raw || "").trim()
        if (!l || seen[l]) return
        seen[l] = true
        var magnet = /^magnet:/i.test(l)
        var torrent = magnet ? /[?&]x\.soarr\.torrent=([^&]+)/.exec(l) : null
        var nzb = magnet ? /[?&]x\.soarr\.nzb=([^&]+)/.exec(l) : null
        if (torrent) files.push({ name: magnetName(l) + ".torrent", data: torrent[1] })
        else if (nzb) nzbs.push({ name: magnetName(l, "download.nzb"), zdata: nzb[1] })
        else if (l.charAt(0) === "/" && /\.torrent$/i.test(l)) files.push({ name: baseName(l), path: l })
        else if (l.charAt(0) === "/" && /\.nzb$/i.test(l)) nzbs.push({ name: baseName(l), path: l })
        else links.push(l)
    })
    return { links: links, files: files, nzbs: nzbs }
}

function isNzb(link) {
    var l = String(link || "").trim()
    return /^\/.*\.nzb$/i.test(l) || (/^magnet:/i.test(l) && /[?&]x\.soarr\.nzb=/.test(l))
}

function baseName(path) { return path.slice(path.lastIndexOf("/") + 1) }

function magnetName(link, fallback) {
    var m = /[?&]dn=([^&]*)/.exec(link)
    var none = fallback || "torrent"
    try { return m && m[1] ? decodeURIComponent(m[1].replace(/\+/g, " ")) : none } catch (e) { return none }
}

// --- states and filters
var DOWNLOADING = ["downloading", "metaDL", "forcedMetaDL", "stalledDL", "queuedDL", "forcedDL", "allocating", "checkingDL"]
var SEEDING = ["uploading", "stalledUP", "queuedUP", "forcedUP", "checkingUP"]
var STOPPED = ["pausedDL", "pausedUP", "stoppedDL", "stoppedUP"]
var ERRORED = ["error", "missingFiles"]

function has(list, s) { return list.indexOf(s) >= 0 }
function isStopped(t) { return has(STOPPED, t.state) }

var filters = ["all", "downloading", "seeding", "completed", "stopped", "active", "errored"]
function filterLabels(v5) {
    return { all: qsTr("All"), downloading: qsTr("Downloading"), seeding: qsTr("Seeding"),
             completed: qsTr("Completed"), stopped: v5 ? qsTr("Stopped") : qsTr("Paused"),
             active: qsTr("Active"), errored: qsTr("Errored") }
}

function matches(t, filter) {
    switch (filter) {
    case "downloading": return has(DOWNLOADING, t.state)
    case "seeding": return has(SEEDING, t.state)
    case "completed": return t.progress >= 1
    case "stopped": return isStopped(t)
    case "active": return (t.dlspeed || 0) + (t.upspeed || 0) > 0
    case "errored": return has(ERRORED, t.state)
    default: return true
    }
}

var sorts = ["added", "name", "size", "progress", "dlspeed", "upspeed", "ratio"]
var sortLabels = { added: qsTr("Newest"), name: qsTr("Name"), size: qsTr("Largest"), progress: qsTr("Progress"),
                   dlspeed: qsTr("Download speed"), upspeed: qsTr("Upload speed"), ratio: qsTr("Ratio") }

function sortList(list, key) {
    var l = list.slice(0)
    var cmp = {
        added: function(a, b) { return (b.added_on || 0) - (a.added_on || 0) },
        name: function(a, b) { return String(a.name).toLowerCase() < String(b.name).toLowerCase() ? -1
                                    : String(a.name).toLowerCase() > String(b.name).toLowerCase() ? 1 : 0 },
        size: function(a, b) { return (b.size || 0) - (a.size || 0) },
        progress: function(a, b) { return (b.progress || 0) - (a.progress || 0) },
        dlspeed: function(a, b) { return (b.dlspeed || 0) - (a.dlspeed || 0) },
        upspeed: function(a, b) { return (b.upspeed || 0) - (a.upspeed || 0) },
        ratio: function(a, b) { return (b.ratio || 0) - (a.ratio || 0) }
    }[key] || function() { return 0 }
    return l.map(function(t, i) { return { t: t, i: i } })
            .sort(function(a, b) { return cmp(a.t, b.t) || (a.i - b.i) })
            .map(function(x) { return x.t })
}

function stateLabel(s, v5) {
    return ({ downloading: qsTr("Downloading"), metaDL: qsTr("Fetching metadata"), forcedMetaDL: qsTr("Fetching metadata"),
              stalledDL: qsTr("Stalled"), queuedDL: qsTr("Queued"), forcedDL: qsTr("Downloading (forced)"),
              allocating: qsTr("Allocating"), checkingDL: qsTr("Checking"), checkingUP: qsTr("Checking"),
              checkingResumeData: qsTr("Checking"), uploading: qsTr("Seeding"), stalledUP: qsTr("Seeding"),
              queuedUP: qsTr("Queued"), forcedUP: qsTr("Seeding (forced)"),
              pausedDL: qsTr("Paused"), pausedUP: qsTr("Paused (done)"),
              stoppedDL: qsTr("Stopped"), stoppedUP: qsTr("Stopped (done)"),
              moving: qsTr("Moving"), error: qsTr("Error"), missingFiles: qsTr("Files missing") })[s] || s || ""
}

function line(t) {
    var parts = [stateLabel(t.state)]
    if (t.progress < 1 && t.size > 0)
        parts.push(qsTr("%1 of %2").arg(Format.bytes(t.size - (t.amount_left || 0))).arg(Format.bytes(t.size)))
    else if (t.size > 0) parts.push(Format.bytes(t.size))
    if (t.dlspeed > 0) parts.push("↓ " + Format.speed(t.dlspeed))
    if (t.upspeed > 0) parts.push("↑ " + Format.speed(t.upspeed))
    if (t.progress < 1 && t.eta > 0 && t.eta < 8640000) parts.push(Format.duration(t.eta))
    return parts.join(" · ")
}

function detailLine(t) {
    if (t.message) return t.message       // Transmission / Deluge: what went wrong (an errored torrent)
    var parts = [qsTr("ratio %1").arg((t.ratio || 0).toFixed(2)),
                 Format.seedsPeers(t.num_seeds || 0, t.num_leechs || 0)]
    if (t.category) parts.push(t.category)
    return parts.join(" · ")
}

// Header line: "↓ 3.0 MB/s · ↑ 166 KB/s · limit 1.0 MB/s · alternative speed"
function transferLine(tr, alt) {
    if (!tr) return ""
    var parts = ["↓ " + Format.speed(tr.dl_info_speed), "↑ " + Format.speed(tr.up_info_speed)]
    if (tr.dl_rate_limit > 0) parts.push(qsTr("limit %1").arg(Format.speed(tr.dl_rate_limit)))
    if (alt) parts.push(qsTr("alternative speed"))
    return parts.join(" · ")
}
