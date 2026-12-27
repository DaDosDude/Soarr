// Page test steps (tests/run_page_tests.sh). Steps are separated by a line "---";
// each runs after the previous one had 600 ms to settle. $P = qml/pages URL.
// Globals: T (state), expect(cond, msg), top(), pageStack, Services, Api, app.
// A row's context-menu item by its text (positions shift when items are added)
T.clickMenu = function(row, text) {
    var items = row.menuItem.items
    for (var i = 0; i < items.length; i++) if (items[i].text === text) { items[i].clicked(); return true }
    throw new Error("menu item not found: " + text)
}
T.son = Services.services.filter(function(s) { return s.type === "sonarr" })[0]
T.rad = Services.services.filter(function(s) { return s.type === "radarr" })[0]
expect(T.son && T.rad, "two mock services")
T.dash = top()
T.dash.refresh()
---
// Dashboard rows get their summary (regression: ASI turned the refresh loop into "true(...)")
expect(T.dash.children !== undefined, "dashboard is up")
T.rows = []
for (var i = 0; i < 2; i++) T.rows.push(T.dash.svcSummary(i))
expect(T.rows.join("|").indexOf("Connecting") < 0 && T.rows[0].indexOf("in queue") >= 0, "dashboard summaries: " + T.rows.join("|"))
---
// Service dialog: type via ChoiceButton → OptionPage (no ComboBox)
T.sd = pageStack.push("$P/ServiceDialog.qml")
---
expect(T.sd.typeKey === T.sd.types[0].type && T.sd.typePicker.enabled, "new service: first type, picker enabled")
T.sd.testMessage = "old"
T.op = T.sd.typePicker.open()
---
expect(top() === T.op && T.op.keys.indexOf("nzbget") >= 0 && T.op.labels.nzbget, "type options page: " + T.op.keys.join(","))
T.op.picked("nzbget"); pageStack.pop()
---
expect(top() === T.sd && T.sd.typeKey === "nzbget" && !T.sd.usesApiKey && T.sd.collect().type === "nzbget" && T.sd.testMessage === "",
       "picked nzbget: user/password auth, test message cleared")
T.sd.urlText = "nas.lan"
---
expect(T.sd.collect().url === "http://nas.lan:6789", "new service: bare address gets the usual port: " + T.sd.collect().url)
pageStack.pop()
---
// A saved service without a port (reverse proxy) keeps it that way when saved again
T.px = Services.save({ type: "sonarr", name: "Proxy", url: "http://proxy.lan", apiKey: "k" })
T.sd = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.px) })
---
expect(T.sd.collect().url === "http://proxy.lan", "saved service: no port stays no port: " + T.sd.collect().url)
pageStack.pop()
Services.remove(T.px)
// Add server, http at home and https outside: the certificate switch counts
T.sv0 = T.dash.openAddServer()
---
T.sv0.addressText = "http://cert.lan"; T.sv0.outsideOn = true; T.sv0.outsideText = "https://cert.example"
T.sv0.pick("sonarr", true)
---
expect(T.sv0.anyHttps && T.sv0.collect()[0].insecure === false, "add server: https outside, switch off: not insecure")
T.sv0.insecureOn = true
---
expect(T.sv0.collect()[0].insecure === true, "add server: https outside, switch on: saved as insecure")
pageStack.pop()
// Add server: address once, tick services (usual ports), then each service's dialog for its key/login
T.n = Services.services.length
T.sv = T.dash.openAddServer()
---
T.sv.addressText = "https://box.lan:9999/x"
T.sv.outsideText = " box.vpn "
T.sv.outsideOn = true
T.sv.pick("sonarr", true); T.sv.pick("sabnzbd", true); T.sv.pick("qbittorrent", true)
---
expect(T.sv.https && !T.sv.canAccept && T.sv.clash === "SABnzbd / qBittorrent: 8080", "add server: same port twice blocks: " + T.sv.clash)
T.sv.pick("qbittorrent", true, "")
---
expect(!T.sv.canAccept, "add server: an empty port blocks")
T.sv.pick("qbittorrent", true, "8090")
---
T.svc = T.sv.collect()
expect(T.sv.canAccept && T.svc.length === 3 && T.svc[0].url === "https://box.lan:8989" && T.svc[2].url === "https://box.lan:8090"
       && T.svc[0].outside === "box.vpn" && T.svc[0].name.indexOf("Sonarr") === 0,
       "add server: one service per tick: " + T.svc.map(function(s) { return s.name + "=" + s.url }).join(", "))
T.sv.accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
expect(Services.services.length === T.n + 3, "add server: three services saved")
expect(top().step === "1 of 3" && top().service.type === "sonarr" && top().usesApiKey, "add server: Sonarr's dialog first (1 of 3)")
top().apiKeyText = "k1"
top().accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
expect(top().step === "2 of 3" && top().service.type === "sabnzbd", "add server: then SABnzbd (2 of 3)")
top().reject(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
T.new = Services.services.filter(function(s) { return s.url.indexOf("box.lan") >= 0 })
expect(top() === T.dash && T.dash.setupQueue.length === 0 && T.new.filter(function(s) { return s.apiKey === "k1" }).length === 1,
       "add server: back ends the round; Sonarr kept its key")
T.sv = T.dash.openAddServer()
---
T.sv.addressText = "box.lan"
---
expect(T.sv.existing("sonarr") && !T.sv.existing("radarr") && !T.sv.https, "add server: what is already on that server is shown")
pageStack.pop()
// Edit server: filled in from the services on box.lan; new address for all, untick removes, tick adds
T.es = T.dash.openEditServer("box.lan")
---
expect(T.es.editing && T.es.addressText === "https://box.lan" && T.es.outsideOn && T.es.outsideText === "box.vpn"
       && T.es.picked.sonarr === "8989" && T.es.picked.qbittorrent === "8090" && T.es.picked.sabnzbd === "8080",
       "edit server: filled in: " + T.es.addressText + " " + JSON.stringify(T.es.picked))
T.es.addressText = "https://box2.lan"
T.es.outsideOn = false
T.es.pick("sabnzbd", false)
T.es.pick("lidarr", true)
---
expect(T.es.removing.length === 1 && T.es.removing[0].type === "sabnzbd" && T.es.wasThere("sabnzbd") && !T.es.wasThere("lidarr"),
       "edit server: untick shows what goes")
T.es.accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
T.onHost = function(h) { return Services.services.filter(function(s) { return s.url.indexOf("//" + h + ":") >= 0 }) }
T.box2 = T.onHost("box2.lan")
expect(T.box2.length === 3 && T.onHost("box.lan").length === 0
       && T.box2.filter(function(s) { return s.type === "sonarr" })[0].url === "https://box2.lan:8989"
       && T.box2.filter(function(s) { return s.type === "sonarr" })[0].apiKey === "k1"
       && T.box2.every(function(s) { return s.outside === "" }) && !T.box2.some(function(s) { return s.type === "sabnzbd" }),
       "edit server: address for all, key kept, outside off, SABnzbd removed: "
       + T.box2.map(function(s) { return s.type + "=" + s.url + "/" + s.outside }).join(", "))
expect(top().step === "1 of 1" && top().service.type === "lidarr", "edit server: the new Lidarr's dialog follows")
top().reject(); pageStack.pop()
---
// Untick with the countdown cancelled: the service stays, with the new address; nothing is added
T.dupe = Services.save({ type: "sonarr", name: "Other Sonarr", url: "http://dupe.lan:8989", apiKey: "k" })
T.es2 = T.dash.openEditServer("box2.lan")
---
T.es2.addressText = "http://dupe.lan"
---
expect(T.es2.duplicates && !T.es2.canAccept, "edit server: moving onto a server with the same type is blocked")
Services.remove(T.dupe)
T.es2.addressText = "https://box3.lan"
T.es2.pick("qbittorrent", false)
T.findRemorse = function(o) {
  for (var i = 0; i < o.children.length; i++) { var c = o.children[i]; if (c.cancelNext !== undefined) return c; var r = T.findRemorse(c); if (r) return r }
  return null
}
T.findRemorse(T.dash).cancelNext = true
T.es2.reviewKeys = true
T.es2.accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
T.box3 = T.onHost("box3.lan")
expect(T.box3.length === 3 && T.box3.some(function(s) { return s.type === "qbittorrent" }) && T.onHost("box2.lan").length === 0
       && T.dash.pendingServer === null, "edit server: removal cancelled, kept with the new address")
expect(top().step === "1 of 3" && top().service.id === T.box3[0].id, "edit server: going through the keys: " + top().step)
top().reject(); pageStack.pop()
T.box3.forEach(function(s) { Services.remove(s.id) })
---
// Other web pages: any number per server, each its name and port; edited and removed one by one
T.wp = T.dash.openAddServer()
---
T.wp.addressText = "pi.lan"
T.wp.pick("homeassistant", true)
T.wp.addWebPage(); T.wp.addWebPage()
---
expect(T.wp.webPages.length === 2 && T.wp.webPages[0].port === "8080" && T.wp.webPages[1].port === "8081",
       "web pages: two rows, free ports: " + JSON.stringify(T.wp.webPages))
T.wp.setWebPage(0, "name", "Pi-hole"); T.wp.setWebPage(0, "port", "8081")
---
expect(T.wp.clash.indexOf("Pi-hole") >= 0 && !T.wp.canAccept, "web pages: same port twice is blocked: " + T.wp.clash)
T.wp.setWebPage(0, "port", "80"); T.wp.setWebPage(1, "name", "Grafana")
---
expect(T.wp.canAccept && T.wp.collect().length === 3, "web pages: ready")
T.wp.accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
T.pi = T.onHost("pi.lan")
T.piName = function(n) { return T.pi.filter(function(s) { return s.name === n })[0] }
expect(T.pi.length === 3 && T.piName("Pi-hole").type === "web" && T.piName("Pi-hole").url === "http://pi.lan:80"
       && T.piName("Grafana").url === "http://pi.lan:8081", "web pages saved: " + T.pi.map(function(s) { return s.name + "=" + s.url }).join(", "))
while (top() !== T.dash) { top().reject(); pageStack.pop() }
---
T.we = T.dash.openEditServer("pi.lan")
---
expect(T.we.webPages.length === 2 && T.we.webPages.some(function(w) { return w.name === "Grafana" && w.port === "8081" && w.id }),
       "web pages: edit fills them in: " + JSON.stringify(T.we.webPages))
T.gi = T.we.webPages.map(function(w) { return w.name }).indexOf("Grafana")
T.we.setWebPage(T.gi, "name", "Grafana 2"); T.we.setWebPage(T.gi, "port", "3000")
T.we.removeWebPage(1 - T.gi)
T.we.addWebPage(); T.we.setWebPage(1, "name", "Uptime")
---
expect(T.we.removing.length === 1 && T.we.removing[0].name === "Pi-hole", "web pages: the removed one is listed")
T.findRemorse(T.dash).cancelNext = false
T.we.accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
void 0
---
T.pi = T.onHost("pi.lan")
expect(T.pi.length === 3 && !T.piName("Pi-hole") && T.piName("Grafana 2").url === "http://pi.lan:3000"
       && T.piName("Uptime") && T.piName("Uptime").type === "web",
       "web pages edited: " + T.pi.map(function(s) { return s.name + "=" + s.url }).join(", "))
while (top() !== T.dash) { top().reject(); pageStack.pop() }
T.pi.forEach(function(s) { Services.remove(s.id) })
---
expect(Services.services.length === T.n, "test servers removed")
// Hide a service from the overview: off the overview, listed in Settings, shown again from there
T.hid = Services.save({ type: "radarr", name: "Hidden Radarr", url: "http://127.0.0.1:8765", apiKey: "k1", hidden: true })
T.dash.rebuild()
---
expect(!T.dash.svcRow(T.hid) && Services.get(T.hid).hidden === true, "hidden service: not on the overview")
T.set = pageStack.push("$P/SettingsPage.qml")
---
expect(T.set.hiddenServices.length === 1 && T.set.hiddenServices[0].id === T.hid, "hidden service: listed in Settings")
pageStack.pop()
T.hsd = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.hid) })
---
expect(T.hsd.collect().hidden === true, "hidden service: the dialog keeps it hidden")
pageStack.pop()
T.hs = Services.get(T.hid); T.hs.hidden = false; Services.save(T.hs)
T.dash.rebuild()
---
expect(T.dash.svcRow(T.hid) !== null, "hidden service: shown again")
Services.remove(T.hid)
---
// Copy log: secrets scrubbed, a header with the version and kinds of services
expect(Log.scrub("GET http://u:pw@nas:8080/api?apikey=abc123&mode=queue X-Api-Key: abcdef password=hunter2 {\"apiKey\":\"k9\"}")
       === "GET http://***@nas:8080/api?… X-Api-Key: ***", "log: secrets scrubbed: " + Log.scrub("GET http://u:pw@nas:8080/api?apikey=abc123&mode=queue X-Api-Key: abcdef password=hunter2 {\"apiKey\":\"k9\"}"))
expect(Log.scrub("login password=hunter2, token: xyz {\"apiKey\":\"k9\"}") === "login password=***, token: *** {\"apiKey\":\"***\"}",
       "log: pairs scrubbed: " + Log.scrub("login password=hunter2, token: xyz {\"apiKey\":\"k9\"}"))
console.log("Soarr: test line for the log")
T.ab = pageStack.push("$P/AboutPage.qml")
---
T.lt = T.ab.logText()
expect(T.lt.indexOf("Soarr ") === 0 && T.lt.indexOf("sonarr") > 0 && T.lt.indexOf("test line for the log") > 0, "log: header and lines")
T.ab.copyLog()
T.clip = Qt.createQmlObject("import QtQuick 2.0; import Sailfish.Silica 1.0; QtObject { function get() { return Clipboard.text } }", app)
expect(T.clip.get().indexOf("Soarr ") === 0 && T.clip.get().indexOf("test line for the log") > 0, "log: copied")
pageStack.pop()
T.sd = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.son.id) })
---
expect(T.sd.typeKey === "sonarr" && T.sd.usesApiKey && !T.sd.typePicker.enabled && T.sd.typePicker.value === "sonarr",
       "edit: type fixed to sonarr")
// Outside address: offered for every URL; saved with the service
T.sd.urlText = "http://nas.local:8989"
T.sd.outsideText = " nas.internal "
---
expect(T.sd.collect().outside === "nas.internal", "outside address for a .local URL")
T.sd.urlText = "http://192.168.1.250:8989"
---
expect(T.sd.collect().outside === "nas.internal", "outside address for an IP URL too")
T.tmp = T.sd.collect(); T.tmp.id = ""; T.tmp.url = "http://nas.local:8989"; T.tmp.outside = "nas.internal/"
T.tmpId = Services.save(T.tmp)
expect(Services.get(T.tmpId).outside === "nas.internal", "outside address saved (trailing / dropped)")
Services.remove(T.tmpId)
pageStack.pop()
---
// Cover: posters of the latest imports across Sonarr + Radarr, newest first
T.cover = Qt.createComponent("$P/../cover/CoverPage.qml").createObject(app)
T.cover.status = 2   // Cover.Active
---
expect(T.cover.posters.map(function(p) { return p.title }).join(",") === "The Expanse,Dune,Andor",
       "cover posters: " + T.cover.posters.map(function(p) { return p.title }).join(","))
expect(T.cover.tiles.join(",") === "0,1,2", "cover tiles: " + T.cover.tiles.join(","))
T.cover.posters = [1,2,3,4,5,6].map(function(i) { return { key: "k" + i, title: "t" + i, poster: "" } })
T.cover.tiles = [0, 1, 2, 3]; T.cover.nextPoster = 4
T.cover.rotate(); T.cover.rotate(); T.cover.rotate()
T.ct = T.cover.tiles.slice(0).sort()
expect(T.ct.length === 4 && T.ct[0] !== T.ct[1] && T.ct[1] !== T.ct[2] && T.ct[2] !== T.ct[3] && T.cover.tiles.join(",") !== "0,1,2,3",
       "cover rotates without duplicates: " + T.cover.tiles.join(","))
T.cover.destroy()
---
// Sonarr: the Dashboard opens the library; the overview is attached to its right
T.list = pageStack.push("$P/arr/MediaListPage.qml", { service: T.son })
T.list.status = 2   // PageStatus.Active: attaches the overview
---
expect(T.list.all.length === 2 && T.list.shown.length === 2, "library loaded")
expect(T.list.canNavigateForward && T.list.overview, "overview attached")
T.home = T.list.overview
expect(T.home.version === "Sonarr 4.0.9", "home version: " + T.home.version)
expect(T.home.health.length === 1, "home health")
expect(T.home.queueCount === 3 && T.list.queueCount === 3, "queue count on overview and library: " + T.list.queueCount)
T.list.filter = "missing"
expect(T.list.shown.length === 1 && T.list.shown[0].title === "The Expanse", "filter missing")
T.list.filter = "all"; T.list.sort = "next"
expect(T.list.shown[0].title === "Andor", "sort next airing")
T.view = null; for (var i = 0; i < T.list.children.length; i++) if (T.list.children[i].cellWidth !== undefined) T.view = T.list.children[i]
T.model0 = T.view.model
T.list.search = "exp"
expect(T.list.shown.length === 1 && T.view.count === 1, "search")
// Qt 5.6 rebuilds a view's header (and its SearchField) when the model is replaced
expect(T.view.model === T.model0, "search keeps the view model (keyboard stays open)")
T.list.search = ""; T.list.sort = "title"
expect(T.list.gallery && T.list.columns === 3, "gallery by default, 3 columns")
expect(T.list.subtitle(T.list.shown[0]).indexOf("Next:") > 0, "subtitle next airing: " + T.list.subtitle(T.list.shown[0]))
T.picker = T.list.openPicker("show")
---
expect(top() === T.picker && T.picker.keys.length === 7 && T.picker.current === "all", "filter picker page")
T.picker.current = "x"; T.picker.picked("missing"); pageStack.pop()
---
expect(top() === T.list && T.list.filter === "missing" && T.list.shown.length === 1, "picked a filter")
T.list.filter = "all"
T.picker = T.list.openPicker("sort")
---
expect(T.picker.current === "title" && T.picker.labels["next"] === "Next airing", "sort picker page")
pageStack.pop()
T.list.setGallery(false)
---
expect(!T.list.gallery && Services.setting("arrLibraryView") === "list", "list view remembered")
T.list.setGallery(true)
T.list.openItem(T.list.shown[1])
---
T.series = top()
expect(T.series.item.title === "The Expanse", "series detail")
expect(T.series.seasons.length === 2 && T.series.seasons[0].seasonNumber === 1, "seasons: specials last")
T.series.toggleMonitored()
---
expect(T.series.item.monitored === false, "series unmonitored")
expect(T.list.all.filter(function(s) { return s.id === 1 })[0].monitored === false, "list got the update")
T.series.setSeasonMonitored(1, false)
---
expect(T.series.item.seasons.filter(function(s) { return s.seasonNumber === 1 })[0].monitored === false, "season unmonitored")
T.season = pageStack.push("$P/arr/SeasonPage.qml", { service: T.son, series: T.series.item, seasonNumber: 1, detailPage: T.series })
---
expect(T.season.episodes.length === 3 && T.season.episodes[0].episodeNumber === 1, "season episodes")
T.season.setMonitored([101], false)
---
expect(!T.season.episodes[0].monitored && T.series.needsReload, "episode unmonitored, detail marked")
T.rel = pageStack.push("$P/arr/ReleasesPage.qml", { service: T.son, query: { episodeId: 103 }, title: "x", media: T.series.item })
---
expect(T.rel.releases.length === 2 && T.rel.releases[0].approved, "releases, approved first")
expect(T.rel.details(T.rel.releases[1]).indexOf("375 d") > 0, "release details: " + T.rel.details(T.rel.releases[1]))
// Server size limits (mock: WEBDL-1080p 20, HDTV-720p 30 MiB/min; 45 min episode)
expect(T.rel.details(T.rel.releases[0]).indexOf("server max 900.0 MB") > 0 && T.rel.overLimit(T.rel.releases[0]), "limit shown, over: " + T.rel.details(T.rel.releases[0]))
expect(T.rel.details(T.rel.releases[1]).indexOf("max") < 0, "limit hidden when under it and the switch is off: " + T.rel.details(T.rel.releases[1]))
T.rel.setUseLimits(true)
expect(T.rel.details(T.rel.releases[0]).indexOf("server max 1.32 GB") > 0, "limit shown with the switch on: " + T.rel.details(T.rel.releases[0]))
expect(T.rel.releases.length === 1 && T.rel.releases[0].guid === "g2" && Services.setting("releases.sonarr.limits") === "1",
       "within quality settings, remembered")
T.rel.setMaxGb(0.5)
expect(T.rel.releases.length === 1 && T.rel.releases[0].guid === "g2", "slider ignored while the server limit is on")
T.rel.setUseLimits(false); T.rel.setMaxGb(1)
expect(T.rel.releases.length === 1 && T.rel.releases[0].guid === "g2", "max size filter")
T.rel.setMaxGb(0.5)
expect(T.rel.releases.length === 0 && Number(Services.setting("releases.sonarr.maxGb")) === 0.5, "fractional max size, remembered")
T.rel.setMaxGb(0); T.rel.approved = "approved"
expect(T.rel.releases.length === 1 && T.rel.releases[0].guid === "g1", "approved only")
T.rel.approved = "all"; T.rel.protocol = "torrent"
expect(T.rel.releases.length === 1 && T.rel.releases[0].guid === "g2", "torrent only")
T.rel.protocol = "all"; T.rel.setSort("size")
expect(T.rel.releases[0].guid === "g2" && Services.setting("releases.sonarr.sort") === "size", "sort by size, remembered")
T.rel.setSort("preferred")
T.rel.grab(T.rel.releases[0])
---
expect(T.rel.grabbed["g1"] === true, "grabbed")
pageStack.pop(); pageStack.pop()
T.series.status = 2   // PageStatus.Active: reloads the counts it was told changed
---
// Edit: options dialog → page saves (PUT), detail + shared library updated
T.series.askEdit()
---
T.ed = top()
expect(T.ed.editing && T.ed.profileId === "1" && T.ed.rootPath === T.ed.originalRoot && T.ed.rootPath !== "" && !T.ed.rootChanged, "edit dialog prefilled: " + T.ed.profileId + " " + T.ed.rootPath)
T.ed.seriesType = "anime"; T.ed.monitored = true
T.ed.accept()
pageStack.pop()     // the real Dialog closes itself
---
expect(T.series.item.seriesType === "anime" && T.series.item.monitored === true, "series saved")
expect(app.store.library(T.son.id).items.filter(function(s) { return s.id === 1 })[0].seriesType === "anime", "edit reached the shared library")
---
// Delete the series from its page: dialog → page does the call → back to the list
T.series.askDelete()
---
T.del = top()
T.del.deleteFiles = true
T.del.accept()
pageStack.pop()     // the real Dialog closes itself
---
expect(top() === T.list, "back on the list after delete")
expect(T.list.all.length === 1, "removed from the list")
expect(app.store.library(T.son.id).items.length === 1, "removed from the shared library")
expect(pageStack.navigateForward() === T.home && top() === T.home, "swipe to the overview")
---
// Queue, wanted, history, add
T.home.open("QueuePage.qml")
---
T.q = top()
expect(T.q.records.length === 1 && T.q.statusLine(T.q.records[0]).indexOf("1d 2h") >= 0, "queue: " + T.q.statusLine(T.q.records[0]))
expect(T.q.messages(T.q.records[0]) === "Not enough seeders", "queue messages")
T.qview = null; for (var i = 0; i < T.q.children.length; i++) if (T.q.children[i].highlightRangeMode !== undefined) T.qview = T.q.children[i]
T.qview.currentIndex = 0
T.qrow = T.qview.currentItem
T.q.load()
---
// a refresh must keep the row (a remorse countdown or open menu lives in it)
expect(T.qview.currentItem === T.qrow && T.qrow.rec.id === 21, "queue row survives a refresh")
// Remove via the long-press menu like a user: the menu is destroyed before the countdown ends
T.qrow.openMenu()
T.clickMenu(T.qrow, "Remove and blocklist")
---
expect(T.q.records.length === 0, "queue item removed")
// Shared state: every screen shows the new count without a manual refresh
expect(T.home.queueCount === 2 && T.list.queueCount === 2, "queue count follows on overview and library: " + T.home.queueCount)
expect(T.dash.svcSummary(0).indexOf("2 in queue") === 0, "Dashboard row follows: " + T.dash.svcSummary(0))
pageStack.pop()
T.home.open("WantedPage.qml")
---
T.w = top()
expect(T.w.records.length === 1 && !T.w.more, "wanted")
expect(T.w.subtitle(T.w.records[0]).indexOf("S01E03") === 0, "wanted subtitle")
T.w.reload()
---
expect(T.w.records.length === 1, "wanted reload")
pageStack.pop()
T.home.open("HistoryPage.qml")
---
T.h = top()
expect(T.h.records.length === 2 && T.h.title(T.h.records[0]) === "The Expanse S01E02", "history")
pageStack.pop()
T.home.open("CalendarPage.qml", { services: [T.home.service] })
---
T.cal = top()
expect(T.cal.rows.map(function(r) { return r.id }).join(",") === "203,202", "sonarr calendar: yesterday..4 weeks: "
       + T.cal.rows.map(function(r) { return r.id }).join(","))
expect(T.cal.dayLabel(T.cal.rows[0].day) === "Yesterday" && T.cal.stateText(T.cal.rows[0]) === "Downloaded"
       && T.cal.rows[1].subtitle === "S01E02 · Upcoming", "calendar rows: " + T.cal.rows[1].subtitle)
T.cal.loadMore()
---
expect(T.cal.rows.length === 3 && T.cal.rows[2].id === 204, "calendar: 4 more weeks")
T.cal.detail(T.cal.rows[1])
---
expect(top().item && top().item.id === 2 && top().item.title === "Andor", "calendar opens the series")
pageStack.pop(); pageStack.pop()
T.home.open("AddMediaPage.qml")
---
T.add = top()
T.add.search("severance")
---
expect(T.add.results.length === 2, "lookup results")
T.add.open(T.add.results[1], 1)
---
T.dlg = top()
expect(T.dlg.canAccept, "add dialog ready")
T.p = T.dlg.payload()
expect(T.p.qualityProfileId === 1 && T.p.rootFolderPath === "/data/media" && T.p.addOptions.monitor === "all"
       && T.p.languageProfileId === 1, "add payload")
T.dlg.accept()
pageStack.pop()
---
expect(T.add.results[1].id === 99, "added: result marked in library")
T.add.open(T.add.results[0])
---
expect(top().item && top().item.id === 1, "existing result opens its detail page")
pageStack.pop(); pageStack.pop(); pageStack.pop()
expect(top() === T.list, "back on the library")
pageStack.pop()   // library + its attached overview
---
// Reopening the library: the shared list shows at once (no spinner, no second download)
T.list2 = pageStack.push("$P/arr/MediaListPage.qml", { service: T.son })
expect(T.list2.all.length === 3 && T.list2.shown.length === 3, "library reopens instantly from the store (Andor + added Severance + The Expanse re-put by its detail page): " + T.list2.all.length + "/" + T.list2.shown.length)
pageStack.pop()
---
// Radarr
T.rlist = pageStack.push("$P/arr/MediaListPage.qml", { service: T.rad })
T.rlist.status = 2
---
T.rhome = T.rlist.overview
expect(T.rlist.all.length === 3, "movies loaded")
T.rlist.filter = "missing"
expect(T.rlist.shown.length === 1 && T.rlist.shown[0].title === "Arrival", "movies missing")
T.rlist.filter = "all"
T.rlist.openItem(T.rlist.all.filter(function(m) { return m.id === 1 })[0])
---
T.movie = top()
expect(T.movie.statusText() === "Downloaded" && T.movie.file && T.movie.rating() === "", "movie detail")
T.movie.toggleMonitored()
---
expect(T.movie.item.monitored === false, "movie unmonitored")
T.movie.askEdit()
---
T.ed = top()
T.ed.availability = "announced"
T.ed.accept()
pageStack.pop()
---
expect(T.movie.item.minimumAvailability === "announced", "movie saved: " + T.movie.item.minimumAvailability)
pageStack.pop()
pageStack.navigateForward()
T.rhome.open("WantedPage.qml")
---
expect(top().records.length === 1 && top().title(top().records[0]) === "Arrival", "radarr wanted")
pageStack.pop()
T.rhome.open("QueuePage.qml")
---
expect(top().records.length === 1 && Math.abs(top().progress(top().records[0]) - 0.75) < 0.01, "radarr queue")
pageStack.pop()
T.rhome.open("HistoryPage.qml")
---
expect(top().records.length === 1 && top().title(top().records[0]) === "Arrival", "radarr history")
pageStack.pop()
T.rhome.open("AddMediaPage.qml")
---
top().search("blade")
---
top().open(top().results[1], 1)
---
T.rp = top().payload()
expect(T.rp.minimumAvailability === "released" && T.rp.addOptions.searchForMovie === true && T.rp.monitored === true, "radarr add payload")
pageStack.pop(); pageStack.pop()
---
// Calendar of every Sonarr + Radarr (Dashboard pull-down): merged by day; a movie per release date
T.cal = pageStack.push("$P/arr/CalendarPage.qml")
---
T.ids = function() { return T.cal.rows.map(function(r) { return r.kind[0] + r.id + (r.kind === "movie" ? r.subtitle.split(" ")[0] : "") }).join(",") }
expect(T.ids() === "e203,m3In,e202,m3Digital", "merged calendar: " + T.ids())
T.cal.loadMore()
---
expect(T.ids() === "e203,m3In,e202,m3Digital,m3Disc,e204", "merged calendar, 4 more weeks: " + T.ids())
T.cal.detail(T.cal.rows[1])
---
expect(top().item && top().item.id === 3, "calendar opens the movie")
pageStack.pop(); pageStack.pop()
---
// About: author, project page, TMDB credit
T.about = pageStack.push("$P/AboutPage.qml")
---
expect(T.about.projectUrl === "https://github.com/DaDosDude/Soarr", "about page")
pageStack.pop()
---
// First start: welcome dialog sets online discovery and is not shown again
T.wel = pageStack.push("$P/WelcomeDialog.qml")
---
T.wel.online = true
T.wel.webUiInApp = true; T.wel.webUiLogins = true
T.wel.accept()
expect(Services.onlineDiscover && Services.setupDone && app.goDiscover === app.discoverOn,
       "welcome: online discovery on, setup done; Discover next only if there is one")
expect(Services.setting("webUiIn", "") === "app" && String(Services.setting("webUiLogins", false)) === "true",
       "welcome: web interfaces inside Soarr, logins kept")
Services.setSetting("webUiIn", "browser"); Services.setSetting("webUiLogins", false)
expect(!app.goAddServer, "welcome: services there, no Add server after it")
app.goAddServer = true
T.dash.goOn()
expect(!app.goAddServer && top() !== undefined, "welcome: Add server flag cleared when there are services")
app.goDiscover = false
pageStack.pop()
Services.onlineDiscover = false
T.wlid = Services.save({ type: "lidarr", name: "Lidarr", url: "http://127.0.0.1:8765", apiKey: "k1" })
T.wel2 = pageStack.push("$P/WelcomeDialog.qml")
---
T.wel2.music = true
// The genre / publisher pickers under their switches: what is picked there is saved (MusicGenresPage saves at once)
T.wgp = pageStack.push("$P/arr/MusicGenresPage.qml", { picked: [], genreList: [["Marvel", "Marvel"], ["Image", "Image"]], settingKey: "comicPublishers", title: "Publishers" })
---
T.wgp.toggle("Marvel")
expect(Services.setting("comicPublishers", "") === '["Marvel"]', "welcome: a publisher picked and saved")
pageStack.pop()
Services.setSetting("comicPublishers", "[]")
---
expect(top() === T.wel2 && T.wel2.publishers !== undefined && T.wel2.musicGenres !== undefined && T.wel2.bookGenres !== undefined,
       "welcome: genre and publisher pickers there")
T.wel2.accept()
expect(Services.onlineMusic && !Services.onlineDiscover && app.goDiscover, "welcome: music on with a Lidarr: Discover next")
app.goDiscover = false
pageStack.pop()
Services.onlineMusic = false
Services.remove(T.wlid)
---
// Settings: start page and TMDB key (stored encrypted)
T.set = pageStack.push("$P/SettingsPage.qml")
---
expect(T.set.startKeys.indexOf("service:" + T.son.id) >= 0 && T.set.startLabels.calendar === "Calendar", "start page choices")
Services.startPage = "calendar"
pageStack.pop()
app.openStart()
---
expect(top().weeks === 4, "start page: calendar opens on start")
pageStack.pop()
Services.startPage = "service:" + T.rad.id
app.openStart()
---
expect(top().service && top().service.id === T.rad.id && top().gallery !== undefined, "start page: a service")
pageStack.pop()
Services.startPage = "dashboard"
T.set = pageStack.push("$P/SettingsPage.qml")
---
Services.onlineDiscover = true
T.set.tmdbKeyText = "tk"
T.set.saveKey()
expect(Services.hasTmdbKey && String(Services.setting("tmdbKey")).indexOf("v1:") === 0 && T.set.tmdbKeyText === "",
       "TMDB key saved encrypted: " + String(Services.setting("tmdbKey")).substring(0, 3))
pageStack.pop()
---
// Discover: only when on; then attached to the right of the overview (swipe), rows of TMDB lists
pageStack.pop(T.dash)
Services.onlineDiscover = false
T.dash.status = 0; T.dash.status = 2
---
expect(T.dash.attached === "downloads" && T.dash.canNavigateForward && !T.dash.discoverOn, "discover off: Downloads attached instead")
Services.onlineDiscover = true
Services.setTmdbKey("tk")
---
expect(Services.startPage === "discover", "discover on: it becomes the start page")
expect(T.dash.canNavigateForward, "discover attached to the overview")
Services.setSetting("discoverKind", "movies")
pageStack.navigateForward()
---
T.disc = top()
T.titles = function(i) { return T.disc.row(i).items.map(function(x) { return x.title + (x.inLibrary ? "*" : "") }).join(",") }
expect(T.disc.discoverOn && T.disc.row(0).title === "Trending" && T.disc.row(1).title === "Coming soon"
       && T.disc.row(2).title === "Top rated", "three rows")
expect(T.titles(0) === "Dune*,Blade Runner" && T.titles(1) === "Soon Film" && T.titles(2) === "Blade Runner",
       "movie rows, owned marked: " + T.titles(0) + " | " + T.titles(1) + " | " + T.titles(2))
expect(T.disc.row(1).soonText(T.disc.row(1).items[0]).indexOf("2099") >= 0, "coming soon shows its date")
expect(T.disc.recentRow() && T.disc.recentRow().visible && T.disc.recentRow().items.length >= 1
       && T.disc.recentRow().items[0].badge !== "", "recently downloaded row: " + (T.disc.recentRow() ? T.disc.recentRow().items.map(function(x) { return x.title }).join(",") : "none"))
T.disc.open(T.disc.recentRow().items[0])
---
expect(top().item && top().item.id > 0 && top() !== T.disc, "recently downloaded opens the library page: " + (top().item ? top().item.title : ""))
pageStack.pop()
---
// Refresh: every row anew (also "Recently downloaded")
T.disc.row(0).items = []
T.disc.recentRow().items = []
T.disc.refresh()
---
void 0
---
expect(T.disc.row(0).items.length === 2 && T.disc.recentRow().items.length >= 1, "discover: refresh reloads the rows")
T.disc.syncDownloads()
expect(T.disc.hasDownloaders && T.disc.canNavigateForward, "Downloads attached after Discover")
// A tap: the detail page (summary, trailers, cast), add from there
T.det = T.disc.open(T.disc.row(0).items[1])
---
expect(T.det.details && T.det.details.overview === "Long summary." && T.det.details.trailers.length === 3
       && T.det.details.cast.length === 2 && !T.det.libraryItem && T.det.facts() === "1982 · 117 min",
       "movie detail page: " + T.det.facts())
T.rt = function(d) { return d.ratingList().map(function(r) { return r.source + " " + r.text }).join(", ") }
T.ln = function(d) { return d.linkList().map(function(l) { return l.name + "=" + l.url }).join(" ") }
expect(T.rt(T.det) === "TMDB 7.9, IMDb 8.1, Rotten Tomatoes 89%, Metacritic 84", "movie ratings incl. Radarr's: " + T.rt(T.det))
expect(T.ln(T.det) === "IMDb=https://www.imdb.com/title/tt0083658/ TMDB=https://www.themoviedb.org/movie/78", "movie links: " + T.ln(T.det))
T.soon = T.det.details; T.c = {}; for (T.k in T.soon) T.c[T.k] = T.soon[T.k]; T.c.date = "2099-05-01"; T.det.details = T.c
expect(T.det.ratingList().length === 0, "not out yet: no ratings")
T.det.details = T.soon
T.person = T.det.openPerson(T.det.details.cast[0])
---
T.cr = function() { return T.person.shown.map(function(c) { return c.kind[0] + c.tmdbId + (c.inLibrary ? "*" : "") }).join(",") }
expect(T.person.person && T.person.person.name === "Harrison Ford" && T.cr() === "s83867*,m438631*,m78,m7000",
       "actor page: credits newest first, talk show left out, library marked: " + T.cr())
T.person.filter = "series"
expect(T.cr() === "s83867*", "actor page: series only")
T.person.filter = "all"
T.det2 = T.person.open(T.person.shown[2])
---
expect(T.det2.kind === "movies" && T.det2.tmdbId === 78 && T.det2.details && T.det2.details.title === "Blade Runner",
       "a credit opens its detail page")
pageStack.pop(); pageStack.pop()
---
T.det.startAdd()
---
expect(top().payload !== undefined && top().payload().tmdbId === 78, "add dialog for a TMDB movie via Radarr lookup")
top().accept()
pageStack.pop()
---
expect(!!T.det.libraryItem, "detail page: in the library after adding")
pageStack.pop()
---
expect(T.titles(0) === "Dune*,Blade Runner*" && T.titles(2) === "Blade Runner*", "added: marked in every row: " + T.titles(0))
T.det = T.disc.open(T.disc.row(0).items[0])
---
expect(T.det.libraryItem && T.det.libraryItem.id === 1, "a title in the library: its detail page knows the library copy")
T.det.openLibrary()
---
expect(top().item && top().item.id === 1, "and opens its library page")
pageStack.pop(); pageStack.pop()
T.disc.setKind("series")
---
expect(T.titles(0) === "Andor*,Breaking Bad" && T.disc.row(0).more && T.titles(1) === "Soon Show",
       "one tap to series: " + T.titles(0))
T.disc.row(0).loadMore()
---
expect(T.titles(0) === "Andor*,Breaking Bad,Game of Thrones", "row loads the next page, no doubles: " + T.titles(0))
T.det = T.disc.open(T.disc.row(0).items[1])
---
expect(T.det.details && T.det.details.makers.join() === "Vince Gilligan" && T.det.facts() === "2008 · 5 seasons",
       "series detail page: " + T.det.facts())
expect(T.rt(T.det) === "TMDB 7.9, Sonarr 9.5" && T.ln(T.det) === "IMDb=https://www.imdb.com/title/tt0903747/ "
       + "TMDB=https://www.themoviedb.org/tv/1396 TVDB=https://thetvdb.com/dereferrer/series/81189", "series ratings + links: " + T.rt(T.det) + " | " + T.ln(T.det))
T.det.startAdd()
---
expect(top().payload !== undefined && top().payload().tvdbId === 81189, "add dialog for a TMDB series via Sonarr lookup")
pageStack.pop()
pageStack.pop()
---
// Search: any title through the user's own Sonarr/Radarr lookup; results replace the rows
T.disc.searchText = "sev"
T.disc.search()
---
T.st = function() { return T.disc.results.map(function(x) { return x.title + (x.inLibrary ? "*" : "") + (x.tmdbId ? "" : "#") }).join(",") }
expect(T.disc.searchOn && !T.disc.row(0).visible && T.st() === "The Expanse*#,Severance#", "series search via Sonarr: " + T.st())
T.disc.open(T.disc.results[1])
---
expect(top().payload !== undefined && top().payload().tvdbId === 371980, "result without TMDB id: add dialog straight away")
top().accept()
pageStack.pop()
---
expect(T.st() === "The Expanse*#,Severance*#", "added from the search: marked: " + T.st())
T.disc.setKind("movies")
---
expect(T.st() === "Dune*,Blade Runner*", "Movies tap searches again, via Radarr: " + T.st())
T.det = T.disc.open(T.disc.results[1])
---
expect(T.det.tmdbId === 78 && T.det.kind === "movies", "result with TMDB id: the detail page")
pageStack.pop()
T.disc.searchText = ""
T.disc.search()
T.disc.setKind("series")
---
expect(!T.disc.searchOn && T.disc.results.length === 0 && T.disc.row(0).visible, "search cleared: rows back")
T.srvPage = T.disc.openServer()
---
expect(T.srvPage.service && T.srvPage.service.type === (T.disc.movies ? "radarr" : "sonarr"), "Discover pull-down: Go to Radarr/Sonarr")
pageStack.pop()
---
// Pull-down shortcuts: Discover → Calendar → Discover (via the overview) → Services
app.openCalendar()
---
expect(top().addDays !== undefined, "Discover pull-down: Calendar")
app.openDiscover()
---
T.dash.status = 0; T.dash.status = 2
---
expect(top() === T.disc, "Calendar pull-down: Discover (back over the overview)")
app.goServices()
---
expect(top() === T.dash, "Discover pull-down: Services")
pageStack.navigateForward()
---
pageStack.pop()     // back to the overview (swipe left-to-right)
T.dash.status = 0; T.dash.status = 2
---
expect(top() === T.dash && T.dash.canNavigateForward, "back on the overview, Discover still to the right")
Services.onlineDiscover = false
---
expect(T.dash.attached === "downloads" && Services.startPage === "dashboard", "discover off: Downloads attached again, start page back")
Services.setTmdbKey("")
Services.setSetting("discoverKind", "movies")
// Radarr library + overview open again, as the steps below expect
T.rlist = pageStack.push("$P/arr/MediaListPage.qml", { service: T.rad })
T.rlist.status = 2
---
T.rhome = T.rlist.overview
pageStack.navigateForward()
---
// --- NZBGet (phase 3)
T.view = function(pg) { for (var i = 0; i < pg.children.length; i++) if (pg.children[i].highlightRangeMode !== undefined) return pg.children[i] }
T.nzb = Services.services.filter(function(s) { return s.type === "nzbget" })[0]
T.ng = pageStack.push("$P/download/NzbgetPage.qml", { service: T.nzb })
---
expect(T.ng.groups.length === 3 && T.ng.srv && !T.ng.srv.DownloadPaused, "nzbget queue: " + T.ng.groups.length)
expect(T.ng.eta[11] > 0 && T.ng.eta[12] > T.ng.eta[11] && T.ng.eta[13] === undefined, "nzbget eta in queue order, paused item none")
T.ng.pause(12)
---
expect(T.ng.byId[12].Status === "PAUSED", "nzbget item paused")
T.ng.resume(12); T.ng.moveTop(13)
---
expect(T.ng.byId[12].Status === "QUEUED" && T.ng.groups[0].NZBID === 13, "nzbget resumed, moved to top")
T.ng.pauseAll()
---
expect(T.ng.srv.DownloadPaused && Object.keys(T.ng.eta).length === 0, "nzbget all paused")
T.ng.resumeAll()
T.ng.openLimits()
---
expect(top().title === "Speed limit" && top().keys.indexOf("1048576") >= 0, "speed limit options")
top().picked("1048576"); pageStack.pop()
---
expect(top() === T.ng && T.ng.srv.DownloadLimit === 1048576 && !T.ng.srv.DownloadPaused, "nzbget speed limit, resumed")
// Delete through the row menu like a user; a refresh during the countdown must not cancel it
T.ngv = T.view(T.ng); T.ngv.currentIndex = 1
T.ngrow = T.ngv.currentItem
expect(T.ngrow.g.NZBID === 11, "nzbget row 2 is item 11")
T.ngrow.openMenu()
T.clickMenu(T.ngrow, "Delete")
T.ng.load()
---
expect(!T.ng.byId[11] && T.ng.groups.length === 2, "nzbget item deleted")
T.ngh = pageStack.push("$P/download/NzbgetHistoryPage.qml", { service: T.nzb })
---
expect(T.ngh.items.length === 2 && T.ngh.items[1].NZBID === 8, "nzbget history")
T.ngh.redownload(8)
---
expect(T.ngh.items.length === 1 && T.ngh.items[0].NZBID === 9, "redownload leaves the history")
T.ngh.remove(9)
---
expect(T.ngh.items.length === 0, "deleted from history")
pageStack.pop()
T.ng.reload()
---
expect(T.ng.byId[8] && T.ng.groups.length === 3, "redownloaded item back in the queue")
pageStack.pop()
---
// Delete a service through its row menu on the overview, like a user (the menu is gone when the countdown ends)
T.gone = Services.save({ type: "prowlarr", name: "Delete me", url: "http://127.0.0.1:1", apiKey: "x" })
pageStack.pop(T.dash)
---
T.dv = T.view(T.dash)
T.di = -1
for (T.k = 0; T.k < T.dv.count; T.k++) { T.dv.currentIndex = T.k; if (T.dv.currentItem.children.length && T.dash.svcSummary !== undefined && T.dv.model.get(T.k).sid === T.gone) T.di = T.k }
T.dv.currentIndex = T.di
T.dv.currentItem.openMenu()
T.its = T.dv.currentItem.menuItem.items
for (T.k = 0; T.k < T.its.length; T.k++) if (T.its[T.k].text === "Delete") T.its[T.k].clicked()
---
expect(T.di >= 0 && !Services.get(T.gone).id, "service deleted from its row menu")
T.rlist = pageStack.push("$P/arr/MediaListPage.qml", { service: T.rad })
T.rlist.status = 2
---
T.rhome = T.rlist.overview
pageStack.navigateForward()
---
// --- SABnzbd
T.sabs = Services.services.filter(function(s) { return s.type === "sabnzbd" })[0]
T.sp = pageStack.push("$P/download/SabnzbdPage.qml", { service: T.sabs })
---
expect(T.sp.slots.length === 3 && T.sp.srv && !T.sp.srv.paused, "sab queue: " + T.sp.slots.length)
T.sp.pause("SABnzbd_nzo_b")
---
expect(T.sp.byId["SABnzbd_nzo_b"].status === "Paused", "sab item paused")
T.sp.resume("SABnzbd_nzo_b"); T.sp.moveTop("SABnzbd_nzo_c")
---
expect(T.sp.byId["SABnzbd_nzo_b"].status === "Queued" && T.sp.slots[0].nzo_id === "SABnzbd_nzo_c", "sab resumed, moved to top")
T.sp.pauseAll()
---
expect(T.sp.srv.paused, "sab all paused")
T.sp.resumeAll()
T.sp.openLimits()
---
top().picked("1048576"); pageStack.pop()
---
expect(top() === T.sp && Number(T.sp.srv.speedlimit_abs) === 1048576 && !T.sp.srv.paused, "sab speed limit, resumed")
T.spv = T.view(T.sp); T.spv.currentIndex = 1
T.sprow = T.spv.currentItem
expect(T.sprow.g.nzo_id === "SABnzbd_nzo_a", "sab row 2 is item a")
T.sprow.openMenu()
T.clickMenu(T.sprow, "Delete")
T.sp.load()
---
expect(!T.sp.byId["SABnzbd_nzo_a"] && T.sp.slots.length === 2, "sab item deleted")
T.sph = pageStack.push("$P/download/SabnzbdHistoryPage.qml", { service: T.sabs })
---
expect(T.sph.items.length === 2 && T.sph.items[1].fail_message.indexOf("Not on your") >= 0, "sab history with failure reason")
T.sph.retry("SABnzbd_nzo_h2")
---
expect(T.sph.items.length === 1, "retry leaves the history")
T.sph.remove("SABnzbd_nzo_h1")
---
expect(T.sph.items.length === 0, "sab deleted from history")
pageStack.pop()
T.sp.reload()
---
expect(T.sp.slots.length === 3, "retried item back in the queue")
pageStack.pop()
---
// --- qBittorrent 5 (phase 3)
T.qbs = Services.services.filter(function(s) { return s.type === "qbittorrent" })[0]
T.qp = pageStack.push("$P/download/TorrentPage.qml", { service: T.qbs })
---
expect(T.qp.all.length === 3 && T.qp.shown === 3 && T.qp.v5 && T.qp.transfer.dl_info_speed > 0, "qbit torrents, v5, transfer")
T.qp.setFilter("downloading")
expect(T.qp.shown === 1, "qbit filter downloading")
T.qp.setFilter("stopped")
expect(T.qp.shown === 1 && Services.setting("qbit.filter") === "stopped", "qbit filter stopped, remembered")
T.qp.setFilter("all")
T.qp.stop(["aaa"]); T.qp.start(["ccc"])
---
expect(T.qp.byHash.aaa.state === "stoppedDL" && T.qp.byHash.ccc.state === "stalledDL", "qbit stop/start via the v5 names")
T.qp.toggleAlt()
---
expect(T.qp.alt, "qbit alternative speed on")
T.qp.toggleAlt()
T.qp.openLimits()
---
top().picked("2097152"); pageStack.pop()
---
expect(!T.qp.alt && T.qp.transfer.dl_rate_limit === 2097152, "qbit alt speed off, limit 2 MB/s")
T.qprow = null; T.qpv = T.view(T.qp)
for (var i = 0; i < T.qp.shown; i++) { T.qpv.currentIndex = i; if (T.qpv.currentItem.t.hash === "bbb") T.qprow = T.qpv.currentItem }
T.qprow.openMenu()
T.clickMenu(T.qprow, "Delete with files")
T.qp.load()
---
expect(!T.qp.byHash.bbb && T.qp.all.length === 2, "qbit deleted with files")
Qt.createQmlObject("import QtQuick 2.0; import Sailfish.Silica 1.0; QtObject { Component.onCompleted: Clipboard.text = \"magnet:?xt=urn:btih:from-clipboard\" }", app)
T.ad = T.qp.openAdd()
---
expect(T.ad.input === "magnet:?xt=urn:btih:from-clipboard", "add dialog prefilled from the clipboard")
T.ad.input = "magnet:?xt=urn:btih:abc   magnet:?xt=urn:btih:def"
T.ad.accept()
pageStack.pop()
---
expect(T.ad.urls === "magnet:?xt=urn:btih:abc\nmagnet:?xt=urn:btih:def" && T.qp.all.length === 4, "qbit added two magnets: " + T.qp.all.length)
// A magnet link tapped in the browser while this page is open: its add dialog, prefilled (not the clipboard)
Links.open(["https://example.org/not-a-magnet", "magnet:?xt=urn:btih:tapped"])
---
expect(top().prefill === "magnet:?xt=urn:btih:tapped" && top().input === "magnet:?xt=urn:btih:tapped" && pageStack.previousPage(top()) === T.qp,
       "tapped magnet link opens the add dialog on this page")
Links.open(["magnet:?xt=urn:btih:second"])
---
expect(top().input === "magnet:?xt=urn:btih:tapped\nmagnet:?xt=urn:btih:second" && pageStack.previousPage(top()) === T.qp,
       "a second tapped link joins the open add dialog")
// Torrent files: one opened from the downloads (file:// becomes a path), one carried in a link from the
// Android helper; neither lands in the text field; the same file twice is added once
Links.open(["file:///home/u/Downloads/My%20Show.torrent", "/home/u/Downloads/not-a-torrent.txt",
            "magnet:?xt=urn:btih:9370&dn=Sample+File&x.soarr.torrent=ZDg6YW5ub3VuY2UxODpodHRwOi8vdC5leGFtcGxlL2E0OmluZm9kNjpsZW5ndGhpNWU0Om5hbWUxMTpTYW1wbGUgRmlsZTEyOnBpZWNlIGxlbmd0aGkxNjM4NGU2OnBpZWNlczIwOmFhYWFhYWFhYWFhYWFhYWFhYWFhZWU"])
Links.open(["/home/u/Downloads/My Show.torrent"])
---
expect(top().files.length === 2 && top().files[0].path === "/home/u/Downloads/My Show.torrent"
       && top().files[1].name === "Sample File.torrent" && top().input === "magnet:?xt=urn:btih:tapped\nmagnet:?xt=urn:btih:second",
       "torrent files join the add dialog: " + JSON.stringify(top().files.map(function(f) { return f.name })))
T.ad = top()
T.ad.files = [T.ad.files[1]]   // the path one doesn't exist here
T.ad.input = ""
T.ad.accept()
pageStack.pop()
T.qp.load()
---
expect(T.qp.all.filter(function(t) { return t.name === "Sample File.torrent" }).length === 1, "torrent file uploaded from the add dialog")
pageStack.pop()
---
// ... and from another page: a qBittorrent page opens underneath the dialog
expect(top() !== T.qp && !top().openAdd, "back on a page that isn't qBittorrent")
Links.open(["magnet:?xt=urn:btih:tapped2"])
---
expect(top().input === "magnet:?xt=urn:btih:tapped2" && pageStack.previousPage(top()).service.type === "qbittorrent",
       "tapped magnet link from another page")
expect(Links.takePending().length === 0, "link queue emptied")
pageStack.pop()
pageStack.pop()
---
// --- Transmission and Deluge: the same torrent page, through Torrent.js
T.trId = Services.save({ type: "transmission", name: "Transmission", url: "http://127.0.0.1:8765", username: "u", password: "p" })
T.dlId = Services.save({ type: "deluge", name: "Deluge", url: "http://127.0.0.1:8765", password: "deluge" })
T.tp = pageStack.push("$P/download/TorrentPage.qml", { service: Services.get(T.trId) })
---
void 0
---
expect(T.tp.all.length === 3 && T.tp.v5 && T.tp.hasAlt && T.tp.transfer && T.tp.transfer.dl_info_speed === 2000000,
       "transmission: torrents, Stop wording, alternative speed: " + T.tp.all.length + " " + T.tp.loadError)
T.tp.setFilter("errored")
expect(T.tp.shown === 1, "transmission: the errored torrent")
T.tp.setFilter("all")
T.tp.stop(["aaa111"])
---
void 0
---
expect(T.tp.byHash.aaa111.state === "stoppedDL", "transmission: stopped")
T.tp.toggleAlt()
---
void 0
---
expect(T.tp.alt, "transmission: alternative speed on")
pageStack.pop()
T.dp = pageStack.push("$P/download/TorrentPage.qml", { service: Services.get(T.dlId) })
---
void 0
---
void 0
---
expect(T.dp.all.length === 2 && !T.dp.v5 && !T.dp.hasAlt && T.dp.byHash.eee555.state === "pausedUP",
       "deluge: logged in, connected, torrents, Pause wording, no alternative speed: " + T.dp.all.length + " " + T.dp.loadError)
pageStack.pop()
// Deluge asks for its password only
T.dsd = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.dlId) })
---
expect(T.dsd.passwordOnly && T.dsd.collect().username === "" && T.dsd.collect().password === "deluge", "deluge: password only")
pageStack.pop()
---
// A tapped magnet link with several torrent clients: pick one
Links.open(["magnet:?xt=urn:btih:pickme"])
---
expect(top().keys && top().keys.length === 3 && top().keys.indexOf(T.trId) >= 0 && top().keys.indexOf(T.dlId) >= 0,
       "magnet link: qBittorrent, Transmission and Deluge offered")
top().picked(T.dlId); pageStack.pop()
---
void 0
---
expect(top().prefill === "magnet:?xt=urn:btih:pickme" && pageStack.previousPage(top()).service.type === "deluge",
       "magnet link: Deluge's page with its add dialog")
pageStack.pop()
pageStack.pop()
Services.remove(T.trId)
Services.remove(T.dlId)
---
// NZB files go to NZBGet: its page opens with the add dialog; categories come from the server config.
// A torrent opened at the same time still goes to qBittorrent.
T.depth = pageStack.depth
Links.open(["file:///home/u/Downloads/Some%20Show.nzb", "/home/u/Downloads/Some Show.nzb",
            "magnet:?dn=Packed.nzb&x.soarr.nzb=AAAAvXicPc1BDoIwEIXhPadoZi8F3RjTFhfEE-ABKI5Y0w6EKRY5vSEx7L7Fn_dUtQQvPjixG0hDmRcgkLrh4ajXcG9uhzNUJlO0WrEET6zhFeN4kTKllBOm1TrKuyHIuqnlsShOklYLRj2dR8GzfWMXNXAbRo9gFGMfkCLvEvYbkTWUIGgOFqeNpr1aJf-F2cVGyW3XqO3EZD8nSD7s"])
---
expect(top().title === "Add to" && top().keys.length === 2, "NZB files: NZBGet or SABnzbd")
top().picked(T.nzb.id); pageStack.pop()
---
expect(top().downloader === "nzbget" && top().files.length === 2 && top().files[0].path === "/home/u/Downloads/Some Show.nzb"
       && top().files[1].name === "Packed.nzb" && top().categories.join(",") === "Movies,Series"
       && pageStack.previousPage(top()).service.type === "nzbget",
       "NZB files open NZBGet's add dialog: " + JSON.stringify(top().files.map(function(f) { return f.name })) + " " + top().categories)
// Too large to carry in the link: the helper sends the Android path; Soarr maps it to ~/android_storage
// (and ignores paths that try to leave it)
Links.open(["magnet:?dn=Big.nzb&x.soarr.android=%2Fstorage%2Femulated%2F0%2FDownload%2FBig%20One.nzb",
            "magnet:?dn=Evil.nzb&x.soarr.android=%2Fstorage%2Femulated%2F0%2F..%2F..%2Fetc%2Fx.nzb",
            "magnet:?dn=Other.nzb&x.soarr.android=%2Fdata%2Fx.nzb"])
---
expect(top().files.length === 3 && /\/android_storage\/Download\/Big One\.nzb$/.test(top().files[2].path)
       && top().files[2].name === "Big One.nzb", "large NZB by its Android path: " + top().files.length + " " + (top().files[2] || {}).path)
T.nd = top()
T.nd.files = [T.nd.files[1]]   // the path ones don't exist here
T.nd.category = "Series"
T.nd.accept()
pageStack.pop()
T.np = top()
T.np.load()
---
expect(T.np.groups.filter(function(g) { return g.NZBName === "Packed" && g.Category === "Series" }).length === 1,
       "NZB uploaded with its category")
pageStack.pop()
---
// The same to SABnzbd: its own add dialog, categories from the server, uploaded paused
Links.open(["magnet:?dn=Packed.nzb&x.soarr.nzb=AAAAvXicPc1BDoIwEIXhPadoZi8F3RjTFhfEE-ABKI5Y0w6EKRY5vSEx7L7Fn_dUtQQvPjixG0hDmRcgkLrh4ajXcG9uhzNUJlO0WrEET6zhFeN4kTKllBOm1TrKuyHIuqnlsShOklYLRj2dR8GzfWMXNXAbRo9gFGMfkCLvEvYbkTWUIGgOFqeNpr1aJf-F2cVGyW3XqO3EZD8nSD7s"])
---
top().picked(T.sabs.id); pageStack.pop()
---
expect(top().downloader === "sabnzbd" && top().files.length === 1 && top().categories.join(",") === "movies,tv",
       "NZB to SABnzbd's add dialog: " + top().categories)
top().category = "tv"
top().accept()
---
pageStack.pop()
T.sp2 = top()
T.sp2.load()
---
expect(T.sp2.slots.filter(function(x) { return x.filename === "Packed" && x.cat === "tv" }).length === 1,
       "NZB uploaded to SABnzbd with its category")
pageStack.pop()
---
expect(pageStack.depth === T.depth, "back where we were")
---
// Service gone while its pages are open: back to the Dashboard
T.wq = T.rhome.open("QueuePage.qml")
Services.remove(T.rad.id)
---
expect(top() === T.dash, "back on the Dashboard after removal")
// Downloads: all downloaders in one list (unfinished torrents only), attached to the overview here (Discover off)
T.dash.status = 0; T.dash.status = 2
app.openDownloads()
---
T.dl = top()
T.dlIds = function() { return T.dl.downloaders.map(function(s) { return s.type + ":" + (T.dl.info[s.id] ? T.dl.info[s.id].items.length + (T.dl.info[s.id].error ? "!" : "") : "-") }).join(",") }
expect(T.dl.count !== undefined && T.dl.loaded && !app.goDownloads && T.dl.count > 0
       && T.dl.downloaders.every(function(s) { return T.dl.info[s.id] && !T.dl.info[s.id].error }),
       "downloads screen: every downloader loaded: " + T.dlIds())
T.qbItems = T.dl.info[T.qbs.id].items
expect(T.qbItems.every(function(it) { return it.progress < 1 }), "downloads: only unfinished torrents")
T.first = T.dl.byRid[Object.keys(T.dl.byRid)[0]]
T.dl.pause(T.first)
---
expect(T.dl.byRid[T.first.rid].paused, "downloads: item paused (" + T.first.type + ")")
T.dl.resume(T.dl.byRid[T.first.rid])
---
expect(!T.dl.byRid[T.first.rid].paused, "downloads: item resumed")
T.dl.setAll(true)
---
expect(T.dl.allPaused, "downloads: pause all: " + T.dl.downloaders.map(function(s) { var i = T.dl.info[s.id]; return s.type + "=" + i.paused + "/" + i.items.map(function(x) { return x.paused ? "p" : "r" }).join("") }).join(","))
T.dl.setAll(false)
---
expect(!T.dl.allPaused, "downloads: resume all")
T.dl.openDownloader(T.first.sid)
---
expect(top().service && top().service.id === T.first.sid, "downloads: a tap on a downloader opens its page")
pageStack.pop()
---
// --- Lidarr: artists (library), artist → albums → tracks, overview pages, add
T.lidId = Services.save({ type: "lidarr", name: "Lidarr", url: "http://127.0.0.1:8765", apiKey: "k1" })
T.lid = Services.get(T.lidId)
T.llist = pageStack.push("$P/arr/MediaListPage.qml", { service: T.lid })
T.llist.status = 2
---
expect(T.llist.lidarr && T.llist.all.length === 2 && T.llist.shown[0].title === "The Beatles"
       && T.llist.sorts.indexOf("year") < 0 && T.llist.subtitle(T.llist.all[0]).indexOf("Alternative Rock") >= 0,
       "lidarr library: artists by sort name: " + T.llist.shown.map(function(a) { return a.title }).join(","))
T.llist.filter = "missing"
---
expect(T.llist.shown.length === 1 && T.llist.shown[0].title === "Radiohead", "lidarr filter: missing tracks")
T.llist.filter = "all"
T.llist.openItem(T.llist.all[0])
---
T.art = top()
expect(T.art.albums.length === 3 && T.art.albums[0].title === "New One" && T.art.st.have === 10 && T.art.statusText() === "Active",
       "artist page: albums newest first: " + T.art.albums.map(function(a) { return a.title }).join(","))
T.art.setAlbumMonitored(12, false)
---
expect(T.art.albums.filter(function(a) { return a.id === 12 })[0].monitored === false, "artist page: album unmonitored")
T.art.setAlbumMonitored(12, true)
---
pageStack.push("$P/arr/AlbumPage.qml", { service: T.lid, artist: T.art.item, album: T.art.albums[2], detailPage: T.art })
---
T.alb = top()
expect(T.alb.tracks.length === 10 && T.alb.discs && T.alb.tracks[5].mediumNumber === 2, "album page: tracks, two discs")
T.alb.setMonitored(false)
---
expect(!T.alb.album.monitored && T.art.needsReload, "album page: unmonitored, artist page reloads")
T.alb.interactive()
---
expect(top().query && top().query.albumId === 11, "album: interactive search by albumId")
pageStack.pop(); pageStack.pop(); pageStack.pop()
---
T.lhome = pageStack.push("$P/arr/ArrHomePage.qml", { service: T.lid })
---
expect(T.lhome.version === "Lidarr 3.1.6.5079", "lidarr overview: version via /api/v1")
T.lw = pageStack.push("$P/arr/WantedPage.qml", { service: T.lid })
---
expect(T.lw.records.length === 1 && T.lw.title(T.lw.records[0]) === "Radiohead"
       && T.lw.subtitle(T.lw.records[0]).indexOf("A Moon Shaped Pool") === 0, "lidarr wanted: missing albums")
pageStack.pop()
T.lh = pageStack.push("$P/arr/HistoryPage.qml", { service: T.lid })
---
expect(T.lh.records.length === 2 && T.lh.title(T.lh.records[0]) === "Radiohead – Kid A", "lidarr history")
pageStack.pop()
T.lq = pageStack.push("$P/arr/QueuePage.qml", { service: T.lid })
---
expect(T.lq.records.length === 1, "lidarr queue")
pageStack.pop()
T.ladd = pageStack.push("$P/arr/AddMediaPage.qml", { service: T.lid })
---
T.ladd.search("portishead")
---
expect(T.ladd.results.length === 2 && T.ladd.results[1].title === "Portishead" && T.ladd.results[0].id === 1, "lidarr lookup: titles")
T.ladd.open(T.ladd.results[1], 1)
---
T.lopt = top()
expect(T.lopt.lidarr && T.lopt.metaProfileId === "1" && T.lopt.canAccept, "add artist dialog: metadata profile picked")
T.lopt.monitor = "latest"
T.lpay = T.lopt.payload()
expect(T.lpay.metadataProfileId === 1 && T.lpay.addOptions.monitor === "latest" && T.lpay.rootFolderPath === "/music",
       "add artist payload")
T.lopt.accept(); pageStack.pop()
---
expect(T.ladd.results[1].id === 3, "artist added")
pageStack.pop(); pageStack.pop(); pageStack.pop()
Services.remove(T.lidId)
---
// --- Discover → Music (ListenBrainz mock), pictures and adding through Lidarr. Portishead was added above.
Services.onlineMusic = true
T.lidId = Services.save({ type: "lidarr", name: "Lidarr", url: "http://127.0.0.1:8765", apiKey: "k1" })
Services.setSetting("musicGenres", JSON.stringify(["jazz"]))
Services.setSetting("discoverKind", "music")
T.md = pageStack.push("$P/arr/DiscoverPage.qml")
---
T.mt = function(i) { return T.md.musicRow(i).items.map(function(x) { return x.title + (x.inLibrary ? "*" : "") }).join(",") }
expect(T.md.music && T.md.kinds.join(",") === "music" && T.md.musicRows.join(",") === "trending,albums,similar,genre:jazz",
       "music tab: rows " + T.md.musicRows.join(","))
expect(T.mt(0) === "Radiohead*,Portishead*" && T.mt(1) === "Dummy*" && T.mt(2) === "Nirvana" && T.mt(3) === "Chet Baker,Ella Fitzgerald",
       "music rows: " + T.mt(0) + " | " + T.mt(1) + " | " + T.mt(2) + " | " + T.mt(3))
expect(T.md.musicRow(1).items[0].badge === "Artist in library" && T.md.musicRow(0).ratio === 1, "album: artist in library badge; square tiles")
T.md.open(T.md.musicRow(1).items[0])
---
expect(top().item && top().item.artistName === "Portishead", "album with artist in library: the artist page")
pageStack.pop()
T.md.open(T.md.musicRow(2).items[0])
---
T.mdlg = top()
expect(T.mdlg.lidarr && T.mdlg.item.title === "Nirvana", "artist not in library: the add dialog")
T.mdlg.accept(); pageStack.pop()
---
expect(T.mt(2) === "Nirvana*", "added artist marked: " + T.mt(2))
T.md.pickGenres()
---
top().toggle("rock")
expect(T.md.genres.join(",") === "jazz,rock" && T.md.musicRows[4] === "genre:rock"
       && Services.setting("musicGenres", "") === '["jazz","rock"]', "genres: rock added, saved")
pageStack.pop()
T.md.searchText = "port"
T.md.search()
---
expect(T.md.results.length === 2 && T.md.results[1].title === "Portishead", "music search: Lidarr lookup")
T.md.open(T.md.results[0])
---
expect(top().item && top().item.artistName === "Radiohead", "music search result in library: the artist page")
pageStack.pop()
T.md.results = [{ key: "x", title: "VOLA", tmdbId: 0, inLibrary: false, libraryItem: null,
                  arrItem: { artistName: "VOLA", title: "VOLA", foreignArtistId: "fd529c0d", images: [], genres: [] } }]
T.md.open(T.md.results[0])
---
expect(top().lidarr && top().item.title === "VOLA", "music search result not in library: the add dialog")
pageStack.pop()
T.md.searchText = ""
T.md.search()
T.lidSaved = Services.get(T.lidId)
Services.remove(T.lidId)
---
expect(T.md.kinds.length === 0 && !app.discoverOn && T.md.musicRows.length === 0, "music on, Lidarr removed: no Music tab, no Discover")
T.lidId = Services.save({ type: "lidarr", name: "Lidarr", url: "http://127.0.0.1:8765", apiKey: "k1" })
---
expect(T.md.kinds.join(",") === "music" && app.discoverOn, "Lidarr back: Music tab back")
Services.onlineMusic = false
---
expect(T.md.kinds.length === 0 && !T.md.discoverOn && T.md.musicRows.length === 0, "music off: tab gone")
Services.setSetting("discoverKind", "movies")
Services.setSetting("musicGenres", "[]")
pageStack.pop()
Services.remove(T.lidId)
---
// --- Whisparr v2 (Sonarr-based: sites, years, scenes) on /w2 of the mock
T.w2Id = Services.save({ type: "whisparr", name: "Whisparr", url: "http://127.0.0.1:8765/w2", apiKey: "k1" })
T.w2 = Services.get(T.w2Id)
T.w2list = pageStack.push("$P/arr/MediaListPage.qml", { service: T.w2 })
T.w2list.status = 2
---
expect(T.w2list.sonarr && T.w2list.all.length === 1 && T.w2list.subtitle(T.w2list.all[0]).length >= 0,
       "whisparr v2 library: sites")
T.w2list.openItem(T.w2list.all[0])
---
T.site = top()
expect(T.site.seasons.length === 2 && T.site.seasons[0].seasonNumber === 2006, "site page: years, newest first")
pageStack.push("$P/arr/SeasonPage.qml", { service: T.w2, series: T.site.item, seasonNumber: 2005, detailPage: T.site })
---
T.yr = top()
expect(T.yr.episodes.map(function(e) { return e.title }).join(",") === "Early Scene,Late Scene,Unwatched",
       "year page: scenes by release date: " + T.yr.episodes.map(function(e) { return e.title }).join(","))
T.yr.interactive({ episodeId: 11 }, T.site.item.title + " " + T.yr.episodeName(T.yr.episodes[1]))
---
expect(top().query && top().query.episodeId === 11 && top().title === "Test Site Late Scene", "scene: interactive search by its title")
pageStack.pop(); pageStack.pop(); pageStack.pop(); pageStack.pop()
---
T.w2w = pageStack.push("$P/arr/WantedPage.qml", { service: T.w2 })
---
expect(T.w2w.records.length === 1 && T.w2w.subtitle(T.w2w.records[0]).indexOf("Late Scene") === 0, "whisparr v2 wanted: scenes")
pageStack.pop()
T.w2h = pageStack.push("$P/arr/HistoryPage.qml", { service: T.w2 })
---
expect(T.w2h.records.length === 1 && T.w2h.title(T.w2h.records[0]) === "Test Site Early Scene", "whisparr v2 history")
pageStack.pop()
T.w2add = pageStack.push("$P/arr/AddMediaPage.qml", { service: T.w2 })
---
T.w2add.search("site")
---
expect(T.w2add.results.length === 2 && T.w2add.results[0].id === 1, "whisparr v2 lookup: sites")
T.w2add.open(T.w2add.results[1], 1)
---
T.w2opt = top()
expect(T.w2opt.sonarr && T.w2opt.monitorLabels.firstSeason === "First year only" && T.w2opt.canAccept, "add site dialog")
T.w2opt.accept(); pageStack.pop()
---
expect(T.w2add.results[1].id === 98, "site added")
pageStack.pop(); pageStack.pop()
---
// --- Whisparr v3 (Radarr-based: movies and scenes) on /w3
T.w3Id = Services.save({ type: "whisparr3", name: "Whisparr 3", url: "http://127.0.0.1:8765/w3", apiKey: "k1" })
T.w3 = Services.get(T.w3Id)
T.w3list = pageStack.push("$P/arr/MediaListPage.qml", { service: T.w3 })
T.w3list.status = 2
---
expect(!T.w3list.sonarr && T.w3list.all.length === 2, "whisparr v3 library: movies and scenes")
T.w3list.openItem(T.w3list.all.filter(function(m) { return m.itemType === "scene" })[0])
---
expect(top().item && top().item.itemType === "scene", "scene opens the movie page")
pageStack.pop()
---
T.w3add = pageStack.push("$P/arr/AddMediaPage.qml", { service: T.w3 })
---
T.w3add.search("test")
---
expect(T.w3add.results.length === 4 && T.w3add.results[3].title === "New Scene" && T.w3add.results[2].id === 2,
       "whisparr v3 lookup: movies and scenes")
T.w3add.open(T.w3add.results[3], 3)
---
T.w3opt = top()
expect(T.w3opt.canAccept, "add scene dialog")
T.w3opt.accept(); pageStack.pop()
---
expect(T.w3add.results[3].id === 98, "scene added (matched by foreignId)")
pageStack.pop(); pageStack.pop()
---
T.cover2 = Qt.createComponent("$P/../cover/CoverPage.qml").createObject(app)
T.cover2.refreshPosters(true)
---
expect(T.cover2.posters.every(function(p) { return p.key.indexOf(T.w2Id) !== 0 && p.key.indexOf(T.w3Id) !== 0 }),
       "cover: no Whisparr posters")
T.cover2.destroy()
Services.remove(T.w2Id)
Services.remove(T.w3Id)
---
// --- Chaptarr (authors → books, ebook / audiobook) on /ch of the mock
T.chId = Services.save({ type: "chaptarr", name: "Chaptarr", url: "http://127.0.0.1:8765/ch", apiKey: "k1" })
T.ch = Services.get(T.chId)
T.chlist = pageStack.push("$P/arr/MediaListPage.qml", { service: T.ch })
T.chlist.status = 2
---
expect(T.chlist.chaptarr && T.chlist.counted && T.chlist.all.length === 2 && T.chlist.shown[0].title === "Ursula K. Le Guin"
       && T.chlist.sorts.indexOf("year") < 0, "chaptarr library: authors by sort name: " + T.chlist.shown.map(function(a) { return a.title }).join(","))
T.chlist.openItem(T.chlist.all[0])
---
T.au = top()
expect(T.au.books.length === 4 && T.au.books[0].title === "New Book" && T.au.kindsText() === "Ebooks · Audiobooks",
       "author page: books newest first, kinds: " + T.au.kindsText())
T.au.filter = "audiobook"
---
expect(T.au.shown.length === 1 && T.au.shown[0].mediaType === "audiobook", "author page: audiobooks only")
T.au.filter = "missing"
---
expect(T.au.shown.length === 1 && T.au.shown[0].id === 12, "author page: missing books")
T.au.filter = "all"
T.au.setBookMonitored(13, true)
---
expect(T.au.books.filter(function(b) { return b.id === 13 })[0].monitored === true, "author page: book monitored")
T.au.interactive(T.au.books[2])
---
expect(top().query && top().query.bookId === 11 && top().title.indexOf("(Ebook)") > 0, "book: interactive search by bookId")
---
expect(top().releases ? top().releases.length === 1 : true, "chaptarr releases: the list inside the answer")
pageStack.pop()
T.au.toggleMonitored()
---
expect(T.au.item.monitored === false && T.au.item.ebookMonitored === false && T.au.item.audiobookMonitored === false,
       "author unmonitored: both kinds")
T.au.askEdit()
---
T.aed = top()
expect(T.aed.kinds.join(",") === "ebook,audiobook" && T.aed.ebook.profile === "1" && T.aed.audiobook.profile === "2"
       && T.aed.idKeys(T.aed.metaFor("audiobook")).join(",") === "1,3", "edit author: both kinds, audiobook metadata profiles only: " + T.aed.kinds + " " + JSON.stringify(T.aed.ebook) + JSON.stringify(T.aed.audiobook) + " " + T.aed.idKeys(T.aed.metaFor("audiobook")))
T.aed.set("audiobook", "monitored", true)
T.aed.set("ebook", "meta", "3")
T.aedItem = T.aed.item()
expect(T.aedItem.audiobookMonitored === true && T.aedItem.ebookMonitored === false && T.aedItem.monitored === true
       && T.aedItem.ebookMetadataProfileId === 3, "edit author payload")
T.aed.accept(); pageStack.pop()
---
expect(T.au.item.audiobookMonitored === true && T.au.item.monitored === true, "author saved")
T.au.askDelete()
---
T.adel = top()
expect(T.adel.kinds.join(",") === "ebook,audiobook" && T.adel.kind === "both", "delete author: asks which kind")
T.adel.kind = "ebook"
expect(T.adel.exclude === false, "one kind deleted: no exclusion (it would cover the whole author)")
T.adel.accept(); pageStack.pop()
---
void 0
---
expect(top() === T.au && T.au.kindsText() === "Audiobooks" && T.au.books.every(function(b) { return b.mediaType === "audiobook" }),
       "ebooks deleted: the author stays with the audiobooks: " + T.au.kindsText())
pageStack.pop()
---
T.chw = pageStack.push("$P/arr/WantedPage.qml", { service: T.ch })
---
expect(T.chw.records.length === 1 && T.chw.title(T.chw.records[0]) === "Terry Pratchett"
       && T.chw.subtitle(T.chw.records[0]).indexOf("Audiobook") > 0, "chaptarr wanted: books with author")
pageStack.pop()
T.chh = pageStack.push("$P/arr/HistoryPage.qml", { service: T.ch })
---
expect(T.chh.records.length === 1 && T.chh.title(T.chh.records[0]) === "Terry Pratchett – The Colour of Magic", "chaptarr history")
pageStack.pop()
T.chadd = pageStack.push("$P/arr/AddMediaPage.qml", { service: T.ch })
---
T.chadd.search("gaiman")
---
expect(T.chadd.results.length === 2 && T.chadd.results[1].title === "Neil Gaiman", "chaptarr lookup: authors")
expect(T.chadd.shownResults[0].id === 1 && T.chadd.shownResults[1].id === undefined,
       "chaptarr lookup: an author in the library found by name: " + T.chadd.shownResults.map(function(r) { return r.title + "#" + r.id }).join(","))
T.chadd.open(T.chadd.results[1], 1)
---
T.chopt = top()
expect(T.chopt.kindKeys.join(",") === "ebook,audiobook,both" && T.chopt.kind === "ebook" && T.chopt.canAccept
       && T.chopt.ebook.profile === "1" && T.chopt.ebook.meta === "2", "add author dialog: ebook defaults from the root folder")
T.chopt.kind = "both"
T.chopt.set("audiobook", "path", "/audio")
T.chpay = T.chopt.payload()
expect(T.chpay.mediaType === "both" && T.chpay.audiobookRootFolderPath === "/audio" && T.chpay.audiobookQualityProfileId === 2
       && T.chpay.ebookRootFolderPath === "/books" && T.chpay.audiobookMetadataProfileId === 1, "add author payload: both kinds")
T.chopt.accept(); pageStack.pop()
---
expect(T.chadd.results[1].id === 97, "author added")
T.chadd.search("queued")
---
T.chadd.open(T.chadd.results[0], 0)
---
top().accept(); pageStack.pop()
---
expect(T.chadd.results[0].queued === true && T.chadd.results[0].title === "Queued Author", "queued author: row marked, can't be added twice")
pageStack.pop(); pageStack.pop()
---
T.cover3 = Qt.createComponent("$P/../cover/CoverPage.qml").createObject(app)
T.cover3.refreshPosters(true)
---
expect(T.cover3.posters.some(function(p) { return p.key.indexOf(T.chId + ":") === 0 && p.poster.indexOf("/mediacover/book/11/") > 0 }),
       "cover: Chaptarr book covers")
T.cover3.destroy()
Services.remove(T.chId)
---
// --- Discover → Books (Open Library mock), adding through Chaptarr as ebook or audiobook
T.bch = Services.save({ type: "chaptarr", name: "Chaptarr", url: "http://127.0.0.1:8765/ch", apiKey: "k1" })
T.wel3 = pageStack.push("$P/WelcomeDialog.qml")
---
T.wel3.books = true
T.wel3.accept()
expect(Services.onlineBooks && !Services.onlineMusic && app.goDiscover && app.discoverKinds.join(",") === "books",
       "welcome: books on with a Chaptarr: Discover next, Books tab: " + app.discoverKinds.join(","))
app.goDiscover = false
pageStack.pop()
Services.setSetting("bookGenres", JSON.stringify(["fantasy"]))
Services.setSetting("discoverKind", "books")
T.bd = pageStack.push("$P/arr/DiscoverPage.qml")
---
void 0
---
T.bt = function(i) { return T.bd.bookRow(i).items.map(function(x) { return x.title + (x.inLibrary ? "*" : "") }).join(",") }
expect(T.bd.books && T.bd.bookRows.join(",") === "week,year,genre:fantasy", "books tab: rows " + T.bd.bookRows.join(","))
expect(T.bt(0) === "The Hobbit,Atomic Habits,Mort*" && T.bt(1) === "Atomic Habits,Mort*" && T.bt(2) === "Alice's Adventures in Wonderland"
       && T.bd.bookRow(0).items[2].badge === "Author in library" && T.bd.bookRow(0).items[0].poster.indexOf("/olc/b/id/14627509-M.jpg") > 0,
       "book rows: " + T.bt(0) + " | " + T.bt(1) + " | " + T.bt(2))
T.bd.open(T.bd.bookRow(0).items[0])
---
void 0
---
T.bk = top()
T.bkst = T.bk.chaptarrStates[T.bch] || {}
expect(T.bk.info.description === "A hobbit goes on an adventure." && T.bkst.book && T.bkst.folders.ebook && T.bkst.folders.audiobook,
       "book page: details from Open Library, the book found in Chaptarr by ISBN: " + JSON.stringify(T.bkst.error || ""))
expect(T.bk.buttonText(Services.get(T.bch), "ebook") === "Add as ebook"
       && T.bk.buttonText(Services.get(T.bch), "audiobook") === "Audiobook wanted: open author", "book page: a button per kind, with what Chaptarr has")
T.bk.pressed(Services.get(T.bch), "ebook")
---
T.bdlg = top()
expect(T.bdlg.fixedKind === "ebook" && T.bdlg.kind === "ebook" && T.bdlg.canAccept && T.bdlg.bookOptions().rootFolderPath === "/books",
       "add book dialog: ebook only, folder for ebooks")
T.bdlg.accept(); pageStack.pop()
---
expect(T.bk.buttonText(Services.get(T.bch), "ebook") === "Ebook wanted: open author", "book added as ebook: its button says so")
pageStack.pop()
---
T.bd.open(T.bd.bookRow(0).items[2])
---
void 0
---
T.bk3 = top()
expect(T.bk3.seed.title === "Mort" && T.bk3.buttonText(Services.get(T.bch), "ebook") === "Ebook wanted: open author",
       "Mort: Chaptarr already wants the ebook: " + T.bk3.buttonText(Services.get(T.bch), "ebook"))
T.bk3.pressed(Services.get(T.bch), "ebook")
---
void 0
---
expect(top().item && top().item.authorName === "Terry Pratchett",
       "open author from the book page (Chaptarr says \"Sir Terry Pratchett\"): " + (top().item ? top().item.authorName : "not opened"))
pageStack.pop()
pageStack.pop()
T.bd.searchText = "habits"
T.bd.search()
---
expect(T.bd.results.length === 1 && T.bd.results[0].title === "Atomic Habits" && !!T.bd.results[0].arrBook, "book search: through Chaptarr")
T.bd.open(T.bd.results[0])
---
T.bk2 = top()
expect(T.bk2.searchServiceId === T.bch && (T.bk2.chaptarrStates[T.bch] || {}).book && T.bk2.chaptarrStates[T.bch].book.title === "Atomic Habits",
       "search result: the book page uses the Chaptarr book")
T.bk2.add(Services.get(T.bch), "audiobook", { rootFolderPath: "/audio", qualityProfileId: 2, metadataProfileId: 1, search: false })
---
expect(T.bk2.buttonText(Services.get(T.bch), "audiobook") === "Audiobook queued for import", "queued book: no second add")
pageStack.pop()
T.bd.searchText = ""
T.bd.search()
Services.remove(T.bch)
---
expect(T.bd.kinds.length === 0 && !app.discoverOn && T.bd.bookRows.length === 0, "books on, Chaptarr removed: no Books tab")
Services.onlineBooks = false
Services.setSetting("bookGenres", "[]")
Services.setSetting("discoverKind", "movies")
pageStack.pop()
---
// --- Other services (only opened): service dialog, overview line, in-app page (private or kept logins)
T.od = pageStack.push("$P/ServiceDialog.qml")
---
T.od.typeKey = "homeassistant"
---
expect(T.od.other && !T.od.usesApiKey && T.od.openIn === "browser" && T.od.fullUrl === "" , "other service dialog: no key, opens in the browser by default")
T.od.urlText = "127.0.0.1"
T.od.openIn = "app"
T.od.keepLogins = false
T.oc = T.od.collect()
expect(T.oc.url === "http://127.0.0.1:8123" && T.oc.openIn === "app" && T.oc.keepLogins === false && T.oc.apiKey === "",
       "other service: usual port, opens in Soarr, private: " + JSON.stringify(T.oc))
pageStack.pop()
T.haId = Services.save({ type: "homeassistant", name: "HA", url: "http://127.0.0.1:8765", openIn: "app", keepLogins: false })
T.plexId = Services.save({ type: "plex", name: "Plex", url: "http://127.0.0.1:8765", openIn: "app", keepLogins: true })
T.bId = Services.save({ type: "jellyfin", name: "Jelly", url: "http://127.0.0.1:8765" })
expect(Services.get(T.haId).openIn === "app" && Services.get(T.haId).keepLogins === false && Services.get(T.plexId).keepLogins === true
       && Services.get(T.bId).openIn === "browser", "other services saved with where they open")
---
T.dash.rebuild()
---
void 0
---
T.rowOf = function(id) { return T.dash.svcRow(id) }
expect(T.rowOf(T.haId) && T.rowOf(T.haId).category === "Other services" && T.rowOf(T.haId).summary === "Opens in Soarr, private"
       && T.rowOf(T.plexId).summary === "Opens in Soarr, logins kept" && T.rowOf(T.bId).summary === "Opens in the browser",
       "overview: other services under their heading, with where they open")
app.openOther(Services.get(T.haId))
---
T.wp = top()
expect(T.wp.startUrl === "http://127.0.0.1:8765/" && T.wp.children.length > 0, "in-app page opens the service")
expect(T.wp.passwordSavingOff(), "in-app page: the engine's password saving is off (its prompt crashed Soarr)")
pageStack.pop()
app.openOther(Services.get(T.plexId))
---
T.wp2 = top()
expect(T.wp2.startUrl === "http://127.0.0.1:8765/web/", "Plex opens on its web page (web/)")
pageStack.pop()
Services.remove(T.haId)
Services.remove(T.plexId)
Services.remove(T.bId)
---
// A managed service's web interface: where it opens is one setting for all (Settings), not per service
T.sonApp = Services.save({ type: "sonarr", name: "Sonarr in app", url: "http://127.0.0.1:8765", apiKey: "k1" })
T.sd3 = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.sonApp) })
---
expect(T.sd3.collect().webUi === "" && T.sd3.webUi === "settings", "Sonarr: web interface as in Settings by default")
pageStack.pop()
T.st = pageStack.push("$P/SettingsPage.qml")
---
expect(T.st.webUiIn === "browser" && !T.st.webUiLogins().visible, "settings: web interfaces open in the browser at first")
T.st.webUiIn = "app"; Services.setSetting("webUiIn", "app")
T.st.webUiLogins().checked = true
---
expect(T.st.webUiLogins().visible && String(Services.setting("webUiLogins", false)) === "true", "settings: Soarr, logins kept")
pageStack.pop()
---
app.openWebUi(Services.get(T.sonApp))
---
void 0
---
expect(top().startUrl === "http://127.0.0.1:8765/" && top().service.keepLogins === true,
       "Sonarr's web interface opens inside Soarr, logins kept: " + top().startUrl)
pageStack.pop()
// Its own setting goes first: browser for this one, though Settings says Soarr
T.sd4 = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.sonApp) })
---
T.sd4.webUi = "browser"
T.c4 = T.sd4.collect()
expect(T.c4.webUi === "browser" && T.c4.keepLogins === false, "Sonarr: own setting, browser")
Services.save(T.c4)
pageStack.pop()
---
expect(Services.get(T.sonApp).webUi === "browser", "Sonarr: own setting saved")
// (not opened here: the browser would open on the test machine)
T.sd5 = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.sonApp) })
---
T.sd5.webUi = "app"; T.sd5.keepLogins = false
Services.save(T.sd5.collect())
pageStack.pop()
---
app.openWebUi(Services.get(T.sonApp))
---
void 0
---
expect(top().startUrl === "http://127.0.0.1:8765/" && top().service.keepLogins === false,
       "Sonarr's own setting: inside Soarr, private, though Settings keeps logins")
pageStack.pop()
// Edit service's "Open web interface" (to copy the key) follows the same choice: the key page inside Soarr
T.sd6 = pageStack.push("$P/ServiceDialog.qml", { service: Services.get(T.sonApp) })
---
T.sd6.openWeb()
---
void 0
---
expect(top().startUrl === "http://127.0.0.1:8765/settings/general" && top().service.keepLogins === false,
       "Edit service: the API-key page opens inside Soarr: " + top().startUrl)
pageStack.pop()
---
expect(top() === T.sd6, "back from the key page: the edit screen again")
pageStack.pop()
Services.setSetting("webUiIn", "browser"); Services.setSetting("webUiLogins", false)
Services.remove(T.sonApp)
---
// --- Service icons: every type has one that loads (bundled PNG; "web" and "newznab" use theme icons, not checked here)
T.icons = Services.serviceTypes.filter(function(t) { return t.type !== "web" && t.type !== "newznab" }).map(function(t) {
    return Qt.createQmlObject('import "$P/../components"; ServiceIcon { type: "' + t.type + '"; asynchronous: false }', app)
})
---
T.badIcons = T.icons.filter(function(i) { return i.status !== 1 }).map(function(i) { return i.type + "=" + i.status })
expect(T.icons.length >= 20 && T.badIcons.length === 0, "service icons load for all " + T.icons.length + " types: " + T.badIcons.join(","))
T.icons.forEach(function(i) { i.destroy() })
---
// --- Server information: the bar at the bottom of the overview
T.dash.loadServer(0)
---
void 0
---
T.sb = T.dash.serverBar()
expect(T.dash.hasServerInfo && T.dash.serverInfo && T.dash.serverInfo.disks.length > 0 && T.sb.visible && !T.sb.expanded
       && T.sb.height === T.sb.barHeight, "server bar: loaded, collapsed: " + (T.dash.serverInfo ? JSON.stringify(T.dash.serverInfo.disks.length) : "none"))
T.sb.expanded = true
---
void 0
---
expect(T.sb.height > T.sb.barHeight * 2, "server bar opens upwards: " + T.sb.height)
T.sb.expanded = false
---
// --- Prowlarr: indexers, toggle, test, search + grab, statistics, history
T.prId = Services.save({ type: "prowlarr", name: "Prowlarr", url: "http://127.0.0.1:8765/pr", apiKey: "k1" })
T.pr = pageStack.push("$P/prowlarr/ProwlarrPage.qml", { service: Services.get(T.prId) })
---
expect(T.pr.list.length === 3 && T.pr.list[0].failing && T.pr.statusText(T.pr.list[0]).indexOf("Failing") === 0
       && T.pr.statusText(T.pr.list[2]) === "Disabled", "prowlarr: indexers with status: " + T.pr.list.map(function(x) { return x.name }).join(","))
T.pr.toggle(T.pr.list[2])
---
void 0
---
expect(T.pr.list[2].enable === true, "prowlarr: indexer enabled")
T.pr.test(T.pr.list[1])
---
T.ps = pageStack.push("$P/IndexerSearchPage.qml", { service: Services.get(T.prId) })
---
T.ps.search("ubuntu")
---
expect(T.ps.results.length === 2 && T.ps.line(T.ps.results[1]).indexOf("120 seeders") > 0, "prowlarr search: " + T.ps.results.length)
T.ps.grab(T.ps.results[0])
T.psNz = Services.save({ type: "nzbget", name: "NZB2", url: "http://127.0.0.1:8765", username: "u", password: "p" })
T.psDl = Services.services.filter(function(x) { return x.id === T.psNz })[0]
T.ps.send(T.ps.results[0], T.psDl)
---
void 0
---
Services.remove(T.psNz)
pageStack.pop()
T.pst = pageStack.push("$P/prowlarr/ProwlarrStatsPage.qml", { service: Services.get(T.prId) })
---
expect(T.pst.list.length === 2 && T.pst.list[0].indexerName === "1337x", "prowlarr statistics, most queried first")
pageStack.pop()
T.ph = pageStack.push("$P/prowlarr/ProwlarrHistoryPage.qml", { service: Services.get(T.prId) })
---
expect(T.ph.records.length === 2 && !T.ph.more, "prowlarr history")
pageStack.pop(); pageStack.pop()
Services.remove(T.prId)
---
// --- Bazarr: counts, issues, wanted + search, history, providers
T.bzId = Services.save({ type: "bazarr", name: "Bazarr", url: "http://127.0.0.1:8765/bz", apiKey: "k1" })
T.bz = pageStack.push("$P/bazarr/BazarrPage.qml", { service: Services.get(T.bzId) })
---
expect(T.bz.badges && T.bz.badges.episodes === 2 && T.bz.issues.length === 1, "bazarr: wanted counts and issues")
T.bz.open("BazarrWantedPage.qml", { kind: "episodes" })
---
T.bw = top()
expect(T.bw.records.length === 2 && T.bw.title(T.bw.records[0]) === "The Expanse 1x03" && T.bw.total === 2, "bazarr wanted episodes")
T.bw.search(T.bw.records[0])
pageStack.pop()
T.bz.open("BazarrWantedPage.qml", { kind: "movies" })
---
expect(top().records.length === 1 && top().title(top().records[0]) === "Arrival", "bazarr wanted movies")
pageStack.pop()
T.bz.open("BazarrHistoryPage.qml", { kind: "episodes" })
---
expect(top().records.length === 1, "bazarr history")
pageStack.pop()
T.bz.open("BazarrProvidersPage.qml", {})
---
expect(top().list.length === 1 && top().list[0].status === "TooManyRequests", "bazarr providers with trouble")
pageStack.pop(); pageStack.pop()
Services.remove(T.bzId)
---
// --- Instant start: the last known data kept in the cache folder
Services.cacheWrite("test-roundtrip", { a: 1, list: ["x", "y"] })
---
void 0
---
T.rt = Services.cacheRead("test-roundtrip")
expect(T.rt && T.rt.a === 1 && T.rt.list.length === 2 && Services.cacheRead("no-such-file") === undefined || Services.cacheRead("no-such-file") === null,
       "cache: written and read back")
expect(Services.cacheRead("../escape") === undefined || Services.cacheRead("../escape") === null, "cache: names can't leave the folder")
Services.cacheRemove("test-roundtrip")
// A library: saved after loading, restored on the next start (here: forgotten, then restored)
T.ison = Services.services.filter(function(s) { return s.type === "sonarr" })[0]
app.store.loadLibrary(T.ison, 0)
---
void 0
---
T.icount = app.store.library(T.ison.id).items.length
app.store._save()
---
void 0
---
T.ilib = Services.cacheRead("lib-" + T.ison.id)
expect(T.icount > 0 && T.ilib && T.ilib.items.length === T.icount && T.ilib.key === Services.cacheKey(T.ison) && T.ilib.at > 0,
       "cache: library saved (" + T.icount + ")")
expect(JSON.stringify(T.ilib).indexOf(T.ison.apiKey) < 0, "cache: no API key in the saved library")
T.slibs = {}; for (var k in app.store.libraries) if (k !== T.ison.id) T.slibs[k] = app.store.libraries[k]
app.store.libraries = T.slibs
app.store.restore()
expect(app.store.library(T.ison.id).items.length === T.icount && app.store.library(T.ison.id).cached, "cache: library restored at start")
// Another key: the saved data doesn't belong to it any more
T.other = JSON.parse(JSON.stringify(T.ison)); T.other.id = ""; T.other.apiKey = "different"
expect(Services.cacheKey(T.other) !== Services.cacheKey(T.ison), "cache: another key, another fingerprint")
// The overview: a row's last line shown at once
T.dash.rowCache[T.ison.id] = { key: Services.cacheKey(T.ison), summary: "from the last run", healthy: true }
T.dash.rebuild()
expect(T.dash.svcRow(T.ison.id).summary === "from the last run", "cache: overview line from the last run, before the fresh one")
---
void 0
---
expect(T.dash.svcRow(T.ison.id).summary !== "from the last run" && T.dash.rowCache[T.ison.id].summary !== "from the last run",
       "cache: then the fresh line, kept for next time: " + T.dash.svcRow(T.ison.id).summary)
// A removed service takes its cached library with it
T.tmpSvc = Services.save({ type: "radarr", name: "Cache test", url: "http://127.0.0.1:8765", apiKey: "k1" })
Services.cacheWrite("lib-" + T.tmpSvc, { key: "x", at: 1, items: [] })
---
void 0
---
expect(!!Services.cacheRead("lib-" + T.tmpSvc), "cache: written for the test service")
Services.remove(T.tmpSvc)
expect(!Services.cacheRead("lib-" + T.tmpSvc), "cache: removed with its service")
---
// --- Since you last looked: on opening (message + server bar), then from now on; the cover's icons and "Seen"
Services.setSetting("lastLooked", Date.now() - 86400000)
app.lookCheck()
---
void 0
---
expect(app.lookSentence.indexOf("imported") >= 0 && app.lookSentence.indexOf("since") > 0 && T.dash.serverBar().lead === app.lookShort,
       "summary on opening: " + app.lookSentence)
expect(Date.now() - Number(Services.setting("lastLooked", 0)) < 60000, "summary: the last look is now")
app.lookCheck()
---
void 0
---
expect(app.lookShort === "" || app.lookShort.indexOf("imported") >= 0, "summary: next time only what is new: " + app.lookShort)
Services.setSetting("lastLooked", Date.now() - 86400000)
T.lcover = Qt.createComponent("$P/../cover/CoverPage.qml").createObject(app)
T.lcover.refreshLook()
---
void 0
---
expect(T.lcover.hasLook && T.lcover.look.imported > 0, "cover: icons with counts since the last look")
T.lcover.seen()
expect(!T.lcover.hasLook && Date.now() - Number(Services.setting("lastLooked", 0)) < 60000, "cover: Seen clears them")
T.lcover.destroy()
---
// --- Backup and restore: a password-protected file (here in a test folder, not ~/Downloads)
T.bd = pageStack.push("$P/BackupDialog.qml")
---
T.bd.password = "secret1"; T.bd.repeat = "secret2"
expect(!T.bd.canAccept, "backup: the two passwords must match")
T.bd.repeat = "secret1"
expect(T.bd.canAccept, "backup: matching passwords")
pageStack.pop()
T.nBefore = Services.services.length
T.bres = null
Services.exportBackup("secret1", function(ok, r) { T.bres = [ok, r] })
---
void 0
---
expect(T.bres && T.bres[0] && T.bres[1].indexOf("Soarr backup ") === 0 && Services.backupFiles().length === 1,
       "backup: written: " + JSON.stringify(T.bres))
T.bfile = Services.backupFiles()[0]
T.rres = null
Services.restoreBackup(T.bfile.path, "wrong", function(ok, r) { T.rres = [ok, r] })
---
void 0
---
expect(T.rres && !T.rres[0] && T.rres[1] === "Wrong password, or not a Soarr backup", "backup: wrong password refused: " + JSON.stringify(T.rres))
// Restore overwrites everything: a server added and a setting changed after the backup are gone again
T.keyBefore = Services.services.filter(function(s) { return s.type === "sonarr" })[0].apiKey
T.after = Services.save({ type: "radarr", name: "After the backup", url: "http://127.0.0.1:8765", apiKey: "k1" })
Services.setSetting("qbit.sort", "name-after-backup")
T.rp = pageStack.push("$P/RestorePage.qml")
---
expect(T.rp.files.length === 1, "restore page: the backup listed")
T.rd = T.rp.ask(T.rp.files[0])
---
T.rd.password = "secret1"
T.rd.accept()
---
void 0
---
void 0
---
expect(Services.services.length === T.nBefore && !Services.get(T.after).id
       && Services.services.filter(function(s) { return s.type === "sonarr" })[0].apiKey === T.keyBefore,
       "restore: servers overwritten, keys back")
expect(Services.setting("qbit.sort", "") !== "name-after-backup", "restore: settings overwritten too: " + Services.setting("qbit.sort", ""))
expect(top() !== T.rp, "restore page: closes after restoring")
---
// --- Manual import: a stuck download's files, one matched by hand (series → season → episode), then imported
T.mson = Services.services.filter(function(s) { return s.type === "sonarr" })[0]
app.store.loadLibrary(T.mson, 0)
T.mi = pageStack.push("$P/arr/ManualImportPage.qml", { service: T.mson, downloadId: "dl-tv", title: "The Expanse S01E03" })
---
void 0
---
expect(T.mi.items.length === 2 && T.mi.chosen.length === 0, "manual import: two files, the rejected one not selected")
T.mi.toggle(0)
expect(T.mi.chosen.length === 1, "manual import: selected by a tap")
T.mi.choose(1)
---
expect(top().keys && top().keys.indexOf("1") >= 0, "manual import: pick the series")
top().picked("1"); pageStack.pop()
---
void 0
---
expect(top().keys && top().keys.indexOf("1") >= 0, "manual import: pick the season: " + (top().keys || []).join(","))
top().picked("1"); pageStack.pop()
---
void 0
---
expect(top().episodes && top().episodes.length === 3 && !top().canAccept, "manual import: the season's episodes")
top().toggle(102)
top().accept(); pageStack.pop()
---
expect(T.mi.chosen.length === 2 && T.mi.items[1].episodes.length === 1 && T.mi.items[1].episodes[0].id === 102, "manual import: matched by hand: " + T.mi.items[1].episodes.map(function(e) { return e.id }).join(","))
T.mi.doImport()
---
void 0
---
void 0
---
expect(top() !== T.mi, "manual import: started, back to the queue (status " + T.mi.status + ", importing " + T.mi.importing + ")")
---
// --- Manual import, Lidarr: the unmatched file matched by hand (artist → album → track on its monitored release)
T.milId = Services.save({ type: "lidarr", name: "Lidarr MI", url: "http://127.0.0.1:8765", apiKey: "k1" })
T.mil = Services.get(T.milId)
app.store.loadLibrary(T.mil, 0)
T.mi = pageStack.push("$P/arr/ManualImportPage.qml", { service: T.mil, downloadId: "dl-music", title: "Abbey Road" })
---
void 0
---
expect(T.mi.items.length === 2 && T.mi.chosen.length === 0 && T.mi.chooseText === "Choose album and track…",
       "lidarr manual import: two files, the rejected one not selected")
T.mi.choose(1)
---
expect(top().keys && top().keys.indexOf("2") >= 0, "lidarr manual import: pick the artist: " + (top().keys || []).join(","))
top().picked("2"); pageStack.pop()
---
void 0
---
expect(top().keys && top().keys.indexOf("21") >= 0, "lidarr manual import: pick the album: " + (top().keys || []).join(","))
top().picked("21"); pageStack.pop()
---
void 0
---
expect(top().keys && top().keys.join(",") === "2111,2112" && top().labels["2112"] === "2. Something",
       "lidarr manual import: the release's tracks: " + (top().keys || []).join(","))
top().picked("2112"); pageStack.pop()
---
expect(T.mi.chosen.length === 1 && T.mi.items[1].albumReleaseId === 211 && T.mi.items[1].tracks[0].id === 2112
       && T.mi.items[1].disableReleaseSwitching === true, "lidarr manual import: matched by hand")
T.mi.doImport()
---
void 0
---
expect(top() !== T.mi, "lidarr manual import: started")
Services.remove(T.milId)
---
// --- Manual import, Chaptarr: the audiobook matched by hand (author → audiobook; its monitored audiobook edition)
T.micId = Services.save({ type: "chaptarr", name: "Chaptarr MI", url: "http://127.0.0.1:8765/ch", apiKey: "k1" })
T.mic = Services.get(T.micId)
app.store.loadLibrary(T.mic, 0)
T.mi = pageStack.push("$P/arr/ManualImportPage.qml", { service: T.mic, downloadId: "dl-book", title: "Books" })
---
void 0
---
expect(T.mi.items.length === 2 && T.mi.chosen.length === 1, "chaptarr manual import: the matched ebook selected")
T.mi.choose(1)
---
expect(top().keys && top().keys.indexOf("1") >= 0, "chaptarr manual import: pick the author")
top().picked("1"); pageStack.pop()
---
void 0
---
expect(top().keys && top().keys.indexOf("12") >= 0 && top().keys.indexOf("11") < 0,
       "chaptarr manual import: only audiobooks offered: " + (top().keys || []).join(","))
top().picked("12"); pageStack.pop()
---
void 0
---
expect(T.mi.chosen.length === 2 && T.mi.items[1].editionId === 122, "chaptarr manual import: the audiobook edition: " + T.mi.items[1].editionId)
pageStack.pop()
Services.remove(T.micId)
---
// --- Search libraries (overview pull-down): titles from every library, under their service
T.ls = pageStack.push("$P/arr/LibrarySearchPage.qml")
---
void 0
---
T.ls.search = "the"
---
void 0
---
expect(T.ls.found > 0 && T.ls.arrs.length > 0, "search libraries: found " + T.ls.found + " in " + T.ls.arrs.length + " libraries")
T.ls.search = "zzzz-nothing"
---
void 0
---
expect(T.ls.found === 0, "search libraries: nothing found")
pageStack.pop()
---
// --- Blocklist: entries with the reason, one removed (after the countdown)
T.bls = Services.services.filter(function(s) { return s.type === "sonarr" })[0]
T.blp = pageStack.push("$P/arr/BlocklistPage.qml", { service: T.bls })
---
void 0
---
expect(T.blp.records.length >= 1 && T.blp.total === T.blp.records.length, "blocklist: entries: " + T.blp.records.length)
T.blCount = T.blp.records.length
T.blp.remove(T.blp.records[0])
---
void 0
---
expect(T.blp.records.length === T.blCount - 1 && T.blp.total === T.blCount - 1, "blocklist: one removed")
pageStack.pop()
---
// --- Test all connections: every service at once, home or outside, how fast, or the error
T.cp = pageStack.push("$P/ConnectionsPage.qml")
---
void 0
---
T.cpr = Services.services.map(function(s) { return T.cp.results[s.id] })
expect(T.cp.running === 0 && T.cpr.length === Services.services.length && T.cpr.every(function(r) { return r && !r.running })
       && T.cpr.some(function(r) { return r.ok && r.ms >= 0 && r.away === false }),
       "connections: all tested: " + T.cpr.map(function(r) { return r ? (r.ok ? "ok" : r.message) : "-" }).join(", "))
pageStack.pop()
---
// --- Wake-on-LAN: a MAC address per server (Add server), woken by hand; automatic only when switched on
T.wsv = T.dash.openAddServer()
---
T.wsv.addressText = "wol.lan"
T.wsv.pick("sonarr", true)
T.wsv.macText = "aa:bb:cc"
expect(!T.wsv.canAccept, "wol: a broken MAC address blocks saving")
T.wsv.macText = "AA:BB:CC:DD:EE:01"
expect(T.wsv.canAccept, "wol: a MAC address")
T.wsv.accept(); pageStack.pop()
T.dash.status = 0; T.dash.status = 2
---
while (top() !== T.dash) { if (top().reject) top().reject(); pageStack.pop() }
---
expect(T.dash.wolMac("wol.lan") === "AA:BB:CC:DD:EE:01", "wol: kept for the server")
expect(T.dash.serverBar().wakeHosts.indexOf("wol.lan") >= 0, "wol: offered in the server bar")
expect(T.dash.wake("wol.lan", true) === true, "wol: wake-up sent by hand")
expect(T.dash.wake("wol.lan", false) === false, "wol: not automatically again within 5 minutes")
// Every setting goes into the settings backup: these new ones too (and come back on restore)
Services.setSetting("wolAuto", true)
Services.setSetting("webUiIn", "app")
T.wolSvc = Services.get(Services.services.filter(function(s) { return s.url.indexOf("//wol.lan:") >= 0 })[0].id)
T.wolSvc.hidden = true; T.wolSvc.webUi = "browser"; Services.save(T.wolSvc)
T.bk2 = null
Services.exportBackup("pw-all", function(ok, r) { T.bk2 = [ok, r] })
---
void 0
---
expect(T.bk2 && T.bk2[0], "backup with the new settings written")
T.bk2path = Services.backupFiles()[0].path
Services.setSetting("wolAuto", false); Services.setSetting("webUiIn", "browser"); T.dash.setWol("wol.lan", "")
T.rs2 = null
Services.restoreBackup(T.bk2path, "pw-all", function(ok, r) { T.rs2 = [ok, r] })
---
void 0
---
T.wolBack = Services.services.filter(function(s) { return s.url.indexOf("//wol.lan:") >= 0 })[0]
expect(T.rs2 && T.rs2[0] && String(Services.setting("wolAuto", false)) === "true" && Services.setting("webUiIn", "") === "app"
       && T.dash.wolMac("wol.lan") === "AA:BB:CC:DD:EE:01" && T.wolBack && T.wolBack.hidden === true && T.wolBack.webUi === "browser",
       "backup: Wake-on-LAN, web interfaces and hidden services come back")
Services.setSetting("wolAuto", false); Services.setSetting("webUiIn", "browser")
T.wolIds = Services.services.filter(function(s) { return s.url.indexOf("//wol.lan:") >= 0 }).map(function(s) { return s.id })
T.wolIds.forEach(function(id) { Services.remove(id) })
T.dash.setWol("wol.lan", "")
---
// --- Download details: a torrent's files, trackers and peers; an NZBGet download's log
T.dq = Services.services.filter(function(s) { return s.type === "qbittorrent" })[0]
T.ddp = pageStack.push("$P/download/DownloadDetailsPage.qml", { service: T.dq, itemId: "aaa", title: "ubuntu" })
---
void 0
---
expect(T.ddp.details.files.length === 2 && T.ddp.details.trackers.length === 2 && T.ddp.details.peers.length === 1,
       "details: torrent files, trackers, peers")
pageStack.pop()
T.dn = Services.services.filter(function(s) { return s.type === "nzbget" })[0]
T.ddn = pageStack.push("$P/download/DownloadDetailsPage.qml", { service: T.dn, itemId: "101", title: "show" })
---
void 0
---
expect(T.ddn.details.log.length === 2 && T.ddn.details.log[1].kind === "ERROR" && T.ddn.details.files.length === 1,
       "details: NZBGet log with the error")
pageStack.pop()
---
// --- Select several in the library: taps select instead of opening; monitor, then delete (asked, with a countdown)
T.selSvc = Services.services.filter(function(s) { return s.type === "sonarr" })[0]     // the mock Radarr is gone by now
app.store.loadLibrary(T.selSvc, 0)
T.sel = pageStack.push("$P/arr/MediaListPage.qml", { service: T.selSvc })
---
void 0
---
void 0
---
expect(T.sel.shown.length > 0, "select: the library is there: " + T.sel.shown.length)
T.sel.startSelecting()
T.sel.openItem(T.sel.shown[0])
expect(T.sel.selecting && T.sel.pickedIds.length === 1 && top() === T.sel, "select: a tap selects, doesn't open")
T.sel.openItem(T.sel.shown[0])
expect(T.sel.pickedIds.length === 0, "select: a second tap deselects")
T.sel.selectAllShown()
expect(T.sel.pickedIds.length === T.sel.shown.length, "select: all shown")
T.sel.monitorPicked(true)
---
void 0
---
expect(!T.sel.selecting, "select: monitored, selection ends")
T.sel.startSelecting(); T.sel.toggle(T.sel.shown[0].id)
T.dmd = T.sel.askDelete()
---
expect(T.dmd.count === 1 && !T.dmd.deleteFiles, "select: delete asks first, files kept by default")
T.dmd.deleteFiles = true
T.dmd.accept(); pageStack.pop()
---
void 0
---
expect(!T.sel.selecting, "select: deleted after the countdown")
T.sel.stopSelecting()
pageStack.pop()
---
// --- First start after a restore: the welcome dialog's switches show the restored settings, so Start keeps them
Services.setSetting("webUiIn", "app")
Services.onlineDiscover = true
T.wr = pageStack.push("$P/WelcomeDialog.qml")
---
T.wr.takeRestored()
expect(T.wr.online === true && T.wr.webUiInApp === true, "welcome after restore: switches show the restored settings")
T.wr.accept()
expect(Services.onlineDiscover === true && Services.setting("webUiIn", "") === "app", "welcome after restore: Start keeps them")
pageStack.pop()
Services.onlineDiscover = false; Services.setSetting("webUiIn", "browser")
app.goDiscover = false
---
// --- rTorrent: the same torrent page (XML-RPC), Stop wording, no alternative speed
T.rtId = Services.save({ type: "rtorrent", name: "rTorrent", url: "http://127.0.0.1:8765" })
T.rtp = pageStack.push("$P/download/TorrentPage.qml", { service: Services.get(T.rtId) })
---
void 0
---
expect(T.rtp.all.length >= 1 && T.rtp.v5 && !T.rtp.hasAlt && T.rtp.transfer, "rtorrent: torrents over XML-RPC, Stop wording, no alternative speed: " + T.rtp.all.length + " " + T.rtp.loadError)
pageStack.pop()
Services.remove(T.rtId)
---
// --- Seerr: pending requests with their titles (from Seerr), approve one
T.seId = Services.save({ type: "seerr", name: "Seerr", url: "http://127.0.0.1:8765/se", apiKey: "k1" })
T.sep = pageStack.push("$P/seerr/SeerrPage.qml", { service: Services.get(T.seId) })
---
void 0
---
expect(T.sep.records.length === 2 && T.sep.counts && T.sep.counts.pending === 2 && T.sep.name(T.sep.records[0]).indexOf("(") > 0,
       "seerr: pending requests with titles: " + T.sep.records.map(function(r) { return T.sep.name(r) }).join(", "))
T.sep.setFilter("all")
---
void 0
---
expect(T.sep.records.length >= 3, "seerr: all requests: " + T.sep.records.length)
pageStack.pop()
Services.remove(T.seId)
---
// --- Tautulli: now playing (with the image proxy), history, most watched
T.ttId = Services.save({ type: "tautulli", name: "Tautulli", url: "http://127.0.0.1:8765/tt", apiKey: "k1" })
T.ttp = pageStack.push("$P/tautulli/TautulliPage.qml", { service: Services.get(T.ttId) })
---
void 0
---
expect(T.ttp.now && T.ttp.rows.length === 2, "tautulli: now playing: " + T.ttp.rows.length + " " + T.ttp.loadError)
T.ttp.setView("history")
---
void 0
---
expect(T.ttp.rows.length === 1 && T.ttp.historyTotal === 1, "tautulli: history")
T.ttp.setView("stats")
---
void 0
---
expect(T.ttp.stats.length === 2, "tautulli: most watched (empty lists left out)")
pageStack.pop()
Services.remove(T.ttId)
---
// --- Tracearr: the same page as Tautulli (now playing, history by cursor with "Load more", most watched)
T.taId = Services.save({ type: "tracearr", name: "Tracearr", url: "http://127.0.0.1:8765/ta", apiKey: "trr_pub_k1" })
T.tap = pageStack.push("$P/tautulli/TautulliPage.qml", { service: Services.get(T.taId) })
---
void 0
---
expect(T.tap.tracearr && T.tap.now && T.tap.rows.length >= 1, "tracearr: now playing: " + T.tap.rows.length + " " + T.tap.loadError)
T.tap.setView("history")
---
void 0
---
expect(T.tap.rows.length === 2 && T.tap.historyMore && T.tap.historyLine(T.tap.rows[0]).indexOf("soarr · Test phone") === 0,
       "tracearr: history, a page and more: " + T.tap.rows.length)
T.tap.load()
---
void 0
---
expect(T.tap.rows.length === 3 && !T.tap.historyMore, "tracearr: history, the next page: " + T.tap.rows.length)
T.tap.setView("stats")
---
void 0
---
expect(T.tap.stats.length === 1 && T.tap.stats[0].rows.length === 2, "tracearr: most watched (the empty shows list left out)")
pageStack.pop()
Services.remove(T.taId)
---
// --- Jackett: indexers (an error shown), test all one by one, search with "Didn't answer"
T.jkId = Services.save({ type: "jackett", name: "Jackett", url: "http://127.0.0.1:8765/jk", apiKey: "k1", password: "jpw" })
T.jkp = pageStack.push("$P/jackett/JackettPage.qml", { service: Services.get(T.jkId) })
---
void 0
---
expect(T.jkp.list.length === 2 && T.jkp.list[1].last_error === "Request timed out", "jackett: indexers: " + T.jkp.list.length + " " + T.jkp.loadError)
T.jkp.testAll()
---
void 0
---
expect(T.jkp.testing === 0, "jackett: tested all")
T.jks = pageStack.push("$P/IndexerSearchPage.qml", { service: Services.get(T.jkId) })
---
T.jks.search("debian")
---
void 0
---
expect(T.jks.results.length === 2 && T.jks.failedIndexers.length === 1 && T.jks.line(T.jks.results[1]).indexOf("40 seeders") > 0
       && T.jks.results[0].title.indexOf("Ubuntu") === 0,
       "jackett search: " + T.jks.results.length + " " + T.jks.searchError)
pageStack.pop(); pageStack.pop()
Services.remove(T.jkId)
---
// --- One Newznab feed: the search page with its categories; usenet grabs and torrent seeders in the line
T.nzId = Services.save({ type: "newznab", name: "NZBgeek", url: "http://127.0.0.1:8765/nz", apiKey: "k1" })
T.nzs = pageStack.push("$P/IndexerSearchPage.qml", { service: Services.get(T.nzId) })
---
void 0
---
expect(T.nzs.oneNewznab && T.nzs.categories.keys.join(",") === ",2000,2040,7000,7020", "newznab: its own categories: " + T.nzs.categories.keys.join(","))
T.nzs.category = "7000"
T.nzs.search("debian")
---
void 0
---
expect(T.nzs.results.length === 2 && T.nzs.line(T.nzs.results[0]).indexOf("22 grabs") > 0
       && T.nzs.line(T.nzs.results[1]).indexOf("9 seeders") > 0, "newznab search: " + T.nzs.results.length + " " + T.nzs.searchError)
pageStack.pop()
Services.remove(T.nzId)
---
// --- Search indexers (overview): all at once (two Newznab indexers and Jackett), then one indexer (its own
// categories, remembered)
T.si1 = Services.save({ type: "newznab", name: "Geek", url: "http://127.0.0.1:8765/nz", apiKey: "k1" })
T.si2 = Services.save({ type: "newznab", name: "Finder", url: "http://localhost:8765/nz", apiKey: "k1" })
T.si3 = Services.save({ type: "jackett", name: "Jackett S", url: "http://127.0.0.1:8765/jk", apiKey: "k1", password: "jpw" })
Services.setSetting("indexerSearchIn", "all")
T.sip = pageStack.push("$P/IndexerSearchPage.qml", { several: true })
---
void 0
---
expect(T.sip.targets.length >= 4 && T.sip.target === "all" && T.sip.sources.length >= 3 && T.sip.categories.keys.indexOf("7020") > 0,
       "search indexers: all, targets " + T.sip.targets.length + ", categories: " + T.sip.categories.keys.join(","))
T.sip.category = "2000"
T.sip.search("debian")
---
void 0
---
expect(!T.sip.searching && T.sip.results.length === 4 && T.sip.failedIndexers.join(";").indexOf("SlowTracker") >= 0,
       "search indexers: merged, the same releases from both Newznab indexers once: " + T.sip.results.length + " " + T.sip.failedIndexers.join(";"))
T.sip.setTarget(T.si2)
---
void 0
---
expect(T.sip.sources.length === 1 && T.sip.sources[0].id === T.si2 && T.sip.results.length === 2
       && T.sip.categories.keys.join(",") === ",2000,2040,7000,7020" && Services.setting("indexerSearchIn", "") === T.si2,
       "search indexers: one indexer, its categories, remembered: " + T.sip.results.length + " " + T.sip.categories.keys.join(","))
pageStack.pop()
Services.setSetting("indexerSearchIn", "all")
Services.remove(T.si1); Services.remove(T.si2); Services.remove(T.si3)
---
// --- Mylar3: library, a comic (want an issue, pause), wanted / this week / history, add a comic
T.myId = Services.save({ type: "mylar3", name: "Mylar3", url: "http://127.0.0.1:8765/my", apiKey: "k1" })
T.myp = pageStack.push("$P/mylar/MylarPage.qml", { service: Services.get(T.myId) })
---
void 0
---
expect(T.myp.all.length === 2 && T.myp.loadError === "", "mylar3: library: " + T.myp.all.length + " " + T.myp.loadError)
T.myc = pageStack.push("$P/mylar/MylarComicPage.qml", { service: Services.get(T.myId), comicId: "160511", comic: T.myp.all[0] })
---
void 0
---
expect(T.myc.issues.length === 4 && T.myc.comic.publisher === "DC Comics", "mylar3: comic and its issues: " + T.myc.issues.length)
T.myc.issueAction(T.myc.issues[1], true)
---
void 0
---
expect(T.myc.issues[1].status === "Wanted", "mylar3: an issue wanted: " + T.myc.issues[1].status)
T.myc.comicAction(function(a, s, id, cb) { a.call(s, "GET", "?cmd=pauseComic&id=" + id, null, cb) }, "Paused")
---
void 0
---
expect(T.myc.paused, "mylar3: paused")
pageStack.pop()
T.myl = pageStack.push("$P/mylar/MylarListPage.qml", { service: Services.get(T.myId), view: "wanted" })
---
void 0
---
expect(T.myl.rows.length >= 1 && T.myl.title(T.myl.rows[0]).indexOf("#27") > 0, "mylar3: wanted: " + T.myl.rows.length)
T.myl.setView("history")
---
void 0
---
expect(T.myl.rows.length === 1 && T.myl.line(T.myl.rows[0]).indexOf("NZBgeek") > 0, "mylar3: history: " + T.myl.line(T.myl.rows[0] || {}))
T.myl.setView("upcoming")
---
void 0
---
expect(T.myl.rows.length === 1, "mylar3: this week")
pageStack.pop()
T.mya = pageStack.push("$P/mylar/MylarAddPage.qml", { service: Services.get(T.myId) })
---
T.mya.search("saga")
---
void 0
---
expect(T.mya.results.length === 2 && T.mya.have["49901"] === true, "mylar3: find, Saga marked in the library: " + T.mya.results.length)
T.mya.add(T.mya.results[1])
---
void 0
---
expect(T.mya.have["83140"] === true, "mylar3: added")
pageStack.pop(); pageStack.pop()
---
// --- Discover comics: ComicVine rows (with the key), a series' details, add to Mylar3
Services.onlineComics = true
Services.setComicVineKey("cvkey")
T.cdp = pageStack.push("$P/mylar/ComicDetailPage.qml", { seed: { volumeId: "160511", title: "Absolute Wonder Woman" }, serviceId: T.myId })
---
void 0
---
expect(T.cdp.info && T.cdp.info.publisher === "DC Comics" && T.cdp.info.description.indexOf("Second & last.") > 0, "comics: details " + T.cdp.loadError)
T.cdp.add()
---
void 0
---
expect(T.cdp.added, "comics: added to Mylar3")
pageStack.pop()
expect(app.discoverKinds.indexOf("comics") >= 0, "comics: a Discover tab with a Mylar3 and the switch on: " + app.discoverKinds.join(","))
Services.onlineComics = false
Services.setComicVineKey("")
Services.remove(T.myId)
---
// --- Tankarr: library, a series (its volumes, ignore one, monitoring), wanted / queue, add a series
T.tkId = Services.save({ type: "tankarr", name: "Tankarr", url: "http://127.0.0.1:8765/tk", apiKey: "k1" })
T.tkp = pageStack.push("$P/tankarr/TankarrPage.qml", { service: Services.get(T.tkId) })
---
void 0
---
expect(T.tkp.all.length === 2 && T.tkp.loadError === "", "tankarr: library: " + T.tkp.all.length + " " + T.tkp.loadError)
T.tkp.filter = "titan"
expect(T.tkp.shown.count === 1 && T.tkp.all[T.tkp.shown.get(0).idx].title === "ATTACK ON TITAN", "tankarr: filter by title: " + T.tkp.shown.count)
T.tkp.filter = "kyojin"
expect(T.tkp.shown.count === 1, "tankarr: filter by the original title")
T.tkp.filter = ""
T.tks = pageStack.push("$P/tankarr/TankarrSeriesPage.qml", { service: Services.get(T.tkId), seriesId: T.tkp.all[0].id, info: T.tkp.all[0] })
---
void 0
---
expect(T.tks.books.length === 4 && T.tks.info.title === "ATTACK ON TITAN", "tankarr: series and its volumes: " + T.tks.books.length + " " + T.tks.loadError)
T.tks.setVolume(T.tks.books[3], "ignored")
---
void 0
---
expect(T.tks.books[3].ignored === true && T.tks.books[3].volume_monitor_state === "ignored", "tankarr: a volume ignored")
T.tks.action(function(a, s, id, cb) { a.call(s, "POST", "/api/manga/" + id + "/search", {}, cb) }, "Searching")
---
void 0
---
pageStack.pop()
T.tkl = pageStack.push("$P/tankarr/TankarrListPage.qml", { service: Services.get(T.tkId), view: "wanted" })
---
void 0
---
expect(T.tkl.rows.length === 1 && T.tkl.line(T.tkl.rows[0]).indexOf("Volume 3") > 0, "tankarr: wanted: " + T.tkl.rows.length + " " + (T.tkl.rows[0] ? T.tkl.line(T.tkl.rows[0]) : T.tkl.loadError))
T.tkl.setView("queue")
---
void 0
---
expect(T.tkl.rows.length === 5 && T.tkl.line(T.tkl.rows[0]).indexOf("25 %") >= 0 && T.tkl.line(T.tkl.rows[1]).indexOf("Ready to import") === 0,
       "tankarr: queue: " + T.tkl.rows.length + " " + (T.tkl.rows[1] ? T.tkl.line(T.tkl.rows[1]) : T.tkl.loadError))
T.tkl.torrentAction(T.tkl.rows[1].x, false)
---
void 0
---
expect(T.tkl.rows[1].x.status === "imported" && !T.tkl.busy[4], "tankarr: a torrent imported: " + T.tkl.rows[1].x.status)
T.tkl.torrentAction(T.tkl.rows[2].x, true)
---
void 0
---
expect(T.tkl.rows[2].x.status === "queued", "tankarr: a failed torrent retried: " + T.tkl.rows[2].x.status)
pageStack.pop()
T.tka = pageStack.push("$P/tankarr/TankarrAddPage.qml", { service: Services.get(T.tkId) })
---
T.tka.search("dragon ball")
---
void 0
---
expect(T.tka.results.length === 2 && T.tka.results[0].in_library === true, "tankarr: find: " + T.tka.results.length + " " + T.tka.searchError)
T.tka.add(T.tka.results[1])
---
void 0
---
expect(T.tka.added["mb:21481"] === true, "tankarr: added")
pageStack.pop(); pageStack.pop()
---
// --- Discover manga: AniList details, matched in Tankarr by AniList id (already in the library), the Discover tab
Services.onlineManga = true
T.mdp = pageStack.push("$P/tankarr/MangaDetailPage.qml", { seed: { anilistId: "30042", title: "Dragon Ball" }, serviceId: T.tkId })
---
void 0
---
void 0
---
expect(T.mdp.info && T.mdp.info.authors.join() === "Akira Toriyama" && T.mdp.inLibrary && T.mdp.match.library_manga_id === "8878cd6e",
       "manga: details and the Tankarr match: " + T.mdp.loadError + " " + T.mdp.matchError)
pageStack.pop()
expect(app.discoverKinds.indexOf("manga") >= 0, "manga: a Discover tab with a Tankarr and the switch on: " + app.discoverKinds.join(","))
Services.setSetting("mangaGenres", JSON.stringify(["Horror"]))
Services.setSetting("discoverKind", "manga")
T.mgd = pageStack.push("$P/arr/DiscoverPage.qml")
---
void 0
---
T.mt = function(i) { return T.mgd.mangaRow(i).items.map(function(x) { return x.title + (x.inLibrary ? "*" : "") }).join(",") }
expect(T.mgd.manga && T.mgd.mangaRows.join(",") === "trending,popular,top,genre:Horror", "manga tab: rows " + T.mgd.mangaRows.join(","))
expect(T.mgd.recentRow() && T.mgd.recentRow().items.length === 1 && T.mgd.recentRow().items[0].title === "ATTACK ON TITAN",
       "manga tab: recently downloaded from Tankarr: " + (T.mgd.recentRow() ? T.mgd.recentRow().items.map(function(x) { return x.title }).join() : "none"))
T.mgd.open(T.mgd.recentRow().items[0])
---
void 0
---
expect(top().seriesId === "d05ed5d1-edd9-4db9-a3af-de8c7270c345", "manga tab: a recent tile opens the series in Tankarr")
pageStack.pop()
expect(T.mt(0) === "Blink Master of the Magic Academy,Dragon Ball*" && T.mt(2) === "Berserk,One Piece" && T.mt(3) === "Chainsaw Man",
       "manga rows: " + T.mt(0) + " | " + T.mt(2) + " | " + T.mt(3))
T.mgd.open(T.mgd.mangaRow(2).items[0])
---
void 0
---
expect(top().seed.title === "Berserk" && top().serviceId === T.tkId, "manga tab: a tile opens its page")
pageStack.pop(); pageStack.pop()
Services.setSetting("discoverKind", "")
Services.setSetting("mangaGenres", "[]")
Services.onlineManga = false
expect(app.discoverKinds.indexOf("manga") < 0, "manga: no tab with the switch off")
Services.remove(T.tkId)
---
// --- Proxmox and Unraid (built from their API docs; mock only)
T.pxId = Services.save({ type: "proxmox", name: "Proxmox", url: "http://127.0.0.1:8765/px", apiKey: "root@pam!soarr=secret" })
T.pxp = pageStack.push("$P/server/ProxmoxPage.qml", { service: Services.get(T.pxId) })
---
void 0
---
expect(T.pxp.res && T.pxp.res.nodes.length === 1 && T.pxp.res.guests.length === 2, "proxmox: node and guests (template left out)")
pageStack.pop()
Services.remove(T.pxId)
T.urId = Services.save({ type: "unraid", name: "Unraid", url: "http://127.0.0.1:8765/ur", apiKey: "k1" })
T.urp = pageStack.push("$P/server/UnraidPage.qml", { service: Services.get(T.urId) })
---
void 0
---
expect(T.urp.arr && T.urp.arr.disks.length === 2 && T.urp.rows.length >= 2, "unraid: array, disks, containers and VMs: " + T.urp.rows.length + " " + T.urp.vmError)
pageStack.pop()
Services.remove(T.urId)
