.pragma library
.import "Format.js" as Format
.import "Nzbget.js" as Nzbget
.import "Sab.js" as Sab
.import "Qbit.js" as Qbit
.import "Torrent.js" as Torrent

// The downloads screen: what every downloader (NZBGet, SABnzbd, qBittorrent, Transmission, Deluge, rTorrent) is busy with,
// in one list. Torrent clients (Torrent.js): only torrents that aren't finished (seeding and completed ones stay on
// their own page).
// Item: {rid ("<service id>/<id>"), sid, id, type, name, progress (0..1), line, paused}

var TYPES = ["nzbget", "sabnzbd", "qbittorrent", "transmission", "deluge", "rtorrent"]
function isDownloader(svc) { return TYPES.indexOf(svc.type) >= 0 }

function item(svc, id, name, progress, line, paused) {
    return { rid: svc.id + "/" + id, sid: svc.id, id: id, type: svc.type, name: name || "", progress: progress || 0,
             line: line, paused: !!paused }
}

// One downloader. v5: says "Stop"/"Start" (Torrent.wording).
// cb(ok, {items, status (header line), paused (all paused)}, error)
// Always answers exactly once: an answer of the wrong shape (a proxy's login page, HTTP 200) is reported, not a
// silent throw that would leave this downloader "in flight" and never loaded again
function load(apiIn, svc, cbIn) {
    var answered = false
    var cb = function(ok, data, err) { if (answered) return; answered = true; cbIn(ok, data, err) }
    var odd = qsTr("Unexpected answer (is this address the service's own?)")
    var api = { call: function(s, m, path, body, handler, timeoutMs) {
        apiIn.call(s, m, path, body, function(ok, st, d, err) {
            if (ok && (d === null || typeof d !== "object") && svc.type !== "nzbget") return cb(false, null, odd)
            try { handler(ok, st, d, err) } catch (e) { console.warn("Soarr: downloads of", svc.type, e); cb(false, null, odd) }
        }, timeoutMs)
    } }
    if (svc.type === "nzbget") {
        var st = null, groups = null, failed = "", left = 2
        var done = function() {
            if (--left > 0) return
            if (failed) return cb(false, null, failed)
            if (!st || typeof st !== "object" || !Array.isArray(groups)) return cb(false, null, odd)
            var eta = Nzbget.etas(groups, st.DownloadRate, st.DownloadPaused)
            cb(true, { status: Nzbget.statusLine(st), paused: !!st.DownloadPaused,
                       items: groups.map(function(g) {
                           return item(svc, g.NZBID, g.NZBName, Nzbget.progress(g), Nzbget.line(g, eta[g.NZBID] || 0),
                                       Nzbget.isPaused(g))
                       }) }, "")
        }
        Nzbget.status(api, svc, function(ok, s, d, err) { if (ok) st = d; else failed = failed || err; done() })
        Nzbget.groups(api, svc, function(ok, s, d, err) { if (ok) groups = d || []; else failed = failed || err; done() })
    } else if (svc.type === "sabnzbd") {
        Sab.queue(api, svc, function(ok, s, q, err) {
            if (!ok) return cb(false, null, err)
            if (!q) return cb(false, null, odd)
            cb(true, { status: Sab.statusLine(q), paused: !!q.paused,
                       items: (q.slots || []).map(function(x) {
                           return item(svc, x.nzo_id, x.filename, Sab.progress(x), Sab.line(x, q.paused), Sab.isPaused(x))
                       }) }, "")
        })
    } else if (Torrent.isTorrent(svc.type)) {
        Torrent.torrents(api, svc, function(ok, s, list, err) {
            if (!ok) return cb(false, null, err)
            if (!Array.isArray(list)) return cb(false, null, odd)
            var busy = Qbit.sortList((list || []).filter(function(t) { return t.progress < 1 }), "added")
            var speed = 0
            ;(list || []).forEach(function(t) { speed += t.dlspeed || 0 })
            var stopped = busy.filter(function(t) { return Qbit.isStopped(t) }).length
            var errored = busy.filter(function(t) { return Qbit.has(Qbit.ERRORED, t.state) }).length
            cb(true, { status: busy.length ? qbitStatus(speed, busy.length - errored, stopped) : qsTr("Nothing downloading"),
                       paused: stopped > 0 && stopped + errored === busy.length,     // errored ones can't run anyway
                       items: busy.map(function(t) {
                           return item(svc, t.hash, t.name, t.progress, Qbit.line(t), Qbit.isStopped(t))
                       }) }, "")
        })
    } else cb(false, null, qsTr("Not a downloader"))
}

function qbitStatus(speed, count, stopped) {
    var parts = [speed > 0 ? "↓ " + Format.speed(speed) : qsTr("Idle")]
    parts.push(qsTr("%n downloading", "", count - stopped))
    if (stopped) parts.push(qsTr("%n stopped", "", stopped))
    return parts.join(" · ")
}

// --- Actions on one item; cb is an Api.call callback

function pause(api, svc, it, v5, cb) {
    if (svc.type === "nzbget") Nzbget.pause(api, svc, it.id, cb)
    else if (svc.type === "sabnzbd") Sab.pause(api, svc, it.id, cb)
    else Torrent.stop(api, svc, v5, [it.id], cb)
}

function resume(api, svc, it, v5, cb) {
    if (svc.type === "nzbget") Nzbget.resume(api, svc, it.id, cb)
    else if (svc.type === "sabnzbd") Sab.resume(api, svc, it.id, cb)
    else Torrent.start(api, svc, v5, [it.id], cb)
}

// An unfinished torrent goes with its data: half a download is of no use
function remove(api, svc, it, cb) {
    if (svc.type === "nzbget") Nzbget.remove(api, svc, it.id, cb)
    else if (svc.type === "sabnzbd") Sab.remove(api, svc, it.id, cb)
    else Torrent.remove(api, svc, [it.id], true, cb)
}

// Everything on one downloader. Torrent clients: only the unfinished torrents (ids), so seeding stays as it is.
function pauseAll(api, svc, ids, v5, cb) {
    if (svc.type === "nzbget") Nzbget.pauseAll(api, svc, cb)
    else if (svc.type === "sabnzbd") Sab.pauseAll(api, svc, cb)
    else if (ids.length) Torrent.stop(api, svc, v5, ids, cb)
    else cb(true, 200, null, "")
}

function resumeAll(api, svc, ids, v5, cb) {
    if (svc.type === "nzbget") Nzbget.resumeAll(api, svc, cb)
    else if (svc.type === "sabnzbd") Sab.resumeAll(api, svc, cb)
    else if (ids.length) Torrent.start(api, svc, v5, ids, cb)
    else cb(true, 200, null, "")
}

// --- All downloaders at once (the cover's pause/resume action)

// The state over every downloader: cb({sid: {ok, paused, ids}}, pausedOnly). pausedOnly: something is paused and
// nothing is running (then the action resumes; otherwise it pauses). Usenet: paused is the downloader's own
// pause, which also holds what is added later; torrents: all unfinished ones stopped.
function overview(api, list, cb) {
    var info = {}, left = list.length
    if (!left) return cb(info, false)
    list.forEach(function(s) {
        load(api, s, function(ok, d) {
            info[s.id] = ok ? { ok: true, paused: !!d.paused, ids: d.items.map(function(it) { return it.id }) }
                            : { ok: false, paused: false, ids: [] }
            if (--left > 0) return
            var anyPaused = false, anyRunning = false
            list.forEach(function(x) {
                var i = info[x.id]
                if (!i.ok) return
                if (i.paused) anyPaused = true
                else if (i.ids.length) anyRunning = true
            })
            cb(info, anyPaused && !anyRunning)
        })
    })
}

// Pause or resume everything (torrent clients: their unfinished torrents), with the state from overview().
// cb(failed: [error texts]) once every downloader answered.
function setAll(api, list, info, pausing, cb) {
    var todo = list.filter(function(s) { return info[s.id] && info[s.id].ok })
    var left = todo.length, failed = []
    if (!left) return cb(failed)
    function one(s, v5) {
        ;(pausing ? pauseAll : resumeAll)(api, s, info[s.id].ids, v5, function(ok, st, d, err) {
            if (!ok) failed.push(s.name + ": " + err)
            if (--left === 0) cb(failed)
        })
    }
    todo.forEach(function(s) {
        // qBittorrent: "stop" (v5) or "pause" (v4) by its WebAPI version; when that can't be read, v5 (as the
        // Downloads page does). The other torrent clients know their wording without asking.
        if (s.type === "qbittorrent" && info[s.id].ids.length)
            Qbit.webapiVersion(api, s, function(ok, st, d) { one(s, ok ? Qbit.isV5(d) : true) })
        else if (Torrent.isTorrent(s.type)) Torrent.wording(api, s, function(v5) { one(s, v5) })
        else one(s, true)
    })
}
