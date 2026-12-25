.pragma library

// Mylar3 (comics): its API is Headphones' (GET /api?apikey=…&cmd=…; ApiClient adds /api and the key, and makes
// {success: false, error} an error). Reading commands answer {success: true, data} or a plain list / object;
// actions answer "OK". Covers: Mylar3's own getArt (from its cache, fetched by Mylar3 itself), not the ComicVine
// addresses it lists: Soarr only talks to the user's Mylar3.

var ODD = "Unexpected answer (is this address the service's own?)"

function cmd(api, svc, command, params, cb, timeoutMs) {
    var q = "?cmd=" + encodeURIComponent(command)
    for (var k in (params || {})) q += "&" + encodeURIComponent(k) + "=" + encodeURIComponent(params[k])
    api.call(svc, "GET", q, null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, d, err)              // the answer kept: refresh() reads Mylar3's error page
        // {success: true, data}: the data; a plain answer as it is
        if (d && typeof d === "object" && !Array.isArray(d) && d.success === true && d.data !== undefined) d = d.data
        cb(true, st, d, "")
    }, timeoutMs)
}

// "Mylar3 0dcf7c2" (its build: a git commit)
function version(api, svc, cb) {
    cmd(api, svc, "getVersion", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || typeof d !== "object" || d.current_version === undefined) return cb(false, st, null, qsTr(ODD))
        cb(true, st, "Mylar3" + (d.current_version ? " " + String(d.current_version).substring(0, 7) : ""), "")
    })
}

// The library: cb(ok, st, [{id, name, year, publisher, status, latestIssue, totalIssues, imageURL}], error), by name
function library(api, svc, cb) {
    cmd(api, svc, "getIndex", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d, "")
    }, 60000)
}

// One comic: cb(ok, st, {comic, issues (newest first), annuals}, error)
function comic(api, svc, id, cb) {
    cmd(api, svc, "getComic", { id: id }, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !Array.isArray(d.issues)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, { comic: (d.comic && d.comic[0]) || {}, issues: d.issues, annuals: d.annuals || [] }, "")
    }, 60000)
}

// Wanted issues: cb(ok, st, [{ComicName, ComicYear, Issue_Number, IssueName, IssueDate, ReleaseDate, Status, ComicID,
// IssueID}], error), newest first
function wanted(api, svc, cb) {
    cmd(api, svc, "getWanted", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || typeof d !== "object") return cb(false, st, null, qsTr(ODD))
        var list = (d.issues || []).concat(d.annuals || [])
        list.sort(function(a, b) { return String(b.IssueDate || b.ReleaseDate || "").localeCompare(String(a.IssueDate || a.ReleaseDate || "")) })
        cb(true, st, list, "")
    }, 60000)
}

// This week's issues of the comics in the library: [{ComicName, DisplayComicName, IssueNumber, IssueDate, Status,
// ComicID, IssueID}]; with downloaded ones too
function upcoming(api, svc, cb) {
    cmd(api, svc, "getUpcoming", { include_downloaded_issues: "Y" }, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d, "")
    })
}

// What was sent to a downloader: [{ComicName, Issue_Number, Size, DateAdded, Status, Provider, ComicID, IssueID}]
function history(api, svc, cb) {
    cmd(api, svc, "getHistory", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d, "")
    }, 60000)
}

// Find a comic to add (Mylar3 asks ComicVine: it needs its ComicVine key): [{name, comicid, comicyear, issues,
// publisher, ...}], newest first
function find(api, svc, name, cb) {
    cmd(api, svc, "findComic", { name: name }, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr(ODD))
        cb(true, st, d, "")
    }, 120000)
}

// Actions (cb: an Api.call callback)
function add(api, svc, comicId, cb) { cmd(api, svc, "addComic", { id: comicId }, cb, 60000) }
function remove(api, svc, comicId, withFiles, cb) {
    cmd(api, svc, "delComic", { id: comicId, directory: withFiles ? "true" : "false" }, cb, 60000)
}
function pause(api, svc, comicId, cb) { cmd(api, svc, "pauseComic", { id: comicId }, cb) }
function resume(api, svc, comicId, cb) { cmd(api, svc, "resumeComic", { id: comicId }, cb) }
// Mylar3 (0dcf7c2) starts the refresh, then fails building its answer ("not all arguments converted during string
// formatting" in _refreshComic): HTTP 500 with that traceback means it was submitted
function refresh(api, svc, comicId, cb) {
    cmd(api, svc, "refreshComic", { id: comicId }, function(ok, st, d, err) {
        if (!ok && st === 500 && /_refreshComic/.test(String(d || "")) && /successfully submitted/.test(String(d || "")))
            return cb(true, 200, "OK", "")
        cb(ok, st, d, err)
    }, 60000)
}
// Wanted, and searched at once
function want(api, svc, issueId, cb) { cmd(api, svc, "queueIssue", { id: issueId }, cb, 60000) }
function skip(api, svc, issueId, cb) { cmd(api, svc, "unqueueIssue", { id: issueId }, cb) }
// Searches every wanted issue (Mylar3 answers when it is done: a long timeout)
function searchWanted(api, svc, cb) { cmd(api, svc, "forceSearch", {}, cb, 300000) }

// An issue number as a number to compare ("12", "0.5", "1.MU" → 1; none: -1)
function issueValue(n) { var v = parseFloat(String(n === undefined || n === null ? "" : n)); return isNaN(v) ? -1 : v }

// Several issues of a comic wanted at once: the skipped ones from issue `from` on (from < 0: all of them). One
// changeStatus (Skipped → Wanted for the whole comic), then the skipped ones before `from` back to skipped (that
// doesn't search), then one search for wanted issues: wanting them one by one would make Mylar3 search the
// indexers once per issue (and use up their daily API calls). Downloaded issues stay as they are.
// issues: the comic's issues as getComic gave them. cb(ok, count, error) once the statuses are set; the search
// runs on in Mylar3 (searchDone(ok, error) when it answers).
function wantMany(api, svc, comicId, issues, from, cb, searchDone) {
    var skipped = (issues || []).filter(function(i) { return i.status === "Skipped" })
    var back = from < 0 ? [] : skipped.filter(function(i) { return issueValue(i.number) < from })
    var count = skipped.length - back.length
    if (!count) return cb(false, 0, qsTr("No skipped issues to want"))
    cmd(api, svc, "changeStatus", { id: comicId, status_from: "Skipped", status_to: "Wanted" }, function(ok, st, d, err) {
        if (!ok) return cb(false, 0, err)
        var left = back.length, failed = ""
        function next() {
            if (left > 0) return
            if (failed) return cb(false, count, failed)
            cb(true, count, "")
            searchWanted(api, svc, function(ok2, st2, d2, err2) { if (searchDone) searchDone(ok2, err2) })
        }
        if (!left) return next()
        back.forEach(function(i) {
            skip(api, svc, i.id, function(ok3, st3, d3, err3) { if (!ok3) failed = failed || err3; left--; next() })
        })
    }, 60000)
}

// A comic's cover through Mylar3 (base: Api.webUrl(service): the outside address when away, .local as its IP)
function cover(base, svc, comicId) {
    if (!comicId || !base) return ""
    return String(base).replace(/\/+$/, "") + "/api?apikey=" + encodeURIComponent(svc.apiKey || "")
         + "&cmd=getArt&id=" + encodeURIComponent(comicId)
}

// "2019 · Image · 54 issues"
function comicLine(c) {
    var p = []
    if (c.year) p.push(c.year)
    if (c.publisher) p.push(c.publisher)
    if (c.totalIssues) p.push(c.totalIssues === 1 ? qsTr("1 issue") : qsTr("%1 issues").arg(c.totalIssues))
    return p.join(" · ")
}

function statusLabel(s) {
    var m = { Wanted: qsTr("Wanted"), Skipped: qsTr("Skipped"), Downloaded: qsTr("Downloaded"), Snatched: qsTr("Snatched"),
              Archived: qsTr("Archived"), Ignored: qsTr("Ignored"), Active: qsTr("Active"), Paused: qsTr("Paused"),
              Loading: qsTr("Loading"), Error: qsTr("Error") }
    return m[s] || s || ""
}

// "#12" (an issue number)
function issueNo(n) { return n !== undefined && n !== null && n !== "" ? "#" + n : "" }

// The counts on the overview: cb(ok, text)
function summary(api, svc, cb) {
    library(api, svc, function(ok, st, list, err) {
        if (!ok) return cb(false, err)
        wanted(api, svc, function(ok2, st2, w, err2) {
            var n = list.length === 1 ? qsTr("1 comic") : qsTr("%1 comics").arg(list.length)
            if (!ok2) return cb(true, n)
            cb(true, w.length ? n + " · " + (w.length === 1 ? qsTr("1 wanted") : qsTr("%1 wanted").arg(w.length)) : n)
        })
    })
}
