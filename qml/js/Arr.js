.pragma library

// Sonarr / Radarr / Lidarr API semantics, shared by the pages in qml/pages/arr/.
// Sonarr and Radarr speak /api/v3, Lidarr /api/v1, all with the same patterns; "series" vs "movie" vs
// "artist" (albums, tracks) differs. Lidarr artists get title/sortTitle copied from artistName/sortName
// (withTitles), so lists, search and sorting work on all three alike.
// Callbacks: function(ok, status, data, error) unless noted.

var API = "/api/v3"
var LIBRARY_TIMEOUT = 60000
var RELEASE_TIMEOUT = 180000      // interactive search asks every indexer

function isSonarr(svc) { return svc && svc.type === "sonarr" }
function isLidarr(svc) { return svc && svc.type === "lidarr" }
function isArr(svc) { return !!svc && (svc.type === "sonarr" || svc.type === "radarr" || svc.type === "lidarr") }
// Counted in parts (episodes / tracks) rather than one file per item (Radarr)
function counted(svc) { return isSonarr(svc) || isLidarr(svc) }
function noun(svc) { return isSonarr(svc) ? "series" : isLidarr(svc) ? "artist" : "movie" }
// The page that shows one library item
function detailPage(svc) { return isSonarr(svc) ? "SeriesDetailPage.qml" : isLidarr(svc) ? "ArtistDetailPage.qml" : "MovieDetailPage.qml" }
function base(svc) { return isLidarr(svc) ? "/api/v1" : API }

// Lidarr: title/sortTitle from artistName/sortName (an object or a list), for the shared list code
function withTitles(svc, d) {
    if (!isLidarr(svc) || !d) return d
    function one(x) {
        if (x && x.artistName !== undefined && x.title === undefined) { x.title = x.artistName; x.sortTitle = x.sortName || x.artistName }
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
function deleteItem(api, svc, id, deleteFiles, exclude, cb) {
    var p = { deleteFiles: !!deleteFiles }
    p[isSonarr(svc) || isLidarr(svc) ? "addImportListExclusion" : "addImportExclusion"] = !!exclude
    api.call(svc, "DELETE", base(svc) + "/" + noun(svc) + "/" + id + qs(p), null, cb)
}

// ---- commands ----

function command(api, svc, body, cb) {
    api.call(svc, "POST", base(svc) + "/command", body, cb)
}

function searchItem(api, svc, id, cb) {
    command(api, svc, isSonarr(svc) ? { name: "SeriesSearch", seriesId: id }
                    : isLidarr(svc) ? { name: "ArtistSearch", artistId: id }
                                    : { name: "MoviesSearch", movieIds: [id] }, cb)
}

function refreshItem(api, svc, id, cb) {
    command(api, svc, isSonarr(svc) ? { name: "RefreshSeries", seriesId: id }
                    : isLidarr(svc) ? { name: "RefreshArtist", artistId: id }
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
                                                                     : "MissingMoviesSearch" }, cb)
}

// ---- interactive search ----

// query: {episodeId} | {seriesId, seasonNumber} | {movieId} | {albumId} (Lidarr)
function releases(api, svc, query, cb) {
    api.call(svc, "GET", base(svc) + "/release" + qs(query), null, cb, RELEASE_TIMEOUT)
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
    else p.includeMovie = true
    return p
}

function removeFromQueue(api, svc, id, blocklist, cb) {
    api.call(svc, "DELETE", base(svc) + "/queue/" + id + qs({ removeFromClient: true, blocklist: !!blocklist }), null, cb)
}

// Latest imports for the cover: cb([{key, title, date, poster}]), one per series/movie, newest first.
function recentImports(api, svc, count, cb) {
    var son = isSonarr(svc), lid = isLidarr(svc)
    // eventType 3: downloadFolderImported (Sonarr/Radarr), trackFileImported (Lidarr: one per track)
    var p = includes(svc, { page: 1, pageSize: lid ? 100 : 30, eventType: 3, sortKey: "date", sortDirection: "descending" })
    api.call(svc, "GET", base(svc) + "/history" + qs(p), null, function(ok, st, d) {
        if (!ok || !d) return cb([])
        var seen = {}, out = []
        var recs = d.records || []
        for (var i = 0; i < recs.length && out.length < count; i++) {
            var item = son ? recs[i].series : lid ? recs[i].album : recs[i].movie
            if (!item || recs[i].eventType !== (lid ? "trackFileImported" : "downloadFolderImported")) continue
            var key = svc.id + ":" + item.id
            if (seen[key]) continue
            seen[key] = true
            out.push({ key: key, title: item.title, date: recs[i].date,
                       poster: lid ? poster(api, svc, item, true, "cover") : poster(api, svc, item, true) })
        }
        cb(out)
    })
}

var PAGE_SIZE = 50

// cb(ok, records, total, error). Episodes (Sonarr, with series), albums (Lidarr, with artist) or movies (Radarr).
// Radarr before /wanted/missing existed: filtered library, one page.
function wanted(api, svc, page, cb) {
    var p = { page: page, pageSize: PAGE_SIZE, monitored: true }
    if (isSonarr(svc)) { p.sortKey = "airDateUtc"; p.sortDirection = "descending"; p.includeSeries = true }
    else if (isLidarr(svc)) { p.sortKey = "releaseDate"; p.sortDirection = "descending"; p.includeArtist = true }
    else { p.sortKey = "movieMetadata.sortTitle"; p.sortDirection = "ascending" }
    api.call(svc, "GET", base(svc) + "/wanted/missing" + qs(p), null, function(ok, st, d, err) {
        if (ok) return cb(true, d.records || [], d.totalRecords || 0, "")
        if (counted(svc) || st !== 404) return cb(false, [], 0, err)
        loadLibrary(api, svc, function(ok2, st2, d2, err2) {
            if (!ok2) return cb(false, [], 0, err2)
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
        cb(true, d.records || [], d.totalRecords || 0, "")
    })
}

// True while more pages exist (stops when the server returns nothing new).
function hasMore(loaded, total, lastPageCount) {
    return lastPageCount >= PAGE_SIZE && loaded < total
}

// ---- add ----

function lookup(api, svc, term, cb) {
    api.call(svc, "GET", base(svc) + "/" + noun(svc) + "/lookup" + qs({ term: term }), null, titled(svc, cb), 60000)
}

// cb(ok, {profiles, folders, languageProfiles, metadataProfiles}, error)
function addOptions(api, svc, cb) {
    var out = { profiles: null, folders: null, languageProfiles: [], metadataProfiles: [] }
    var pending = isSonarr(svc) || isLidarr(svc) ? 3 : 2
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
    api.call(svc, "POST", base(svc) + "/" + noun(svc), payload, titled(svc, cb), 60000)
}

// ---- presentation ----

// Poster URL. Library items have local MediaCover paths (fetched via the API with apikey,
// smaller "-250" variant for lists); lookup results only have remote URLs.
// coverType: "poster" (default), Lidarr albums "cover". Lidarr's API routes are
// /mediacover/artist/<id>/… and /mediacover/album/<id>/… (its MediaCover paths: /<id>/…, /Albums/<id>/…).
function poster(api, svc, item, small, coverType) {
    var type = coverType || "poster"
    var imgs = (item && item.images) || []
    for (var i = 0; i < imgs.length; i++) {
        if (imgs[i].coverType !== type) continue
        if (imgs[i].url && imgs[i].url.indexOf("/MediaCover/") >= 0) {
            // The API route, not /MediaCover/: with "authentication required" the
            // static path redirects to the login page and ignores apikey=.
            var u = isLidarr(svc)
                    ? imgs[i].url.replace("/MediaCover/Albums/", base(svc) + "/mediacover/album/")
                                 .replace("/MediaCover/", base(svc) + "/mediacover/artist/")
                    : imgs[i].url.replace("/MediaCover/", base(svc) + "/mediacover/")
            // small: true → 250 px wide, 500 → 500 px; falsy → original (can be 1 MB+)
            if (small) u = u.replace(new RegExp(type + "\\.jpg"), type + (small === 500 ? "-500.jpg" : "-250.jpg"))
            return api.imageUrl(svc, u)
        }
        if (imgs[i].remoteUrl) return imgs[i].remoteUrl
    }
    return (item && item.remotePoster) || ""
}

function qualityName(q) {
    return q && q.quality ? q.quality.name : ""
}

function episodeCode(season, episode) {
    function p(n) { return n < 10 ? "0" + n : "" + n }
    return "S" + p(season || 0) + "E" + p(episode || 0)
}

// downloaded | unaired | missing | unmonitored
function episodeState(ep, now) {
    if (ep.hasFile) return "downloaded"
    if (!ep.airDateUtc || new Date(ep.airDateUtc) > (now || new Date())) return "unaired"
    return ep.monitored ? "missing" : "unmonitored"
}

function seasonLabel(n) {
    return n === 0 ? qsTr("Specials") : qsTr("Season %1").arg(n)
}

// Episode counts for a series or season ({episodeFileCount, episodeCount, totalEpisodeCount}),
// track counts for a Lidarr artist or album ({trackFileCount, trackCount, totalTrackCount}).
function stats(o) {
    var s = (o && o.statistics) || {}
    return { have: s.episodeFileCount || s.trackFileCount || 0, want: s.episodeCount || s.trackCount || 0,
             total: s.totalEpisodeCount || s.totalTrackCount || 0, size: s.sizeOnDisk || 0 }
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
    var n = (now || new Date()).toISOString()
    var dates = [item.inCinemas, item.digitalRelease, item.physicalRelease].filter(function(d) { return d && d > n })
    dates.sort()
    return dates.length ? dates[0] : ""
}

// One-line status for a library row.
function itemSummary(svc, item) {
    if (counted(svc)) {
        var s = stats(item)
        return isLidarr(svc) ? qsTr("%1/%2 tracks").arg(s.have).arg(s.want) : qsTr("%1/%2 episodes").arg(s.have).arg(s.want)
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
        return r.series.title + (r.episode ? " " + episodeCode(r.episode.seasonNumber, r.episode.episodeNumber) : "")
    if (r.movie) return r.movie.title
    if (r.artist) return r.artist.artistName + (r.album ? " – " + r.album.title : "")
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
    albumImportIncomplete: qsTr("Import incomplete")
}

function historyLabel(eventType) { return historyLabels[eventType] || eventType || "" }
function historyFailed(eventType) { return eventType === "downloadFailed" || eventType === "albumImportIncomplete" }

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
            if (!x.airDateUtc) return
            var d = new Date(x.airDateUtc), day = dayKey(d)
            if (day < startKey || day >= endKey) return
            rows.push({ key: "e" + x.id, day: day, time: d.getTime(), sid: svc.id, kind: "episode", id: x.id,
                        itemId: x.seriesId, title: x.series ? x.series.title : "",
                        subtitle: episodeCode(x.seasonNumber, x.episodeNumber) + (x.title ? " · " + x.title : ""),
                        state: episodeState(x, now), item: x.series || { id: x.seriesId } })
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
        var dates = [["inCinemas", qsTr("In cinemas")], ["digitalRelease", qsTr("Digital release")],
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
    api.call(svc, "GET", base(svc) + "/calendar" + qs(p), null, function(ok, st, d, err) {
        cb(ok, ok ? calendarRows(svc, d, dayKey(start), dayKey(end)) : [], err)
    }, LIBRARY_TIMEOUT)
}
