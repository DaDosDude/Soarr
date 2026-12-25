.pragma library

// Newznab / Torznab indexers: an indexer's own API (NZBgeek, NZBFinder…), or one of Prowlarr's or Jackett's
// indexers as a feed (Prowlarr: http://nas:9696/<id>; Jackett: …/api/v2.0/indexers/<id>/results/torznab).
// ApiClient adds /api and the key and turns the XML into {title, items} or, for t=caps, {caps, server, categories}.
// Results come out in the shape of Prowlarr's search results, so the search page and "Send to" serve all.

// cb(ok, status, {server, limits, categories}, error)
function caps(api, svc, cb) {
    api.call(svc, "GET", "?t=caps", null, function(ok, st, d, err) {
        if (ok && !(d && d.caps)) return cb(false, st, null, qsTr("Unexpected answer (is this a Newznab or Torznab address?)"))
        cb(ok, st, d, err)
    }, 20000)
}

// "Newznab · Prowlarr" (the server's own name); the key is checked too (a wrong one: 401 or <error>)
function version(api, svc, cb) {
    caps(api, svc, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        cb(true, st, qsTr("Indexer") + (d.server ? " · " + d.server : ""), "")
    })
}

// Search: cb(ok, status, [result], error). category: a Newznab category id ("2000" movies) or ""
function search(api, svc, query, category, cb) {
    var q = "?t=search&extended=1&limit=100&q=" + encodeURIComponent(query)
    if (category) q += "&cat=" + encodeURIComponent(category)
    api.call(svc, "GET", q, null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !Array.isArray(d.items)) return cb(false, st, null, qsTr("Unexpected answer (is this a Newznab or Torznab address?)"))
        cb(true, st, d.items.map(function(x) { return result(svc, x) }), "")
    }, 120000)
}

function hoursSince(date) {
    var t = Date.parse(date || "")
    return isNaN(t) ? undefined : Math.max(0, (Date.now() - t) / 3600000)
}

// One feed item in Prowlarr's result shape: {title, indexer, size, ageHours, protocol, seeders, peers, grabs,
// downloadUrl, magnetUrl, guid, infoUrl}
function result(svc, x) {
    var a = x.attrs || {}, enc = x.enclosure || {}
    var link = enc.url || x.link || ""
    var torrent = enc.type === "application/x-bittorrent" || a.seeders !== undefined || a.infohash !== undefined
                  || /^magnet:/i.test(link)
    var magnet = a.magneturl || (/^magnet:/i.test(link) ? link : "")
    return { title: x.title || "", indexer: x.indexer || svc.name || "", size: Number(x.size) || 0,
             ageHours: hoursSince(x.pubDate), protocol: torrent ? "torrent" : "usenet",
             seeders: a.seeders !== undefined ? Number(a.seeders) : undefined,
             peers: a.peers !== undefined ? Number(a.peers) : undefined,
             grabs: a.grabs !== undefined ? Number(a.grabs) : undefined,
             downloadUrl: /^magnet:/i.test(link) ? "" : link, magnetUrl: magnet, guid: x.guid || link,
             infoUrl: x.comments || "" }
}

// The categories to search in: [{id, name}] (main ones; "" all)
function categoryOptions(c) {
    var keys = [""], labels = { "": qsTr("All categories") }
    ;((c && c.categories) || []).forEach(function(x) {
        if (!x.id || keys.indexOf(x.id) >= 0) return
        keys.push(x.id)
        labels[x.id] = x.name || x.id
    })
    return { keys: keys, labels: labels }
}
