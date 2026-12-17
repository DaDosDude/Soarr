.pragma library
.import "Arr.js" as Arr
.import "Logic.js" as Logic
.import "Format.js" as Format
.import "Torrent.js" as Torrent

// Server information for the bar at the bottom of the overview: disk space, issues the *arrs report, and what the
// downloaders downloaded per day. Only the user's own servers are asked.
//  Disks: every *arr reports its folders (/api/v3|v1/diskspace) with free and total space; folders on the same disk
// report the same numbers, so they are merged into one disk. NZBGet and SABnzbd report their download disk, the
// torrent clients its free space.
//  Issues: the *arrs' (and Prowlarr's) /health messages.
//  History: bytes per local day over the last DAYS days, per downloader (NZBGet history, SABnzbd history,
// the torrent clients' finished torrents).

var DAYS = 14

function arrBase(type) {
    if (type === "lidarr" || type === "chaptarr" || type === "prowlarr") return "/api/v1"
    return "/api/v3"
}
function hasDisks(type) { return Arr.ARR_TYPES.indexOf(type) >= 0 }
function hasHealth(type) { return hasDisks(type) || type === "prowlarr" || type === "bazarr" }
function isDownloader(type) { return type === "nzbget" || type === "sabnzbd" || Torrent.isTorrent(type) }

// Local "yyyy-MM-dd" of the last DAYS days, oldest first
function dayKeys(now) {
    var out = [], d = new Date(now || new Date())
    d.setHours(12, 0, 0, 0)
    for (var i = DAYS - 1; i >= 0; i--) out.push(Arr.dayKey(new Date(d.getTime() - i * 86400000)))
    return out
}

// Adds one download (unix seconds, bytes) to a client's day buckets
function addDay(buckets, keys, unixSeconds, bytes) {
    if (!(unixSeconds > 0) || !(bytes > 0)) return
    var i = keys.indexOf(Arr.dayKey(new Date(unixSeconds * 1000)))
    if (i >= 0) buckets[i] += bytes
}

// Disks merged by (free, total): [{key, free, total, used, places: ["Sonarr: /tv", …]}], fullest first
function mergeDisks(reports) {
    var by = {}, order = []
    reports.forEach(function(r) {
        if (!(r.total > 0) && !r.freeOnly) return
        var key = r.free + "|" + r.total          // torrent clients tell free space only: total 0, its own entry
        if (!by[key]) { by[key] = { key: key, free: r.free, total: r.total, used: r.total - r.free, places: [] }; order.push(key) }
        var place = r.service + ": " + r.path
        if (by[key].places.indexOf(place) < 0) by[key].places.push(place)
    })
    function share(d) { return d.total > 0 ? d.used / d.total : 0 }
    return order.map(function(k) { return by[k] }).sort(function(a, b) { return share(b) - share(a) })
}

// cb({disks, issues: [{service, type (error|warning|notice), message}], history: {days, clients: [{name, type, bytes[]}],
// total}, failed: [service names that didn't answer]}). Answers once, after every service answered or failed.
function load(api, services, cb, now) {
    var keys = dayKeys(now)
    var reports = [], issues = [], clients = [], failed = []
    var left = 0
    function done() { if (--left === 0) cb({ disks: mergeDisks(reports), issues: issues, history: history(), failed: failed }) }
    function history() {
        var total = 0
        clients.forEach(function(c) { c.bytes.forEach(function(b) { total += b }) })
        return { days: keys, clients: clients.filter(function(c) { return c.bytes.some(function(b) { return b > 0 }) }), total: total }
    }
    function fail(svc) { if (failed.indexOf(svc.name) < 0) failed.push(svc.name) }
    function call(svc, path, handle, timeoutMs) {
        left++
        api.call(svc, "GET", path, null, function(ok, st, d) {
            try { if (ok) handle(d); else fail(svc) } catch (e) { fail(svc) }
            done()
        }, timeoutMs || 20000)
    }
    function post(svc, body, handle) {
        left++
        api.call(svc, "POST", "", body, function(ok, st, d) {
            try { if (ok) handle(d); else fail(svc) } catch (e) { fail(svc) }
            done()
        }, 20000)
    }

    left++                                   // held until every request is sent
    ;(services || []).forEach(function(svc) {
        var t = svc.type, name = svc.name || Logic.typeLabel(t)
        if (hasDisks(t)) call(svc, arrBase(t) + "/diskspace", function(d) {
            ;(Array.isArray(d) ? d : []).forEach(function(x) {
                reports.push({ service: name, path: x.label || x.path, free: x.freeSpace || 0, total: x.totalSpace || 0 })
            })
        })
        // Bazarr: {data: [{object, issue}]}, all warnings
        if (t === "bazarr") call(svc, "/api/system/health", function(d) {
            ;((d && Array.isArray(d.data)) ? d.data : []).forEach(function(x) {
                if (x && x.issue) issues.push({ service: name, type: "warning", message: (x.object ? x.object + ": " : "") + x.issue })
            })
        })
        else if (hasHealth(t)) call(svc, arrBase(t) + "/health", function(d) {
            ;(Array.isArray(d) ? d : []).forEach(function(x) {
                if (x && x.message) issues.push({ service: name, type: x.type || "warning", message: x.message })
            })
        })
        if (t === "nzbget") {
            var nz = { name: name, type: t, bytes: keys.map(function() { return 0 }) }
            clients.push(nz)
            post(svc, { method: "status" }, function(d) {
                if (d && d.TotalDiskSpaceMB > 0)
                    reports.push({ service: name, path: qsTr("downloads"), free: d.FreeDiskSpaceMB * 1048576, total: d.TotalDiskSpaceMB * 1048576 })
            })
            post(svc, { method: "history", params: [false] }, function(d) {
                ;(Array.isArray(d) ? d : []).forEach(function(h) {
                    if (h.Kind && h.Kind !== "NZB") return
                    if (!/^SUCCESS/.test(String(h.Status || ""))) return
                    var exact = (h.FileSizeHi || 0) * 4294967296 + (h.FileSizeLo || 0)
                    addDay(nz.bytes, keys, h.HistoryTime, exact || (h.FileSizeMB || 0) * 1048576)
                })
            })
        }
        if (t === "sabnzbd") {
            var sb = { name: name, type: t, bytes: keys.map(function() { return 0 }) }
            clients.push(sb)
            call(svc, "mode=queue&limit=1", function(d) {
                var q = d && d.queue
                if (q && parseFloat(q.diskspacetotal1) > 0)
                    reports.push({ service: name, path: qsTr("downloads"), free: parseFloat(q.diskspace1) * 1073741824,
                                   total: parseFloat(q.diskspacetotal1) * 1073741824 })
            })
            call(svc, "mode=history&limit=300", function(d) {
                ;((d && d.history && d.history.slots) || []).forEach(function(h) {
                    if (h.status === "Completed") addDay(sb.bytes, keys, h.completed, h.bytes)
                })
            })
        }
        if (Torrent.isTorrent(t)) {
            var tc = { name: name, type: t, bytes: keys.map(function() { return 0 }) }
            clients.push(tc)
            left += 2
            Torrent.freeSpace(api, svc, function(free, total) {
                // Most torrent clients tell free space only (Transmission the disk's size too)
                if (free > 0) reports.push({ service: name, path: qsTr("downloads"), free: free, total: total || 0, freeOnly: !(total > 0) })
                done()
            })
            Torrent.completed(api, svc, function(list) {
                list.forEach(function(x) { addDay(tc.bytes, keys, x.completion_on, x.size) })
                done()
            })
        }
    })
    done()
}

// The bar's one line: the fullest disk's free space, and how many issues
function summary(info) {
    if (!info) return ""
    var parts = []
    var full = info.disks.filter(function(d) { return d.total > 0 })[0] || info.disks[0]
    if (full) parts.push(qsTr("%1 free").arg(Format.bytes(full.free)))
    // Errors and warnings as the *arrs label them (Allowed Hosts is a warning)
    var errors = info.issues.filter(function(i) { return i.type === "error" }).length
    var warnings = info.issues.length - errors
    if (errors) parts.push(errors === 1 ? qsTr("1 error") : qsTr("%1 errors").arg(errors))
    if (warnings) parts.push(warnings === 1 ? qsTr("1 warning") : qsTr("%1 warnings").arg(warnings))
    return parts.join(" · ")
}
