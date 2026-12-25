.pragma library
.import "Format.js" as Format
.import "Mylar.js" as Mylar

// Discover → Comics: ComicVine's lists (new issues this week, new series, new from the publishers the user picked),
// a series' details and a search, only while "Discover comics online" is on and with the user's own ComicVine key (Api.call({type:
// "comicvine"}, …): ApiClient::sendComicVine adds the key; approved by Dos, 2026-12-25). Adding goes through the
// user's Mylar3 (its comic id is ComicVine's volume id). Items: {key, volumeId, title, subtitle, year, poster, date,
// inLibrary, libraryItem}.

var CV = { type: "comicvine" }
var PAGE = 30
var ISSUE_FIELDS = "id,name,issue_number,store_date,cover_date,volume,image"
var VOLUME_FIELDS = "id,name,start_year,publisher,count_of_issues,image,deck"

// The publishers to pick from (Settings, first start, the Comics tab), as ComicVine names them; one row each.
// (ComicVine has no upcoming issues, no ratings and no popularity: no "coming soon" or "popular" rows.)
function publishers() {
    return [["Marvel", "Marvel"], ["DC Comics", "DC"], ["Image", "Image"], ["Dark Horse Comics", "Dark Horse"],
            ["IDW Publishing", "IDW"], ["Boom! Studios", "BOOM! Studios"], ["Dynamite Entertainment", "Dynamite"],
            ["Mad Cave Studios", "Mad Cave"], ["Oni Press", "Oni Press"], ["Titan Comics", "Titan"],
            ["Archie Comics", "Archie"], ["Valiant", "Valiant"], ["Ablaze", "Ablaze"], ["Rebellion", "Rebellion"],
            ["Fantagraphics", "Fantagraphics"], ["Shueisha", "Shueisha (manga)"], ["Kodansha", "Kodansha (manga)"],
            ["Shogakukan", "Shogakukan (manga)"], ["Square Enix", "Square Enix (manga)"]]
}
function publisherLabel(key) {
    var l = publishers()
    for (var i = 0; i < l.length; i++) if (l[i][0] === key) return l[i][1]
    return key
}
function parsePublishers(s) {
    try { var l = JSON.parse(s || "[]"); return Array.isArray(l) ? l : [] } catch (e) { return [] }
}

// The rows, top to bottom: new this week, new series, then one per picked publisher
function rows(picked) {
    return ["week", "new"].concat((picked || []).map(function(p) { return "pub:" + p }))
}
function rowLabel(r) {
    if (r.indexOf("pub:") === 0) return qsTr("New from %1").arg(publisherLabel(r.substring(4)))
    return { week: qsTr("New this week"), new: qsTr("New series") }[r] || r
}

// The last two weeks' issues with their series' publisher, for the publisher rows: up to 3 pages of issues and
// their series looked up 100 at a time (ComicVine can't filter issues by publisher). Kept 30 minutes, shared by
// every publisher row; requests going out are shared too. cb(ok, [item + publisher], error)
var recent = { at: 0, items: [], waiting: [], busy: false }
function recentWithPublishers(api, cb) {
    if (recent.items.length && Date.now() - recent.at < 30 * 60000) return cb(true, recent.items, "")
    recent.waiting.push(cb)
    if (recent.busy) return
    recent.busy = true
    var to = new Date(), from = new Date(Date.now() - 14 * 86400000), issues = [], pages = 0
    function finish(ok, items, err) {
        recent.busy = false
        if (ok) { recent.items = items; recent.at = Date.now() }
        var w = recent.waiting
        recent.waiting = []
        w.forEach(function(f) { f(ok, items, err) })
    }
    function page(off) {
        var path = "/issues/?filter=" + encodeURIComponent("store_date:" + day(from) + "|" + day(to))
                 + "&sort=store_date:desc&limit=100&offset=" + off + "&field_list=" + ISSUE_FIELDS
        api.call(CV, "GET", path, null, function(ok, st, d, err) {
            if (!ok) return finish(false, [], err)
            if (!Array.isArray(d)) return finish(false, [], qsTr("Unexpected answer from ComicVine"))
            issues = issues.concat(d)
            if (d.length === 100 && ++pages < 3) return page(off + 100)
            publishersOf(issues)
        }, 30000)
    }
    function publishersOf(list) {
        var ids = [], byVol = {}
        list.forEach(function(x) { var v = x.volume && x.volume.id; if (v && ids.indexOf(String(v)) < 0) ids.push(String(v)) })
        var chunks = []
        for (var i = 0; i < ids.length; i += 100) chunks.push(ids.slice(i, i + 100))
        var left = chunks.length
        if (!left) return finish(true, [], "")
        chunks.forEach(function(c) {
            api.call(CV, "GET", "/volumes/?filter=id:" + c.join("|") + "&limit=100&field_list=id,publisher", null,
                     function(ok, st, d, err) {
                if (ok && Array.isArray(d)) d.forEach(function(v) { byVol[String(v.id)] = (v.publisher && v.publisher.name) || "" })
                if (--left > 0) return
                var seen = {}, out = []
                list.forEach(function(x) {
                    var it = issueItem(x)
                    if (!it.volumeId || seen[it.volumeId]) return
                    seen[it.volumeId] = true
                    it.publisher = byVol[it.volumeId] || ""
                    out.push(it)
                })
                finish(true, out, "")
            }, 30000)
        })
    }
    page(0)
}

function day(d) { return Qt.formatDate(d, "yyyy-MM-dd") }
// Monday to Sunday of this week (offset 0) or the next (1); comics come out on Wednesdays
function week(offset, now) {
    var d = now ? new Date(now) : new Date()
    var monday = new Date(d.getFullYear(), d.getMonth(), d.getDate() - ((d.getDay() + 6) % 7) + 7 * offset)
    var sunday = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + 6)
    return day(monday) + "|" + day(sunday)
}

// ComicVine's cover sizes: medium for the rows, larger on the detail page
function poster(image, large) {
    if (!image) return ""
    return (large ? image.super_url || image.screen_large_url || image.medium_url : image.medium_url || image.small_url) || ""
}

function issueItem(x) {
    var v = x.volume || {}
    return { key: "i" + x.id, volumeId: v.id ? String(v.id) : "", title: v.name || x.name || "",
             subtitle: x.issue_number ? "#" + x.issue_number : "", poster: poster(x.image), date: x.store_date || "",
             inLibrary: false, libraryItem: null, badge: "" }
}

function volumeItem(v) {
    return { key: "v" + v.id, volumeId: String(v.id), title: v.name || "", year: v.start_year || "",
             subtitle: (v.publisher && v.publisher.name) || "", poster: poster(v.image), date: "",
             inLibrary: false, libraryItem: null, badge: "" }
}

// In the library (Mylar3's getIndex: comic id = ComicVine volume id)
function markOwned(items, library) {
    var have = {}
    ;(library || []).forEach(function(c) { have[String(c.id)] = c })
    return (items || []).map(function(x) {
        var c = {}
        for (var k in x) c[k] = x[k]
        c.libraryItem = have[x.volumeId] || null
        c.inLibrary = !!c.libraryItem
        return c
    })
}

// A row, a page at a time: cb(ok, items, hasMore, error)
function items(api, row, page, library, cb) {
    if (row.indexOf("pub:") === 0) {
        if (page > 1) return cb(true, [], false, "")
        var name = row.substring(4).toLowerCase()
        return recentWithPublishers(api, function(ok, list, err) {
            if (!ok) return cb(false, [], false, err)
            cb(true, markOwned(list.filter(function(x) { return x.publisher.toLowerCase() === name }), library), false, "")
        })
    }
    var filter = row === "new" ? "issue_number:1,store_date:" + day(new Date(Date.now() - 28 * 86400000)) + "|" + day(new Date())
               : "store_date:" + week(0)
    var path = "/issues/?filter=" + encodeURIComponent(filter) + "&sort=store_date:desc&limit=" + PAGE
             + "&offset=" + ((page - 1) * PAGE) + "&field_list=" + ISSUE_FIELDS
    api.call(CV, "GET", path, null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], false, err)
        if (!Array.isArray(d)) return cb(false, [], false, qsTr("Unexpected answer from ComicVine"))
        // One tile per series in a row (two issues of one series in a week: the first)
        var seen = {}, out = []
        d.map(issueItem).forEach(function(x) {
            if (!x.volumeId || seen[x.volumeId]) return
            seen[x.volumeId] = true
            out.push(x)
        })
        cb(true, markOwned(out, library), d.length === PAGE && page < 5, "")
    }, 30000)
}

// Search series: cb(ok, items, error)
function search(api, term, library, cb) {
    var path = "/search/?query=" + encodeURIComponent(term) + "&resources=volume&limit=30&field_list=" + VOLUME_FIELDS
    api.call(CV, "GET", path, null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        if (!Array.isArray(d)) return cb(false, [], qsTr("Unexpected answer from ComicVine"))
        cb(true, markOwned(d.map(volumeItem), library), "")
    }, 30000)
}

// ComicVine's descriptions are HTML: plain text with paragraphs
function plain(html) {
    return String(html || "").replace(/<\s*(\/p|\/h\d)\s*>/gi, "\n\n").replace(/<\s*(br|\/li)\s*\/?>/gi, "\n").replace(/<[^>]+>/g, "")
        .replace(/&amp;/g, "&").replace(/&quot;/g, "\"").replace(/&#0?39;|&apos;/g, "'").replace(/&lt;/g, "<")
        .replace(/&gt;/g, ">").replace(/&nbsp;/g, " ").replace(/\n{3,}/g, "\n\n").trim()
}

// A series: cb(ok, {title, year, publisher, issues, deck, description, poster, url, lastIssue}, error)
function details(api, volumeId, cb) {
    api.call(CV, "GET", "/volume/4050-" + encodeURIComponent(volumeId) + "/?field_list="
             + "id,name,start_year,publisher,count_of_issues,deck,description,image,site_detail_url,last_issue", null,
             function(ok, st, v, err) {
        if (!ok) return cb(false, null, err)
        if (!v || typeof v !== "object" || !v.id) return cb(false, null, qsTr("Unexpected answer from ComicVine"))
        cb(true, { title: v.name || "", year: v.start_year || "", publisher: (v.publisher && v.publisher.name) || "",
                   issues: v.count_of_issues || 0, deck: plain(v.deck), description: plain(v.description),
                   poster: poster(v.image, true), url: v.site_detail_url || "",
                   lastIssue: v.last_issue ? "#" + v.last_issue.issue_number : "" }, "")
    }, 30000)
}

// "Recently downloaded": what Mylar3 sent to a downloader lately, one tile per comic (cover through Mylar3)
function recentItems(api, svc, base, cb) {
    Mylar.history(api, svc, function(ok, st, list, err) {
        if (!ok) return cb(false, [], false, err)
        var seen = {}, out = []
        list.forEach(function(h) {
            var id = String(h.ComicID || "")
            if (!id || seen[id] || out.length >= 20) return
            seen[id] = true
            out.push({ key: "r" + id, volumeId: id, title: h.ComicName || "", subtitle: Mylar.issueNo(h.Issue_Number),
                       poster: Mylar.cover(base, svc, id), recent: true, inLibrary: false, libraryItem: { id: id },
                       badge: h.DateAdded ? Format.relativeDate(String(h.DateAdded).replace(" ", "T")) : "" })
        })
        cb(true, out, false, "")
    })
}
