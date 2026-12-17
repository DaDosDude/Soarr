.pragma library

// Seerr (Overseerr / Jellyseerr; merged as Seerr): requests from the people who use the media server.
// API /api/v1, key in X-Api-Key (Settings → General in Seerr). Checked against Seerr 3.5.2 (Docker, connected to a
// Jellyfin test server, 2026-12-17).
// A request carries no title, only the TMDB id: titles come from Seerr's own /movie/{id} and /tv/{id} (Seerr looks
// them up itself), remembered per id. No posters: those would come straight from TMDB's image server.

var API = "/api/v1"
var PAGE = 20

function get(api, svc, path, cb, timeoutMs) { api.call(svc, "GET", API + path, null, cb, timeoutMs || 30000) }
function odd() { return qsTr("Unexpected answer (is this address the service's own?)") }

// "Seerr 3.5.2"
function version(api, svc, cb) {
    get(api, svc, "/status", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !d.version) return cb(false, st, null, qsTr("Unexpected response — wrong URL?"))
        cb(true, st, "Seerr " + d.version, "")
    })
}

// {total, movie, tv, pending, approved, declined, processing, available}
function counts(api, svc, cb) {
    get(api, svc, "/request/count", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || typeof d !== "object") return cb(false, st, null, odd())
        cb(true, st, d, "")
    })
}

// filter: all | pending | approved | processing | available | declined (Seerr's names). cb(ok, requests, total, error)
var FILTERS = ["pending", "approved", "processing", "available", "declined", "all"]
function filterLabels() {
    return { pending: qsTr("Pending"), approved: qsTr("Approved"), processing: qsTr("Processing"),
             available: qsTr("Available"), declined: qsTr("Declined"), all: qsTr("All") }
}
function requests(api, svc, filter, page, cb) {
    get(api, svc, "/request?take=" + PAGE + "&skip=" + ((page - 1) * PAGE) + "&filter=" + encodeURIComponent(filter || "all")
                  + "&sort=added", function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err)
        if (!d || !Array.isArray(d.results)) return cb(false, [], 0, odd())
        cb(true, d.results, (d.pageInfo && d.pageInfo.results) || d.results.length, "")
    })
}

// Titles by TMDB id ("movie:438631" → {title, year}), asked of Seerr once per id
var titles = {}
function title(api, svc, r, cb) {
    var m = r.media || {}
    var key = svc.id + ":" + (r.type || m.mediaType) + ":" + m.tmdbId
    if (titles[key]) return cb(titles[key])
    var path = (r.type === "tv" || m.mediaType === "tv" ? "/tv/" : "/movie/") + m.tmdbId
    get(api, svc, path, function(ok, st, d) {
        if (!ok || !d) return cb(null)
        var date = String(d.releaseDate || d.firstAirDate || "")
        titles[key] = { title: d.title || d.name || "", year: date.substring(0, 4) }
        cb(titles[key])
    })
}

function approve(api, svc, id, cb) { api.call(svc, "POST", API + "/request/" + id + "/approve", {}, cb) }
function decline(api, svc, id, cb) { api.call(svc, "POST", API + "/request/" + id + "/decline", {}, cb) }
function remove(api, svc, id, cb) { api.call(svc, "DELETE", API + "/request/" + id, null, cb) }

// Request a title (Discover): kind "movies" | "series" (all seasons)
function requestTitle(api, svc, kind, tmdbId, cb) {
    var body = kind === "series" ? { mediaType: "tv", mediaId: Number(tmdbId), seasons: "all" }
                                 : { mediaType: "movie", mediaId: Number(tmdbId) }
    api.call(svc, "POST", API + "/request", body, cb, 60000)
}

// Request status: 1 pending, 2 approved, 3 declined, 4 failed, 5 completed; media status: 1 unknown, 2 pending,
// 3 processing, 4 partially available, 5 available, 6 deleted
function statusLabel(r) {
    var m = (r && r.media) || {}
    if (r.status === 3) return qsTr("Declined")
    if (r.status === 4) return qsTr("Failed")
    if (r.status === 1) return qsTr("Pending approval")
    if (m.status === 5) return qsTr("Available")
    if (m.status === 4) return qsTr("Partly available")
    if (m.status === 3 || r.status === 2) return qsTr("Approved, processing")
    return qsTr("Approved")
}
function statusBad(r) { return r && (r.status === 3 || r.status === 4) }

// "Series · seasons 1, 2 · family · 3 days ago"
function line(r, when) {
    var parts = [r.type === "tv" ? qsTr("Series") : qsTr("Movie")]
    if (r.type === "tv" && r.seasons && r.seasons.length)
        parts.push(r.seasons.length === 1 ? qsTr("season %1").arg(r.seasons[0].seasonNumber)
                                          : qsTr("seasons %1").arg(r.seasons.map(function(s) { return s.seasonNumber }).join(", ")))
    var who = r.requestedBy && (r.requestedBy.displayName || r.requestedBy.jellyfinUsername || r.requestedBy.plexUsername || r.requestedBy.username)
    if (who) parts.push(who)
    if (when) parts.push(when)
    return parts.join(" · ")
}
