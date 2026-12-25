.pragma library

// Sonarr / Radarr / Lidarr / Whisparr API semantics, shared by the pages in qml/pages/arr/.
// Sonarr and Radarr speak /api/v3, Lidarr /api/v1, all with the same patterns; "series" vs "movie" vs
// "artist" (albums, tracks) differs. Whisparr v2 ("whisparr") is Sonarr-based: sites as series, years as
// seasons, scenes as episodes without numbers (a release date instead), so it takes the Sonarr branches
// (isSonarr) with a few labels changed. Whisparr v3 ("whisparr3") is Radarr-based: movies and scenes in one
// /movie list (itemType), so it takes the Radarr branches. Chaptarr (/api/v1, a Readarr fork) is shaped like
// Lidarr: authors (title from authorName) with books, each book an ebook or an audiobook (mediaType). Lidarr artists get title/sortTitle copied from artistName/sortName
// (withTitles), so lists, search and sorting work on all three alike.
// Callbacks: function(ok, status, data, error) unless noted.

var API = "/api/v3"
var LIBRARY_TIMEOUT = 60000
var RELEASE_TIMEOUT = 180000      // interactive search asks every indexer

// Series-shaped (Sonarr, Whisparr v2)
function isSonarr(svc) { return !!svc && (svc.type === "sonarr" || svc.type === "whisparr") }
function isLidarr(svc) { return !!svc && svc.type === "lidarr" }
function isWhisparr(svc) { return !!svc && svc.type === "whisparr" }       // v2: sites → years → scenes
function isWhisparr3(svc) { return !!svc && svc.type === "whisparr3" }     // v3: movies and scenes
function isChaptarr(svc) { return !!svc && svc.type === "chaptarr" }       // authors → books (ebook / audiobook)
var ARR_TYPES = ["sonarr", "radarr", "lidarr", "whisparr", "whisparr3", "chaptarr"]
function isArr(svc) { return !!svc && ARR_TYPES.indexOf(svc.type) >= 0 }
// Counted in parts (episodes / tracks) rather than one file per item (Radarr)
function counted(svc) { return isSonarr(svc) || isLidarr(svc) || isChaptarr(svc) }
function noun(svc) { return isSonarr(svc) ? "series" : isLidarr(svc) ? "artist" : isChaptarr(svc) ? "author" : "movie" }
// The page that shows one library item
function detailPage(svc) {
    return isSonarr(svc) ? "SeriesDetailPage.qml" : isLidarr(svc) ? "ArtistDetailPage.qml"
         : isChaptarr(svc) ? "AuthorDetailPage.qml" : "MovieDetailPage.qml"
}
function base(svc) { return isLidarr(svc) || isChaptarr(svc) ? "/api/v1" : API }

// Lidarr / Chaptarr: title/sortTitle from artistName / authorName and sortName (an object or a list), for the
// shared list code
function withTitles(svc, d) {
    if (!(isLidarr(svc) || isChaptarr(svc)) || !d || typeof d !== "object") return d
    var key = isLidarr(svc) ? "artistName" : "authorName"
    function one(x) {
        if (x && x[key] !== undefined && x.title === undefined) { x.title = x[key]; x.sortTitle = x.sortName || x[key] }
        return x
    }
    return d.map ? d.map(one) : one(d)
}
function titled(svc, cb) { return function(ok, st, d, err) { cb(ok, st, ok ? withTitles(svc, d) : d, err) } }

function qs(params) {
    var out = []
    for (var k in params)
        if (params[k] !== undefined && params[k] !== null)
            out.push(encodeURIComponent(k) + "=" + encodeURIComponent(params[k]))
    return out.length ? "?" + out.join("&") : ""
}

function copy(o) { return JSON.parse(JSON.stringify(o)) }

// ---- library ----

function loadLibrary(api, svc, cb) {
    api.call(svc, "GET", base(svc) + "/" + noun(svc), null, titled(svc, cb), LIBRARY_TIMEOUT)
}

function loadItem(api, svc, id, cb) {
    api.call(svc, "GET", base(svc) + "/" + noun(svc) + "/" + id, null, titled(svc, cb))
}

// Lidarr: an artist's albums (newest first) and an album's tracks (disc, then track order)
function loadAlbums(api, svc, artistId, cb) {
    api.call(svc, "GET", base(svc) + "/album" + qs({ artistId: artistId }), null, function(ok, st, d, err) {
        if (ok && d && d.sort) d.sort(function(a, b) { return String(b.releaseDate || "").localeCompare(String(a.releaseDate || "")) })
        cb(ok, st, d, err)
    }, LIBRARY_TIMEOUT)
}

function loadTracks(api, svc, albumId, cb) {
    api.call(svc, "GET", base(svc) + "/track" + qs({ albumId: albumId }), null, function(ok, st, d, err) {
        if (ok && d && d.sort) d.sort(function(a, b) {
            return (a.mediumNumber || 0) - (b.mediumNumber || 0) || (a.absoluteTrackNumber || 0) - (b.absoluteTrackNumber || 0)
        })
        cb(ok, st, d, err)
    }, LIBRARY_TIMEOUT)
}

function setAlbumsMonitored(api, svc, albumIds, monitored, cb) {
    api.call(svc, "PUT", base(svc) + "/album/monitor", { albumIds: albumIds, monitored: monitored }, cb)
}

function searchAlbums(api, svc, albumIds, cb) {
    command(api, svc, { name: "AlbumSearch", albumIds: albumIds }, cb)
}

// Chaptarr: an author's books, newest first (books without a date last)
function loadBooks(api, svc, authorId, cb) {
    api.call(svc, "GET", base(svc) + "/book" + qs({ authorId: authorId }), null, function(ok, st, d, err) {
        if (ok && !Array.isArray(d)) return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        if (ok) d.sort(function(a, b) { return String(b.releaseDate || "").localeCompare(String(a.releaseDate || ""))
                                               || String(a.title || "").localeCompare(String(b.title || "")) })
        cb(ok, st, d, err)
    }, LIBRARY_TIMEOUT)
}

function setBooksMonitored(api, svc, bookIds, monitored, cb) {
    api.call(svc, "PUT", base(svc) + "/book/monitor", { bookIds: bookIds, monitored: monitored }, cb)
}

function searchBooks(api, svc, bookIds, cb) {
    command(api, svc, { name: "BookSearch", bookIds: bookIds }, cb)
}

// "Ebook" / "Audiobook"
function mediaTypeLabel(t) { return t === "audiobook" ? qsTr("Audiobook") : t === "ebook" ? qsTr("Ebook") : "" }

// Book row line: "2009 · Ebook · Discworld #1"
function bookLine(b) {
    var y = b.releaseDate ? String(b.releaseDate).substring(0, 4) : ""
    var series = b.seriesTitle ? String(b.seriesTitle).split(";")[0] : ""
    return [y, mediaTypeLabel(b.mediaType), series].filter(function(x) { return x }).join(" · ")
}

// downloaded | missing | unmonitored | unaired (not out yet or no date)
function bookState(b, now) {
    var s = b.statistics || {}
    if (b.hasFiles || s.bookFileCount > 0) return "downloaded"
    if (!b.monitored) return "unmonitored"
    // releaseDate is a calendar date (UTC midnight): compared as the local day
    if (!b.releaseDate || String(b.releaseDate).substring(0, 10) > dayKey(now || new Date())) return "unaired"
    return "missing"
}

function loadEpisodes(api, svc, seriesId, cb) {
    api.call(svc, "GET", base(svc) + "/episode" + qs({ seriesId: seriesId }), null, cb, LIBRARY_TIMEOUT)
}

// PUT takes the full object and returns the updated one.
function updateItem(api, svc, item, cb) {
    api.call(svc, "PUT", base(svc) + "/" + noun(svc) + "/" + item.id, item, titled(svc, cb))
}

// Edit an existing series/movie. moveFiles: move it on disk when the path changed.
function saveItem(api, svc, item, moveFiles, cb) {
    api.call(svc, "PUT", base(svc) + "/" + noun(svc) + "/" + item.id + (moveFiles ? qs({ moveFiles: true }) : ""), item, titled(svc, cb))
}

// Root folder an item lives in: its rootFolderPath, else the longest root folder that prefixes
// its path, else its parent directory.
function itemRootFolder(item, folders) {
    if (item.rootFolderPath) return String(item.rootFolderPath).replace(/\/+$/, "")
    var best = ""
    ;(folders || []).forEach(function(f) {
        var p = String(f.path).replace(/\/+$/, "")
        if (item.path && item.path.indexOf(p + "/") === 0 && p.length > best.length) best = p
    })
    if (!best && item.path) {           // not under a root folder: its parent directory
        var parts = String(item.path).replace(/\/+$/, "").split("/")
        parts.pop()
        best = parts.join("/")
    }
    return best
}

// opts: {qualityProfileId, rootFolderPath, monitored, seriesType, seasonFolder, minimumAvailability}
// Returns {item, moved}: moved when the root folder changed (path rewritten, same folder name).
function editPayload(svc, item, opts, folders) {
    var p = copy(item)
    p.qualityProfileId = opts.qualityProfileId
    p.monitored = !!opts.monitored
    if (isLidarr(svc)) {
        if (opts.metadataProfileId) p.metadataProfileId = opts.metadataProfileId
    } else if (isSonarr(svc)) {
        p.seriesType = opts.seriesType || p.seriesType
        p.seasonFolder = !!opts.seasonFolder
    } else {
        p.minimumAvailability = opts.minimumAvailability || p.minimumAvailability
    }
    var oldRoot = itemRootFolder(item, folders)
    var newRoot = String(opts.rootFolderPath || oldRoot).replace(/\/+$/, "")
    var moved = !!newRoot && newRoot !== oldRoot && !!item.path
    if (moved) {
        var name = String(item.path).replace(/\/+$/, "").split("/").pop()
        p.path = newRoot + "/" + name
        p.rootFolderPath = newRoot
    }
    return { item: p, moved: moved }
}

function setMonitored(api, svc, item, monitored, cb) {
    var c = copy(item)
    c.monitored = monitored
    // Chaptarr goes by the flag of each kind the author is kept as (null: not kept as that kind)
    if (isChaptarr(svc)) {
        if (c.ebookMonitored !== null && c.ebookMonitored !== undefined) c.ebookMonitored = monitored
        if (c.audiobookMonitored !== null && c.audiobookMonitored !== undefined) c.audiobookMonitored = monitored
    }
    updateItem(api, svc, c, cb)
}

function setSeasonMonitored(api, svc, series, seasonNumber, monitored, cb) {
    var c = copy(series)
    for (var i = 0; i < c.seasons.length; i++)
        if (c.seasons[i].seasonNumber === seasonNumber)
            c.seasons[i].monitored = monitored
    updateItem(api, svc, c, cb)
}

function setEpisodesMonitored(api, svc, episodeIds, monitored, cb) {
    api.call(svc, "PUT", base(svc) + "/episode/monitor", { episodeIds: episodeIds, monitored: monitored }, cb)
}

// deleteFiles: remove the files from disk; exclude: never re-add from import lists.
// kind (Chaptarr only, optional): "ebook" | "audiobook" | "both" (default)
function deleteItem(api, svc, id, deleteFiles, exclude, cb, kind) {
    var p = { deleteFiles: !!deleteFiles }
    p[counted(svc) ? "addImportListExclusion" : "addImportExclusion"] = !!exclude
    // Chaptarr refuses (409) to delete an author kept as ebooks and audiobooks unless told which:
    // kind "ebook" / "audiobook" removes only that kind (the author stays with the other), "both" all of it
    if (isChaptarr(svc)) {
        if (kind === "ebook" || kind === "audiobook") p.mediaType = kind
        else p.applyToBothFormats = true
    }
    api.call(svc, "DELETE", base(svc) + "/" + noun(svc) + "/" + id + qs(p), null, cb)
}

// ---- commands ----

function command(api, svc, body, cb) {
    api.call(svc, "POST", base(svc) + "/command", body, cb)
}

// ---- manual import: a download the *arr couldn't import by itself ----
// Sonarr (series, episodes), Radarr and Whisparr v3 (a movie), Lidarr (artist, album, release, tracks), Chaptarr
// (author, book, edition). Whisparr v2 has no manual import of its own.
function canManualImport(svc) {
    return isSonarr(svc) || svc.type === "radarr" || isWhisparr3(svc) || isLidarr(svc) || isChaptarr(svc)
}

// The download's files as the *arr sees them: [{path, relativePath / name, size, quality, releaseGroup, downloadId,
// indexerFlags, rejections: [{reason, type}], …}] with the match: series, seasonNumber, episodes (Sonarr);
// movie (Radarr); artist, album, albumReleaseId, tracks (Lidarr); author, book, editionId, edition (Chaptarr)
function manualImportList(api, svc, downloadId, cb) {
    api.call(svc, "GET", base(svc) + "/manualimport" + qs({ downloadId: downloadId, filterExistingFiles: true }), null,
             cb, LIBRARY_TIMEOUT)
}

// Has what it needs to be imported
function importMatched(svc, it) {
    if (!it) return false
    if (isSonarr(svc)) return !!(it.series && it.series.id) && (it.episodes || []).length > 0
    if (isLidarr(svc)) return !!(it.artist && it.artist.id && it.album && it.album.id && it.albumReleaseId)
                              && (it.tracks || []).length > 0
    if (isChaptarr(svc)) return !!(it.author && it.author.id && it.book && it.book.id && it.editionId)
    return !!(it.movie && it.movie.id)
}

// Chaptarr: what the file is, from the book it was matched to or its extension ("ebook" | "audiobook" | "")
var AUDIO_EXT = ["mp3", "m4b", "m4a", "aac", "flac", "ogg", "opus", "wma", "wav"]
var EBOOK_EXT = ["epub", "mobi", "azw", "azw3", "pdf", "cbz", "cbr", "fb2", "djvu", "txt", "rtf", "docx"]
function fileKind(it) {
    if (it && it.edition && it.edition.isEbook !== undefined) return it.edition.isEbook ? "ebook" : "audiobook"
    var ext = String((it && it.path) || "").split(".").pop().toLowerCase()
    return AUDIO_EXT.indexOf(ext) >= 0 ? "audiobook" : EBOOK_EXT.indexOf(ext) >= 0 ? "ebook" : ""
}

// "The Expanse · S01E02, S01E03" / "Dune (2021)" / "Pendulum · Hold Your Colour · 1. Prelude" /
// "Terry Pratchett · The Colour of Magic · Ebook"; "" when nothing is matched
function matchText(svc, it) {
    if (!importMatched(svc, it)) return ""
    if (isSonarr(svc))
        return it.series.title + " · " + it.episodes.map(function(e) { return episodeCode(e.seasonNumber, e.episodeNumber) }).join(", ")
    if (isLidarr(svc))
        return [it.artist.artistName, it.album.title,
                it.tracks.map(function(t) { return (t.trackNumber ? t.trackNumber + ". " : "") + (t.title || "") }).join(", ")]
                .filter(function(x) { return !!x }).join(" · ")
    if (isChaptarr(svc))
        return [it.author.authorName, it.book.title, mediaTypeLabel(fileKind(it))].filter(function(x) { return !!x }).join(" · ")
    return it.movie.title + (it.movie.year ? " (" + it.movie.year + ")" : "")
}

function rejectionText(it) {
    return ((it && it.rejections) || []).map(function(r) { return r.reason }).filter(function(r) { return !!r }).join("; ")
}

// One file for the ManualImport command, with the match the user chose (quality, languages as the *arr detected)
function manualImportFile(svc, it) {
    var f = { path: it.path, quality: it.quality, releaseGroup: it.releaseGroup || "",
              downloadId: it.downloadId || "", indexerFlags: it.indexerFlags || 0 }
    if (isSonarr(svc)) {
        f.languages = it.languages || []
        f.seriesId = it.series.id
        f.episodeIds = it.episodes.map(function(e) { return e.id })
        if (it.releaseType) f.releaseType = it.releaseType
    } else if (isLidarr(svc)) {
        f.artistId = it.artist.id
        f.albumId = it.album.id
        f.albumReleaseId = it.albumReleaseId
        f.trackIds = it.tracks.map(function(t) { return t.id })
        f.disableReleaseSwitching = !!it.disableReleaseSwitching
    } else if (isChaptarr(svc)) {
        f.authorId = it.author.id
        f.bookId = it.book.id
        f.editionId = it.editionId
        if (it.edition && it.edition.foreignEditionId) f.foreignEditionId = it.edition.foreignEditionId
        f.disableReleaseSwitching = !!it.disableReleaseSwitching
    } else {
        f.languages = it.languages || []
        f.movieId = it.movie.id
    }
    return f
}

// Imports the chosen files ("auto": moved or copied as the *arr is set up to)
function manualImport(api, svc, items, cb) {
    command(api, svc, { name: "ManualImport", importMode: "auto",
                        files: items.map(function(it) { return manualImportFile(svc, it) }) }, cb)
}

// Lidarr: the release files go to when an album is picked by hand: the one the file was matched to when it is
// still that album, else the album's monitored release (the one the album's tracks belong to)
function importRelease(album, it) {
    var rel = (album && album.releases) || []
    if (it && it.album && it.album.id === album.id && it.albumReleaseId) return it.albumReleaseId
    var m = rel.filter(function(r) { return r.monitored })[0] || rel[0]
    return m ? m.id : 0
}

// Lidarr: the tracks of one release of an album (an album's own track list is that of its monitored release)
function loadReleaseTracks(api, svc, releaseId, cb) {
    api.call(svc, "GET", base(svc) + "/track" + qs({ albumReleaseId: releaseId }), null, function(ok, st, d, err) {
        if (ok && !Array.isArray(d)) return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        if (ok) d.sort(function(a, b) {
            return (a.mediumNumber || 0) - (b.mediumNumber || 0) || (a.absoluteTrackNumber || 0) - (b.absoluteTrackNumber || 0)
        })
        cb(ok, st, d, err)
    }, LIBRARY_TIMEOUT)
}

// Chaptarr: a book's editions; for an import by hand the monitored one of the file's kind, else the first of it
function loadEditions(api, svc, bookId, cb) {
    api.call(svc, "GET", base(svc) + "/edition" + qs({ bookId: bookId }), null, function(ok, st, d, err) {
        if (ok && !Array.isArray(d)) return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        cb(ok, st, d, err)
    })
}
function importEdition(editions, kind) {
    var fit = (editions || []).filter(function(e) { return !kind || (kind === "ebook") === !!e.isEbook })
    return fit.filter(function(e) { return e.monitored })[0] || fit[0] || null
}

function searchItem(api, svc, id, cb) {
    command(api, svc, isSonarr(svc) ? { name: "SeriesSearch", seriesId: id }
                    : isLidarr(svc) ? { name: "ArtistSearch", artistId: id }
                    : isChaptarr(svc) ? { name: "AuthorSearch", authorId: id }
                                    : { name: "MoviesSearch", movieIds: [id] }, cb)
}

// ---- several at once (the library's selection): the *arrs' editor endpoints ----
// Chaptarr goes item by item: its authors carry an ebook and an audiobook flag (setMonitored), and deleting one
// kept as both needs to say so (deleteItem); its editor endpoint does neither.
// {seriesIds | movieIds | artistIds | authorIds: ids}
function editorIds(svc, ids) { var b = {}; b[noun(svc) + "Ids"] = ids; return b }

// One call per item, cb once: the first error, after all were tried
function eachItem(list, call, cb) {
    var left = list.length, firstError = "", lastStatus = 0
    if (!left) return cb(true, 200, null, "")
    list.forEach(function(x) {
        call(x, function(ok, st, d, err) {
            lastStatus = st
            if (!ok && !firstError) firstError = err || qsTr("HTTP %1").arg(st)
            if (--left === 0) cb(!firstError, lastStatus, null, firstError)
        })
    })
}

// items: the library's records (Chaptarr needs them whole)
function monitorMany(api, svc, items, monitored, cb) {
    if (isChaptarr(svc))
        return eachItem(items, function(it, done) { setMonitored(api, svc, it, !!monitored, done) }, cb)
    var b = editorIds(svc, items.map(function(it) { return it.id }))
    b.monitored = !!monitored
    api.call(svc, "PUT", base(svc) + "/" + noun(svc) + "/editor", b, cb, LIBRARY_TIMEOUT)
}

// Removes them from the *arr; deleteFiles: their files on disk too
function deleteMany(api, svc, items, deleteFiles, cb) {
    if (isChaptarr(svc))
        return eachItem(items, function(it, done) { deleteItem(api, svc, it.id, deleteFiles, false, done) }, cb)
    var b = editorIds(svc, items.map(function(it) { return it.id }))
    b.deleteFiles = !!deleteFiles
    api.call(svc, "DELETE", base(svc) + "/" + noun(svc) + "/editor", b, cb, LIBRARY_TIMEOUT)
}

// A search for each: Radarr (and Whisparr v3) takes them in one command, the others one by one
function searchMany(api, svc, items, cb) {
    var ids = items.map(function(it) { return it.id })
    if (!isSonarr(svc) && !isLidarr(svc) && !isChaptarr(svc))
        return command(api, svc, { name: "MoviesSearch", movieIds: ids }, cb)
    eachItem(ids, function(id, done) { searchItem(api, svc, id, done) }, cb)
}

function refreshItem(api, svc, id, cb) {
    command(api, svc, isSonarr(svc) ? { name: "RefreshSeries", seriesId: id }
                    : isLidarr(svc) ? { name: "RefreshArtist", artistId: id }
                    : isChaptarr(svc) ? { name: "RefreshAuthor", authorId: id }
                                    : { name: "RefreshMovie", movieIds: [id] }, cb)
}

function searchSeason(api, svc, seriesId, seasonNumber, cb) {
    command(api, svc, { name: "SeasonSearch", seriesId: seriesId, seasonNumber: seasonNumber }, cb)
}

function searchEpisodes(api, svc, episodeIds, cb) {
    command(api, svc, { name: "EpisodeSearch", episodeIds: episodeIds }, cb)
}

function searchAllMissing(api, svc, cb) {
    command(api, svc, { name: isSonarr(svc) ? "MissingEpisodeSearch" : isLidarr(svc) ? "MissingAlbumSearch"
                             : isChaptarr(svc) ? "MissingBookSearch" : "MissingMoviesSearch" }, cb)
}

// ---- interactive search ----

// query: {episodeId} | {seriesId, seasonNumber} | {movieId} | {albumId} (Lidarr) | {bookId} (Chaptarr)
// Chaptarr answers {releases: […], hiddenReleases, indexersQueried…} instead of the list
function releases(api, svc, query, cb) {
    api.call(svc, "GET", base(svc) + "/release" + qs(query), null, function(ok, st, d, err) {
        if (ok && d && !Array.isArray(d) && Array.isArray(d.releases)) d = d.releases
        cb(ok, st, d, err)
    }, RELEASE_TIMEOUT)
}

function grab(api, svc, release, cb) {
    api.call(svc, "POST", base(svc) + "/release", { guid: release.guid, indexerId: release.indexerId }, cb, 60000)
}

// --- Interactive search: filter and sort the releases on the device.
// o: {approved: "all"|"approved", quality: "all"|name, maxGb: 0 (any)|GB (may be fractional),
//     useLimits: bool, limitOf: function(release) → bytes (0 = none),
//     protocol: "all"|"usenet"|"torrent", indexer: "all"|name}
// GB here is 1024³ bytes, like Format.bytes, so "4 GB" on the slider matches the sizes shown.
var GB = 1073741824

// Steps of the "Max size" slider (roughly logarithmic); the position after the last one is "Any".
var RELEASE_SIZES = [0.5, 0.75, 1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25, 30, 40, 50, 60, 80]

// Slider position for a size in GB: the nearest step; 0 (any) → the last position.
function sizeStep(gb) {
    if (!(gb > 0)) return RELEASE_SIZES.length
    var best = 0
    for (var i = 1; i < RELEASE_SIZES.length; i++)
        if (Math.abs(Math.log(RELEASE_SIZES[i] / gb)) < Math.abs(Math.log(RELEASE_SIZES[best] / gb))) best = i
    return best
}

// Size in GB for a slider position; 0 = any.
function stepSize(pos) {
    pos = Math.round(pos)
    return pos >= 0 && pos < RELEASE_SIZES.length ? RELEASE_SIZES[pos] : 0
}

function releaseOptions(list) {
    function uniq(f) {
        var seen = {}, out = []
        list.forEach(function(r) { var v = f(r); if (v && !seen[v]) { seen[v] = true; out.push(v) } })
        return out.sort()
    }
    return { qualities: uniq(function(r) { return qualityName(r.quality) }),
             indexers: uniq(function(r) { return r.indexer }),
             protocols: uniq(function(r) { return r.protocol }) }
}

function filterReleases(list, o) {
    var max = o.maxGb > 0 ? o.maxGb * GB : 0
    return list.filter(function(r) {
        if (o.approved === "approved" && !r.approved) return false
        if (o.quality && o.quality !== "all" && qualityName(r.quality) !== o.quality) return false
        if (max && (r.size || 0) > max) return false
        if (o.useLimits && o.limitOf) {
            var lim = o.limitOf(r)
            if (lim && (r.size || 0) > lim) return false
        }
        if (o.protocol && o.protocol !== "all" && r.protocol !== o.protocol) return false
        if (o.indexer && o.indexer !== "all" && r.indexer !== o.indexer) return false
        return true
    })
}

// Size limits of the server, the same two checks Sonarr/Radarr apply to a release:
// - Settings → Quality (GET /qualitydefinition): max MiB per minute of runtime, per quality
// - Settings → Indexers → Maximum Size (GET /config/indexer `maximumSize`, MiB, 0 = none): whole release
// cb(ok, {qualities: {qualityId: {min, max, preferred}} (MiB/min, max 0 = none), maxSize: bytes (0 = none)})
// ok when at least one of the two loaded; a missing part just means no limit from it.
function qualityLimits(api, svc, cb) {
    var out = { qualities: {}, maxSize: 0 }, left = 2, any = false, error = ""
    function done(ok, err) {
        if (ok) any = true; else error = error || err
        if (--left === 0) cb(any, out, any ? "" : error)
    }
    api.call(svc, "GET", base(svc) + "/qualitydefinition", null, function(ok, st, d, err) {
        if (ok && d && d.forEach) d.forEach(function(q) {
            if (q.quality) out.qualities[q.quality.id] = { min: q.minSize || 0, max: q.maxSize || 0, preferred: q.preferredSize || 0 }
        })
        done(ok && !!d, err)
    })
    api.call(svc, "GET", base(svc) + "/config/indexer", null, function(ok, st, d, err) {
        if (ok && d && d.maximumSize > 0) out.maxSize = d.maximumSize * 1048576
        done(ok && !!d, err)
    })
}

// Largest size the server accepts for this release, in bytes; 0 when unknown or unlimited.
// The lower of: quality max × runtime × episodes, and the indexer Maximum Size.
// seasonEpisodes: episodes in the season (for season packs).
function releaseLimit(release, limits, runtime, seasonEpisodes) {
    if (!limits) return 0
    var q = release.quality && release.quality.quality
    var def = q && limits.qualities ? limits.qualities[q.id] : null
    var byQuality = 0
    if (def && def.max && runtime) {
        var eps = 1
        if (release.fullSeason) eps = seasonEpisodes || 0
        else if (release.mappedEpisodeNumbers && release.mappedEpisodeNumbers.length) eps = release.mappedEpisodeNumbers.length
        else if (release.episodeNumbers && release.episodeNumbers.length) eps = release.episodeNumbers.length
        byQuality = eps ? def.max * 1048576 * runtime * eps : 0
    }
    var byIndexer = limits.maxSize || 0
    if (byQuality && byIndexer) return Math.min(byQuality, byIndexer)
    return byQuality || byIndexer
}

function releaseAge(r) {
    if (r.ageHours !== undefined) return r.ageHours
    return r.age !== undefined ? r.age * 24 : 1e9
}

// key: preferred (approved first, then the server's order) | size | sizeDesc | age | seeders
function sortReleases(list, key) {
    var l = list.map(function(r, i) { return { r: r, i: i } })
    var cmp = {
        preferred: function(a, b) { return (b.r.approved ? 1 : 0) - (a.r.approved ? 1 : 0) },
        size: function(a, b) { return (a.r.size || 0) - (b.r.size || 0) },
        sizeDesc: function(a, b) { return (b.r.size || 0) - (a.r.size || 0) },
        age: function(a, b) { return releaseAge(a.r) - releaseAge(b.r) },
        seeders: function(a, b) { return (b.r.seeders || 0) - (a.r.seeders || 0) }
    }[key] || function() { return 0 }
    l.sort(function(a, b) { return cmp(a, b) || (a.i - b.i) })
    return l.map(function(x) { return x.r })
}

// Rejections are strings (v3) or {reason} objects.
function rejections(release) {
    var out = []
    var r = release.rejections || []
    for (var i = 0; i < r.length; i++)
        out.push(typeof r[i] === "string" ? r[i] : (r[i].reason || r[i].message || ""))
    return out
}

// ---- queue / wanted / history ----

function queue(api, svc, cb) {
    var p = { page: 1, pageSize: 100 }
    includes(svc, p)
    api.call(svc, "GET", base(svc) + "/queue" + qs(p), null, cb)
}

// The parent objects a queue/history record should carry (series + episode, movie, artist + album)
function includes(svc, p) {
    if (isSonarr(svc)) { p.includeSeries = true; p.includeEpisode = true }
    else if (isLidarr(svc)) { p.includeArtist = true; p.includeAlbum = true }
    else if (isChaptarr(svc)) { p.includeAuthor = true; p.includeBook = true }
    else p.includeMovie = true
    return p
}

function removeFromQueue(api, svc, id, blocklist, cb) {
    api.call(svc, "DELETE", base(svc) + "/queue/" + id + qs({ removeFromClient: true, blocklist: !!blocklist }), null, cb)
}

// Latest imports for the cover and Discover's "Recently downloaded": cb([{key, title, subtitle, date, poster,
// library}]), one per series/movie/album/book, newest first. library: what opens its page (the series or movie; for an
// album its artist, for a book its author).
function recentImports(api, svc, count, cb) {
    var son = isSonarr(svc), lid = isLidarr(svc), cha = isChaptarr(svc)
    // eventType 3: downloadFolderImported (Sonarr/Radarr), trackFileImported (Lidarr: one per track),
    // bookFileImported (Chaptarr: one per file)
    var imported = lid ? "trackFileImported" : cha ? "bookFileImported" : "downloadFolderImported"
    var p = includes(svc, { page: 1, pageSize: lid || cha ? 100 : 30, eventType: 3, sortKey: "date", sortDirection: "descending" })
    api.call(svc, "GET", base(svc) + "/history" + qs(p), null, function(ok, st, d) {
        if (!ok || !d) return cb([])
        var seen = {}, out = []
        var recs = d.records || []
        for (var i = 0; i < recs.length && out.length < count; i++) {
            var item = son ? recs[i].series : lid ? recs[i].album : cha ? recs[i].book : recs[i].movie
            if (!item || recs[i].eventType !== imported) continue
            var key = svc.id + ":" + item.id
            if (seen[key]) continue
            seen[key] = true
            var owner = lid ? recs[i].artist || { id: item.artistId, artistName: "" }
                      : cha ? recs[i].author || { id: item.authorId, authorName: "" } : null
            out.push({ key: key, title: item.title, date: recs[i].date,
                       subtitle: owner ? (owner.artistName || owner.authorName || "") : "",
                       poster: lid || cha ? poster(api, svc, item, true, "cover") : poster(api, svc, item, true),
                       library: owner ? withTitles(svc, owner) : item })
        }
        cb(out)
    })
}

var PAGE_SIZE = 50

// cb(ok, records, total, error). Episodes (Sonarr, with series), albums (Lidarr, with artist) or movies (Radarr).
// Radarr before /wanted/missing existed: filtered library, one page.
function wanted(api, svc, page, cb) {
    var p = { page: page, pageSize: PAGE_SIZE, monitored: true }
    if (isWhisparr(svc)) { p.sortKey = "episodes.releaseDate"; p.sortDirection = "descending"; p.includeSeries = true }
    else if (isSonarr(svc)) { p.sortKey = "airDateUtc"; p.sortDirection = "descending"; p.includeSeries = true }
    else if (isLidarr(svc)) { p.sortKey = "releaseDate"; p.sortDirection = "descending"; p.includeArtist = true }
    else if (isChaptarr(svc)) { p.sortKey = "releaseDate"; p.sortDirection = "descending"; p.includeAuthor = true }
    else { p.sortKey = "movieMetadata.sortTitle"; p.sortDirection = "ascending" }
    api.call(svc, "GET", base(svc) + "/wanted/missing" + qs(p), null, function(ok, st, d, err) {
        if (ok && (!d || typeof d !== "object")) return cb(false, [], 0, qsTr("Unexpected answer (is this address the service's own?)"))
        if (ok) return cb(true, d.records || [], d.totalRecords || 0, "")
        if (counted(svc) || st !== 404) return cb(false, [], 0, err)
        loadLibrary(api, svc, function(ok2, st2, d2, err2) {
            if (!ok2) return cb(false, [], 0, err2)
            if (!Array.isArray(d2)) return cb(false, [], 0, qsTr("Unexpected answer (is this address the service's own?)"))
            var list = d2.filter(function(m) { return m.monitored && !m.hasFile && m.isAvailable })
            list.sort(function(a, b) { return sortKey(a) < sortKey(b) ? -1 : 1 })
            cb(true, list, list.length, "")
        })
    })
}

function history(api, svc, page, cb) {
    var p = includes(svc, { page: page, pageSize: PAGE_SIZE, sortKey: "date", sortDirection: "descending" })
    api.call(svc, "GET", base(svc) + "/history" + qs(p), null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err)
        if (!d || typeof d !== "object") return cb(false, [], 0, qsTr("Unexpected answer (is this address the service's own?)"))
        cb(true, d.records || [], d.totalRecords || 0, "")
    })
}

// Blocklist (releases the *arr won't grab again), newest first, paged: cb(ok, records, total, error)
function blocklist(api, svc, page, cb) {
    var p = includes(svc, { page: page, pageSize: PAGE_SIZE, sortKey: "date", sortDirection: "descending" })
    api.call(svc, "GET", base(svc) + "/blocklist" + qs(p), null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err)
        if (!d || !Array.isArray(d.records)) return cb(false, [], 0, qsTr("Unexpected answer (is this address the service's own?)"))
        cb(true, d.records, d.totalRecords || 0, "")
    })
}
// Takes one release off the blocklist: it may be grabbed again
function removeBlocklist(api, svc, id, cb) { api.call(svc, "DELETE", base(svc) + "/blocklist/" + id, null, cb) }

// Why it was blocklisted. NZBGet's long status line ("PAR Status: FAILURE - Unpack Status: NONE - …") is cut to
// the parts that failed ("PAR: FAILURE"); other messages as they are.
function blocklistReason(r) {
    var m = String((r && r.message) || "")
    if (/PAR Status:/.test(m)) {
        var bad = m.split(" - ").map(function(p) { return p.split(": ") })
            .filter(function(kv) { return kv.length === 2 && ["NONE", "SUCCESS", "{scriptStatus}"].indexOf(kv[1].trim()) < 0 })
            .map(function(kv) { return kv[0].replace(" Status", "") + ": " + kv[1].trim() })
        return bad.length ? bad.join(" · ") : m
    }
    return m
}

// True while more pages exist (stops when the server returns nothing new).
function hasMore(loaded, total, lastPageCount) {
    return lastPageCount >= PAGE_SIZE && loaded < total
}

// ---- add ----

function lookup(api, svc, term, cb) {
    if (isWhisparr3(svc)) return lookupScenes(api, svc, term, cb)
    api.call(svc, "GET", base(svc) + "/" + noun(svc) + "/lookup" + qs({ term: term }), null, titled(svc, cb), 60000)
}

// Whisparr v3: movies (/movie/lookup) and scenes (/lookup/scene: [{id, isExisting, movie}]) in one list,
// movies first. One of the two failing still shows the other.
function lookupScenes(api, svc, term, cb) {
    var movies = null, scenes = null, left = 2, error = "", status = 0
    var odd = qsTr("Unexpected answer (is this address the service's own?)")
    function done() {
        if (--left > 0) return
        var all = (movies || []).concat(scenes || [])
        // nothing found while one of the two failed: say why rather than "Nothing found"
        if (movies === null && scenes === null || (!all.length && error)) return cb(false, status, null, error)
        cb(true, 200, all, "")
    }
    api.call(svc, "GET", base(svc) + "/movie/lookup" + qs({ term: term }), null, function(ok, st, d, err) {
        if (ok && Array.isArray(d)) movies = d; else { error = error || err || odd; status = st }
        done()
    }, 60000)
    api.call(svc, "GET", base(svc) + "/lookup/scene" + qs({ term: term }), null, function(ok, st, d, err) {
        if (ok && Array.isArray(d)) scenes = d.map(function(r) {
            var m = (r && r.movie) || {}
            if (!(m.id > 0) && r && r.isExisting && r.id > 0) m.id = r.id
            if (!m.foreignId && r && r.foreignId) m.foreignId = r.foreignId
            if (!m.itemType) m.itemType = "scene"
            return m
        }).filter(function(m) { return !!m.title })
        else { error = error || err || odd; status = st }
        done()
    }, 60000)
}

// Chaptarr: its author lookup gives no library id, and other ids (Goodreads "gr:1654") than the library keeps
// (Hardcover "hc:227859"); library authors do carry their Goodreads link (…/author/show/1654.Name). Authors already
// in the library are found by id, else by name: only when the library author has no Goodreads id to tell them
// apart and the name is unique there. Returns the results with those replaced by the library author
// (id > 0: "In library", opens its page).
function markKnownAuthors(results, library) {
    function norm(n) { return String(n || "").toLowerCase().replace(/[\s.,'’"_\-]+/g, " ").trim() }   // keeps any script
    function goodreads(a) {
        var l = (a.links || []).filter(function(x) { return /goodreads\.com\/author\/show\/\d+/.test(x.url || "") })[0]
        return l ? "gr:" + /author\/show\/(\d+)/.exec(l.url)[1] : ""
    }
    var byId = {}, byName = {}, names = {}
    ;(library || []).forEach(function(a) {
        if (a.foreignAuthorId) byId[a.foreignAuthorId] = a
        var g = goodreads(a)
        if (g) byId[g] = a
        var n = norm(a.authorName || a.title)
        if (!n) return
        names[n] = (names[n] || 0) + 1
        if (!g) byName[n] = a
    })
    var found = {}                       // how many results share a name: more than one, never matched by name
    ;(results || []).forEach(function(r) { var n = norm(r.authorName || r.title); if (n) found[n] = (found[n] || 0) + 1 })
    return (results || []).map(function(r) {
        if (r.id > 0) return r
        if (r.foreignAuthorId && byId[r.foreignAuthorId]) return byId[r.foreignAuthorId]
        var n = norm(r.authorName || r.title)
        return n && names[n] === 1 && found[n] === 1 && byName[n] ? byName[n] : r
    })
}

// What marks the same title in a lookup and in an add answer
function lookupKey(svc) {
    return isSonarr(svc) ? "tvdbId" : isLidarr(svc) ? "foreignArtistId" : isChaptarr(svc) ? "foreignAuthorId"
         : isWhisparr3(svc) ? "foreignId" : "tmdbId"
}

// cb(ok, {profiles, folders, languageProfiles, metadataProfiles}, error)
function addOptions(api, svc, cb) {
    var out = { profiles: null, folders: null, languageProfiles: [], metadataProfiles: [] }
    var pending = isSonarr(svc) || isLidarr(svc) || isChaptarr(svc) ? 3 : 2
    var failed = ""
    function done() {
        if (--pending > 0) return
        if (failed) cb(false, out, failed)
        else cb(true, out, "")
    }
    api.call(svc, "GET", base(svc) + "/qualityprofile", null, function(ok, st, d, err) {
        if (ok) out.profiles = d; else failed = failed || err
        done()
    })
    api.call(svc, "GET", base(svc) + "/rootfolder", null, function(ok, st, d, err) {
        if (ok) out.folders = d; else failed = failed || err
        done()
    })
    if (isSonarr(svc)) {
        // Sonarr v3 needs a languageProfileId; v4 has no language profiles (error is fine).
        api.call(svc, "GET", base(svc) + "/languageprofile", null, function(ok, st, d) {
            if (ok && d && d.length) out.languageProfiles = d
            done()
        })
    }
    if (isChaptarr(svc)) {
        // Chaptarr: a metadata profile per kind (profileType 1 audiobook, 2 ebook, 0 "None")
        api.call(svc, "GET", base(svc) + "/metadataprofile", null, function(ok, st, d, err) {
            if (ok && Array.isArray(d)) out.metadataProfiles = d
            else failed = failed || err || qsTr("No metadata profiles")
            done()
        })
    }
    if (isLidarr(svc)) {
        // Lidarr needs a metadata profile (which release types count: albums, EPs, singles…)
        api.call(svc, "GET", base(svc) + "/metadataprofile", null, function(ok, st, d, err) {
            if (ok && d && d.length) out.metadataProfiles = d.filter(function(m) { return m.name !== "None" }).concat(
                                         d.filter(function(m) { return m.name === "None" }))
            else failed = failed || err || qsTr("No metadata profiles")
            done()
        })
    }
}

var sonarrMonitorOptions = ["all", "future", "missing", "existing", "firstSeason", "none"]
var lidarrMonitorOptions = ["all", "future", "missing", "existing", "latest", "first", "none"]
var radarrAvailability = ["announced", "inCinemas", "released"]

// opts: {qualityProfileId, rootFolderPath, monitor (sonarr option | bool for radarr),
//        search, seasonFolder, seriesType, minimumAvailability, languageProfileId}
function addPayload(svc, item, opts) {
    var p = copy(item)
    delete p.id
    p.qualityProfileId = opts.qualityProfileId
    p.rootFolderPath = opts.rootFolderPath
    if (isLidarr(svc)) {
        p.monitored = opts.monitor !== "none"
        p.metadataProfileId = opts.metadataProfileId
        p.monitorNewItems = opts.monitor === "none" ? "none" : "all"
        p.addOptions = { monitor: opts.monitor || "all", searchForMissingAlbums: !!opts.search }
        delete p.title; delete p.sortTitle
    } else if (isSonarr(svc)) {
        p.monitored = opts.monitor !== "none"
        p.seasonFolder = opts.seasonFolder !== false
        p.seriesType = opts.seriesType || "standard"
        if (opts.languageProfileId) p.languageProfileId = opts.languageProfileId
        p.addOptions = { monitor: opts.monitor || "all", searchForMissingEpisodes: !!opts.search,
                         searchForCutoffUnmetEpisodes: false }
    } else {
        p.monitored = opts.monitor !== false
        p.minimumAvailability = opts.minimumAvailability || "released"
        p.addOptions = { searchForMovie: !!opts.search }
    }
    return p
}

function add(api, svc, payload, cb) {
    if (isChaptarr(svc)) return importAuthor(api, svc, payload, cb)
    api.call(svc, "POST", base(svc) + "/" + noun(svc), payload, titled(svc, cb), 60000)
}

// --- Chaptarr: adding an author, as its web interface does (POST /author/import).
// What a root folder holds (folderType 0 both, 1 audiobooks, 2 ebooks): ["ebook", "audiobook"]
function folderKinds(f) {
    var t = f ? f.folderType : 0
    if (t === 1 || t === "audiobook") return ["audiobook"]
    if (t === 2 || t === "ebook") return ["ebook"]
    return ["ebook", "audiobook"]
}

// The kinds a Chaptarr author is kept as: ["ebook", "audiobook"] (a null flag and folder: not that kind)
function authorKinds(a) {
    if (!a) return []
    function has(k) {
        return (a[k + "Monitored"] !== null && a[k + "Monitored"] !== undefined) || !!a[k + "RootFolderPath"]
    }
    return ["ebook", "audiobook"].filter(has)
}

// Edit a Chaptarr author: e = {ebook: {qualityProfileId, metadataProfileId, monitored}, audiobook: {…}} for the
// kinds it is kept as. monitored stays true while any kind is.
function authorEditPayload(a, e) {
    var p = copy(a)
    var any = false
    authorKinds(a).forEach(function(k) {
        var c = e[k]
        if (!c) { any = any || !!a[k + "Monitored"]; return }
        if (c.qualityProfileId) p[k + "QualityProfileId"] = c.qualityProfileId
        if (c.metadataProfileId) p[k + "MetadataProfileId"] = c.metadataProfileId
        p[k + "Monitored"] = !!c.monitored
        any = any || !!c.monitored
    })
    p.monitored = any
    return p
}

// Quality profiles (profileType "ebook"/"audiobook") or metadata profiles (1 audiobook, 2 ebook, 0 none) for a kind
function profilesFor(list, kind) {
    return (list || []).filter(function(p) {
        var t = p.profileType
        if (t === undefined || t === null || t === 0 || t === "") return true
        return t === kind || (kind === "audiobook" && t === 1) || (kind === "ebook" && t === 2)
    })
}

var chaptarrMonitorOptions = ["all", "missing", "existing", "none"]
var chaptarrKinds = ["ebook", "audiobook", "both"]

// o: {kind: "ebook"|"audiobook"|"both", monitor, search,
//     ebook: {rootFolderPath, qualityProfileId, metadataProfileId}, audiobook: {…}}
function importPayload(item, o) {
    var kinds = o.kind === "both" ? ["audiobook", "ebook"] : [o.kind]
    var v = { foreignAuthorId: item.foreignAuthorId, authorName: item.authorName || item.title, mediaType: o.kind,
              manualFlag: true, searchForMissingBooks: !!o.search }
    kinds.forEach(function(k) {
        var c = o[k] || {}
        v[k + "MonitorExistingMode"] = o.monitor || "all"
        v[k + "Monitored"] = o.monitor !== "none"
        v[k + "MonitorNewItems"] = o.monitor === "none" ? "none" : "all"
        if (o.kind === "both") {
            v[k + "RootFolderPath"] = c.rootFolderPath || ""
            v[k + "QualityProfileId"] = c.qualityProfileId || 0
            v[k + "MetadataProfileId"] = c.metadataProfileId || 0
            v[k + "Tags"] = []
        } else {
            v.rootFolder = c.rootFolderPath || ""
            v.qualityProfileId = c.qualityProfileId || 0
            v.metadataProfileId = c.metadataProfileId || 0
            v.monitor = o.monitor || "all"
            v.tags = []
        }
    })
    return v
}

// cb(ok, status, author | {queued: true, message}, error): 201 the author, 202 queued for import
function importAuthor(api, svc, payload, cb) {
    api.call(svc, "POST", base(svc) + "/author/import", payload, function(ok, st, d, err) {
        if (!ok) return cb(ok, st, d, err)
        if (st === 202 || !d || !(d.id > 0))
            return cb(true, st, { queued: true, title: payload.authorName,
                                  message: (d && d.message) || qsTr("Author queued for import") }, "")
        cb(true, st, withTitles(svc, d), "")
    }, 60000)
}

// ---- presentation ----

// Poster URL. Library items have local MediaCover paths (fetched via the API with apikey,
// smaller "-250" variant for lists); lookup results only have remote URLs.
// coverType: "poster" (default), Lidarr albums "cover". Lidarr's API routes are
// /mediacover/artist/<id>/… and /mediacover/album/<id>/… (its MediaCover paths: /<id>/…, /Albums/<id>/…).
function poster(api, svc, item, small, coverType) {
    var type = coverType || "poster"
    var imgs = (item && item.images) || []
    // Whisparr v3 scenes have a screenshot rather than a poster
    if (!coverType && isWhisparr3(svc) && !imgs.some(function(x) { return x.coverType === "poster" })) type = "screenshot"
    for (var i = 0; i < imgs.length; i++) {
        if (imgs[i].coverType !== type) continue
        if (imgs[i].url && imgs[i].url.indexOf("/MediaCover/") >= 0) {
            // The API route, not /MediaCover/: with "authentication required" the
            // static path redirects to the login page and ignores apikey=.
            // Whisparr v3 (3.6): its API route looks in the wrong folder (404), so the static path, which
            // works where the server doesn't ask local addresses to log in
            var u = isLidarr(svc)
                    ? imgs[i].url.replace("/MediaCover/Albums/", base(svc) + "/mediacover/album/")
                                 .replace("/MediaCover/", base(svc) + "/mediacover/artist/")
                    : isChaptarr(svc)
                    ? imgs[i].url.replace("/MediaCover/Books/", base(svc) + "/mediacover/book/")
                                 .replace("/MediaCover/", base(svc) + "/mediacover/author/")
                    : isWhisparr3(svc) ? imgs[i].url
                    : imgs[i].url.replace("/MediaCover/", base(svc) + "/mediacover/")
            // small: true → 250 px wide, 500 → 500 px; falsy → original (can be 1 MB+)
            if (small && type === "screenshot") u = u.replace("screenshot.jpg", "screenshot-360.jpg")
            else if (small) u = u.replace(new RegExp(type + "(-\\d+)?\\.jpg"), type + (small === 500 ? "-500.jpg" : "-250.jpg"))
            // Chaptarr authors only have the sized pictures ("poster-250.jpg"): the largest for the detail page
            else if (isChaptarr(svc)) u = u.replace(new RegExp(type + "-\\d+\\.jpg"), type + "-500.jpg")
            return api.imageUrl(svc, u)
        }
        // Whisparr / Chaptarr: the server's own picture proxy rather than outside hosts (adult sites, Hardcover,
        // Goodreads: not approved); a remote picture only from TMDB / TVDB (allowed in docs/DEVELOPMENT.md)
        if (newerArr(svc) && imgs[i].url && imgs[i].url.indexOf("/MediaCoverProxy/") >= 0) return api.imageUrl(svc, imgs[i].url)
        if (imgs[i].remoteUrl) return remoteOk(svc, imgs[i].remoteUrl) ? imgs[i].remoteUrl : ""
    }
    var rp = (item && item.remotePoster) || ""
    return remoteOk(svc, rp) ? rp : ""
}

function newerArr(svc) { return isWhisparr(svc) || isWhisparr3(svc) || isChaptarr(svc) }

// Outside picture hosts a lookup result may point at: for the newer types only TMDB and TVDB
function remoteOk(svc, url) {
    if (!url || !newerArr(svc)) return !!url
    return /^https?:\/\/([a-z0-9-]+\.)*(tmdb\.org|themoviedb\.org|thetvdb\.com)(:\d+)?\//i.test(url)
}

function qualityName(q) {
    return q && q.quality ? q.quality.name : ""
}

function episodeCode(season, episode) {
    function p(n) { return n < 10 ? "0" + n : "" + n }
    return "S" + p(season || 0) + "E" + p(episode || 0)
}

// "S01E02"; Whisparr v2 scenes have no numbers: their release date "2005-09-04"
function episodeLabel(svc, ep) {
    if (!ep) return ""
    if (isWhisparr(svc)) return ep.releaseDate ? String(ep.releaseDate).substring(0, 10) : ""
    return episodeCode(ep.seasonNumber, ep.episodeNumber)
}

// When an episode airs: airDateUtc (Sonarr), releaseDate (Whisparr v2: a calendar date)
function episodeDate(ep) { return (ep && (ep.airDateUtc || ep.releaseDate)) || "" }

// downloaded | unaired | missing | unmonitored
function episodeState(ep, now) {
    if (ep.hasFile) return "downloaded"
    var d = episodeDate(ep)
    if (!d) return "unaired"
    if (!ep.airDateUtc) {                // Whisparr v2 releaseDate: a calendar date, compared as the local day
        if (String(d).substring(0, 10) > dayKey(now || new Date())) return "unaired"
    } else if (new Date(d) > (now || new Date())) return "unaired"
    return ep.monitored ? "missing" : "unmonitored"
}

// Episodes of a season in order: by number; Whisparr v2 scenes (no numbers) by release date, then title
function sortEpisodes(list) {
    return list.slice(0).sort(function(a, b) {
        if (a.episodeNumber || b.episodeNumber) return (a.episodeNumber || 0) - (b.episodeNumber || 0)
        return String(a.releaseDate || "").localeCompare(String(b.releaseDate || ""))
               || String(a.title || "").localeCompare(String(b.title || ""))
    })
}

// "Season 2", "Specials"; Whisparr v2 seasons are years
function seasonLabel(n, svc) {
    if (isWhisparr(svc)) return n === 0 ? qsTr("Other") : String(n)
    return n === 0 ? qsTr("Specials") : qsTr("Season %1").arg(n)
}

// Words that differ per kind of server: {add, items, searchMissing, searchOnAdd, monitorItem, unmonitorItem,
// searchMonitored, parts ("%1 of %2 episodes"), seasonFolders, monitor: {all…none} (Sonarr add options)}
function words(svc) {
    if (isWhisparr(svc)) return {
        add: qsTr("Add site"), items: qsTr("Sites"), searchMissing: qsTr("Search all missing scenes"),
        searchOnAdd: qsTr("Search for missing scenes"), monitorItem: qsTr("Monitor site"), unmonitorItem: qsTr("Unmonitor site"),
        searchMonitored: qsTr("Search monitored scenes"), parts: qsTr("%1 of %2 scenes"), seasonFolders: qsTr("Year folders"),
        monitor: { all: qsTr("All scenes"), future: qsTr("Future scenes"), missing: qsTr("Missing scenes"),
                   existing: qsTr("Existing scenes"), firstSeason: qsTr("First year only"), none: qsTr("None") } }
    if (isWhisparr3(svc)) return {
        add: qsTr("Add movie or scene"), items: qsTr("Movies and scenes"), searchMissing: qsTr("Search all missing"),
        searchOnAdd: qsTr("Search for it"), monitorItem: qsTr("Monitor"), unmonitorItem: qsTr("Unmonitor") }
    if (isLidarr(svc)) return { add: qsTr("Add artist"), items: qsTr("Artists"), searchMissing: qsTr("Search all missing albums"),
                                searchOnAdd: qsTr("Search for missing albums") }
    if (isChaptarr(svc)) return { add: qsTr("Add author"), items: qsTr("Authors"), searchMissing: qsTr("Search all missing books"),
                                  searchOnAdd: qsTr("Search for missing books"), monitorItem: qsTr("Monitor author"),
                                  unmonitorItem: qsTr("Unmonitor author"), searchMonitored: qsTr("Search monitored books"),
                                  parts: qsTr("%1 of %2 books") }
    if (isSonarr(svc)) return {
        add: qsTr("Add series"), items: qsTr("Series"), searchMissing: qsTr("Search all missing episodes"),
        searchOnAdd: qsTr("Search for missing episodes"), monitorItem: qsTr("Monitor series"), unmonitorItem: qsTr("Unmonitor series"),
        searchMonitored: qsTr("Search monitored episodes"), parts: qsTr("%1 of %2 episodes"), seasonFolders: qsTr("Season folders"),
        monitor: { all: qsTr("All episodes"), future: qsTr("Future episodes"), missing: qsTr("Missing episodes"),
                   existing: qsTr("Existing episodes"), firstSeason: qsTr("First season only"), none: qsTr("None") } }
    return { add: qsTr("Add movie"), items: qsTr("Movies"), searchMissing: qsTr("Search all missing movies"),
             searchOnAdd: qsTr("Search for the movie"), monitorItem: qsTr("Monitor"), unmonitorItem: qsTr("Unmonitor") }
}

// Whisparr v3: "Scene · Studio" / "Movie · Studio"; "" elsewhere
function kindLine(svc, item) {
    if (!isWhisparr3(svc) || !item) return ""
    return [item.itemType === "scene" ? qsTr("Scene") : qsTr("Movie"), item.studioTitle || ""]
           .filter(function(x) { return x }).join(" · ")
}

// Episode counts for a series or season ({episodeFileCount, episodeCount, totalEpisodeCount}),
// track counts for a Lidarr artist or album ({trackFileCount, trackCount, totalTrackCount}).
function stats(o) {
    var s = (o && o.statistics) || {}
    return { have: s.episodeFileCount || s.trackFileCount || s.bookFileCount || 0,
             want: s.episodeCount || s.trackCount || s.bookCount || 0,
             total: s.totalEpisodeCount || s.totalTrackCount || s.totalBookCount || 0, size: s.sizeOnDisk || 0 }
}

// Lidarr album: "Album", "EP", "Single"… plus the year
function albumLine(a) {
    var y = a.releaseDate ? String(a.releaseDate).substring(0, 4) : ""
    return [a.albumType || "", y].filter(function(x) { return x }).join(" · ")
}

// Track length "4:11" from milliseconds
function trackTime(ms) {
    var t = Math.round((ms || 0) / 1000), m = Math.floor(t / 60), s = t % 60
    return t ? m + ":" + (s < 10 ? "0" : "") + s : ""
}

// Library filter/sort. filter: all|monitored|unmonitored|missing|downloaded|continuing|ended
function matches(svc, item, filter, text) {
    if (text && String(item.title).toLowerCase().indexOf(text) < 0) return false
    switch (filter) {
    case "monitored": return !!item.monitored
    case "unmonitored": return !item.monitored
    case "missing":
        if (counted(svc)) { var s = stats(item); return item.monitored && s.have < s.want }
        return item.monitored && !item.hasFile && item.isAvailable
    case "downloaded":
        if (counted(svc)) { var t = stats(item); return t.want > 0 && t.have >= t.want }
        return !!item.hasFile
    case "continuing": return item.status === "continuing" || item.status === "upcoming"
    case "ended": return item.status === "ended"
    }
    return true
}

function sortKey(item) { return String(item.sortTitle || item.title || "").toLowerCase() }

// sort: title|added|year|size|next
function sortList(svc, list, sort) {
    var out = list.slice(0)
    var cmpTitle = function(a, b) { var x = sortKey(a), y = sortKey(b); return x < y ? -1 : (x > y ? 1 : 0) }
    var by = {
        title: cmpTitle,
        added: function(a, b) { return String(b.added || "").localeCompare(String(a.added || "")) || cmpTitle(a, b) },
        year: function(a, b) { return (b.year || 0) - (a.year || 0) || cmpTitle(a, b) },
        size: function(a, b) {
            var x = counted(svc) ? stats(a).size : (a.sizeOnDisk || 0)
            var y = counted(svc) ? stats(b).size : (b.sizeOnDisk || 0)
            return y - x || cmpTitle(a, b)
        },
        next: function(a, b) {
            // soonest upcoming first, items without a date last
            var x = nextDate(svc, a), y = nextDate(svc, b)
            if (!x && !y) return cmpTitle(a, b)
            if (!x) return 1
            if (!y) return -1
            return x.localeCompare(y) || cmpTitle(a, b)
        }
    }
    out.sort(by[sort] || cmpTitle)
    return out
}

// Next airing (Sonarr) or next release date in the future (Radarr), ISO string or "".
function nextDate(svc, item, now) {
    if (isSonarr(svc)) return item.nextAiring || ""
    if (isLidarr(svc)) return (item.nextAlbum && item.nextAlbum.releaseDate) || ""
    // Chaptarr: a calendar date (UTC midnight): its date part, read as the local day by Format
    if (isChaptarr(svc)) return (item.nextBook && item.nextBook.releaseDate) ? String(item.nextBook.releaseDate).substring(0, 10) : ""
    // Whisparr v3: one release date, a calendar date: its date part, compared with the local day
    if (isWhisparr3(svc)) {
        var r = item.releaseDate ? String(item.releaseDate).substring(0, 10) : ""
        return r && r >= dayKey(now || new Date()) ? r : ""
    }
    var n = (now || new Date()).toISOString()
    var dates = [item.inCinemas, item.digitalRelease, item.physicalRelease]
                .filter(function(d) { return d && d > n })
    dates.sort()
    return dates.length ? dates[0] : ""
}

// One-line status for a library row.
function itemSummary(svc, item) {
    if (counted(svc)) {
        var s = stats(item)
        return isLidarr(svc) ? qsTr("%1/%2 tracks").arg(s.have).arg(s.want)
             : isChaptarr(svc) ? qsTr("%1/%2 books").arg(s.have).arg(s.want)
             : isWhisparr(svc) ? qsTr("%1/%2 scenes").arg(s.have).arg(s.want)
                               : qsTr("%1/%2 episodes").arg(s.have).arg(s.want)
    }
    if (item.hasFile) return qualityName(item.movieFile && item.movieFile.quality) || qsTr("Downloaded")
    if (!item.isAvailable) return qsTr("Not available yet")
    return item.monitored ? qsTr("Missing") : qsTr("Not downloaded")
}

// Rating as "7.5" or "". Sonarr: {votes, value}; Radarr: {imdb: {value}, tmdb: {value}}.
function rating(item) {
    var r = (item && item.ratings) || {}
    var v = r.value || (r.imdb && r.imdb.value) || (r.tmdb && r.tmdb.value) || 0
    return v ? Number(v).toFixed(1) : ""
}

// Poster badge in the gallery: {text, ok}. Sonarr "↓ 9/9 · 21 GB"; Radarr "↓ 9 GB" / "Missing".
function badge(svc, item, bytes) {
    if (counted(svc)) {
        var s = stats(item)
        return { text: "↓ " + s.have + "/" + s.want + (s.size ? " · " + bytes(s.size) : ""), ok: itemOk(svc, item) }
    }
    if (item.hasFile) return { text: "↓ " + bytes(item.sizeOnDisk || 0), ok: true }
    if (!item.isAvailable) return { text: qsTr("Not out yet"), ok: true }
    return { text: item.monitored ? qsTr("Missing") : qsTr("Not downloaded"), ok: !item.monitored }
}

// Healthy-looking (true) or attention (false) for colouring a row.
function itemOk(svc, item) {
    if (!item.monitored) return true
    if (counted(svc)) { var s = stats(item); return s.have >= s.want }
    return item.hasFile || !item.isAvailable
}

// Queue record title: "Series S01E02" / movie title / release title.
function queueTitle(svc, r) {
    if (isSonarr(svc) && r.series)
        return r.series.title + (r.episode ? " " + (isWhisparr(svc) ? r.episode.title || episodeLabel(svc, r.episode)
                                                                   : episodeLabel(svc, r.episode)) : "")
    if (r.movie) return r.movie.title
    if (r.artist) return r.artist.artistName + (r.album ? " – " + r.album.title : "")
    if (r.author) return r.author.authorName + (r.book ? " – " + r.book.title : "")
    return r.title || ""
}

var historyLabels = {
    grabbed: qsTr("Grabbed"),
    downloadFolderImported: qsTr("Imported"),
    downloadFailed: qsTr("Download failed"),
    episodeFileDeleted: qsTr("File deleted"),
    movieFileDeleted: qsTr("File deleted"),
    episodeFileRenamed: qsTr("Renamed"),
    movieFileRenamed: qsTr("Renamed"),
    downloadIgnored: qsTr("Ignored"),
    seriesFolderImported: qsTr("Imported"),
    movieFolderImported: qsTr("Imported"),
    // Lidarr
    artistFolderImported: qsTr("Imported"),
    trackFileImported: qsTr("Track imported"),
    downloadImported: qsTr("Imported"),
    trackFileDeleted: qsTr("File deleted"),
    trackFileRenamed: qsTr("Renamed"),
    trackFileRetagged: qsTr("Retagged"),
    albumImportIncomplete: qsTr("Import incomplete"),
    // Chaptarr
    authorFolderImported: qsTr("Imported"),
    bookFileImported: qsTr("Imported"),
    bookFileDeleted: qsTr("File deleted"),
    bookFileRenamed: qsTr("Renamed"),
    bookFileRetagged: qsTr("Retagged"),
    bookImportIncomplete: qsTr("Import incomplete")
}

function historyLabel(eventType) { return historyLabels[eventType] || eventType || "" }
function historyFailed(eventType) {
    return eventType === "downloadFailed" || eventType === "albumImportIncomplete" || eventType === "bookImportIncomplete"
}

// --- Calendar (in-app only; nothing is written to the device calendar)
// Local "yyyy-MM-dd" of a Date: the day a row is listed under.
function dayKey(d) {
    function p(n) { return n < 10 ? "0" + n : "" + n }
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
}

// Calendar rows of one server between local days startKey (incl.) and endKey (excl.):
// [{key, day, time, sid, kind: "episode"|"movie"|"album", id, itemId, title, subtitle, state, item, poster}]
// Lidarr: one row per album on its release date (a calendar date, like Radarr's).
// Sonarr: one row per episode (time = air time). Radarr: one row per release date (cinema, digital,
// disc) inside the range; those dates are calendar dates, so their date part is used as it is.
function calendarRows(svc, list, startKey, endKey, now) {
    var rows = []
    now = now || new Date()
    ;(list || []).forEach(function(x) {
        if (isSonarr(svc)) {
            // Whisparr v2: releaseDate, a calendar date (no time)
            if (!x.airDateUtc && !x.releaseDate) return
            var d = x.airDateUtc ? new Date(x.airDateUtc) : null
            var day = d ? dayKey(d) : String(x.releaseDate).substring(0, 10)
            if (day < startKey || day >= endKey) return
            rows.push({ key: "e" + x.id, day: day, time: d ? d.getTime() : -1, sid: svc.id, kind: "episode", id: x.id,
                        itemId: x.seriesId, title: x.series ? x.series.title : "",
                        subtitle: isWhisparr(svc) ? (x.title || "")
                                  : episodeCode(x.seasonNumber, x.episodeNumber) + (x.title ? " · " + x.title : ""),
                        state: episodeState(x, now), item: x.series || { id: x.seriesId } })
            return
        }
        if (isChaptarr(svc)) {
            if (!x.releaseDate) return
            var bday = String(x.releaseDate).substring(0, 10)
            if (bday < startKey || bday >= endKey) return
            var bs = bookState(x, now)
            rows.push({ key: "b" + x.id, day: bday, time: -1, sid: svc.id, kind: "book", id: x.id,
                        itemId: x.authorId, title: x.author ? x.author.authorName : "",
                        subtitle: x.title + (x.mediaType ? " · " + mediaTypeLabel(x.mediaType) : ""),
                        state: bs,
                        item: withTitles(svc, x.author || { id: x.authorId }) })
            return
        }
        if (isLidarr(svc)) {
            if (!x.releaseDate) return
            var aday = String(x.releaseDate).substring(0, 10)
            if (aday < startKey || aday >= endKey) return
            var st = stats(x)
            rows.push({ key: "a" + x.id, day: aday, time: -1, sid: svc.id, kind: "album", id: x.id,
                        itemId: x.artistId, title: x.artist ? x.artist.artistName : "",
                        subtitle: x.title + (x.albumType ? " · " + x.albumType : ""),
                        state: st.want > 0 && st.have >= st.want ? "downloaded" : (!x.monitored ? "unmonitored"
                               : (aday <= dayKey(now) ? "missing" : "unaired")),
                        item: withTitles(svc, x.artist || { id: x.artistId }) })
            return
        }
        var dates = isWhisparr3(svc) ? [["releaseDate", x.itemType === "scene" ? qsTr("Scene") : qsTr("Release")]]
                  : [["inCinemas", qsTr("In cinemas")], ["digitalRelease", qsTr("Digital release")],
                     ["physicalRelease", qsTr("Disc release")]]
        dates.forEach(function(p) {
            var v = x[p[0]]
            if (!v) return
            var day = String(v).substring(0, 10)
            if (day < startKey || day >= endKey) return
            rows.push({ key: "m" + x.id + p[0], day: day, time: -1, sid: svc.id, kind: "movie", id: x.id,
                        itemId: x.id, title: x.title, subtitle: p[1] + (x.year ? " · " + x.year : ""),
                        state: x.hasFile ? "downloaded" : (!x.monitored ? "unmonitored"
                               : (day <= dayKey(now) && x.isAvailable ? "missing" : "unaired")),
                        item: x })
        })
    })
    return rows
}

// Rows of all servers in one list: by day, then time (movies, without a time, first), then title.
function mergeCalendar(rows) {
    var out = rows.slice(0)
    out.sort(function(a, b) {
        if (a.day !== b.day) return a.day < b.day ? -1 : 1
        if (a.time !== b.time) return a.time - b.time
        return String(a.title).localeCompare(String(b.title))
    })
    return out
}

// GET /calendar for local days [dayKey(start), dayKey(end)) (start/end: Dates at local midnight).
// Asked a day wider on both sides: movie dates are UTC midnight, which can fall outside the local range
// the server compares with; the rows are cut to the exact days here. cb(ok, rows, error)
function calendar(api, svc, start, end, cb) {
    var day = 86400000
    var p = { start: new Date(start.getTime() - day).toISOString(), end: new Date(end.getTime() + day).toISOString() }
    if (isSonarr(svc)) p.includeSeries = "true"
    if (isLidarr(svc)) p.includeArtist = "true"
    if (isChaptarr(svc)) p.includeAuthor = "true"
    api.call(svc, "GET", base(svc) + "/calendar" + qs(p), null, function(ok, st, d, err) {
        cb(ok, ok ? calendarRows(svc, d, dayKey(start), dayKey(end)) : [], err)
    }, LIBRARY_TIMEOUT)
}
