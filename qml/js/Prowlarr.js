.pragma library

// Prowlarr (/api/v1, X-Api-Key like the other *arrs): indexers with their status, enable/disable, tests, a search
// across all indexers with grab, statistics and history. Callbacks: function(ok, status, data, error) unless noted.

var API = "/api/v1"

function get(api, svc, path, cb, timeoutMs) { api.call(svc, "GET", API + path, null, cb, timeoutMs || 20000) }

// Indexers with their status merged in: [{…indexer, failing: bool, disabledTill: ISO|""}], by name
function indexers(api, svc, cb) {
    var list = null, status = [], left = 2, error = "", code = 0
    function done() {
        if (--left > 0) return
        if (!list) return cb(false, code, null, error)
        var by = {}
        status.forEach(function(s) { by[s.indexerId] = s })
        cb(true, 200, list.map(function(x) {
            var s = by[x.id] || {}
            var c = {}
            for (var k in x) c[k] = x[k]
            c.disabledTill = s.disabledTill || ""
            c.failing = !!s.disabledTill && new Date(s.disabledTill) > new Date()
            return c
        }).sort(function(a, b) { return String(a.name).localeCompare(String(b.name)) }), "")
    }
    get(api, svc, "/indexer", function(ok, st, d, err) {
        if (ok && Array.isArray(d)) list = d
        else { error = err || qsTr("Unexpected answer (is this address the service's own?)"); code = st }
        done()
    })
    get(api, svc, "/indexerstatus", function(ok, st, d) {
        if (ok && Array.isArray(d)) status = d
        done()
    })
}

// PUT takes the whole indexer
function setEnabled(api, svc, indexer, on, cb) {
    var c = strip(indexer)
    c.enable = on
    api.call(svc, "PUT", API + "/indexer/" + indexer.id, c, cb, 30000)
}

// Test one indexer (the whole indexer; Prowlarr answers 400 with what failed)
function test(api, svc, indexer, cb) {
    api.call(svc, "POST", API + "/indexer/test", strip(indexer), cb, 60000)
}

// Test all: cb(ok, status, [{id, isValid, validationFailures}], error)
function testAll(api, svc, cb) {
    api.call(svc, "POST", API + "/indexer/testall", {}, cb, 120000)
}

// The indexer without the fields Soarr added
function strip(x) {
    var c = JSON.parse(JSON.stringify(x))
    delete c.failing
    delete c.disabledTill
    return c
}

// One line per indexer: "Torrent · public · priority 25"
function indexerLine(x) {
    var p = []
    if (x.protocol) p.push(x.protocol === "usenet" ? qsTr("Usenet") : qsTr("Torrent"))
    if (x.privacy) p.push({ public: qsTr("public"), private: qsTr("private"), semiPrivate: qsTr("semi-private") }[x.privacy] || x.privacy)
    if (x.priority !== undefined) p.push(qsTr("priority %1").arg(x.priority))
    return p.join(" · ")
}

// --- Search across all indexers (type "search"; results sorted by the server)
// category: a Newznab category id ("2000" movies), optional; indexerId: only that one of Prowlarr's indexers
function search(api, svc, query, cb, category, indexerId) {
    get(api, svc, "/search?query=" + encodeURIComponent(query) + "&type=search&limit=100"
        + (category ? "&categories=" + encodeURIComponent(category) : "")
        + (indexerId ? "&indexerIds=" + encodeURIComponent(indexerId) : ""), function(ok, st, d, err) {
        if (ok && !Array.isArray(d)) return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        cb(ok, st, d, err)
    }, 120000)
}

// Grab: Prowlarr sends it to its own download client (set up in Prowlarr)
function grab(api, svc, release, cb) {
    api.call(svc, "POST", API + "/search", { guid: release.guid, indexerId: release.indexerId }, cb, 60000)
}

// --- Send a result straight to one of the user's downloaders (without Prowlarr's own download client)
// Which downloaders fit a result: usenet → NZBGet, SABnzbd; torrent → qBittorrent, Transmission, Deluge, rTorrent
function downloadersFor(services, release) {
    var types = release.protocol === "torrent" ? ["qbittorrent", "transmission", "deluge", "rtorrent"] : ["nzbget", "sabnzbd"]
    return (services || []).filter(function(s) { return types.indexOf(s.type) >= 0 })
}

// The link a downloader can fetch. A magnet link needs nothing fetched. Prowlarr builds its download links with the
// address Soarr reached it on (nas.local, which a downloader in a container can't resolve): that part becomes
// Prowlarr's address as Soarr uses it now (webUrl: a .local name as its IP; the outside address when away).
function linkFor(prowlarrBase, release) {
    if (release.protocol === "torrent" && release.magnetUrl) return release.magnetUrl
    var u = String(release.downloadUrl || "")
    var m = /^https?:\/\/[^\/]+(\/.*)$/.exec(u)
    if (!m || !prowlarrBase) return u
    var base = String(prowlarrBase).replace(/\/+$/, "")
    // Prowlarr's link path already has its own URL base: keep only the base's origin
    var origin = /^(https?:\/\/[^\/]+)/.exec(base)
    return (origin ? origin[1] : base) + m[1]
}

// The same server: a link's host and a service's address (a Newznab indexer's links point to the indexer itself;
// only links on the service's own host get its current address)
function sameHost(link, url) {
    var a = /^https?:\/\/([^\/:?#]+)/i.exec(String(link || "")), b = /^https?:\/\/([^\/:?#]+)/i.exec(String(url || ""))
    return !!a && !!b && a[1].toLowerCase() === b[1].toLowerCase()
}

// --- Statistics: cb(ok, status, [{indexerId, indexerName, numberOfQueries, numberOfGrabs, numberOfFailedQueries,
// averageResponseTime}], error), most queried first
function stats(api, svc, cb) {
    get(api, svc, "/indexerstats", function(ok, st, d, err) {
        if (!ok) return cb(ok, st, d, err)
        var l = (d && Array.isArray(d.indexers)) ? d.indexers.slice(0) : []
        l.sort(function(a, b) { return (b.numberOfQueries || 0) - (a.numberOfQueries || 0) })
        cb(true, st, l, "")
    }, 60000)
}

// --- History (newest first, paged): cb(ok, records, total, error)
var PAGE = 50
function history(api, svc, page, cb) {
    get(api, svc, "/history?page=" + page + "&pageSize=" + PAGE + "&sortKey=date&sortDirection=descending", function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err)
        cb(true, (d && d.records) || [], (d && d.totalRecords) || 0, "")
    })
}

function historyLabel(r) {
    return { indexerQuery: qsTr("Search"), indexerRss: qsTr("RSS"), releaseGrabbed: qsTr("Grabbed"),
             indexerAuth: qsTr("Login"), indexerInfo: qsTr("Info") }[r.eventType] || r.eventType || ""
}

// "Search: dune (12 results)" / "Grabbed: Dune.2021…"
function historyText(r) {
    var d = r.data || {}
    if (r.eventType === "releaseGrabbed") return d.grabTitle || d.title || ""
    var q = d.query || d.searchQuery || ""
    var n = d.queryResults
    return q + (n !== undefined && n !== "" ? " " + qsTr("(%1 results)").arg(n) : "")
}
