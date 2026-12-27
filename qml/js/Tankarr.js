.pragma library

// Tankarr (manga, manhwa, comics: "Sonarr for manga"). Its own API under /api with the key in X-Api-Key
// (ApiClient). A series is a "manga" with its books (volumes) or chapters ("units"); wanted lists what is missing
// per series. Covers: the address Tankarr gives (its metadata source, e.g. images.mangabaka.dev; Dos allowed them,
// 2026-12-27). Checked against Tankarr 0.24.3 on Dos's NAS.

var ODD = "Unexpected answer (is this address the service's own?)"

function get(api, svc, path, cb, timeoutMs) { api.call(svc, "GET", path, null, cb, timeoutMs || 30000) }
function send(api, svc, method, path, body, cb, timeoutMs) { api.call(svc, method, path, body || {}, cb, timeoutMs || 30000) }

// "Tankarr 0.24.3"
function version(api, svc, cb) {
    get(api, svc, "/api/system/status", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !d.version) return cb(false, st, null, qsTr(ODD))
        cb(true, st, "Tankarr " + d.version, "")
    })
}

// The library: [{id, title, year, authors, status, cover_url, monitored, monitor_mode, library_count {unit,
// downloaded_count, expected_count, missing_count}, ...}], by title
function library(api, svc, cb) {
    get(api, svc, "/api/manga", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr(ODD))
        d.sort(function(a, b) { return String(a.title).localeCompare(String(b.title)) })
        cb(true, st, d, "")
    }, 60000)
}

function series(api, svc, id, cb) {
    get(api, svc, "/api/manga/" + encodeURIComponent(id) + "?compact=true", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !d.id) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d, "")
    })
}

// Its books (volumes) or chapters as Tankarr plans them: {series_unit, expected_book_count, books: [{key, volume,
// status (missing, downloaded…), owned, monitored, ignored, volume_monitor_state, chapter_range {first, last},
// chapter_count, downloaded_chapter_count}]}
function units(api, svc, id, cb) {
    get(api, svc, "/api/manga/" + encodeURIComponent(id) + "/units", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !Array.isArray(d.books)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d, "")
    }, 60000)
}

// A volume: "monitored", "ignored" or "automatic" (as the series' monitoring decides)
function setVolume(api, svc, id, volume, state, cb) {
    send(api, svc, "PATCH", "/api/manga/" + encodeURIComponent(id) + "/volumes/" + encodeURIComponent(volume) + "/monitoring",
         { state: state }, cb)
}
function setChapter(api, svc, id, chapterId, monitored, cb) {
    send(api, svc, "PATCH", "/api/manga/" + encodeURIComponent(id) + "/chapters/" + encodeURIComponent(chapterId) + "/monitored",
         { monitored: !!monitored }, cb)
}
// Series monitoring: all, future, existing, none, on_completion
function setMonitoring(api, svc, id, mode, cb) {
    send(api, svc, "PATCH", "/api/manga/" + encodeURIComponent(id), { monitor_mode: mode }, cb)
}
function searchMissing(api, svc, id, cb) { send(api, svc, "POST", "/api/manga/" + encodeURIComponent(id) + "/search", {}, cb, 60000) }
function refresh(api, svc, id, cb) { send(api, svc, "POST", "/api/manga/" + encodeURIComponent(id) + "/refresh", {}, cb, 60000) }
function remove(api, svc, id, withFiles, cb) {
    api.call(svc, "DELETE", "/api/manga/" + encodeURIComponent(id) + "?delete_files=" + (withFiles ? "true" : "false"), null, cb, 60000)
}

// Wanted, per series: [{manga {id, title, cover_url}, chapters: [{id, volume, chapter, title, monitored, queue_status}],
// no_sources}], series with nothing missing left out
function wanted(api, svc, cb) {
    get(api, svc, "/api/wanted?compact=true", function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d.filter(function(w) { return w && w.manga && (w.chapters || []).length }), "")
    }, 60000)
}
function searchWanted(api, svc, cb) { send(api, svc, "POST", "/api/wanted/search", {}, cb, 60000) }

// Find a series to add (Tankarr asks its metadata catalogue): cb(ok, st, [{id ("mb:997"), provider, title, year,
// authors, status, cover_url, work_type, volume_count, chapter_count, in_library, library_manga_id,
// external_sources [{source, url}]}], error)
function find(api, svc, term, cb) {
    get(api, svc, "/api/search?q=" + encodeURIComponent(term), function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        var r = d && (Array.isArray(d.results) ? d.results : Array.isArray(d) ? d : null)
        if (!r) return cb(false, st, null, qsTr(ODD))
        cb(true, st, r, "")
    }, 120000)
}

// Add a series: monitor (all, future, existing, none, on_completion), unit (automatic, chapters, volumes)
function add(api, svc, result, monitor, unit, searchNow, cb) {
    send(api, svc, "POST", "/api/manga", { manga_id: result.id, provider: result.provider || "catalogue",
                                           language: result.language || "en", monitor_mode: monitor || "all",
                                           series_unit: unit || "automatic", search_now: searchNow !== false }, cb, 60000)
}

// The AniList id of a search result (from its sources: "https://anilist.co/manga/30042"), or ""
function anilistId(r) {
    var s = ((r && r.external_sources) || []).filter(function(x) { return x.source === "anilist" })[0]
    var m = s && /anilist\.co\/manga\/(\d+)/.exec(s.url || "")
    return m ? m[1] : ""
}

// The queue: jobs that are running or waiting, and torrents. cb(ok, st, {jobs, torrents}, error)
function queue(api, svc, cb) {
    var out = { jobs: [], torrents: [] }, left = 2, failed = ""
    function done() {
        if (--left > 0) return
        if (failed && !out.jobs.length && !out.torrents.length) return cb(false, 0, null, failed)
        cb(true, 200, out, "")
    }
    get(api, svc, "/api/jobs?limit=50", function(ok, st, d, err) {
        if (ok && Array.isArray(d)) out.jobs = d.filter(function(j) { return !/^(completed|done|succeeded|cancelled)$/i.test(j.status || "") })
        else if (!ok) failed = err
        done()
    })
    get(api, svc, "/api/torrents?limit=50", function(ok, st, d, err) {
        if (ok && Array.isArray(d)) out.torrents = d
        else if (!ok) failed = failed || err
        done()
    })
}

// A finished torrent into the library now (Tankarr also does it on its own, on its next check), or a failed one
// sent to qBittorrent again. Import can take a while: it unpacks and checks the files (a 34-volume pack took longer
// than 5 minutes on Dos's NAS; Tankarr goes on after the request timed out). english: the user confirms the pages are
// in English (Tankarr refuses scans its text recognition can't read: "confirm the language to import them").
function importTorrent(api, svc, id, english, cb) {
    send(api, svc, "POST", "/api/torrents/" + encodeURIComponent(id) + "/import", english ? { confirm_language: true } : {}, cb, 120000)
}
function needsLanguage(t) { return !!t && /confirm the language/i.test(t.message || "") }
function retryTorrent(api, svc, id, cb) { send(api, svc, "POST", "/api/torrents/" + encodeURIComponent(id) + "/retry", {}, cb, 60000) }
function canImport(t) { return !!t && (/^(completed|import_failed)$/.test(t.status || "") || needsLanguage(t)) }
function canRetry(t) { return t && /^(failed|import_failed|error)$/.test(t.status || "") }

// --- presentation

// "1984 · Akira Toriyama · 0 of 42 volumes"
function count(m) {
    var c = m.library_count || {}
    var unit = c.unit === "chapter" ? qsTr("chapters") : qsTr("volumes")
    if (c.expected_count) return qsTr("%1 of %2 %3").arg(c.downloaded_count || 0).arg(c.expected_count).arg(unit)
    if (c.downloaded_count) return qsTr("%1 %2").arg(c.downloaded_count).arg(unit)
    return ""
}
function seriesLine(m) {
    return [m.year || m.publication_year || "", (m.authors || []).slice(0, 2).join(", "), count(m)]
        .filter(function(x) { return !!x }).join(" · ")
}
function statusLabel(s) {
    return { ended: qsTr("Ended"), continuing: qsTr("Continuing"), ongoing: qsTr("Continuing"), hiatus: qsTr("On hiatus"),
             cancelled: qsTr("Cancelled"), missing: qsTr("Missing"), downloaded: qsTr("Downloaded"),
             complete: qsTr("Complete"), queued: qsTr("Queued"), downloading: qsTr("Downloading"),
             completed: qsTr("Ready to import"), imported: qsTr("Imported"), importing: qsTr("Importing"),
             failed: qsTr("Failed"), import_failed: qsTr("Import failed"), checking: qsTr("Checking") }[String(s || "").toLowerCase()] || s || ""
}
function monitorLabel(m) {
    return { all: qsTr("All"), future: qsTr("Future only"), existing: qsTr("Existing only"), none: qsTr("None"),
             on_completion: qsTr("When complete") }[m] || m || ""
}
var MONITOR_MODES = ["all", "future", "existing", "on_completion", "none"]
var UNITS = ["automatic", "volumes", "chapters"]
function unitLabel(u) { return { automatic: qsTr("Automatic"), volumes: qsTr("Volumes"), chapters: qsTr("Chapters") }[u] || u }

// A book's line: "Ch. 1–5 · Missing" / "Downloaded"
function bookLine(b) {
    var r = b.chapter_range && b.chapter_range.first ? qsTr("Ch. %1–%2").arg(b.chapter_range.first).arg(b.chapter_range.last || "?") : ""
    var state = b.ignored ? qsTr("Ignored") : b.owned ? qsTr("Downloaded") : statusLabel(b.status)
    return [r, state].filter(function(x) { return !!x }).join(" · ")
}

// A wanted entry's name: "Volume 3" / "Chapter 12"
function unitName(c) {
    if (c.volume && !c.chapter) return qsTr("Volume %1").arg(c.volume)
    if (c.chapter) return qsTr("Chapter %1").arg(c.chapter) + (c.volume ? " (" + qsTr("vol. %1").arg(c.volume) + ")" : "")
    return c.title || ""
}

// The overview's line: "3 series · 76 missing"
function summary(api, svc, cb) {
    library(api, svc, function(ok, st, list, err) {
        if (!ok) return cb(false, err)
        var missing = 0
        list.forEach(function(m) { missing += (m.library_count && m.library_count.missing_count) || 0 })
        var n = list.length === 1 ? qsTr("1 series") : qsTr("%1 series").arg(list.length)
        cb(true, missing ? n + " · " + qsTr("%1 missing").arg(missing) : n)
    })
}
