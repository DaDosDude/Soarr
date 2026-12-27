.pragma library
.import "Tankarr.js" as Tankarr
.import "Format.js" as Format

// Discover → Manga: AniList's lists (trending, popular, top rated, and per picked genre), a title's details, only
// while "Discover manga online" is on (Api.call({type: "anilist"}, "POST", "", {query, variables}):
// ApiClient::sendAniList, reading only; approved by Dos, 2026-12-27). Adding goes through the user's Tankarr: its
// catalogue search lists each result's AniList id, so the right series is found. Items: {key, anilistId, title,
// subtitle, year, poster, rating, date, inLibrary, libraryItem}.

var AL = { type: "anilist" }
var PAGE = 25
var FIELDS = "id title { romaji english } startDate { year month day } status chapters volumes averageScore genres format "
           + "countryOfOrigin coverImage { large }"

function genres() {
    return [["Action", qsTr("Action")], ["Adventure", qsTr("Adventure")], ["Comedy", qsTr("Comedy")], ["Drama", qsTr("Drama")],
            ["Fantasy", qsTr("Fantasy")], ["Horror", qsTr("Horror")], ["Mystery", qsTr("Mystery")], ["Psychological", qsTr("Psychological")],
            ["Romance", qsTr("Romance")], ["Sci-Fi", qsTr("Science fiction")], ["Slice of Life", qsTr("Slice of life")],
            ["Sports", qsTr("Sports")], ["Supernatural", qsTr("Supernatural")], ["Thriller", qsTr("Thriller")],
            ["Mecha", qsTr("Mecha")], ["Music", qsTr("Music")], ["Mahou Shoujo", qsTr("Magical girl")]]
}
function genreLabel(key) {
    var g = genres()
    for (var i = 0; i < g.length; i++) if (g[i][0] === key) return g[i][1]
    return key
}
function parseGenres(s) {
    try { var l = JSON.parse(s || "[]"); return Array.isArray(l) ? l : [] } catch (e) { return [] }
}

// The rows, top to bottom: trending, popular, top rated, then one per picked genre
function rows(picked) { return ["trending", "popular", "top"].concat((picked || []).map(function(g) { return "genre:" + g })) }
function rowLabel(r) {
    if (r.indexOf("genre:") === 0) return qsTr("Popular in %1").arg(genreLabel(r.substring(6)))
    return { trending: qsTr("Trending now"), popular: qsTr("Popular"), top: qsTr("Top rated") }[r] || r
}

function kindOf(country) { return country === "KR" ? qsTr("Manhwa") : country === "CN" || country === "TW" ? qsTr("Manhua") : "" }
function pad(n) { return n < 10 ? "0" + n : String(n) }

function item(m) {
    var t = m.title || {}, d = m.startDate || {}
    return { key: "a" + m.id, anilistId: String(m.id), title: t.english || t.romaji || "", subtitle: kindOf(m.countryOfOrigin),
             year: d.year || "", poster: (m.coverImage && m.coverImage.large) || "",
             rating: m.averageScore ? (m.averageScore / 10).toFixed(1) : "",
             date: d.year ? d.year + "-" + pad(d.month || 1) + "-" + pad(d.day || 1) : "",
             romaji: t.romaji || "", inLibrary: false, libraryItem: null, badge: "" }
}

// In the library: by title (Tankarr's library has no AniList id; its titles are often in capitals)
// (ES5: the phone's Qt 5.6 has no \p{…} classes; punctuation and spaces go, letters of any script stay)
function norm(s) { return String(s || "").toLowerCase().replace(/[\s.,:;!?'’"`~()\[\]{}<>\/\\|_\-–—*&^%$#@+=]+/g, " ").trim() }
function markOwned(items, library) {
    var have = {}
    ;(library || []).forEach(function(m) { have[norm(m.title)] = m; if (m.source_title) have[norm(m.source_title)] = m })
    return (items || []).map(function(x) {
        var c = {}
        for (var k in x) c[k] = x[k]
        c.libraryItem = have[norm(x.title)] || have[norm(x.romaji)] || null
        c.inLibrary = !!c.libraryItem
        return c
    })
}

// A row, a page at a time: cb(ok, items, hasMore, error)
function items(api, row, page, library, cb) {
    var sort = row === "popular" ? "POPULARITY_DESC" : row === "top" ? "SCORE_DESC" : row === "trending" ? "TRENDING_DESC" : "POPULARITY_DESC"
    var genre = row.indexOf("genre:") === 0 ? row.substring(6) : null
    var q = "query ($page: Int, $perPage: Int, $sort: [MediaSort], $genre: String) { Page(page: $page, perPage: $perPage) { "
          + "pageInfo { hasNextPage } media(type: MANGA, sort: $sort, isAdult: false, genre: $genre) { " + FIELDS + " } } }"
    var vars = { page: page, perPage: PAGE, sort: [sort] }
    if (genre) vars.genre = genre
    api.call(AL, "POST", "", { query: q, variables: vars }, function(ok, st, d, err) {
        if (!ok) return cb(false, [], false, err)
        var p = d && d.Page
        if (!p || !Array.isArray(p.media)) return cb(false, [], false, qsTr("Unexpected answer from AniList"))
        cb(true, markOwned(p.media.map(item), library), !!(p.pageInfo && p.pageInfo.hasNextPage) && page < 6, "")
    }, 30000)
}

// Search titles: cb(ok, items, error)
function search(api, term, library, cb) {
    var q = "query ($search: String) { Page(page: 1, perPage: 30) { media(type: MANGA, search: $search, isAdult: false, "
          + "sort: SEARCH_MATCH) { " + FIELDS + " } } }"
    api.call(AL, "POST", "", { query: q, variables: { search: term } }, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        var p = d && d.Page
        if (!p || !Array.isArray(p.media)) return cb(false, [], qsTr("Unexpected answer from AniList"))
        cb(true, markOwned(p.media.map(item), library), "")
    }, 30000)
}

// AniList's descriptions have some HTML (<br>, <i>) and a "(Source: …)" line
function plain(html) {
    return String(html || "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, "").replace(/&amp;/g, "&")
        .replace(/&quot;/g, "\"").replace(/&#0?39;|&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
        .replace(/\n{3,}/g, "\n\n").trim()
}

// A title: cb(ok, {title, romaji, year, status, chapters, volumes, rating, genres, authors, description, poster,
// url, kind}, error)
function details(api, id, cb) {
    var q = "query ($id: Int) { Media(id: $id, type: MANGA) { id title { romaji english native } startDate { year } status "
          + "chapters volumes averageScore genres countryOfOrigin siteUrl description(asHtml: false) coverImage { extraLarge large } "
          + "staff(perPage: 4, sort: RELEVANCE) { edges { role node { name { full } } } } } }"
    api.call(AL, "POST", "", { query: q, variables: { id: Number(id) } }, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        var m = d && d.Media
        if (!m || !m.id) return cb(false, null, qsTr("Unexpected answer from AniList"))
        var authors = (((m.staff || {}).edges) || []).filter(function(e) { return /story|art/i.test(e.role || "") })
            .map(function(e) { return e.node && e.node.name ? e.node.name.full : "" }).filter(function(n) { return !!n })
        var t = m.title || {}
        cb(true, { title: t.english || t.romaji || "", romaji: t.romaji || "", native: t.native || "",
                   year: (m.startDate && m.startDate.year) || "", status: m.status || "", chapters: m.chapters || 0,
                   volumes: m.volumes || 0, rating: m.averageScore ? (m.averageScore / 10).toFixed(1) : "",
                   genres: m.genres || [], authors: authors.filter(function(n, i) { return authors.indexOf(n) === i }),
                   description: plain(m.description), poster: (m.coverImage && (m.coverImage.extraLarge || m.coverImage.large)) || "",
                   url: m.siteUrl || "", kind: kindOf(m.countryOfOrigin) }, "")
    }, 30000)
}

// "Recently downloaded": the user's Tankarr has no history, so its series by when files last came into the library
// (last_library_update), newest first. Tiles open the series in Tankarr.
function recentItems(api, svc, cb) {
    Tankarr.library(api, svc, function(ok, st, list, err) {
        if (!ok) return cb(false, [], false, err)
        var out = list.filter(function(m) { return !!m.last_library_update })
            .sort(function(a, b) { return String(b.last_library_update).localeCompare(String(a.last_library_update)) })
            .slice(0, 20).map(function(m) {
                return { key: "r" + m.id, seriesId: m.id, title: m.title || "", subtitle: Tankarr.count(m), poster: m.cover_url || "",
                         recent: true, inLibrary: false, libraryItem: m, badge: Format.relativeDate(m.last_library_update) }
            })
        cb(true, out, false, "")
    })
}

function statusLabel(s) {
    return { FINISHED: qsTr("Finished"), RELEASING: qsTr("Releasing"), NOT_YET_RELEASED: qsTr("Not yet released"),
             CANCELLED: qsTr("Cancelled"), HIATUS: qsTr("On hiatus") }[s] || s || ""
}

// The Tankarr series for an AniList title: searched in Tankarr's catalogue by its titles, matched on the AniList id
// its results list. cb(ok, result or null, error): result.in_library / library_manga_id say whether it is there.
function tankarrMatch(api, svc, info, anilistId, cb) {
    var tries = [info.title, info.romaji].filter(function(t, i, a) { return !!t && a.indexOf(t) === i })
    function next() {
        var term = tries.shift()
        if (!term) return cb(true, null, "")
        Tankarr.find(api, svc, term, function(ok, st, list, err) {
            if (!ok) return cb(false, null, err)
            var hit = list.filter(function(r) { return Tankarr.anilistId(r) === String(anilistId) })[0]
            if (hit) return cb(true, hit, "")
            next()
        })
    }
    next()
}
