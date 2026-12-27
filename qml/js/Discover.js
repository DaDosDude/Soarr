.pragma library
.import "Arr.js" as Arr
.import "Format.js" as Format

// Discover: what is trending, coming soon and top rated; titles already in the library are marked
// (inLibrary + libraryItem) and open their page.
//  From TMDB (themoviedb.org), and only when the user switched on online discovery (Settings): without it,
//  Discover isn't shown at all, and Api.call refuses TMDB requests. Adding goes through Radarr/Sonarr, which
//  look the title up by its TMDB id ("tmdb:<id>").
// Items: {key, tmdbId, title, year, overview, poster, rating, inLibrary, libraryItem}

// Discover's tabs: each only while its switch is on (Settings) and there is a service to add to:
// movies with a Radarr, series with a Sonarr, music with a Lidarr, books with a Chaptarr, comics with a Mylar3,
// manga with a Tankarr.
// None: no Discover at all.
function kinds(services, tmdbOn, musicOn, booksOn, comicsOn, mangaOn) {
    function has(t) { return (services || []).some(function(s) { return s.type === t }) }
    return (tmdbOn && has("radarr") ? ["movies"] : []).concat(tmdbOn && has("sonarr") ? ["series"] : [])
            .concat(musicOn && has("lidarr") ? ["music"] : []).concat(booksOn && has("chaptarr") ? ["books"] : [])
            .concat(comicsOn && has("mylar3") ? ["comics"] : []).concat(mangaOn && has("tankarr") ? ["manga"] : [])
}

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
                     poster: img(r.poster_path),
                     rating: r.vote_average ? Number(r.vote_average).toFixed(1) : "",
                     date: date, inLibrary: false, libraryItem: null }
        })
        cb(true, markOwned(items, library), !!d && d.page < d.total_pages, "")
    }, 30000)
}

// --- Details, cast, trailers, people (TMDB; same opt-in as the lists)

var IMG = "https://image.tmdb.org/t/p/"
function img(path, size) { return path ? IMG + (size || "w342") + path : "" }

function year(date) { return date ? Number(String(date).substring(0, 4)) : 0 }

// Trailers and teasers first, official first; YouTube/Vimeo only (opened in the browser on a tap)
function trailers(videos) {
    var rank = { Trailer: 0, Teaser: 1 }
    return (videos || []).filter(function(v) {
        return (v.site === "YouTube" || v.site === "Vimeo") && v.key && rank[v.type] !== undefined
    }).sort(function(a, b) {
        return (rank[a.type] - rank[b.type]) || ((b.official ? 1 : 0) - (a.official ? 1 : 0))
    }).slice(0, 6).map(function(v) {
        return { name: v.name || v.type, type: v.type, site: v.site,
                 url: v.site === "YouTube" ? "https://www.youtube.com/watch?v=" + v.key : "https://vimeo.com/" + v.key }
    })
}

// kind: "movies" | "series". cb(ok, details, error). details: {kind, tmdbId, title, year, date, overview, tagline,
// poster, backdrop, rating, genres[], runtime (min), seasons, status, makers[] (directors / creators),
// cast[{id, name, character, photo}], trailers[{name, type, site, url}]}
function tmdbDetails(api, kind, tmdbId, language, cb) {
    var t = kind === "movies" ? "movie" : "tv"
    var lang2 = String(language || "").split("-")[0]
    var path = "/" + t + "/" + tmdbId + "?append_to_response=credits,videos,external_ids"
               + (language ? "&language=" + encodeURIComponent(language) : "")
               + "&include_video_language=" + (lang2 && lang2 !== "en" ? lang2 + "," : "") + "en,null"
    api.call({ type: "tmdb" }, "GET", path, null, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        var date = d.release_date || d.first_air_date || ""
        var crew = (d.credits && d.credits.crew) || []
        var makers = t === "movie" ? crew.filter(function(c) { return c.job === "Director" }).map(function(c) { return c.name })
                                   : (d.created_by || []).map(function(c) { return c.name })
        cb(true, {
            kind: kind, tmdbId: d.id, title: d.title || d.name || "", year: year(date), date: date,
            overview: d.overview || "", tagline: d.tagline || "",
            poster: img(d.poster_path), backdrop: img(d.backdrop_path, "w780"),
            rating: d.vote_average ? Number(d.vote_average).toFixed(1) : "",
            genres: (d.genres || []).map(function(g) { return g.name }),
            runtime: d.runtime || ((d.episode_run_time || [])[0] || 0),
            seasons: d.number_of_seasons || 0, status: d.status || "", makers: makers,
            votes: d.vote_count || 0,
            imdbId: d.imdb_id || (d.external_ids && d.external_ids.imdb_id) || "",
            tvdbId: (d.external_ids && d.external_ids.tvdb_id) || 0,
            cast: ((d.credits && d.credits.cast) || []).slice(0, 20).map(function(c) {
                return { id: c.id, name: c.name || "", character: c.character || "", photo: img(c.profile_path, "w185") }
            }),
            trailers: trailers(d.videos && d.videos.results)
        }, "")
    }, 30000)
}

// Ratings to show: TMDB's own, plus what the user's Radarr (IMDb, Rotten Tomatoes, Metacritic) or Sonarr
// (one score) knows. arrItem: the Radarr/Sonarr lookup result, or null. [{source, text}]
function ratings(details, arrItem, today) {
    var out = []
    // Not out yet (or no date): early votes say little, so no ratings at all
    if (!details || !details.date || details.date > Arr.dayKey(today || new Date())) return out
    if (details && details.rating) out.push({ source: "TMDB", text: details.rating })
    var r = arrItem && arrItem.ratings
    if (r && r.imdb && r.imdb.value) out.push({ source: "IMDb", text: Number(r.imdb.value).toFixed(1) })
    if (r && r.rottenTomatoes && r.rottenTomatoes.value) out.push({ source: "Rotten Tomatoes", text: r.rottenTomatoes.value + "%" })
    if (r && r.metacritic && r.metacritic.value) out.push({ source: "Metacritic", text: String(r.metacritic.value) })
    if (r && r.value !== undefined && !r.imdb && r.value > 0)        // Sonarr: one score
        out.push({ source: "Sonarr", text: Number(r.value).toFixed(1) })
    return out
}

// Pages about the title elsewhere, opened in the browser on a tap (Soarr itself doesn't contact them)
function links(details, arrItem) {
    if (!details) return []
    var out = []
    var imdb = details.imdbId || (arrItem && arrItem.imdbId) || ""
    var tvdb = details.tvdbId || (arrItem && arrItem.tvdbId) || 0
    if (imdb) out.push({ name: "IMDb", url: "https://www.imdb.com/title/" + imdb + "/" })
    out.push({ name: "TMDB", url: "https://www.themoviedb.org/" + (details.kind === "movies" ? "movie/" : "tv/") + details.tmdbId })
    if (details.kind === "series" && tvdb) out.push({ name: "TVDB", url: "https://thetvdb.com/dereferrer/series/" + tvdb })
    return out
}

// A person and what they worked on, newest first (no date: last); talk shows and news left out.
// cb(ok, person, error). person: {id, name, biography, photo, born, died, place, department,
// credits[{key, kind, tmdbId, title, year, date, role, poster, rating, inLibrary, libraryItem}]}
function tmdbPerson(api, personId, language, cb) {
    var path = "/person/" + personId + "?append_to_response=combined_credits"
               + (language ? "&language=" + encodeURIComponent(language) : "")
    api.call({ type: "tmdb" }, "GET", path, null, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        var seen = {}, list = []
        var cc = d.combined_credits || {}
        function addAll(arr, crew) {
            ;(arr || []).forEach(function(c) {
                if (c.media_type !== "movie" && c.media_type !== "tv") return
                var g = c.genre_ids || []
                if (c.media_type === "tv" && (g.indexOf(10767) >= 0 || g.indexOf(10763) >= 0)) return
                var kind = c.media_type === "movie" ? "movies" : "series"
                var key = kind + c.id, role = crew ? (c.job || "") : (c.character || "")
                if (seen[key]) {
                    if (role && seen[key].role.indexOf(role) < 0) seen[key].role += (seen[key].role ? ", " : "") + role
                    return
                }
                var date = c.release_date || c.first_air_date || ""
                seen[key] = { key: key, kind: kind, tmdbId: c.id, title: c.title || c.name || "", year: year(date), date: date,
                              role: role, poster: img(c.poster_path, "w185"),
                              rating: c.vote_average ? Number(c.vote_average).toFixed(1) : "",
                              inLibrary: false, libraryItem: null }
                list.push(seen[key])
            })
        }
        addAll(cc.cast, false)
        addAll(cc.crew, true)
        list.sort(function(a, b) { return (b.date || "0") < (a.date || "0") ? -1 : (b.date || "0") > (a.date || "0") ? 1 : 0 })
        cb(true, { id: d.id, name: d.name || "", biography: d.biography || "", photo: img(d.profile_path, "w342"),
                   born: d.birthday || "", died: d.deathday || "", place: d.place_of_birth || "",
                   department: d.known_for_department || "", credits: list }, "")
    }, 30000)
}

// Marks credits of both kinds against a Radarr and a Sonarr library
function markCredits(credits, movieLibrary, seriesLibrary) {
    var movies = markOwned(credits.filter(function(c) { return c.kind === "movies" }), movieLibrary)
    var series = markOwned(credits.filter(function(c) { return c.kind === "series" }), seriesLibrary)
    var byKey = {}
    movies.concat(series).forEach(function(c) { byKey[c.key] = c })
    return credits.map(function(c) { return byKey[c.key] })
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

// --- Recently downloaded: what the tab's own server imported lately (its history; no outside service).
// cb(ok, items, hasMore, error); items open their library page (recent + libraryItem), badge: when ("Today").
function recentItems(api, svc, cb) {
    Arr.recentImports(api, svc, 20, function(list) {
        cb(true, list.map(function(x) {
            return { key: "r" + x.key, title: x.title || "", subtitle: x.subtitle || "", poster: x.poster || "",
                     recent: true, libraryItem: x.library, inLibrary: false, badge: Format.relativeDate(x.date) }
        }), false, "")
    })
}

// --- Search: any title, through the user's own Radarr (movies) or Sonarr (series) lookup, so the search terms
// go only to the user's own server. Results with a TMDB id open the detail page like the rows; the rest
// (Sonarr sometimes has none) open the library copy or the add dialog straight away.
// cb(ok, items, error). Items as in the rows, plus arrItem (the lookup result, for adding).
function searchItems(api, svc, term, library, cb) {
    Arr.lookup(api, svc, term, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        var items = (d || []).map(function(r, i) {
            var lib = r.id > 0 ? r : null
            return { key: r.tmdbId ? "t" + r.tmdbId : "a" + (r.tvdbId || i), tmdbId: r.tmdbId || 0,
                     title: r.title || "", year: r.year || 0, overview: r.overview || "",
                     poster: Arr.isLidarr(svc) && !lib ? (r.remotePoster || "").replace("assets.fanart.tv/fanart/", "assets.fanart.tv/preview/")
                                                       : Arr.poster(api, svc, r, true),
                     rating: "", date: "", inLibrary: !!lib, libraryItem: lib, arrItem: r }
        })
        cb(true, markOwned(items, library), "")
    })
}
