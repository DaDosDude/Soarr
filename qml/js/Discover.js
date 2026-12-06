.pragma library
.import "Arr.js" as Arr

// Discover: what is trending, coming soon and top rated; titles already in the library are marked
// (inLibrary + libraryItem) and open their page.
//  From TMDB (themoviedb.org), and only when the user switched on online discovery (Settings): without it,
//  Discover isn't shown at all, and Api.call refuses TMDB requests. Adding goes through Radarr/Sonarr, which
//  look the title up by its TMDB id ("tmdb:<id>").
// Items: {key, tmdbId, title, year, overview, poster, rating, inLibrary, libraryItem}

// The rows of the Discover page, top to bottom
var ROWS = ["trending", "upcoming", "top_rated"]

function listLabels() {
    return { trending: qsTr("Trending"), popular: qsTr("Popular"), upcoming: qsTr("Coming soon"),
             top_rated: qsTr("Top rated") }
}

// tmdbId -> library item, for everything in a Radarr/Sonarr library
function owned(library) {
    var have = {}
    ;(library || []).forEach(function(x) { if (x.tmdbId) have[x.tmdbId] = x })
    return have
}

// Marks what is in the library (new copies, for bindings); the rest stays as it was
function markOwned(items, library) {
    var have = owned(library)
    return items.map(function(x) {
        var lib = have[x.tmdbId] || null
        if (!lib && !x.inLibrary) return x
        var c = {}
        for (var k in x) c[k] = x[k]
        if (lib) { c.inLibrary = true; c.libraryItem = lib }
        return c
    })
}

// kind: "movies" | "series". "upcoming": not out yet, most anticipated (popularity) first.
function tmdbPath(kind, list, page, language, today) {
    var t = kind === "movies" ? "movie" : "tv"
    var base
    if (list === "trending") base = "/trending/" + t + "/week?"
    else if (list === "upcoming")
        base = "/discover/" + t + "?sort_by=popularity.desc&" + (t === "movie" ? "primary_release_date.gte=" : "first_air_date.gte=")
               + Arr.dayKey(today || new Date()) + "&"
    else base = "/" + t + "/" + list + "?"
    return base + "page=" + (page || 1) + (language ? "&language=" + encodeURIComponent(language) : "")
}

// cb(ok, items, hasMore, error). language: e.g. "en-US" (titles and overviews in the phone's language).
function tmdbItems(api, kind, list, page, language, library, cb) {
    api.call({ type: "tmdb" }, "GET", tmdbPath(kind, list, page, language), null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], false, err)
        var items = ((d && d.results) || []).map(function(r) {
            var date = r.first_air_date || r.release_date || ""
            return { key: "t" + r.id, tmdbId: r.id, title: r.name || r.title || r.original_name || r.original_title || "",
                     year: date ? Number(date.substring(0, 4)) : 0, overview: r.overview || "",
                     poster: r.poster_path ? "https://image.tmdb.org/t/p/w342" + r.poster_path : "",
                     rating: r.vote_average ? Number(r.vote_average).toFixed(1) : "",
                     date: date, inLibrary: false, libraryItem: null }
        })
        cb(true, markOwned(items, library), !!d && d.page < d.total_pages, "")
    }, 30000)
}

// "en_US" → "en-US" (TMDB's language format)
function tmdbLanguage(localeName) {
    return String(localeName || "").replace("_", "-")
}

// --- Adding

// The title as the user's Radarr/Sonarr knows it, for adding (or its library copy: id > 0).
// cb(ok, item, error)
function lookupForAdd(api, svc, tmdbId, cb) {
    Arr.lookup(api, svc, "tmdb:" + tmdbId, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        if (!d || !d.length)
            return cb(false, null, Arr.isSonarr(svc) ? qsTr("Sonarr doesn't know this series") : qsTr("Radarr doesn't know this movie"))
        cb(true, d[0], "")
    })
}
