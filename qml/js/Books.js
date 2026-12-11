.pragma library
.import "Arr.js" as Arr

// Discover → Books: lists of books from Open Library (openlibrary.org, no key), covers from covers.openlibrary.org,
// only when the user switched on "Discover books online" (Settings): without it the Books tab isn't there, and
// Api.call refuses Open Library requests (the image loader refuses its covers). Approved by Dos (2026-12-11) for
// exactly this, covers included.
//  Adding goes through the user's Chaptarr: it looks the book up by ISBN (from Open Library) and adds it as an
// ebook or an audiobook, each with its own button, shown only for a Chaptarr that keeps that kind.
// Items: {key, olid ("OL27482W"), title, subtitle (author), author, year, poster, inLibrary, libraryItem, badge}

var OL = { type: "openlibrary" }
var PAGE = 20

// Subjects to pick from (Open Library subject keys)
function genres() {
    return [["fantasy", qsTr("Fantasy")], ["science_fiction", qsTr("Science fiction")], ["mystery", qsTr("Mystery")],
            ["thriller", qsTr("Thriller")], ["romance", qsTr("Romance")], ["horror", qsTr("Horror")],
            ["historical_fiction", qsTr("Historical fiction")], ["humor", qsTr("Humour")], ["poetry", qsTr("Poetry")],
            ["classics", qsTr("Classics")], ["young_adult_fiction", qsTr("Young adult")], ["children", qsTr("Children")],
            ["graphic_novels", qsTr("Graphic novels")], ["biography", qsTr("Biography")], ["history", qsTr("History")],
            ["science", qsTr("Science")], ["philosophy", qsTr("Philosophy")], ["psychology", qsTr("Psychology")],
            ["self-help", qsTr("Self-help")], ["business", qsTr("Business")], ["cooking", qsTr("Cooking")],
            ["travel", qsTr("Travel")], ["art", qsTr("Art")], ["music", qsTr("Music")]]
}
function genreLabel(key) {
    var g = genres()
    for (var i = 0; i < g.length; i++) if (g[i][0] === key) return g[i][1]
    return key
}
function parseGenres(s) {
    try { var l = JSON.parse(s || "[]"); return Array.isArray(l) ? l : [] } catch (e) { return [] }
}

// The rows, top to bottom: trending this week, popular this year, one per picked genre
function rows(picked) {
    return ["week", "year"].concat((picked || []).map(function(g) { return "genre:" + g }))
}
function rowLabel(list) {
    if (list.indexOf("genre:") === 0) return qsTr("Popular in %1").arg(genreLabel(list.substring(6)))
    return { week: qsTr("Trending this week"), year: qsTr("Popular this year") }[list] || list
}

// Cover picture (medium) by Open Library cover id; "" while book discovery is off
function cover(api, id, size) {
    var base = api.coverBase ? api.coverBase() : ""
    return id && base ? base + "/b/id/" + id + "-" + (size || "M") + ".jpg" : ""
}

function workId(key) { return String(key || "").replace("/works/", "") }

// --- Library marking: a book counts by its author (Chaptarr keeps authors); found by name
function norm(n) { return String(n || "").toLowerCase().replace(/[\s.,'’"_\-]+/g, " ").trim() }
function authorsByName(library) {
    var by = {}
    ;(library || []).forEach(function(a) { var n = norm(a.authorName || a.title); if (n) by[n] = a })
    return by
}
function markOwned(items, library) {
    var by = authorsByName(library)
    return items.map(function(x) {
        var lib = by[norm(x.author)] || null
        if (!!lib === !!x.inLibrary) return x
        var c = {}
        for (var k in x) c[k] = x[k]
        c.inLibrary = !!lib; c.libraryItem = lib
        c.badge = lib ? qsTr("Author in library") : ""
        return c
    })
}

function item(api, w) {
    var author = (w.author_name && w.author_name[0]) || (w.authors && w.authors[0] && w.authors[0].name) || ""
    return { key: "o" + workId(w.key), olid: workId(w.key), title: w.title || "", subtitle: author, author: author,
             year: w.first_publish_year || 0, poster: cover(api, w.cover_i || w.cover_id),
             inLibrary: false, libraryItem: null, badge: "" }
}

// cb(ok, items, hasMore, error). page counts from 1.
function items(api, list, page, library, cb) {
    var path
    if (list === "week" || list === "year")
        path = "/trending/" + (list === "week" ? "weekly" : "yearly") + ".json?limit=" + PAGE + "&page=" + page
    else if (list.indexOf("genre:") === 0)
        path = "/subjects/" + encodeURIComponent(list.substring(6)) + ".json?limit=" + PAGE + "&offset=" + (page - 1) * PAGE
    else return cb(false, [], false, "?")
    api.call(OL, "GET", path, null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], false, err)
        var works = d && Array.isArray(d.works) ? d.works : null
        if (!works) return cb(false, [], false, qsTr("Unexpected answer from Open Library"))
        var found = works.filter(function(w) { return w && w.key && w.title }).map(function(w) { return item(api, w) })
        cb(true, markOwned(found, library), works.length === PAGE && page < 10, "")
    }, 30000)
}

// Search: through the user's own Chaptarr (search words go only to the user's server, as on the other tabs).
// cb(ok, items, error); items carry arrBook (the Chaptarr lookup result) and no olid.
function search(api, svc, term, library, cb) {
    api.call(svc, "GET", Arr.base(svc) + "/book/lookup?term=" + encodeURIComponent(term), null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        if (!Array.isArray(d)) return cb(false, [], qsTr("Unexpected answer (is this address the service's own?)"))
        var seen = {}
        var found = d.filter(function(b) {
            var k = b && (b.foreignBookId || b.title)
            if (!k || seen[k]) return false
            seen[k] = true
            return true
        }).map(function(b) {
            var author = (b.author && b.author.authorName) || ""
            var y = b.releaseDate ? Number(String(b.releaseDate).substring(0, 4)) : 0
            return { key: "c" + (b.foreignBookId || b.title), olid: "", title: b.title || "", subtitle: author, author: author,
                     year: y, poster: Arr.poster(api, svc, b, true, "cover"), inLibrary: false, libraryItem: null, badge: "",
                     arrBook: b }
        })
        cb(true, markOwned(found, library), "")
    }, 90000)
}

// Whether Chaptarr already has the book as this kind: "files" (downloaded), "wanted" (monitored) or ""
function kindState(book, kind) {
    var local = (book && book[kind === "ebook" ? "localEbookBooks" : "localAudiobookBooks"]) || []
    if (local.some(function(b) { return b.hasFiles || (b.statistics && b.statistics.bookFileCount > 0) })) return "files"
    if (local.some(function(b) { return b.monitored })) return "wanted"
    return ""
}

// The book's details: description, subjects, first published, ISBNs (for Chaptarr), more covers.
// cb(ok, {description, subjects[], published, isbns[], authors[]}, error)
function details(api, olid, cb) {
    var out = { description: "", subjects: [], published: "", isbns: [], authors: [] }, left = 2, error = ""
    function done() {
        if (--left > 0) return
        if (error && !out.isbns.length && !out.description) return cb(false, out, error)
        cb(true, out, "")
    }
    api.call(OL, "GET", "/works/" + encodeURIComponent(olid) + ".json", null, function(ok, st, d, err) {
        if (ok && d && typeof d === "object") {
            var desc = d.description
            out.description = typeof desc === "string" ? desc : (desc && desc.value) || ""
            out.subjects = (d.subjects || []).filter(function(s) { return typeof s === "string" }).slice(0, 8)
            out.published = d.first_publish_date || ""
        } else error = error || err || qsTr("Unexpected answer from Open Library")
        done()
    }, 30000)
    api.call(OL, "GET", "/search.json?q=" + encodeURIComponent("key:/works/" + olid) + "&fields=key,isbn,author_name&limit=1", null,
             function(ok, st, d, err) {
        var doc = ok && d && Array.isArray(d.docs) ? d.docs[0] : null
        if (doc) {
            out.isbns = isbnOrder(doc.isbn || [])
            out.authors = doc.author_name || []
        } else if (!ok) error = error || err
        done()
    }, 30000)
}

// ISBN-13 first (978…: books in most of the world), then ISBN-10; each once
function isbnOrder(list) {
    var seen = {}
    var clean = list.map(function(x) { return String(x).replace(/[^0-9Xx]/g, "") })
                    .filter(function(x) { if (seen[x] || (x.length !== 13 && x.length !== 10)) return false; seen[x] = true; return true })
    return clean.filter(function(x) { return x.length === 13 }).concat(clean.filter(function(x) { return x.length === 10 }))
}

// --- Adding through Chaptarr

// Where a Chaptarr can put each kind: {ebook: rootFolder|null, audiobook: rootFolder|null} from its root folders
function kindsOf(folders) {
    var out = { ebook: null, audiobook: null }
    ;(folders || []).forEach(function(f) {
        Arr.folderKinds(f).forEach(function(k) { if (!out[k]) out[k] = f })
    })
    return out
}

// The book as Chaptarr knows it: looked up by ISBN (the first few that Chaptarr knows), else by title and author;
// only a result by the same author counts. cb(ok, book, error)
function chaptarrBook(api, svc, isbns, title, author, cb) {
    var tries = (isbns || []).slice(0, 4), a = norm(author), lastErr = ""
    // Same author: the names contain each other; a result without an author name never counts
    function sameAuthor(b) {
        var n = norm((b.author && b.author.authorName) || "")
        if (!n) return false
        return !a || n.indexOf(a) >= 0 || a.indexOf(n) >= 0
    }
    function byTitle() {
        api.call(svc, "GET", Arr.base(svc) + "/book/lookup?term=" + encodeURIComponent(title + " " + author), null,
                 function(ok, st, d, err) {
            if (!ok) return cb(false, null, err || lastErr)
            var t = norm(title)
            var mine = (Array.isArray(d) ? d : []).filter(sameAuthor)
            // The exact title first; else one that starts with it and goes on after a separator ("Dune: …")
            var hit = mine.filter(function(b) { return norm(b.title) === t })[0]
                      || mine.filter(function(b) { return norm(String(b.title || "").replace(/\s*[:(].*$/, "")) === t })[0]
            if (!hit) return cb(false, null, qsTr("Chaptarr doesn't know this book"))
            cb(true, hit, "")
        }, 90000)
    }
    function next(i) {
        if (i >= tries.length) return byTitle()
        api.call(svc, "GET", Arr.base(svc) + "/book/lookup?term=" + encodeURIComponent("isbn:" + tries[i]), null,
                 function(ok, st, d, err) {
            if (!ok) { lastErr = err; return next(i + 1) }       // one odd ISBN doesn't end the search
            var hit = (Array.isArray(d) ? d : []).filter(sameAuthor)[0]
            if (hit) return cb(true, hit, "")
            next(i + 1)
        }, 90000)
    }
    next(0)
}

// POST /book for one kind, as Chaptarr's web interface does: the book monitored as that kind, its author added (or
// kept) with only this book monitored. o: {rootFolderPath, qualityProfileId, metadataProfileId, search}
function bookPayload(book, kind, o) {
    var b = Arr.copy(book)
    var a = b.author ? b.author : {}
    a[kind + "QualityProfileId"] = o.qualityProfileId
    a[kind + "MetadataProfileId"] = o.metadataProfileId
    a[kind + "RootFolderPath"] = o.rootFolderPath
    a[kind + "Monitored"] = true
    a[kind + "MonitorNewItems"] = "none"
    a.monitored = true
    a.tags = a.tags || []
    a.addOptions = { monitor: "specificBook", searchForMissingBooks: false, booksToMonitor: [b.foreignBookId] }
    b.author = a
    b.id = 0
    b.localBookId = null
    var opts = {}
    for (var k in (b.addOptions || {})) opts[k] = b.addOptions[k]
    opts.searchForNewBook = !!o.search
    b.addOptions = opts
    b.ebookMonitored = kind === "ebook"
    b.audiobookMonitored = kind === "audiobook"
    b.monitored = true
    b.mediaType = kind
    if (Array.isArray(b.editions) && b.editions.length) {
        if (!b.editions.some(function(e) { return e.monitored })) { b.editions[0].monitored = true; b.editions[0].manualAdd = false }
    } else {
        b.editions = [{ monitored: true, manualAdd: false, title: b.title, overview: b.overview || "" }]
    }
    return b
}

// cb(ok, status, book | {queued: true, message}, error)
function addBook(api, svc, payload, cb) {
    api.call(svc, "POST", Arr.base(svc) + "/book", payload, function(ok, st, d, err) {
        if (!ok) return cb(ok, st, d, err)
        if (st === 202 || !d || !(d.id > 0))
            return cb(true, st, { queued: true, message: (d && d.message) || qsTr("Book queued: Chaptarr adds it when it can") }, "")
        cb(true, st, d, "")
    }, 120000)
}
