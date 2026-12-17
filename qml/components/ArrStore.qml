import QtQuick 2.0
import "../js/Arr.js" as Arr

// App-wide Sonarr/Radarr state (app.store): anything shown on more than one screen
// lives here, so every screen shows the same data without a manual refresh.
//   queueCounts[sid]  queue size (Dashboard, overview, library pull-down, queue page)
//   libraries[sid]    {items, loading, error, at}: series/movies (library, detail pages, add)
// Pages bind to these; changes go through setQueueCount/putItem/removeItem; actions call touched().
// Instant start: libraries are kept in the cache folder (Services.cacheWrite "lib-<id>", only the servers' own
// records and when they were loaded) and restored right after the first frame, so a library opens at once and
// refreshes as usual (`at` keeps its real age; `cached` marks data from the last run).
QtObject {
    id: store

    property var queueCounts: ({})      // service id -> total queue records
    property var libraries: ({})        // service id -> {items, loading, error, at (ms)}
    property var qualityLimits: ({})    // service id -> {qualities: {qualityId: {min, max, preferred}} (MiB/min),
                                        //                maxSize: bytes} (Arr.qualityLimits)
    // what: "queue" (count changed), "library", or "action" (something was done on that server)
    signal changed(string sid, string what)

    property int _loads: 0              // numbers library loads: an old load's answer must not end a newer one
    property var _pending: ({})         // sid -> true while /queue/status is out
    property var _known: ({})           // sid -> url|apiKey the cached data belongs to

    // Forget data of removed services, or of services pointed at another server/key.
    function prune() {
        var keep = {}, known = {}
        Services.services.forEach(function(s) { known[s.id] = s.url + "|" + s.apiKey })
        for (var sid in known)
            if (_known[sid] === undefined || _known[sid] === known[sid]) keep[sid] = true
        function filtered(map) {
            var out = {}
            for (var k in map) if (keep[k]) out[k] = map[k]
            return out
        }
        libraries = filtered(libraries)
        queueCounts = filtered(queueCounts)
        qualityLimits = filtered(qualityLimits)
        _known = known
    }

    property Connections _services: Connections {
        target: Services
        onServicesChanged: store.prune()
    }
    Component.onCompleted: { prune(); _restoreTimer.start() }

    // --- instant start
    property Timer _restoreTimer: Timer { interval: 0; onTriggered: store.restore() }
    function restore() {
        var all = {}, restored = []
        for (var s in libraries) all[s] = libraries[s]
        Services.services.forEach(function(svc) {
            if (!Arr.isArr(svc) || all[svc.id]) return
            var c = Services.cacheRead("lib-" + svc.id)
            if (!c || c.key !== Services.cacheKey(svc) || !Array.isArray(c.items)) return
            all[svc.id] = { items: c.items, loading: false, error: "", at: c.at || 0, cached: true }
            restored.push(svc.id)
        })
        if (!restored.length) return
        libraries = all
        restored.forEach(function(sid) { store.changed(sid, "library") })
    }
    property var _dirty: ({})
    property Timer _saveTimer: Timer { interval: 2000; onTriggered: store._save() }
    function _markDirty(sid) { _dirty[sid] = true; _saveTimer.restart() }
    function _save() {
        var dirty = _dirty
        _dirty = {}
        for (var sid in dirty) {
            var lib = libraries[sid], svc = Services.get(sid)
            if (!lib || !svc.id || !Array.isArray(lib.items) || !lib.at) continue
            Services.cacheWrite("lib-" + sid, { key: Services.cacheKey(svc), at: lib.at, items: lib.items })
        }
    }

    // --- library
    function library(sid) {
        return libraries[sid] || { items: [], loading: false, error: "", at: 0 }
    }

    function _setLibrary(sid, patch) {
        var cur = library(sid), next = {}
        for (var k in cur) next[k] = cur[k]
        for (var p in patch) next[p] = patch[p]
        var all = {}
        for (var s in libraries) all[s] = libraries[s]
        all[sid] = next
        libraries = all
    }

    // Loads unless loaded less than maxAgeMs ago; the old list stays visible meanwhile.
    function loadLibrary(svc, maxAgeMs) {
        if (!svc || !svc.id) return
        svc = Services.get(svc.id).id ? Services.get(svc.id) : svc     // a page's copy can be out of date (Edit server)
        var cur = library(svc.id)
        if (cur.loading || (maxAgeMs > 0 && cur.at && Date.now() - cur.at < maxAgeMs)) return
        var key = svc.url + "|" + svc.apiKey
        var token = ++_loads                                            // this load, among later ones
        _setLibrary(svc.id, { loading: true, token: token })
        Arr.loadLibrary(Api, svc, function(ok, st, d, err) {
            var now = Services.get(svc.id)
            if (!now.id) return                                           // removed
            if (now.url + "|" + now.apiKey !== key) {                       // re-pointed meanwhile: not loading any more
                if (store.library(svc.id).token === token) store._setLibrary(svc.id, { loading: false })
                return
            }
            if (ok) { store._setLibrary(svc.id, { items: d, loading: false, error: "", at: Date.now(), cached: false }); store._markDirty(svc.id) }
            else store._setLibrary(svc.id, { loading: false, error: err })
            store.changed(svc.id, "library")
        })
    }

    // Updated or added series/movie (from a detail page, monitor toggle, add)
    function putItem(sid, item) {
        if (!item || !item.id || !libraries[sid]) return
        var items = library(sid).items.slice(0), found = false
        for (var i = 0; i < items.length; i++)
            if (items[i].id === item.id) { items[i] = item; found = true }
        if (!found) items.push(item)
        _setLibrary(sid, { items: items })
        _markDirty(sid)
        changed(sid, "library")
    }

    function removeItem(sid, id) {
        if (!libraries[sid]) return
        _setLibrary(sid, { items: library(sid).items.filter(function(i) { return i.id !== id }) })
        _markDirty(sid)
        changed(sid, "library")
    }

    // --- size limits (Settings → Quality and → Indexers of that server), loaded once per session
    function loadQualityLimits(svc) {
        if (!svc || !svc.id || qualityLimits[svc.id] || _pending["q" + svc.id]) return
        _pending["q" + svc.id] = true
        Arr.qualityLimits(Api, svc, function(ok, map) {
            delete store._pending["q" + svc.id]
            if (!ok || !Services.get(svc.id).id) return
            var all = {}
            for (var k in store.qualityLimits) all[k] = store.qualityLimits[k]
            all[svc.id] = map
            store.qualityLimits = all
        })
    }

    // --- queue
    function queueCount(sid) {
        return queueCounts[sid] !== undefined ? queueCounts[sid] : -1
    }

    function setQueueCount(sid, n) {
        if (queueCounts[sid] === n) return
        var c = {}
        for (var k in queueCounts) c[k] = queueCounts[k]
        c[sid] = n
        queueCounts = c
        changed(sid, "queue")
    }

    function refreshQueue(svc) {
        if (!svc || !svc.id || _pending[svc.id]) return
        _pending[svc.id] = true
        Api.call(svc, "GET", Arr.base(svc) + "/queue/status", null, function(ok, st, d) {
            delete store._pending[svc.id]
            if (!Services.get(svc.id).id) return        // removed meanwhile
            if (ok && d) store.setQueueCount(svc.id, d.totalCount || 0)
        })
    }

    // After an action: refresh now and again after 3 s and 10 s (grabs and imports
    // take a moment to show up on the server).
    // Other types (downloaders) only get their Dashboard row refreshed.
    function touched(svc) {
        if (!svc || !svc.id) return
        changed(svc.id, "action")
        if (!Arr.isArr(svc)) return
        refreshQueue(svc)
        ;[3000, 10000].forEach(function(ms) {
            var t = Qt.createQmlObject("import QtQuick 2.0; Timer { }", store)
            t.interval = ms
            t.triggered.connect(function() { store.refreshQueue(Services.get(svc.id)); t.destroy() })
            t.start()
        })
    }
}
