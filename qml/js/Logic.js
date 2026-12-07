.pragma library
.import "Format.js" as Format

// Per-type knowledge that does not belong in C++.

var types = {
    sonarr:      { label: "Sonarr",      category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml" },
    radarr:      { label: "Radarr",      category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml" },
    nzbget:      { label: "NZBGet",      category: "download",  page: "download/NzbgetPage.qml" },
    sabnzbd:     { label: "SABnzbd",     category: "download",  page: "download/SabnzbdPage.qml" },
    qbittorrent: { label: "qBittorrent", category: "download",  page: "download/QbittorrentPage.qml" },
    prowlarr:    { label: "Prowlarr",    category: "indexer",   api: "/api/v1", page: "ServicePage.qml" },
    bazarr:      { label: "Bazarr",      category: "subtitles", api: "/api",    page: "ServicePage.qml" }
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

// Connection test. cb(ok, message)
function test(api, svc, cb) {
    var t = svc.type
    var fail = function(st, err) { cb(false, err || qsTr("HTTP %1").arg(st)) }
    switch (t) {
    case "sonarr": case "radarr": case "prowlarr":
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
    case "sonarr": case "radarr":
        api.call(svc, "GET", "/api/v3/queue/status", null, function(ok, st, d, err) {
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
