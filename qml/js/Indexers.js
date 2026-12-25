.pragma library
.import "Prowlarr.js" as Prowlarr
.import "Jackett.js" as Jackett
.import "Newznab.js" as Newznab

// Searching indexers: one service (Prowlarr, Jackett, a Newznab / Torznab indexer), or on the overview's "Search
// indexers" (as nzb360) all of them at once or one indexer: each of Prowlarr's indexers on its own, Jackett, each
// Newznab indexer (targets). Results in Prowlarr's shape, each with the id of the service it came from (sid); the
// same release from two of them (an indexer added on its own and through Prowlarr) shown once.

var TYPES = ["prowlarr", "jackett", "newznab"]
function isIndexer(svc) { return !!svc && TYPES.indexOf(svc.type) >= 0 }

function all(services) { return (services || []).filter(isIndexer) }

// What "Search in" offers: {key: "all"} first, then one indexer each: Prowlarr's (enabled) indexers on their own
// (key "<service id>:<indexer id>", with the categories Prowlarr keeps for it), each Jackett and each Newznab
// indexer (key: the service id). cb([{key, label, detail, sid, indexerId, cats}]); a Prowlarr that doesn't answer:
// itself as one entry (all its indexers).
function targets(api, services, cb) {
    var list = all(services), out = [{ key: "all", label: qsTr("All indexers"), detail: "" }], parts = {}, left = list.length
    function finish() {
        if (--left > 0) return
        list.forEach(function(s) { out = out.concat(parts[s.id] || []) })
        cb(out)
    }
    if (!left) return cb(out)
    list.forEach(function(svc) {
        if (svc.type !== "prowlarr") {
            parts[svc.id] = [{ key: String(svc.id), label: svc.name || svc.type, sid: svc.id,
                               detail: svc.type === "jackett" ? qsTr("Jackett, all its trackers") : qsTr("Newznab, added directly") }]
            return finish()
        }
        api.call(svc, "GET", "/api/v1/indexer", null, function(ok, st, d) {
            var mine = ok && Array.isArray(d) ? d.filter(function(x) { return x.enable !== false }) : []
            mine.sort(function(a, b) { return String(a.name).localeCompare(String(b.name)) })
            parts[svc.id] = mine.length ? mine.map(function(x) {
                return { key: svc.id + ":" + x.id, label: x.name, detail: qsTr("via %1").arg(svc.name), sid: svc.id,
                         indexerId: x.id, cats: (x.capabilities && x.capabilities.categories) || [] }
            }) : [{ key: String(svc.id), label: svc.name, sid: svc.id, detail: qsTr("all its indexers") }]
            finish()
        })
    })
}

// The main Newznab categories (the same ids at every indexer, Prowlarr and Jackett)
function categoryOptions() {
    return { keys: ["", "2000", "5000", "3000", "7000", "4000", "1000", "8000"],
             labels: { "": qsTr("All categories"), "2000": qsTr("Movies"), "5000": qsTr("TV"), "3000": qsTr("Audio"),
                       "7000": qsTr("Books"), "4000": qsTr("PC"), "1000": qsTr("Console"), "8000": qsTr("Other") } }
}

// The categories the chosen services offer, as their indexers report them (every indexer has its own): the
// standard ones (Movies 2000, Movies/HD 2040…) once, in order, each main one followed by its subcategories; an
// indexer's own (100000 and up) only when the standard list lacks its name, with the indexer's name.
// cb({keys, labels (full: "Console/NDS"), rowLabels (in the list: "NDS"), levels (key -> 1: a subcategory),
// owners (key -> the service an indexer's own category belongs to: only that one is searched with it)}); none
// found (nothing answered): the main standard ones.
// Requests: a Newznab indexer's caps (no search counted), Prowlarr's indexer list, Jackett's caps of all trackers.
// target (optional): one entry of targets(); then only its categories, without the indexer's name after them
function loadCategories(api, list, cb, target) {
    var single = !!target && target.key !== "all"
    var found = {}, left = list.length
    // parent: the main category's name for a subcategory listed under it (some indexers name it "NDS", not "Console/NDS")
    function add(id, name, source, parent, sid) {
        id = String(id)
        if (!id || !name) return
        var full = parent && String(name).indexOf("/") < 0 ? parent + "/" + name : String(name)
        var custom = Number(id) >= 100000 && !single
        var key = custom ? id + "@" + source : id
        if (!found[key]) found[key] = { id: id, name: full, source: custom ? source : "", sid: custom ? sid : "" }
    }
    function walk(cats, source, subKey, parent, sid) {
        ;(cats || []).forEach(function(c) {
            add(c.id, c.name, source, parent, sid)
            walk(c[subKey], source, subKey, parent || String(c.name || ""), sid)
        })
    }
    function done() {
        if (--left > 0) return
        var all = Object.keys(found).map(function(k) { return found[k] })
        if (!all.length) return cb(categoryOptions())
        // An indexer's own number for a standard category (Prowlarr lists "Movies/HD" as 2040 and again as 102040 for
        // NZBFinder): the standard one is enough; only names the standard list lacks stay (Console/Switch, x264/1080p)
        // (also for one indexer, whose own numbers carry no name after them)
        var standard = {}
        all.forEach(function(c) { if (Number(c.id) < 100000) standard[c.name.toLowerCase()] = true })
        all = all.filter(function(c) { return Number(c.id) < 100000 || !standard[c.name.toLowerCase()] })
        // The standard main category a name belongs to ("Movies/x264/1080p" → Movies), to sort an own one under it
        var mains = {}
        all.forEach(function(c) { if (Number(c.id) < 100000 && Number(c.id) % 1000 === 0) mains[c.name.toLowerCase()] = Number(c.id) })
        function sortKey(c) {
            var n = Number(c.id)
            if (n < 100000) return [Math.floor(n / 1000), n % 1000 === 0 ? 0 : 1, n, ""]
            var main = mains[c.name.split("/")[0].toLowerCase()]
            return [main !== undefined ? main / 1000 : 99, 2, 0, c.name.toLowerCase() + (c.source || "").toLowerCase()]
        }
        all.sort(function(a, b) {
            var x = sortKey(a), y = sortKey(b)
            for (var i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] - y[i]
            return x[3] < y[3] ? -1 : x[3] > y[3] ? 1 : 0
        })
        var keys = [""], labels = { "": qsTr("All categories") }, rowLabels = {}, levels = {}, owners = {}
        all.forEach(function(c) {
            if (keys.indexOf(c.id) >= 0) return          // the same own id at two indexers: the first one
            var slash = c.name.indexOf("/")
            // A subcategory: a standard one under its main one, or a name with a main part ("Console/Switch")
            var sub = slash > 0 || (Number(c.id) < 100000 && Number(c.id) % 1000 !== 0)
            var own = c.source ? " · " + c.source : ""
            keys.push(c.id)
            labels[c.id] = c.name + own
            rowLabels[c.id] = (slash > 0 ? c.name.substring(slash + 1) : c.name) + own
            if (sub) levels[c.id] = 1
            if (c.sid) owners[c.id] = c.sid
        })
        cb({ keys: keys, labels: labels, rowLabels: rowLabels, levels: levels, owners: owners })
    }
    if (single && target.cats) {              // one of Prowlarr's indexers: the categories Prowlarr keeps for it
        left = 1
        walk(target.cats, target.label, "subCategories", "", target.sid)
        return done()
    }
    if (single) list = list.filter(function(s) { return String(s.id) === String(target.sid) })
    left = list.length
    if (!left) return cb(categoryOptions())
    list.forEach(function(svc) {
        if (svc.type === "newznab") {
            Newznab.caps(api, svc, function(ok, st, c) { if (ok) walk(c.categories, svc.name, "subcats", "", svc.id); done() })
        } else if (svc.type === "jackett") {
            // Jackett's caps of all its trackers, read as a Torznab feed
            var feed = {}
            for (var k in svc) feed[k] = svc[k]
            feed.type = "newznab"
            feed.url = String(svc.url || "").replace(/\/+$/, "") + "/api/v2.0/indexers/all/results/torznab"
            Newznab.caps(api, feed, function(ok, st, c) { if (ok) walk(c.categories, svc.name, "subcats", "", svc.id); done() })
        } else {
            api.call(svc, "GET", "/api/v1/indexer", null, function(ok, st, d) {
                if (ok && Array.isArray(d))
                    d.filter(function(x) { return x.enable !== false }).forEach(function(x) {
                        walk((x.capabilities && x.capabilities.categories) || [], x.name, "subCategories", "", svc.id)
                    })
                done()
            })
        }
    })
}

// One service (indexerId: only that one of a Prowlarr's indexers): cb(ok, [result with sid], error, failed:
// ["Name: error"] (Jackett's trackers))
function searchOne(api, svc, term, category, cb, indexerId) {
    function got(ok, st, d, err, failed) {
        var list = ok && Array.isArray(d) ? d.map(function(r) {
            var c = {}
            for (var k in r) c[k] = r[k]
            c.sid = svc.id
            return c
        }) : []
        cb(ok, list, err || "", failed || [])
    }
    if (svc.type === "jackett") Jackett.search(api, svc, term, got, category)
    else if (svc.type === "newznab") Newznab.search(api, svc, term, category, got)
    else Prowlarr.search(api, svc, term, got, category, indexerId)
}

// The same release from two services once: by title and size (to the MB); the first one found stays
function dedupe(list) {
    var seen = {}, out = []
    list.forEach(function(r) {
        var key = String(r.title || "").toLowerCase() + "|" + Math.round((Number(r.size) || 0) / 1048576)
        if (seen[key]) return
        seen[key] = true
        out.push(r)
    })
    return out
}

// Newest first (results without a date last)
function byAge(list) {
    return list.slice(0).sort(function(a, b) {
        var x = a.ageHours === undefined ? 1e9 : a.ageHours, y = b.ageHours === undefined ? 1e9 : b.ageHours
        return x - y
    })
}

// The link a downloader can fetch for a result from svc: Prowlarr and Jackett build links with the address they
// were reached on (that part becomes their address as Soarr uses it now); a Newznab indexer's own links (another
// host) stay as they are. base: Api.webUrl(svc)
function linkFor(svc, base, r) {
    if (svc.type === "newznab" && !Prowlarr.sameHost(r.downloadUrl, svc.url)) return r.magnetUrl || r.downloadUrl || ""
    return Prowlarr.linkFor(base, r)
}
