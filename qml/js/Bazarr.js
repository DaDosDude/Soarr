.pragma library

// Bazarr (/api, header X-API-KEY): subtitles wanted for episodes and movies, searches, history, providers, health.
// Shapes from Bazarr's own API code (1.6): lists answer {data: […], total}. Callbacks: function(ok, status, data, error)
// unless noted.

var PAGE = 50

function get(api, svc, path, cb, timeoutMs) { api.call(svc, "GET", "/api" + path, null, cb, timeoutMs || 20000) }
function odd() { return qsTr("Unexpected answer (is this address the service's own?)") }

// kind: "episodes" | "movies". cb(ok, records, total, error)
function wanted(api, svc, kind, page, cb) {
    get(api, svc, "/" + kind + "/wanted?start=" + ((page - 1) * PAGE) + "&length=" + PAGE, function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err)
        if (!d || !Array.isArray(d.data)) return cb(false, [], 0, odd())
        cb(true, d.data, d.total || 0, "")
    })
}

function history(api, svc, kind, page, cb) {
    get(api, svc, "/" + kind + "/history?start=" + ((page - 1) * PAGE) + "&length=" + PAGE, function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err)
        if (!d || !Array.isArray(d.data)) return cb(false, [], 0, odd())
        cb(true, d.data, d.total || 0, "")
    })
}

// Search the missing subtitles of one series or movie
function searchItem(api, svc, kind, r, cb) {
    var q = kind === "episodes" ? "/series?seriesid=" + r.sonarrSeriesId : "/movies?radarrid=" + r.radarrId
    api.call(svc, "PATCH", "/api" + q + "&action=search-missing", null, cb, 60000)
}

// Search everything wanted (series and movies): both tasks, one answer
function searchAllWanted(api, svc, cb) {
    var left = 2, error = ""
    function done(ok, st, d, err) { if (!ok) error = error || err; if (--left === 0) cb(!error, 0, null, error) }
    api.call(svc, "PATCH", "/api/series?action=search-wanted", null, done, 60000)
    api.call(svc, "PATCH", "/api/movies?action=search-wanted", null, done, 60000)
}

// Providers: [{name, status, retry}]
function providers(api, svc, cb) {
    get(api, svc, "/providers", function(ok, st, d, err) {
        if (!ok) return cb(ok, st, d, err)
        if (!d || !Array.isArray(d.data)) return cb(false, st, null, odd())
        cb(true, st, d.data, "")
    })
}

function resetProviders(api, svc, cb) { api.call(svc, "POST", "/api/providers?action=reset", null, cb) }

// Health: [{object, issue}]
function health(api, svc, cb) {
    get(api, svc, "/system/health", function(ok, st, d, err) {
        if (!ok) return cb(ok, st, d, err)
        cb(true, st, (d && Array.isArray(d.data)) ? d.data : [], "")
    })
}

function badges(api, svc, cb) { get(api, svc, "/badges", cb) }

// "English, Dutch (forced)"
function languages(list) {
    return (list || []).map(function(l) {
        return (l.name || l.code2 || "") + (l.forced ? " " + qsTr("(forced)") : "") + (l.hi ? " " + qsTr("(HI)") : "")
    }).join(", ")
}

// History action codes, as Bazarr's web interface names them (HistoryIcon.tsx)
function actionLabel(a) {
    return [qsTr("Deleted"), qsTr("Downloaded"), qsTr("Manually downloaded"), qsTr("Upgraded"), qsTr("Uploaded"),
            qsTr("Synced"), qsTr("Translated"), qsTr("Extracted")][a] || ""
}

// Bazarr's timestamps are text ("2 days ago" / a date): shown as they come
