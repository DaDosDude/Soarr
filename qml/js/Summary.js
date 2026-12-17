.pragma library
.import "Arr.js" as Arr

// "Since you last looked": what the *arrs did since a moment, from their own history (GET …/history/since?date=),
// so nothing is missed while the phone was offline or away. No background checking: asked when Soarr opens and
// while the cover shows.
//  Imported: each episode, movie, album or book once (Lidarr logs every track, Chaptarr every file).
//  Failed: failures not resolved since; a failed download that was imported later (the *arr grabbed another
// release by itself, which is common) doesn't count.

var IMPORTED = ["downloadFolderImported", "trackFileImported", "downloadImported", "bookFileImported"]
var FAILED = ["downloadFailed", "albumImportIncomplete", "bookImportIncomplete", "importFailed"]

// What a record is about: an episode (Sonarr, Whisparr v2), album (Lidarr), book (Chaptarr) or movie
function itemId(svc, r) {
    return Arr.isSonarr(svc) ? r.episodeId : Arr.isLidarr(svc) ? r.albumId : Arr.isChaptarr(svc) ? r.bookId : r.movieId
}

// Adds one *arr's records (any order) to the counters: imported/failed are sets "<service id>:<item id>"
function count(svc, records, imported, failed) {
    var recs = records.slice(0).sort(function(a, b) { return String(a.date) < String(b.date) ? -1 : String(a.date) > String(b.date) ? 1 : 0 })
    recs.forEach(function(r) {
        var id = itemId(svc, r)
        if (id === undefined || id === null) return
        var key = svc.id + ":" + id
        if (IMPORTED.indexOf(r.eventType) >= 0) { imported[key] = true; delete failed[key] }
        else if (FAILED.indexOf(r.eventType) >= 0) failed[key] = true
    })
}

// cb({imported, failed, answered (how many *arrs answered), asked})
function load(api, services, sinceMs, cb) {
    var arrs = (services || []).filter(function(s) { return Arr.isArr(s) })
    var imported = {}, failed = {}, left = arrs.length, answered = 0
    if (!left) return cb({ imported: 0, failed: 0, answered: 0, asked: 0 })
    var date = new Date(sinceMs).toISOString()
    arrs.forEach(function(svc) {
        api.call(svc, "GET", Arr.base(svc) + "/history/since" + Arr.qs({ date: date }), null, function(ok, st, d) {
            if (ok && Array.isArray(d)) {
                answered++
                try { count(svc, d, imported, failed) } catch (e) { console.warn("Soarr: summary of", svc.type, e) }
            }
            if (--left === 0)
                cb({ imported: Object.keys(imported).length, failed: Object.keys(failed).length,
                     answered: answered, asked: arrs.length })
        }, 30000)
    })
}

// "3 imported · 1 failed" ("" when nothing happened)
function short(s) {
    if (!s) return ""
    var parts = []
    if (s.imported > 0) parts.push(qsTr("%n imported", "", s.imported))
    if (s.failed > 0) parts.push(qsTr("%n failed", "", s.failed))
    return parts.join(" · ")
}

// "since 14:05" (today), "since yesterday", "since Monday" (this week), "since 3 Dec"
function sinceText(sinceMs, nowMs) {
    var d = new Date(sinceMs), n = new Date(nowMs || Date.now())
    var day = function(x) { return new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime() }
    var days = Math.round((day(n) - day(d)) / 86400000)
    if (days <= 0) return qsTr("since %1").arg(Qt.formatTime(d, "HH:mm"))
    if (days === 1) return qsTr("since yesterday")
    if (days < 7) return qsTr("since %1").arg(Qt.formatDate(d, "dddd"))
    return qsTr("since %1").arg(Qt.formatDate(d, "d MMM"))
}

// "3 imported · 1 failed since yesterday" ("" when nothing happened)
function sentence(s, sinceMs, nowMs) {
    var text = short(s)
    return text ? text + " " + sinceText(sinceMs, nowMs) : ""
}
