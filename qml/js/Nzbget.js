.pragma library
.import "Format.js" as Format

// NZBGet JSON-RPC (v18+ signatures; Dos runs v24). Api.call sends {method, params} to /jsonrpc
// and hands the `result` to the callback; an RPC error becomes ok = false.

function rpc(api, svc, method, params, cb, timeoutMs) {
    api.call(svc, "POST", "", { method: method, params: params || [] }, cb, timeoutMs || 20000)
}

// --- reads
function status(api, svc, cb) { rpc(api, svc, "status", [], cb) }
function groups(api, svc, cb) { rpc(api, svc, "listgroups", [0], cb) }
// The full history comes at once; it can be long, so the page loads it once (and on pull-down).
function history(api, svc, cb) { rpc(api, svc, "history", [false], cb, 60000) }

// --- actions
function pauseAll(api, svc, cb) { rpc(api, svc, "pausedownload", [], cb) }
function resumeAll(api, svc, cb) { rpc(api, svc, "resumedownload", [], cb) }
// limitBps: bytes/s, 0 = unlimited (rate() takes KB/s)
function setLimit(api, svc, limitBps, cb) { rpc(api, svc, "rate", [Math.round((limitBps || 0) / 1024)], cb) }
// editqueue answers true or false: false means NZBGet refused (no error text of its own), which is an error here
function edit(api, svc, command, ids, cb) {
    rpc(api, svc, "editqueue", [command, "", ids], function(ok, st, d, err) {
        if (ok && d === false) return cb(false, st, d, qsTr("NZBGet refused this"))
        cb(ok, st, d, err)
    })
}
function pause(api, svc, id, cb) { edit(api, svc, "GroupPause", [id], cb) }
function resume(api, svc, id, cb) { edit(api, svc, "GroupResume", [id], cb) }
function moveTop(api, svc, id, cb) { edit(api, svc, "GroupMoveTop", [id], cb) }
// Post-processing states (unpacking, repair, scripts): such a download is a post-job. NZBGet answers GroupDelete
// for it with true but leaves it running; PostDelete cancels it (checked on NZBGet 26.3).
var PP_STATES = ["PP_QUEUED", "LOADING_PARS", "VERIFYING_SOURCES", "REPAIRING", "VERIFYING_REPAIRED", "RENAMING",
                 "UNPACKING", "MOVING", "EXECUTING_SCRIPT", "PP_FINISHED"]
function inPostProcessing(group) { return !!group && PP_STATES.indexOf(group.Status) >= 0 }

// To history as deleted. Looks up the download's state first (a failed lookup is an error: guessing could report
// "Deleted" for a post-job that keeps running). Post-processing: PostDelete, else GroupDelete; whichever NZBGet
// refuses (the state can change in between: a post-job just finished, or just started), the other one after all.
function remove(api, svc, id, cb) {
    groups(api, svc, function(ok, st, d, err) {
        if (!ok) return cb(false, st, d, err)
        var g = Array.isArray(d) ? d.filter(function(x) { return x.NZBID === id })[0] : null
        var first = inPostProcessing(g) ? "PostDelete" : "GroupDelete"
        var second = first === "PostDelete" ? "GroupDelete" : "PostDelete"
        edit(api, svc, first, [id], function(ok2, st2, d2, err2) {
            if (ok2 || d2 !== false) return cb(ok2, st2, d2, err2)
            edit(api, svc, second, [id], cb)
        })
    })
}

function redownload(api, svc, id, cb) { edit(api, svc, "HistoryRedownload", [id], cb) }
function retryFailed(api, svc, id, cb) { edit(api, svc, "HistoryRetryFailed", [id], cb) }
function removeHistory(api, svc, id, cb) { edit(api, svc, "HistoryDelete", [id], cb) }

// NZB files: { name, path } or { name, zdata } (Qbit.sortLinks). ApiClient puts the content (base64) in place
// of {__upload}. append returns the new NZBID; 0 or less means NZBGet refused the file.
function append(api, svc, file, category, paused, cb) {
    var upload = { __upload: { name: file.name, path: file.path || "", zdata: file.zdata || "" } }
    rpc(api, svc, "append", [file.name, upload, category || "", 0, false, !!paused, "", 0, "SCORE", []],
        function(ok, st, d, err) {
            if (ok && !(Number(d) > 0)) return cb(false, st, d, qsTr("NZBGet could not add %1").arg(file.name))
            cb(ok, st, d, err)
        }, 120000)
}

// An NZB by link (NZBGet downloads it itself): name is shown in the queue
function appendUrl(api, svc, url, name, category, cb) {
    rpc(api, svc, "append", [String(name || "download") + ".nzb", url, category || "", 0, false, false, "", 0, "SCORE", []],
        function(ok, st, d, err) {
            if (ok && !(Number(d) > 0)) return cb(false, st, d, qsTr("NZBGet could not add %1").arg(name))
            cb(ok, st, d, err)
        }, 60000)
}

// Category names from the server config (Category1.Name, Category2.Name, … in that order)
function categories(api, svc, cb) {
    rpc(api, svc, "config", [], function(ok, st, d, err) {
        if (!ok) return cb(false, st, [], err)
        var found = []
        ;(d || []).forEach(function(o) {
            var m = /^Category(\d+)\.Name$/i.exec(o.Name || "")
            if (m && o.Value) found.push({ n: Number(m[1]), name: o.Value })
        })
        found.sort(function(a, b) { return a.n - b.n })
        cb(true, st, found.map(function(c) { return c.name }))
    })
}

// --- presentation
var MB = 1048576

function size(g) { return (g.FileSizeMB || 0) * MB }
function left(g) { return (g.RemainingSizeMB || 0) * MB }
function progress(g) { return g.FileSizeMB > 0 ? 1 - (g.RemainingSizeMB || 0) / g.FileSizeMB : 0 }
function isPaused(g) { return g.Status === "PAUSED" }

function stateLabel(s) {
    return ({ QUEUED: qsTr("Queued"), PAUSED: qsTr("Paused"), DOWNLOADING: qsTr("Downloading"),
              FETCHING: qsTr("Fetching"), PP_QUEUED: qsTr("Waiting for post-processing"),
              LOADING_PARS: qsTr("Loading pars"), VERIFYING_SOURCES: qsTr("Verifying"),
              REPAIRING: qsTr("Repairing"), VERIFYING_REPAIRED: qsTr("Verifying"), RENAMING: qsTr("Renaming"),
              UNPACKING: qsTr("Unpacking"), MOVING: qsTr("Moving"), EXECUTING_SCRIPT: qsTr("Running script"),
              PP_FINISHED: qsTr("Finished") })[s] || s || ""
}

// Seconds until each group is done when downloading in queue order at `rate` (bytes/s).
// Paused groups are skipped. {NZBID: seconds}; empty when paused or idle.
function etas(list, rate, allPaused) {
    var out = {}
    if (allPaused || !(rate > 0)) return out
    var acc = 0
    list.forEach(function(g) {
        if (isPaused(g) || !(g.RemainingSizeMB > 0)) return
        acc += left(g)
        out[g.NZBID] = acc / rate
    })
    return out
}

function line(g, eta) {
    var parts = [stateLabel(g.Status)]
    var total = size(g)
    if (total > 0) parts.push(g.RemainingSizeMB > 0 && g.RemainingSizeMB < g.FileSizeMB
                              ? qsTr("%1 of %2").arg(Format.bytes(total - left(g))).arg(Format.bytes(total))
                              : Format.bytes(total))
    if (eta > 0) parts.push(Format.duration(eta))
    if (g.Category) parts.push(g.Category)
    if (g.Health !== undefined && g.Health < 1000) parts.push(qsTr("health %1%").arg((g.Health / 10).toFixed(1)))
    return parts.join(" · ")
}

// Header line: "5.0 MB/s · 3.4 GB left · 12 min", "Paused · 3.4 GB left", "Idle"
function statusLine(st) {
    if (!st) return ""
    var parts = []
    var leftB = (st.RemainingSizeMB || 0) * MB
    if (st.DownloadPaused) parts.push(qsTr("Paused"))
    else parts.push(st.DownloadRate > 0 ? Format.speed(st.DownloadRate) : qsTr("Idle"))
    if (leftB > 0) parts.push(qsTr("%1 left").arg(Format.bytes(leftB)))
    if (!st.DownloadPaused && st.DownloadRate > 0 && leftB > 0) parts.push(Format.duration(leftB / st.DownloadRate))
    if (st.DownloadLimit > 0) parts.push(qsTr("limit %1").arg(Format.speed(st.DownloadLimit)))
    return parts.join(" · ")
}

// History "SUCCESS/ALL" → {kind: success|failure|warning|deleted, text}
function historyStatus(h) {
    var s = String(h.Status || "")
    var main = s.split("/")[0], sub = s.split("/")[1] || ""
    var kind = ({ SUCCESS: "success", FAILURE: "failure", WARNING: "warning", DELETED: "deleted" })[main] || "warning"
    var text = ({ success: qsTr("Completed"), failure: qsTr("Failed"), warning: qsTr("Warning"),
                  deleted: qsTr("Deleted") })[kind]
    if (sub && sub !== "ALL" && sub !== "GOOD") text += " (" + sub.toLowerCase() + ")"
    return { kind: kind, text: text }
}

// Details of one download (queue or history): its files and its own log (what went wrong in post-processing):
// cb(ok, {files: [{name, size, progress}], log: [{kind (INFO/WARNING/ERROR/DETAIL), time (s), text}]}, error)
function details(api, svc, id, cb) {
    var out = { files: [], log: [] }, left = 2, failed = ""
    function done() { if (--left === 0) cb(!failed || out.log.length > 0, out, failed) }
    rpc(api, svc, "listfiles", [0, 0, Number(id)], function(ok, st, d, err) {
        if (ok && Array.isArray(d))
            out.files = d.map(function(f) {
                var size = (f.FileSizeMB || 0) * MB, left = (f.RemainingSizeMB || 0) * MB
                return { name: f.Filename || "", size: size, progress: size > 0 ? 1 - left / size : 0 }
            })
        else if (!ok) failed = failed || err
        done()
    })
    rpc(api, svc, "loadlog", [Number(id), 0, 200], function(ok, st, d, err) {
        if (ok && Array.isArray(d)) out.log = d.map(function(m) { return { kind: m.Kind || "", time: m.Time || 0, text: m.Text || "" } })
        else if (!ok) failed = failed || err
        done()
    })
}
