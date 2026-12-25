.pragma library

// Jackett (torrent indexer proxy). Search: /api/v2.0/indexers/all/results?Query=… with the API key (ApiClient adds
// apikey=); the indexer list, tests and version: its web interface's API, which needs its session cookie
// (ApiClient logs in with the admin password, or none). Results come out in Prowlarr's result shape.

var API = "/api/v2.0"

// "Jackett v0.25.257": checks the login (the server config is behind it) and the key: Jackett's caps don't check
// it, a search would ask every tracker, and the config holds the key, so it is compared with that
function version(api, svc, cb) {
    api.call(svc, "GET", API + "/server/config", null, function(ok, st, c, err) {
        if (!ok) return cb(false, st, null, err)
        if (!c || typeof c !== "object" || !c.app_version)
            return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        if (c.api_key && c.api_key !== svc.apiKey) return cb(false, st, null, qsTr("Wrong API key (see the top of Jackett's page)"))
        cb(true, st, "Jackett " + c.app_version, "")
    }, 20000)
}

// The configured indexers: cb(ok, status, [{id, name, type, last_error, site_link}], error), by name
function indexers(api, svc, cb) {
    api.call(svc, "GET", API + "/indexers?configured=true", null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!Array.isArray(d)) return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        var list = d.filter(function(x) { return x.configured !== false })
        list.sort(function(a, b) { return String(a.name).localeCompare(String(b.name)) })
        cb(true, st, list, "")
    })
}

// Tests one indexer (it searches once at its tracker)
function test(api, svc, id, cb) {
    api.call(svc, "POST", API + "/indexers/" + encodeURIComponent(id) + "/test", {}, cb, 60000)
}

// Search all configured indexers: cb(ok, status, [result], error, failed: ["Tracker: error"]). category: a Newznab
// category id, optional
function search(api, svc, query, cb, category) {
    api.call(svc, "GET", API + "/indexers/all/results?Query=" + encodeURIComponent(query)
             + (category ? "&Category%5B%5D=" + encodeURIComponent(category) : ""), null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err, [])
        if (!d || !Array.isArray(d.Results)) return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"), [])
        var failed = (d.Indexers || []).filter(function(i) { return i.Error }).map(function(i) { return i.Name + ": " + i.Error })
        cb(true, st, d.Results.map(result), "", failed)
    }, 120000)
}

function hoursSince(date) {
    var t = Date.parse(date || "")
    return isNaN(t) ? undefined : Math.max(0, (Date.now() - t) / 3600000)
}

// A result in Prowlarr's shape. Jackett is for torrents (a few usenet indexers give .nzb links)
function result(r) {
    var link = r.Link || ""
    var usenet = /\.nzb(\?|$)/i.test(link) || /newznab|usenet/i.test(r.TrackerType || "")
    return { title: r.Title || "", indexer: r.Tracker || r.TrackerId || "", size: Number(r.Size) || 0,
             ageHours: hoursSince(r.PublishDate), protocol: usenet ? "usenet" : "torrent",
             seeders: r.Seeders !== undefined && r.Seeders !== null ? Number(r.Seeders) : undefined,
             peers: r.Peers !== undefined && r.Peers !== null ? Number(r.Peers) : undefined,
             grabs: r.Grabs !== undefined && r.Grabs !== null ? Number(r.Grabs) : undefined,
             downloadUrl: link, magnetUrl: r.MagnetUri || "", guid: r.Guid || link, infoUrl: r.Details || "" }
}

// "Working" / the indexer's last error
function indexerLine(x) {
    return x.last_error ? x.last_error : (x.type === "public" ? qsTr("Public") : x.type === "private" ? qsTr("Private")
                                         : x.type === "semi-private" ? qsTr("Semi-private") : "")
}
