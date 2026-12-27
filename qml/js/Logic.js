.pragma library
.import "Format.js" as Format
.import "Torrent.js" as Torrent
.import "Seerr.js" as Seerr
.import "Tautulli.js" as Tautulli
.import "Tracearr.js" as Tracearr
.import "Mylar.js" as Mylar
.import "Tankarr.js" as Tankarr
.import "Jackett.js" as Jackett
.import "Newznab.js" as Newznab
.import "Proxmox.js" as Proxmox
.import "Unraid.js" as Unraid

// Per-type knowledge that does not belong in C++.

// port: the usual default port; keyPage: where the web UI shows the API key (opened from the service dialog)
var types = {
    sonarr:      { label: "Sonarr",      category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml",
                   port: 8989, keyPage: "settings/general" },
    radarr:      { label: "Radarr",      category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml",
                   port: 7878, keyPage: "settings/general" },
    lidarr:      { label: "Lidarr",      category: "media",     api: "/api/v1", page: "arr/MediaListPage.qml",
                   port: 8686, keyPage: "settings/general" },
    // Whisparr v2 is Sonarr-based (sites, years, scenes), v3 Radarr-based (movies and scenes): told apart by
    // the version the server reports (test)
    whisparr:    { label: "Whisparr v2", category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml",
                   port: 6969, keyPage: "settings/general", app: "whisparr", major: 2 },
    whisparr3:   { label: "Whisparr v3", category: "media",     api: "/api/v3", page: "arr/MediaListPage.qml",
                   port: 6969, keyPage: "settings/general", app: "whisparr", major: 3 },
    chaptarr:    { label: "Chaptarr",    category: "media",     api: "/api/v1", page: "arr/MediaListPage.qml",
                   port: 8789, keyPage: "settings/general" },
    // Mylar3 (comics): Headphones' API, not the *arrs' (its own pages)
    mylar3:      { label: "Mylar3",      category: "media",     page: "mylar/MylarPage.qml", port: 8090, keyPage: "config" },
    // Tankarr (manga, manhwa, comics): its own API, the key in X-Api-Key. No keyPage: its server answers any deeper
    // address with {"detail":"Authentication required"} until logged in, so the key button opens its front page (login)
    tankarr:     { label: "Tankarr",     category: "media",     page: "tankarr/TankarrPage.qml", port: 8787 },
    nzbget:      { label: "NZBGet",      category: "download",  page: "download/NzbgetPage.qml", port: 6789 },
    sabnzbd:     { label: "SABnzbd",     category: "download",  page: "download/SabnzbdPage.qml",
                   port: 8080, keyPage: "config/general/" },
    qbittorrent: { label: "qBittorrent", category: "download",  page: "download/TorrentPage.qml", port: 8080 },
    transmission: { label: "Transmission", category: "download", page: "download/TorrentPage.qml", port: 9091 },
    deluge:      { label: "Deluge",      category: "download",  page: "download/TorrentPage.qml", port: 8112 },
    // rTorrent: its XML-RPC address (often ruTorrent's, with /RPC2: added when missing)
    rtorrent:    { label: "rTorrent",    category: "download",  page: "download/TorrentPage.qml", port: 8000 },
    prowlarr:    { label: "Prowlarr",    category: "indexer",   api: "/api/v1", page: "prowlarr/ProwlarrPage.qml",
                   port: 9696, keyPage: "settings/general" },
    // Jackett: its API key, plus its admin password when one is set (the web interface's API needs a login)
    jackett:     { label: "Jackett",     category: "indexer",   page: "jackett/JackettPage.qml", port: 9117 },
    // One Newznab / Torznab indexer (its own API, or one of Prowlarr's or Jackett's feeds): searched from Soarr.
    // Mostly a public site: https without a port; not on the user's server (not in Add server)
    newznab:     { label: "Newznab / Torznab indexer", category: "indexer", page: "IndexerSearchPage.qml",
                   noPort: true, notOnServer: true },
    bazarr:      { label: "Bazarr",      category: "subtitles", api: "/api",    page: "bazarr/BazarrPage.qml",
                   port: 6767, keyPage: "settings/general" },
    // Seerr (and Overseerr / Jellyseerr, the same API): requests; the "other" overseerr/jellyseerr entries only open
    seerr:       { label: "Seerr (Overseerr, Jellyseerr)", category: "requests", page: "seerr/SeerrPage.qml",
                   port: 5055, keyPage: "settings/main" },
    // Server systems. Unraid without an API key (added before, as an "other service") only opens, like Tautulli
    unraid:      { label: "Unraid",      category: "server", page: "server/UnraidPage.qml", port: 80 },
    proxmox:     { label: "Proxmox VE",  category: "server", page: "server/ProxmoxPage.qml", port: 8006, https: true },
    // Tautulli: managed with its API key; without one (added before, as an "other service") it only opens
    tautulli:    { label: "Tautulli",    category: "monitoring", page: "tautulli/TautulliPage.qml", port: 8181,
                   keyPage: "settings/web_interface" },
    // Tracearr (Plex, Jellyfin, Emby): the same page as Tautulli
    tracearr:    { label: "Tracearr",    category: "monitoring", page: "tautulli/TautulliPage.qml", port: 3000,
                   keyPage: "settings/data/api" },
    // Other services: only opened, in the browser or inside Soarr (openIn); path: where their web page starts
    plex:          { label: "Plex",           category: "other", port: 32400, path: "web/" },
    jellyfin:      { label: "Jellyfin",       category: "other", port: 8096 },
    emby:          { label: "Emby",           category: "other", port: 8096 },
    overseerr:     { label: "Overseerr",      category: "other", port: 5055 },
    jellyseerr:    { label: "Jellyseerr",     category: "other", port: 5055 },

    homeassistant: { label: "Home Assistant", category: "other", port: 8123 },
    portainer:     { label: "Portainer",      category: "other", port: 9443, https: true },

    synology:      { label: "Synology DSM",   category: "other", port: 5000 },
    ugreen:        { label: "UGREEN NAS",     category: "other", port: 9999 },
    web:           { label: "Other web page", category: "other", port: 8080 }
}

var categoryOrder = ["media", "download", "indexer", "subtitles", "requests", "monitoring", "server", "other"]
var categoryLabels = {
    media: qsTr("Media"),
    download: qsTr("Downloaders"),
    indexer: qsTr("Indexers"),
    subtitles: qsTr("Subtitles"),
    requests: qsTr("Requests"),
    monitoring: qsTr("Monitoring"),
    server: qsTr("Servers"),
    other: qsTr("Other services")
}

function info(type) { return types[type] || { label: type, category: "media", page: "ServicePage.qml" } }
function typeLabel(type) { return info(type).label }
function pageFor(type) { return info(type).page }
function categoryIndex(type) { return categoryOrder.indexOf(info(type).category) }
function categoryLabel(type) { return categoryLabels[info(type).category] || "" }
function isDownloader(type) { return info(type).category === "download" }
function defaultPort(type) { return info(type).port || 80 }
// Services Soarr only opens (no key, nothing managed): their web page in the browser or inside Soarr
function isOther(type) { return info(type).category === "other" }
// This service only opens its web page: an other service, or Tautulli without an API key (added before Soarr
// managed it)
function opensOnly(svc) {
    return !!svc && (isOther(svc.type) || ((svc.type === "tautulli" || svc.type === "unraid") && !svc.apiKey))
}
// "Other web page": any number per server, each with its own name and port (the others: one of each type)
function isWebPage(type) { return type === "web" }
// Where an other service's web page starts, after its address ("web/" for Plex)
function webPath(type) { return info(type).path || "" }

// Where to find the API key in the service's web UI (shown under the API key field)
function keyHint(type) {
    if (type === "sabnzbd") return qsTr("In SABnzbd: Config → General → Security → API Key")
    if (type === "seerr") return qsTr("In Seerr: Settings → General → API Key")
    if (type === "unraid") return qsTr("In Unraid: Settings → Management Access → API Keys (optional: without a key Soarr only opens Unraid)")
    if (type === "proxmox") return qsTr("In Proxmox: Datacenter → Permissions → API Tokens; enter it as user@pam!name=secret")
    if (type === "tautulli") return qsTr("In Tautulli: Settings → Web Interface → API (optional: without a key Soarr only opens Tautulli)")
    if (type === "tracearr") return qsTr("In Tracearr: Settings → Data & API → API")
    if (type === "mylar3") return qsTr("In Mylar3: Settings → Web Interface → API (tick Enable API, generate, save)")
    if (type === "tankarr") return qsTr("In Tankarr: Settings → Security → API key")
    if (type === "jackett") return qsTr("In Jackett: the API key at the top of its page. Its admin password below only if one is set")
    if (type === "newznab") return qsTr("The indexer's API key (on its site, under your profile or API). An indexer in Prowlarr: Prowlarr's key, address http://nas:9696/<the indexer's id>")
    if (!info(type).keyPage) return ""
    return qsTr("In %1: Settings → General → Security → API Key").arg(typeLabel(type))
}

// --- One server, several services ("Add server")

// "nas.local", "192.168.1.250:81", "https://nas/x/" → {scheme, host}; host empty when it isn't an address.
// A port or path typed with the address is dropped: each service has its own port.
function parseServer(address) {
    var m = /^\s*(https?:\/\/)?(\[[0-9a-fA-F:.]+\]|[^\/\s:?#\[\]]+)(:\d*)?([\/?#].*)?\s*$/i.exec(String(address || ""))
    if (!m) return { scheme: "http://", host: "", port: 0, path: "" }
    return { scheme: (m[1] || "http://").toLowerCase(), host: m[2], port: Number((m[3] || ":").substring(1)) || 0,
             path: m[4] || "" }
}

function serverUrl(address, port) {
    var s = parseServer(address)
    return s.host ? s.scheme + s.host + ":" + port : ""
}

// The host of a saved service's URL (to see which services already run on a server)
function hostOf(url) { return parseServer(url).host.toLowerCase() }

// A bare address for one service gets the type's usual port: "nas.local" or "http://10.0.0.5" → ":8989" added.
// Left as typed: a port already there, a path (URL base), or https without a port (a reverse proxy on 443).
function withDefaultPort(url, type) {
    var t = String(url || "").trim(), s = parseServer(t)
    // A public site (a Newznab indexer): https unless a scheme was typed, no port added
    if (info(type).noPort) return !s.host || /^https?:\/\//i.test(t) ? t : "https://" + t
    if (!s.host || s.port || s.path.replace(/\/+$/, "") || /^https:\/\//i.test(t) || !defaultPort(type)) return t
    // HTTPS-only services (Portainer): https unless http:// was typed
    var scheme = info(type).https && !/^http:\/\//i.test(t) ? "https://" : s.scheme
    return scheme + s.host + ":" + defaultPort(type)
}

// Services to save for a server: picks [{type, port, name}] (name: web pages only). Name: the one given, else the
// type's label; plus the host when that name is already taken (two Sonarrs). [{type, name, url, outside, insecure}]
function serverServices(address, outside, insecure, picks, existing) {
    var host = parseServer(address).host
    if (!host) return []
    var names = {}
    ;(existing || []).forEach(function(s) { names[s.name] = true })
    return (picks || []).map(function(p) {
        var name = String(p.name || "").trim() || typeLabel(p.type)
        if (names[name]) name += " (" + host + ")"
        names[name] = true
        var url = serverUrl(address, p.port)
        if (info(p.type).https && !/^https?:\/\//i.test(String(address || "").trim())) url = url.replace(/^http:/, "https:")
        return { type: p.type, name: name, url: url, outside: String(outside || "").trim(),
                 insecure: !!insecure, apiKey: "", username: "", password: "" }
    })
}

// --- Edit server: one host's services as a whole

// The services on a host (case-insensitive), in their saved order
function onHost(services, host) {
    var h = String(host || "").toLowerCase()
    return (services || []).filter(function(s) { return !!h && hostOf(s.url) === h })
}

// What the server dialog shows for a host: {address (scheme + host), outside, insecure, picked: type -> port,
// webPages: [{id, name, port}] (every "Other web page" on it, each kept apart)}.
// The first service of each type gives its port ("" when its URL has none, e.g. behind a reverse proxy); the
// outside address and certificate setting come from the first service that has one. Kept as the dialog's
// starting point: serverPlan only changes what the user changed.
function serverState(services, host) {
    var list = onHost(services, host)
    if (!list.length) return null
    var first = parseServer(list[0].url), picked = {}, webPages = [], outside = "", insecure = false
    list.forEach(function(s) {
        var p = parseServer(s.url).port
        if (isWebPage(s.type)) webPages.push({ id: s.id, name: s.name, port: p ? String(p) : "" })
        else if (picked[s.type] === undefined) picked[s.type] = p ? String(p) : ""
        if (!outside && s.outside) outside = s.outside
        insecure = insecure || !!s.insecure
    })
    return { address: first.scheme + first.host, outside: outside, insecure: insecure, picked: picked,
             webPages: webPages }
}

// Saving the edited server: {update: [service maps to save], add: [new ones, as serverServices], remove: [ids],
// keep: [the removed ones as they would be saved, for when the removal is cancelled]}.
// Ticked types that were there get the new host and port (port 0: no port; URL base path kept). Scheme, outside
// address and certificate setting change only when the user changed them (initial: serverState), else each
// service keeps its own. More of one type on the host (two Sonarrs): the first takes the port, the others keep
// theirs. Unticked types: all of them on that host go. Ticked types that weren't there: added.
// Web pages (picks with type "web") go by id instead: one with an id updates that page (port and name), one
// without is added, a saved one whose id isn't in picks goes.
function serverPlan(oldHost, address, outside, insecure, picks, services, initial) {
    var s = parseServer(address), out = { update: [], add: [], remove: [], keep: [] }
    if (!s.host) return out
    var newOutside = String(outside || "").trim()
    var schemeChanged = !initial || parseServer(initial.address).scheme !== s.scheme
    var outsideChanged = !initial || newOutside !== String(initial.outside || "")
    var insecureChanged = !initial || !!insecure !== !!initial.insecure
    var port = {}, seen = {}, web = {}
    ;(picks || []).forEach(function(p) {
        if (isWebPage(p.type)) { if (p.id) web[p.id] = p }
        else port[p.type] = p.port
    })
    onHost(services, oldHost).forEach(function(svc) {
        var u = parseServer(svc.url), wp = isWebPage(svc.type) ? web[svc.id] : null
        var p = isWebPage(svc.type) ? (wp ? wp.port : u.port)
              : port[svc.type] === undefined || seen[svc.type] ? u.port : port[svc.type]
        var c = {}
        for (var k in svc) c[k] = svc[k]
        c.url = (schemeChanged ? s.scheme : u.scheme) + s.host + (p ? ":" + p : "") + u.path
        c.outside = outsideChanged ? newOutside : (svc.outside || "")
        c.insecure = insecureChanged ? !!insecure : !!svc.insecure
        if (isWebPage(svc.type) ? !wp : port[svc.type] === undefined) { out.remove.push(svc.id); out.keep.push(c); return }
        if (wp && String(wp.name || "").trim()) c.name = String(wp.name).trim()
        seen[svc.type] = true
        out.update.push(c)
    })
    var fresh = (picks || []).filter(function(p) { return isWebPage(p.type) ? !p.id : !seen[p.type] })
    out.add = serverServices(address, newOutside, insecure, fresh, services)
    return out
}

// Picks that share a port (can't both be right): the labels, joined; "" when all differ
function portClash(picks) {
    var by = {}, clash = []
    ;(picks || []).forEach(function(p) {
        if (!p.port) return                   // no port (kept as before: behind a reverse proxy, told apart by path)
        if (by[p.port] && clash.indexOf(p.port) < 0) clash.push(p.port)
        by[p.port] = (by[p.port] || []).concat([String(p.name || "").trim() || typeLabel(p.type)])
    })
    return clash.map(function(port) { return by[port].join(" / ") + ": " + port }).join(", ")
}

// An error that means the server didn't answer at all (off, asleep, away without VPN), not that it refused
// (a wrong key or login means it is awake). Wake-on-LAN wakes servers only for these.
function unreachable(error) {
    return /refused|not found|timed out|not reachable|unreachable|no route|host.*(down|closed)|network/i.test(String(error || ""))
        && !/unauthori[sz]ed|forbidden|login|api key|credentials/i.test(String(error || ""))
}

// An API key-looking text (from the clipboard): letters and digits only, 20 to 64 of them
function looksLikeKey(text) { return /^[A-Za-z0-9]{20,64}$/.test(String(text || "").trim()) }

// Connection test. cb(ok, message)
function test(api, svc, cb) {
    var t = svc.type
    var fail = function(st, err) { cb(false, err || qsTr("HTTP %1").arg(st)) }
    switch (t) {
    case "sonarr": case "radarr": case "lidarr": case "prowlarr": case "whisparr": case "whisparr3": case "chaptarr":
        api.call(svc, "GET", info(t).api + "/system/status", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            if (!d || typeof d !== "object" || !d.version) return cb(false, qsTr("Unexpected response — wrong URL?"))
            if (d.appName && String(d.appName).toLowerCase() !== (info(t).app || t))
                return cb(false, qsTr("This is %1, not %2").arg(d.appName).arg(typeLabel(t)))
            var major = parseInt(String(d.version), 10)
            if (info(t).major && (isNaN(major) || major !== info(t).major)) {
                var other = major === 2 ? "whisparr" : major === 3 ? "whisparr3" : ""
                return cb(false, other ? qsTr("This is %1 %2: add it as %3").arg(d.appName || "Whisparr").arg(d.version).arg(typeLabel(other))
                                       : qsTr("Whisparr %1 is not supported").arg(d.version))
            }
            cb(true, (d.appName || typeLabel(t)) + " " + d.version)
        })
        break
    case "bazarr":
        api.call(svc, "GET", "/api/system/status", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "Bazarr " + (d && d.data ? d.data.bazarr_version : ""))
        })
        break
    case "sabnzbd":
        api.call(svc, "GET", "mode=queue&limit=1", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "SABnzbd " + (d && d.queue ? d.queue.version : ""))
        })
        break
    case "nzbget":
        api.call(svc, "POST", "", { method: "version" }, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, "NZBGet " + d)
        })
        break
    case "qbittorrent": case "transmission": case "deluge": case "rtorrent":
        Torrent.test(api, svc, cb)
        break
    case "tracearr":
        Tracearr.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "mylar3":
        Mylar.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "tankarr":
        Tankarr.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "jackett":
        Jackett.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "newznab":
        Newznab.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "tautulli":
        if (!svc.apiKey) return testOpened()
        Tautulli.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "unraid":
        if (!svc.apiKey) return testOpened()
        Unraid.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "proxmox":
        Proxmox.version(api, svc, function(ok, st, d, err) { if (ok) cb(true, d); else fail(st, err) })
        break
    case "seerr":
        // /status answers without the key: the counts check it
        Seerr.version(api, svc, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            Seerr.counts(api, svc, function(ok2, st2, d2, err2) { if (ok2) cb(true, d); else fail(st2, err2) })
        })
        break
    default:
        if (!isOther(t)) return cb(false, qsTr("Unknown service type"))
        testOpened()
    }
    // Other services (and Tautulli / Unraid without a key): only whether something answers at that address (any
    // HTTP answer, a login page too). As a plain web page: not through those types' own API handling in ApiClient.
    function testOpened() {
        var page = {}
        for (var k in svc) page[k] = svc[k]
        page.type = "web"
        api.call(page, "GET", "/" + webPath(t), null, function(ok, st, d, err) {
            if (ok || st > 0) return cb(true, qsTr("Reachable"))
            cb(false, err || qsTr("Not reachable"))
        }, 10000)
    }
}

// Dashboard one-liner. cb(ok, text, downloadSpeedBytesPerSec)
function summary(api, svc, cbIn) {
    var t = svc.type
    // Always answers exactly once: an answer of the wrong shape (e.g. a login page from a proxy, HTTP 200) is an
    // error, not a silent throw that leaves the row "Connecting…" and never polled again
    var answered = false
    var cb = function(ok, text, speed) { if (answered) return; answered = true; cbIn(ok, text, speed) }
    var fail = function(st, err) { cb(false, err || qsTr("HTTP %1").arg(st), 0) }
    var odd = qsTr("Unexpected answer (is this address the service's own?)")
    var apiIn = api
    api = { call: function(s, m, path, body, handler, timeoutMs) {
        apiIn.call(s, m, path, body, function(ok, st, d, err) {
            // (rTorrent answers its speeds as plain numbers: XML-RPC, already checked by ApiClient)
            if (ok && (d === null || typeof d !== "object") && t !== "rtorrent") return fail(st, odd)
            try { handler(ok, st, d, err) } catch (e) { console.warn("Soarr: summary of", t, e); fail(st, odd) }
        }, timeoutMs)
    } }
    switch (t) {
    case "sonarr": case "radarr": case "lidarr": case "whisparr": case "whisparr3": case "chaptarr":
        api.call(svc, "GET", info(t).api + "/queue/status", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            var parts = [qsTr("%n in queue", "", d.totalCount || 0)]
            if (d.errors) parts.push(qsTr("errors"))
            else if (d.warnings) parts.push(qsTr("warnings"))
            cb(!d.errors, parts.join(" · "), 0)
        })
        break
    case "prowlarr":
        api.call(svc, "GET", "/api/v1/indexer", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            if (!Array.isArray(d)) return fail(st, odd)
            var enabled = d.filter(function(i) { return i.enable }).length
            cb(true, qsTr("%1 of %2 indexers enabled").arg(enabled).arg(d.length), 0)
        })
        break
    case "proxmox":
        Proxmox.resources(apiIn, svc, function(ok, r, err) { if (!ok) return fail(0, err); cb(true, Proxmox.summary(r), 0) })
        break
    case "unraid":
        if (!svc.apiKey) return cb(true, openLabel(svc), 0)
        Unraid.array(apiIn, svc, function(ok, a, err) { if (!ok) return fail(0, err); cb(true, Unraid.arrayLine(a), 0) })
        break
    case "mylar3":
        Mylar.summary(apiIn, svc, function(ok, text) { if (!ok) return fail(0, text); cb(true, text, 0) })
        break
    case "tankarr":
        Tankarr.summary(apiIn, svc, function(ok, text) { if (!ok) return fail(0, text); cb(true, text, 0) })
        break
    case "tracearr":
        Tracearr.activity(apiIn, svc, function(ok, a, err) {
            if (!ok) return fail(0, err)
            cb(true, Tracearr.summary(a), 0)
        })
        break
    case "jackett":
        Jackett.indexers(apiIn, svc, function(ok, st, list, err) {
            if (!ok) return fail(st, err)
            var bad = list.filter(function(x) { return !!x.last_error }).length
            var n = list.length === 1 ? qsTr("1 indexer") : qsTr("%1 indexers").arg(list.length)
            cb(true, bad ? n + " · " + (bad === 1 ? qsTr("1 with errors") : qsTr("%1 with errors").arg(bad)) : n, 0)
        })
        break
    case "newznab":
        // No request: indexers count every API call (and limit them per day); the overview polls
        cb(true, qsTr("Tap to search"), 0)
        break
    case "tautulli":
        if (!svc.apiKey) return cb(true, openLabel(svc), 0)
        Tautulli.activity(apiIn, svc, function(ok, a, err) {
            if (!ok) return fail(0, err)
            cb(true, Tautulli.summary(a), 0)
        })
        break
    case "seerr":
        Seerr.counts(api, svc, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, d.pending > 0 ? (d.pending === 1 ? qsTr("1 request waiting") : qsTr("%1 requests waiting").arg(d.pending))
                                   : qsTr("No requests waiting"), 0)
        })
        break
    case "bazarr":
        api.call(svc, "GET", "/api/badges", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            cb(true, qsTr("Wanted: %1 episodes, %2 movies").arg(d.episodes || 0).arg(d.movies || 0), 0)
        })
        break
    case "sabnzbd":
        api.call(svc, "GET", "mode=queue&limit=0", null, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            if (!d.queue) return fail(st, odd)
            var q = d.queue
            var spd = parseFloat(q.kbpersec || 0) * 1024
            var state = q.paused ? qsTr("Paused") : (spd > 0 ? Format.speed(spd) : qsTr("Idle"))
            var n = parseInt(q.noofslots_total || q.noofslots || 0, 10)
            cb(true, state + " · " + (n === 1 ? qsTr("1 item") : qsTr("%1 items").arg(n)), q.paused ? 0 : spd)
        })
        break
    case "nzbget":
        api.call(svc, "POST", "", { method: "status" }, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            var spd = d.DownloadRate || 0
            var state = d.DownloadPaused ? qsTr("Paused") : (spd > 0 ? Format.speed(spd) : qsTr("Idle"))
            var left = (d.RemainingSizeMB || 0) * 1024 * 1024
            cb(true, state + (left > 0 ? " · " + qsTr("%1 left").arg(Format.bytes(left)) : ""), d.DownloadPaused ? 0 : spd)
        })
        break
    case "qbittorrent": case "transmission": case "deluge": case "rtorrent":
        Torrent.transfer(api, svc, function(ok, st, d, err) {
            if (!ok) return fail(st, err)
            if (!d) return fail(st, odd)
            cb(true, "↓ " + Format.speed(d.dl_info_speed) + "  ↑ " + Format.speed(d.up_info_speed), d.dl_info_speed || 0)
        })
        break
    default:
        // Other services: no status (Dos), only where a tap opens them; no request
        if (isOther(t)) return cb(true, openLabel(svc), 0)
        cb(false, qsTr("Unknown service type"), 0)
    }
}

// "Opens in the browser" / "Opens in Soarr" (and whether logins are kept there)
function openLabel(svc) {
    if (svc.openIn !== "app") return qsTr("Opens in the browser")
    return svc.keepLogins ? qsTr("Opens in Soarr, logins kept") : qsTr("Opens in Soarr, private")
}
