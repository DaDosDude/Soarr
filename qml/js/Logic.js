.pragma library
.import "Format.js" as Format

// Per-type knowledge that does not belong in C++.

// port: the usual default port; keyPage: where the web UI shows the API key (opened from the service dialog)
var types = {
    sonarr:      { label: "Sonarr",      category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml",
                   port: 8989, keyPage: "settings/general" },
    radarr:      { label: "Radarr",      category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml",
                   port: 7878, keyPage: "settings/general" },
    lidarr:      { label: "Lidarr",      category: "media",     api: "/api/v1", page: "arr/MediaListPage.qml",
                   port: 8686, keyPage: "settings/general" },
    nzbget:      { label: "NZBGet",      category: "download",  page: "download/NzbgetPage.qml", port: 6789 },
    sabnzbd:     { label: "SABnzbd",     category: "download",  page: "download/SabnzbdPage.qml",
                   port: 8080, keyPage: "config/general/" },
    qbittorrent: { label: "qBittorrent", category: "download",  page: "download/QbittorrentPage.qml", port: 8080 },
    prowlarr:    { label: "Prowlarr",    category: "indexer",   api: "/api/v1", page: "ServicePage.qml",
                   port: 9696, keyPage: "settings/general" },
    bazarr:      { label: "Bazarr",      category: "subtitles", api: "/api",    page: "ServicePage.qml",
                   port: 6767, keyPage: "settings/general" }
}

var categoryOrder = ["media", "download", "indexer", "subtitles"]
var categoryLabels = {
    media: qsTr("Media"),
    download: qsTr("Downloaders"),
    indexer: qsTr("Indexers"),
    subtitles: qsTr("Subtitles")
}

function info(type) { return types[type] || { label: type, category: "media", page: "ServicePage.qml" } }
function typeLabel(type) { return info(type).label }
function pageFor(type) { return info(type).page }
function categoryIndex(type) { return categoryOrder.indexOf(info(type).category) }
function categoryLabel(type) { return categoryLabels[info(type).category] || "" }
function isDownloader(type) { return info(type).category === "download" }
function defaultPort(type) { return info(type).port || 80 }

// Where to find the API key in the service's web UI (shown under the API key field)
function keyHint(type) {
    if (type === "sabnzbd") return qsTr("In SABnzbd: Config → General → Security → API Key")
    if (!info(type).keyPage) return ""
    return qsTr("In %1: Settings → General → Security → API Key").arg(typeLabel(type))
}

// --- One server, several services ("Add server")

// "nas.local", "192.168.1.250:81", "https://nas/x/" → {scheme, host}; host empty when it isn't an address.
// A port or path typed with the address is dropped: each service has its own port.
function parseServer(address) {
    var m = /^\s*(https?:\/\/)?(\[[0-9a-fA-F:.]+\]|[^\/\s:?#\[\]]+)(:\d*)?([\/?#].*)?\s*$/i.exec(String(address || ""))
    if (!m) return { scheme: "http://", host: "" }
    return { scheme: (m[1] || "http://").toLowerCase(), host: m[2] }
}

function serverUrl(address, port) {
    var s = parseServer(address)
    return s.host ? s.scheme + s.host + ":" + port : ""
}

// The host of a saved service's URL (to see which services already run on a server)
function hostOf(url) { return parseServer(url).host.toLowerCase() }

// Services to save for a server: picks [{type, port}]. Name: the type's label, plus the host when that type
// is already there under its plain label (two Sonarrs). [{type, name, url, outside, insecure}]
function serverServices(address, outside, insecure, picks, existing) {
    var host = parseServer(address).host
    if (!host) return []
    var names = {}
    ;(existing || []).forEach(function(s) { names[s.name] = true })
    return (picks || []).map(function(p) {
        var name = typeLabel(p.type)
        if (names[name]) name += " (" + host + ")"
        names[name] = true
        return { type: p.type, name: name, url: serverUrl(address, p.port), outside: String(outside || "").trim(),
                 insecure: !!insecure, apiKey: "", username: "", password: "" }
    })
}

// Picks that share a port (can't both be right): the labels, joined; "" when all differ
function portClash(picks) {
    var by = {}, clash = []
    ;(picks || []).forEach(function(p) {
        if (by[p.port] && clash.indexOf(p.port) < 0) clash.push(p.port)
        by[p.port] = (by[p.port] || []).concat([typeLabel(p.type)])
    })
    return clash.map(function(port) { return by[port].join(" / ") + ": " + port }).join(", ")
}

// An API key-looking text (from the clipboard): letters and digits only, 20 to 64 of them
function looksLikeKey(text) { return /^[A-Za-z0-9]{20,64}$/.test(String(text || "").trim()) }

// Connection test. cb(ok, message)
function test(api, svc, cb) {
    var t = svc.type
    var fail = function(st, err) { cb(false, err || qsTr("HTTP %1").arg(st)) }
    switch (t) {
    case "sonarr": case "radarr": case "lidarr": case "prowlarr":
        api.call(svc, "GET", info(t).api + "/system/status", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            if (!d || !d.version) return cb(false, qsTr("Unexpected response — wrong URL?"))
            if (d.appName && d.appName.toLowerCase() !== t) return cb(false, qsTr("This is %1, not %2").arg(d.appName).arg(typeLabel(t)))
            cb(true, (d.appName || typeLabel(t)) + " " + d.version)
        })
        break
    case "bazarr":
        api.call(svc, "GET", "/api/system/status", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "Bazarr " + (d && d.data ? d.data.bazarr_version : ""))
        })
        break
    case "sabnzbd":
        api.call(svc, "GET", "mode=queue&limit=1", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "SABnzbd " + (d && d.queue ? d.queue.version : ""))
        })
        break
    case "nzbget":
        api.call(svc, "POST", "", { method: "version" }, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "NZBGet " + d)
        })
        break
    case "qbittorrent":
        api.call(svc, "GET", "/api/v2/app/version", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "qBittorrent " + d)
        })
        break
    default:
        cb(false, qsTr("Unknown service type"))
    }
}

// Dashboard one-liner. cb(ok, text, downloadSpeedBytesPerSec)
function summary(api, svc, cb) {
    var t = svc.type
    var fail = function(st, err) { cb(false, err || qsTr("HTTP %1").arg(st), 0) }
    switch (t) {
    case "sonarr": case "radarr": case "lidarr":
        api.call(svc, "GET", info(t).api + "/queue/status", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            var parts = [qsTr("%n in queue", "", d.totalCount || 0)]
            if (d.errors) parts.push(qsTr("errors"))
            else if (d.warnings) parts.push(qsTr("warnings"))
            cb(!d.errors, parts.join(" · "), 0)
        })
        break
    case "prowlarr":
        api.call(svc, "GET", "/api/v1/indexer", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            var enabled = d.filter(function(i) { return i.enable }).length
            cb(true, qsTr("%1 of %2 indexers enabled").arg(enabled).arg(d.length), 0)
        })
        break
    case "bazarr":
        api.call(svc, "GET", "/api/badges", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, qsTr("Wanted: %1 episodes, %2 movies").arg(d.episodes || 0).arg(d.movies || 0), 0)
        })
        break
    case "sabnzbd":
        api.call(svc, "GET", "mode=queue&limit=0", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            var q = d.queue
            var spd = parseFloat(q.kbpersec || 0) * 1024
            var state = q.paused ? qsTr("Paused") : (spd > 0 ? Format.speed(spd) : qsTr("Idle"))
            var n = parseInt(q.noofslots_total || q.noofslots || 0, 10)
            cb(true, state + " · " + (n === 1 ? qsTr("1 item") : qsTr("%1 items").arg(n)), q.paused ? 0 : spd)
        })
        break
    case "nzbget":
        api.call(svc, "POST", "", { method: "status" }, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            var spd = d.DownloadRate || 0
            var state = d.DownloadPaused ? qsTr("Paused") : (spd > 0 ? Format.speed(spd) : qsTr("Idle"))
            var left = (d.RemainingSizeMB || 0) * 1024 * 1024
            cb(true, state + (left > 0 ? " · " + qsTr("%1 left").arg(Format.bytes(left)) : ""), d.DownloadPaused ? 0 : spd)
        })
        break
    case "qbittorrent":
        api.call(svc, "GET", "/api/v2/transfer/info", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "↓ " + Format.speed(d.dl_info_speed) + "  ↑ " + Format.speed(d.up_info_speed), d.dl_info_speed || 0)
        })
        break
    default:
        cb(false, qsTr("Unknown service type"), 0)
    }
}
