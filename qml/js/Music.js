.pragma library
.import "Arr.js" as Arr

// Discover → Music: lists of artists and albums from ListenBrainz (listenbrainz.org, no key), only when the user
// switched on "Discover music online" (Settings): without it the Music tab isn't there, and Api.call refuses
// ListenBrainz requests. Approved by Dos (2026-12-09) for exactly these lists.
//  ListenBrainz gives names and MusicBrainz ids only. Pictures, details and adding come from the user's own
// Lidarr, which looks an artist up by its MusicBrainz id ("lidarr:<mbid>"), like Radarr does "tmdb:<id>".
// Items: {key, kind: "artist"|"album", mbid (artist), rgMbid (album), title, subtitle, inLibrary, libraryItem}

var LB = { type: "listenbrainz" }

// Genres to pick from (MusicBrainz tags, as ListenBrainz uses them)
function genres() {
    return [["rock", qsTr("Rock")], ["pop", qsTr("Pop")], ["electronic", qsTr("Electronic")], ["hip hop", qsTr("Hip hop")],
            ["jazz", qsTr("Jazz")], ["classical", qsTr("Classical")], ["metal", qsTr("Metal")], ["punk", qsTr("Punk")],
            ["indie", qsTr("Indie")], ["alternative rock", qsTr("Alternative rock")], ["folk", qsTr("Folk")],
            ["country", qsTr("Country")], ["blues", qsTr("Blues")], ["soul", qsTr("Soul")], ["r&b", qsTr("R&B")],
            ["funk", qsTr("Funk")], ["reggae", qsTr("Reggae")], ["ambient", qsTr("Ambient")], ["house", qsTr("House")],
            ["techno", qsTr("Techno")], ["drum and bass", qsTr("Drum and bass")], ["dance", qsTr("Dance")],
            ["singer-songwriter", qsTr("Singer-songwriter")], ["soundtrack", qsTr("Soundtrack")], ["latin", qsTr("Latin")],
            ["k-pop", qsTr("K-pop")], ["experimental", qsTr("Experimental")], ["hard rock", qsTr("Hard rock")]]
}
function genreLabel(tag) {
    var g = genres()
    for (var i = 0; i < g.length; i++) if (g[i][0] === tag) return g[i][1]
    return tag
}

// The rows, top to bottom: trending, top albums, similar to the library (with a Lidarr), one per picked genre
function rows(picked, hasLidarr) {
    return ["trending", "albums"].concat(hasLidarr ? ["similar"] : [])
            .concat((picked || []).map(function(t) { return "genre:" + t }))
}
function rowLabel(list) {
    if (list.indexOf("genre:") === 0) return qsTr("Popular in %1").arg(genreLabel(list.substring(6)))
    return { trending: qsTr("Trending artists"), albums: qsTr("Top albums this week"),
             similar: qsTr("Similar to your artists") }[list] || list
}

// Saved as a JSON list in the settings
function parseGenres(s) {
    try { var l = JSON.parse(s || "[]"); return Array.isArray(l) ? l : [] } catch (e) { return [] }
}

// MusicBrainz artist id -> Lidarr artist
function owned(library) {
    var have = {}
    ;(library || []).forEach(function(a) { if (a.foreignArtistId) have[a.foreignArtistId] = a })
    return have
}

// Marks what is in the library (new copies, for bindings). An album counts by its artist (Lidarr adds artists).
function markOwned(items, library) {
    var have = owned(library)
    return items.map(function(x) {
        var lib = have[x.mbid] || null
        if (!!lib === !!x.inLibrary) return x
        var c = {}
        for (var k in x) c[k] = x[k]
        c.inLibrary = !!lib; c.libraryItem = lib
        c.badge = lib && x.kind === "album" ? qsTr("Artist in library") : ""
        return c
    })
}

var PAGE = 25

function artistItem(mbid, name, subtitle) {
    return { key: "a" + mbid, kind: "artist", mbid: mbid, rgMbid: "", title: name || "", subtitle: subtitle || "",
             inLibrary: false, libraryItem: null, badge: "" }
}

// cb(ok, items, hasMore, error). page counts from 1.
function items(api, list, page, library, cb) {
    function done(found, more) { cb(true, markOwned(found, library), more, "") }
    function fail(err) { cb(false, [], false, err) }
    var offset = (page - 1) * PAGE
    if (list === "trending") {
        api.call(LB, "GET", "/stats/sitewide/artists?range=week&count=" + PAGE + "&offset=" + offset, null,
                 function(ok, st, d, err) {
            if (!ok) return fail(err)
            var a = (d && d.payload && d.payload.artists) || []
            done(a.filter(function(x) { return !!x.artist_mbid })
                  .map(function(x) { return artistItem(x.artist_mbid, x.artist_name) }), a.length === PAGE && page < 8)
        })
    } else if (list === "albums") {
        api.call(LB, "GET", "/stats/sitewide/release-groups?range=week&count=" + PAGE + "&offset=" + offset, null,
                 function(ok, st, d, err) {
            if (!ok) return fail(err)
            var g = (d && d.payload && d.payload.release_groups) || []
            done(g.filter(function(x) { return !!x.release_group_mbid && x.artist_mbids && x.artist_mbids.length })
                  .map(function(x) {
                      return { key: "g" + x.release_group_mbid, kind: "album", mbid: x.artist_mbids[0],
                               rgMbid: x.release_group_mbid, title: x.release_group_name || "",
                               subtitle: x.artist_name || "", inLibrary: false, libraryItem: null, badge: "" }
                  }), g.length === PAGE && page < 8)
        })
    } else if (list === "similar") {
        similar(api, library, function(ok, found, err) { if (!ok) return fail(err); done(found, false) })
    } else if (list.indexOf("genre:") === 0) {
        byGenre(api, list.substring(6), function(ok, found, err) { if (!ok) return fail(err); done(found, false) })
    } else {
        fail("?")
    }
}

// Similar to the 3 artists added last (one request each: the labs API takes one artist at a time); what is
// already in the library is left out. Ranked by score, each artist once.
var SIMILAR_ALGO = "session_based_days_7500_session_300_contribution_5_threshold_10_limit_100_filter_True_skip_30"
function similar(api, library, cb) {
    var seeds = (library || []).filter(function(a) { return !!a.foreignArtistId })
            .sort(function(a, b) { return (b.added || "") < (a.added || "") ? -1 : (b.added || "") > (a.added || "") ? 1 : 0 })
            .slice(0, 3)
    if (!seeds.length) return cb(true, [], "")
    var have = owned(library), best = {}, pending = seeds.length, lastErr = "", anyOk = false
    seeds.forEach(function(s, si) {
        api.call(LB, "GET", "labs:/similar-artists/json?artist_mbids=" + s.foreignArtistId + "&algorithm=" + SIMILAR_ALGO,
                 null, function(ok, st, d, err) {
            if (ok) {
                anyOk = true
                ;(Array.isArray(d) ? d : []).forEach(function(x, i) {
                    if (!x.artist_mbid || have[x.artist_mbid]) return
                    var score = 1000 - i * 10 - si     // rank within its list, earlier seeds first on ties
                    if (!best[x.artist_mbid] || best[x.artist_mbid].score < score)
                        best[x.artist_mbid] = { score: score, item: artistItem(x.artist_mbid, x.name, s.artistName) }
                })
            } else {
                lastErr = err
            }
            if (--pending > 0) return
            if (!anyOk) return cb(false, [], lastErr)
            var list = Object.keys(best).map(function(k) { return best[k] })
            list.sort(function(a, b) { return b.score - a.score })
            cb(true, list.slice(0, 40).map(function(x) { return x.item }), "")
        })
    })
}

// Popular artists in a genre: ListenBrainz's tag radio gives popular recordings with that tag; their (first)
// artists, each once, in that order.
function byGenre(api, tag, cb) {
    api.call(LB, "GET", "/lb-radio/tags?tag=" + encodeURIComponent(tag) + "&operator=or&count=60&pop_begin=70&pop_end=100",
             null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        var ids = (Array.isArray(d) ? d : []).map(function(r) { return r.recording_mbid }).filter(function(x) { return !!x })
        if (!ids.length) return cb(true, [], "")
        api.call(LB, "GET", "/metadata/recording/?inc=artist&recording_mbids=" + ids.join(","), null,
                 function(ok2, st2, meta, err2) {
            if (!ok2) return cb(false, [], err2)
            var seen = {}, out = []
            ids.forEach(function(id) {
                var m = meta && meta[id], a = m && m.artist && m.artist.artists && m.artist.artists[0]
                if (!a || !a.artist_mbid || seen[a.artist_mbid]) return
                seen[a.artist_mbid] = true
                out.push(artistItem(a.artist_mbid, a.name))
            })
            cb(true, out, "")
        })
    })
}

// --- Pictures and adding, through the user's Lidarr

// Smaller versions of the remote pictures Lidarr's lookup returns (they can be 1 MB+)
function smaller(url) {
    return (url || "").replace("assets.fanart.tv/fanart/", "assets.fanart.tv/preview/")
                      .replace(/-1200\.jpg$/, "-250.jpg")
}

// Lookups are remembered (per Lidarr + item) and at most 3 run at a time
var cache = {}
var waiting = []
var running = 0
function pump() {
    while (running < 3 && waiting.length) {
        running++
        waiting.shift()()
    }
}

// The item as Lidarr knows it: cb(ok, {poster, arrItem (artist lookup result; for albums the album's artist),
// album}, error)
function lookup(api, svc, x, cb) {
    var key = svc.id + "|" + x.key
    var c = cache[key]
    if (c && c.done) return cb(c.ok, c.value, c.err)
    if (c) { c.cbs.push(cb); return }
    c = cache[key] = { done: false, cbs: [cb] }
    function finish(ok, value, err) {
        running--
        c.done = true; c.ok = ok; c.value = value; c.err = err
        if (!ok) delete cache[key]            // try again next time
        // One waiter that throws (a tile destroyed meanwhile: "invalid context") must not cost the others their
        // answer, nor stall the queue
        try {
            c.cbs.forEach(function(f) {
                try { f(ok, value, err) } catch (e) { console.warn("Soarr: lookup callback failed:", e) }
            })
        } finally {
            pump()
        }
    }
    waiting.push(function() {
        if (x.kind === "album") {
            api.call(svc, "GET", Arr.base(svc) + "/album/lookup?term=" + encodeURIComponent("lidarr:" + x.rgMbid), null,
                     function(ok, st, d, err) {
                if (!ok) return finish(false, null, err)
                var al = d && d[0]
                if (!al) return finish(true, { poster: "", arrItem: null, album: null }, "")
                var art = al.artist || null
                if (art) { art.title = art.artistName; art.sortTitle = art.sortName }
                var cover = al.remoteCover || ""
                ;(al.images || []).forEach(function(i) { if (!cover && i.coverType === "cover") cover = i.remoteUrl || "" })
                finish(true, { poster: smaller(cover), arrItem: art, album: al }, "")
            })
        } else {
            Arr.lookup(api, svc, "lidarr:" + x.mbid, function(ok, st, d, err) {
                if (!ok) return finish(false, null, err)
                var a = d && d[0]
                finish(true, { poster: a ? (a.id > 0 ? Arr.poster(api, svc, a, true) : smaller(a.remotePoster)) : "",
                               arrItem: a || null, album: null }, "")
            })
        }
    })
    pump()
}
