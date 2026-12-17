.pragma library
.import "Format.js" as Format

// SABnzbd API (checked against 5.1). Api.call takes the query string (mode=…); ApiClient adds apikey and
// output=json and turns {status: false, error} into ok = false. Numbers come as strings ("12.34").

function get(api, svc, query, cb, timeoutMs) { api.call(svc, "GET", query, null, cb, timeoutMs || 20000) }
function enc(v) { return encodeURIComponent(v) }

// --- reads
function queue(api, svc, cb) {
    get(api, svc, "mode=queue&start=0&limit=500", function(ok, st, d, err) { cb(ok, st, ok ? d.queue : null, err) })
}
function history(api, svc, cb) {
    get(api, svc, "mode=history&start=0&limit=200", function(ok, st, d, err) {
        cb(ok, st, ok ? ((d.history && d.history.slots) || []) : [], err)
    }, 60000)
}
// Category names; "*" is SABnzbd's "default" and stays out
function categories(api, svc, cb) {
    get(api, svc, "mode=get_cats", function(ok, st, d, err) {
        cb(ok, st, ok ? (d.categories || []).filter(function(c) { return c && c !== "*" }) : [], err)
    })
}

// --- actions
function pauseAll(api, svc, cb) { get(api, svc, "mode=pause", cb) }
function resumeAll(api, svc, cb) { get(api, svc, "mode=resume", cb) }
function pause(api, svc, id, cb) { get(api, svc, "mode=queue&name=pause&value=" + enc(id), cb) }
function resume(api, svc, id, cb) { get(api, svc, "mode=queue&name=resume&value=" + enc(id), cb) }
function moveTop(api, svc, id, cb) { get(api, svc, "mode=switch&value=" + enc(id) + "&value2=0", cb) }
// Leaves the queue without a history entry; files downloaded so far go too
function remove(api, svc, id, cb) { get(api, svc, "mode=queue&name=delete&del_files=1&value=" + enc(id), cb) }
// limitBps: bytes/s, 0 = no limit (SABnzbd takes "500K"; 0 clears it)
function setLimit(api, svc, limitBps, cb) {
    var kb = Math.round((limitBps || 0) / 1024)
    get(api, svc, "mode=config&name=speedlimit&value=" + (kb > 0 ? kb + "K" : "0"), cb)
}
function retry(api, svc, id, cb) { get(api, svc, "mode=retry&value=" + enc(id), cb) }
function removeHistory(api, svc, id, cb) { get(api, svc, "mode=history&name=delete&value=" + enc(id), cb) }

// NZB file { name, path } or { name, zdata } (Qbit.sortLinks) as mode=addfile. A refused file comes back as
// {status: false, nzo_ids: []} without an error text.
function append(api, svc, file, category, paused, cb) {
    var q = "mode=addfile&priority=" + (paused ? "-2" : "-100")
    if (category) q += "&cat=" + enc(category)
    api.call(svc, "POST", q, { __multipart: true, name: [{ name: file.name, path: file.path || "", zdata: file.zdata || "" }] },
        function(ok, st, d, err) {
            var refused = d && d.nzo_ids !== undefined && !d.nzo_ids.length
            if (refused) return cb(false, st, d, qsTr("SABnzbd could not add %1").arg(file.name))
            if (!ok) return cb(false, st, d, err)
            cb(true, st, d, "")
        }, 120000)
}

// An NZB by link (SABnzbd downloads it itself)
function addUrl(api, svc, url, name, category, cb) {
    var q = "mode=addurl&name=" + enc(url) + (name ? "&nzbname=" + enc(name) : "") + (category ? "&cat=" + enc(category) : "")
    get(api, svc, q, function(ok, st, d, err) {
        if (ok && d && d.status === false) return cb(false, st, d, d.error || qsTr("SABnzbd could not add %1").arg(name))
        cb(ok, st, d, err)
    }, 60000)
}

// Details of a queued download: its files (mode=get_files); of a history item: its stage log (in the slot already):
// cb(ok, {files: [{name, size, progress}], log: [{kind, time, text}]}, error)
function details(api, svc, id, historySlot, cb) {
    if (historySlot) {
        var log = []
        ;(historySlot.stage_log || []).forEach(function(stage) {
            ;(stage.actions || []).forEach(function(a) {
                log.push({ kind: /fail|error|missing|repair/i.test(a) ? "ERROR" : "INFO", time: 0, text: stage.name + ": " + a })
            })
        })
        if (historySlot.fail_message) log.push({ kind: "ERROR", time: 0, text: historySlot.fail_message })
        return cb(true, { files: [], log: log }, "")
    }
    get(api, svc, "mode=get_files&value=" + enc(id), function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        cb(true, { files: ((d && d.files) || []).map(function(f) {
            var size = parseFloat(f.mb || 0) * 1048576, left = parseFloat(f.mbleft || 0) * 1048576
            return { name: f.filename || "", size: size, progress: size > 0 ? 1 - left / size : 0 }
        }), log: [] }, "")
    })
}

// --- presentation
var MB = 1048576

function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n }
function size(s) { return num(s.mb) * MB }
function left(s) { return num(s.mbleft) * MB }
function progress(s) { return num(s.percentage) / 100 }
function isPaused(s) { return s.status === "Paused" }
function speed(q) { return num(q && q.kbpersec) * 1024 }
function limit(q) { return num(q && q.speedlimit_abs) }

// "1:02:03" or "2:01:02:03" (days first) → seconds
function seconds(t) {
    var p = String(t || "").split(":").map(function(x) { return Number(x) || 0 })
    if (p.length === 4) return ((p[0] * 24 + p[1]) * 60 + p[2]) * 60 + p[3]
    if (p.length === 3) return (p[0] * 60 + p[1]) * 60 + p[2]
    return 0
}

function stateLabel(s) {
    return ({ Downloading: qsTr("Downloading"), Queued: qsTr("Queued"), Paused: qsTr("Paused"),
              Fetching: qsTr("Fetching"), Grabbing: qsTr("Grabbing"), Propagating: qsTr("Waiting"),
              Checking: qsTr("Checking"), Verifying: qsTr("Verifying"), Repairing: qsTr("Repairing"),
              Extracting: qsTr("Unpacking"), Moving: qsTr("Moving"), Running: qsTr("Running script"),
              Completed: qsTr("Completed"), Failed: qsTr("Failed") })[s] || s || ""
}

function line(s, queuePaused) {
    var parts = [stateLabel(s.status)]
    var total = size(s)
    if (total > 0) parts.push(left(s) > 0 && left(s) < total
                              ? qsTr("%1 of %2").arg(Format.bytes(total - left(s))).arg(Format.bytes(total))
                              : Format.bytes(total))
    var t = seconds(s.timeleft)
    if (t > 0 && !queuePaused && !isPaused(s)) parts.push(Format.duration(t))
    if (s.cat && s.cat !== "*") parts.push(s.cat)
    return parts.join(" · ")
}

// Header line: "5.0 MB/s · 3.4 GB left · 12 min", "Paused · 3.4 GB left", "Idle"
function statusLine(q) {
    if (!q) return ""
    var parts = []
    var leftB = num(q.mbleft) * MB
    if (q.paused) parts.push(qsTr("Paused"))
    else parts.push(speed(q) > 0 ? Format.speed(speed(q)) : qsTr("Idle"))
    if (leftB > 0) parts.push(qsTr("%1 left").arg(Format.bytes(leftB)))
    var t = seconds(q.timeleft)
    if (!q.paused && speed(q) > 0 && t > 0) parts.push(Format.duration(t))
    if (limit(q) > 0) parts.push(qsTr("limit %1").arg(Format.speed(limit(q))))
    return parts.join(" · ")
}

// History status → {kind: success|failure|busy, text}
function historyStatus(h) {
    var s = h.status || ""
    var kind = s === "Completed" ? "success" : s === "Failed" ? "failure" : "busy"
    return { kind: kind, text: stateLabel(s) }
}
