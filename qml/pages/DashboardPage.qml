import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../js/Downloads.js" as Downloads
import "../js/Indexers.js" as Indexers
import "../js/Arr.js" as Arr
import "../js/ServerInfo.js" as ServerInfo
import "../components"

Page {
    id: page
    allowedOrientations: Orientation.All

    // Bumped on rebuild: answers for an earlier list are dropped
    // (a service may have been edited while its request was in flight).
    property int generation: 0
    // sid -> true while a summary request is out; a slow or unreachable
    // server must not pile up a request per timer tick.
    property var pending: ({})

    // --- Wake-on-LAN: a MAC address per server (setting "wol.<host>", Add/Edit server); woken by hand from a row's
    // menu or the server bar, and automatically only when switched on in Settings ("wolAuto"): a server that doesn't
    // answer gets a wake-up, at most every 5 minutes
    function setWol(host, mac) { if (host) Services.setSetting("wol." + host.toLowerCase(), String(mac || "").trim()) }
    function wolMac(host) { return host ? String(Services.setting("wol." + host.toLowerCase(), "") || "") : "" }
    property var woken: ({})             // host -> ms of the last wake-up
    function wake(host, byHand) {
        var mac = wolMac(host)
        if (!mac) return false
        if (!byHand && woken[host] && Date.now() - woken[host] < 300000) return false
        woken[host] = Date.now()
        var ok = Api.wakeOnLan(mac)
        app.notify(ok ? qsTr("Wake-up sent to %1").arg(host) : qsTr("Couldn't send the wake-up to %1").arg(host))
        return ok
    }
    // Instant start: each row's last line (Services.cacheRead "overview": sid -> {key, summary, healthy}), shown until
    // the fresh one comes; a service pointed elsewhere since (other key) starts with "Connecting…"
    property var rowCache: Services.cacheRead("overview") || ({})
    Timer { id: rowCacheSave; interval: 3000; onTriggered: Services.cacheWrite("overview", page.rowCache) }
    // Attached to the right (swipe right-to-left): Discover when it is on (Downloads then hangs off Discover),
    // else Downloads when there is a downloader.
    readonly property bool discoverOn: app.discoverOn
    readonly property bool hasDownloaders: Services.services.some(Downloads.isDownloader)
    property string attached: ""             // "discover" | "downloads" | ""
    function syncDiscover() {
        var want = discoverOn ? "discover" : hasDownloaders ? "downloads" : ""
        if (want === attached && !!want === canNavigateForward) return
        if (canNavigateForward) pageStack.popAttached()
        attached = want
        if (want) pageStack.pushAttached(Qt.resolvedUrl(want === "discover" ? "arr/DiscoverPage.qml"
                                                                            : "download/DownloadsPage.qml"))
    }
    // Shortcuts (app.goDiscover / app.goDownloads): go forward to what was asked for
    function goOn() {
        if (app.goAddServer) {                              // first start: straight on to adding the server
            app.goAddServer = false
            if (!Services.services.length) return firstServer.restart()
        }
        if (app.goDiscover && attached !== "discover") app.goDiscover = false   // nothing to go to: don't jump later
        if (app.goDiscover && attached === "discover") {   // start page, or just switched on in the welcome dialog
            app.goDiscover = false
            pageStack.navigateForward(PageStackAction.Immediate)
        } else if (app.goDownloads && attached) {
            if (attached === "downloads") app.goDownloads = false     // else Discover goes on from there
            pageStack.navigateForward(PageStackAction.Immediate)
        }
    }
    onStatusChanged: {
        if (status !== PageStatus.Active) return
        syncDiscover()
        loadServer(60000)
        if (setupQueue.length) return setupNext.restart()       // Add server: the next service's dialog
        goOn()
    }
    Connections {
        target: Services
        onPrefsChanged: if (page.status === PageStatus.Active) page.syncDiscover()
        onServicesChanged: if (page.status === PageStatus.Active) page.syncDiscover()
    }

    readonly property bool hasArr: Services.services.some(function(s) { return Arr.isArr(s) })
    readonly property bool hasIndexers: Indexers.all(Services.services).length > 0

    function rebuild() {
        generation++
        pending = {}
        svcModel.clear()
        // Hidden services (Edit service) stay off the overview; Settings lists them
        var list = Services.services.filter(function(s) { return !s.hidden })
        // Stable sort by category, keeps the user's order inside a category.
        list = list.map(function(s, i) { return { s: s, i: i } })
        list.sort(function(a, b) {
            return (Logic.categoryIndex(a.s.type) - Logic.categoryIndex(b.s.type)) || (a.i - b.i)
        })
        for (var i = 0; i < list.length; i++) {
            var s = list[i].s
            var c = rowCache[s.id]
            var known = !!c && c.key === Services.cacheKey(s) && typeof c.summary === "string"
            svcModel.append({
                sid: s.id, stype: s.type, name: s.name || Logic.typeLabel(s.type),
                category: Logic.categoryLabel(s.type),
                summary: known ? c.summary : qsTr("Connecting…"), healthy: known ? !!c.healthy : true, away: false
            })
        }
        refresh()
    }

    function refresh() {
        for (var i = 0; i < svcModel.count; i++)
            refreshRow(i)
    }

    function refreshRow(i) {
        var sid = svcModel.get(i).sid
        if (pending[sid])
            return
        pending[sid] = true;   // ";" needed: the next line starts with "("
        (function(idx, svc, gen) {
            Logic.summary(Api, svc, function(ok, text) {
                if (gen !== page.generation)
                    return
                delete page.pending[svc.id]
                if (idx < svcModel.count && svcModel.get(idx).sid === svc.id) {
                    svcModel.setProperty(idx, "summary", text)
                    svcModel.setProperty(idx, "healthy", ok)
                    // Reached through its outside address (away, e.g. over a VPN): the row says so
                    svcModel.setProperty(idx, "away", ok && Api.isAway(svc))
                    page.rowCache[svc.id] = { key: Services.cacheKey(svc), summary: text, healthy: ok }
                    if (!ok && Logic.unreachable(text) && String(Services.setting("wolAuto", false)) === "true")
                        page.wake(Logic.hostOf(svc.url), false)
                    rowCacheSave.restart()
                }
            })
        })(i, Services.get(sid), generation)
    }

    function svcSummary(i) { return svcModel.get(i).summary }   // tests
    function serverBar() { return serverPanel }                  // tests
    function svcRow(sid) {                                       // tests
        for (var i = 0; i < svcModel.count; i++) if (svcModel.get(i).sid === sid) return svcModel.get(i)
        return null
    }

    // Add server: the dialog picks the address and services; saving and the follow-up happen here
    // (a dialog that closes on accept must not own the work)
    property var setupQueue: []          // ids of new services still to get their API key / login
    property int setupTotal: 0
    function openAddServer() {
        var d = pageStack.push(Qt.resolvedUrl("ServerDialog.qml"))
        d.accepted.connect(function() { page.setWol(Logic.parseServer(d.addressText).host, d.macText); page.addServer(d.collect()) })
        return d
    }
    // Edit server: every service on that host at once (address, outside address, which services)
    function openEditServer(host) {
        var d = pageStack.push(Qt.resolvedUrl("ServerDialog.qml"), { editHost: host })
        d.accepted.connect(function() {
            var newHost = Logic.parseServer(d.addressText).host
            if (newHost.toLowerCase() !== host.toLowerCase()) page.setWol(host, "")
            page.setWol(newHost, d.macText)
            page.saveServer(d.plan())
        })
        return d
    }
    // Updates at once; removals after a countdown, and the new services' dialogs only after that (not on top of
    // it, where it can't be seen or cancelled). Cancelled: the unticked services stay, with the new address.
    property var pendingServer: null
    function saveServer(plan) {
        plan.update.forEach(function(s) { Services.save(s) })
        if (!plan.remove.length) return setupAfterEdit(plan)
        // Each countdown finishes its own plan: a second Edit server during a countdown makes Silica run the
        // first one's callback right away, and that must not pick up the new plan.
        pendingServer = plan
        var names = plan.remove.map(function(id) { return Services.get(id).name }).join(", ")
        serverRemorse.execute(qsTr("Removing %1").arg(names), function() { page.finishServer(plan, true) })
    }
    function finishServer(plan, removing) {
        if (!plan || plan.done) return
        plan.done = true
        if (pendingServer === plan) pendingServer = null
        if (removing) plan.remove.forEach(function(id) { Services.remove(id) })
        else plan.keep.forEach(function(s) { Services.save(s) })
        setupAfterEdit(plan, removing ? [] : plan.keep)
    }
    // The key/login round after Edit server: the new services, and with "go through the API keys" all of them
    function setupAfterEdit(plan, kept) {
        var again = plan.reviewKeys ? plan.update.concat(kept || []).map(function(s) { return s.id }) : []
        if (plan.add.length || again.length) addServer(plan.add, again)
    }
    // list: new services to save; again: ids of saved ones to go through as well (first)
    function addServer(list, again) {
        var ids = (again || []).concat(list.map(function(s) { return Services.save(s) }))
        setupTotal = ids.length
        setupQueue = ids
        if (status === PageStatus.Active) setupNext.restart()
    }
    // One service after the other; back (reject) on one of them ends the round, the rest stay without key
    function nextSetup() {
        if (!setupQueue.length || status !== PageStatus.Active) return
        if (pageStack.busy) return setupNext.restart()          // still animating: try again shortly
        var id = setupQueue[0]
        setupQueue = setupQueue.slice(1)
        var svc = Services.get(id)
        if (!svc.id) return nextSetup()
        var d = pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"),
                               { service: svc, step: qsTr("%1 of %2").arg(setupTotal - setupQueue.length).arg(setupTotal) })
        d.rejected.connect(function() { page.setupQueue = [] })
    }
    Timer {
        id: firstServer
        interval: 50                                        // after the welcome dialog's transition
        onTriggered: page.openAddServer()
    }
    Timer {
        id: setupNext
        interval: 50
        onTriggered: page.nextSetup()
    }
    function removeService(id) { Services.remove(id) }

    // Instant start: the server bar's last information, if it was for the same services (refreshed as usual)
    function serverIds() { return Services.services.map(function(s) { return s.id + ":" + Services.cacheKey(s) }).sort().join(",") }
    function restoreServer() {
        var c = Services.cacheRead("server")
        if (c && c.info && c.ids === serverIds() && !serverInfo) serverInfo = c.info
    }

    Component.onCompleted: { app.dashboardPage = page; restoreServer(); rebuild() }

    Connections {
        target: Services
        onServicesChanged: page.rebuild()
    }

    // Queue count or an action on a server elsewhere in the app: update its row
    Connections {
        target: app.store
        onChanged: {
            for (var i = 0; i < svcModel.count; i++)
                if (svcModel.get(i).sid === sid) page.refreshRow(i)
        }
    }

    Timer {
        interval: 15000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.refresh()
    }

    // Server information (the bar at the bottom): disk space, issues, download history. Loaded when the overview
    // becomes active (at most once a minute) and every 5 minutes while it is open.
    readonly property bool hasServerInfo: Services.services.some(function(s) {
        return ServerInfo.hasDisks(s.type) || ServerInfo.hasHealth(s.type) || ServerInfo.isDownloader(s.type)
    })
    property var serverInfo: null
    property double serverAt: 0
    property int serverGen: 0
    function loadServer(maxAgeMs) {
        if (!hasServerInfo || serverPanel.loading) return
        if (maxAgeMs > 0 && Date.now() - serverAt < maxAgeMs) return
        var gen = ++serverGen
        serverPanel.loading = true
        ServerInfo.load(Api, Services.services, function(info) {
            if (typeof page === "undefined" || !page || gen !== page.serverGen) return
            serverPanel.loading = false
            serverAt = Date.now()
            serverInfo = info
            Services.cacheWrite("server", { ids: page.serverIds(), info: info })
        })
    }
    onHasServerInfoChanged: { serverGen++; serverPanel.loading = false; serverInfo = null; serverAt = 0; loadServer(0) }
    Timer {
        interval: 300000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.loadServer(0)
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: ListModel { id: svcModel }
        // room for the server bar, so the last service isn't under it
        footer: Item { width: 1; height: page.hasServerInfo ? serverPanel.barHeight + Theme.paddingLarge : 0 }

        header: PageHeader { title: "Soarr" }

        section.property: "category"
        section.delegate: SectionHeader { text: section }

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: app.openSettings()
            }
            MenuItem {
                text: qsTr("Add single service")
                onClicked: pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"))
            }
            MenuItem {
                text: qsTr("Add server")
                onClicked: page.openAddServer()
            }
            MenuItem {
                text: qsTr("Discover")
                visible: page.discoverOn
                onClicked: app.openDiscover()
            }
            MenuItem {
                text: qsTr("Calendar")
                visible: page.hasArr
                onClicked: app.openCalendar()
            }
            MenuItem {
                text: qsTr("Search libraries")
                visible: page.hasArr
                onClicked: pageStack.push(Qt.resolvedUrl("arr/LibrarySearchPage.qml"))
            }
            MenuItem {
                text: qsTr("Search indexers")
                visible: page.hasIndexers
                onClicked: pageStack.push(Qt.resolvedUrl("IndexerSearchPage.qml"), { several: true })
            }
            MenuItem {
                text: qsTr("Downloads")
                visible: page.hasDownloaders
                onClicked: app.openDownloads()
            }
            MenuItem {
                text: qsTr("Refresh")
                visible: svcModel.count > 0
                onClicked: { page.refresh(); page.loadServer(0) }
            }
        }

        ViewPlaceholder {
            enabled: svcModel.count === 0
            text: Services.services.length ? qsTr("All services are hidden") : qsTr("No services yet")
            hintText: Services.services.length ? qsTr("Show them again in Settings")
                                              : qsTr("Pull down and pick Add server: enter its address once and tick what runs on it")
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeMedium

            // Created when opened, not once per row.
            menu: Component { ContextMenu {
                MenuItem {
                    text: qsTr("Edit")
                    onClicked: pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"), { service: Services.get(sid) })
                }
                MenuItem {
                    text: qsTr("Wake server")
                    visible: page.wolMac(Logic.hostOf(Services.get(sid).url)).length > 0
                    onClicked: page.wake(Logic.hostOf(Services.get(sid).url), true)
                }
                MenuItem {
                    text: qsTr("Edit server")
                    visible: Logic.hostOf(Services.get(sid).url).length > 0
                    onClicked: page.openEditServer(Logic.hostOf(Services.get(sid).url))
                }
                MenuItem {
                    text: qsTr("Move up")
                    onClicked: Services.move(sid, -1)
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        // The menu and its names are gone when the countdown ends: capture the page and id now
                        var p = page, id = sid
                        row.remorseDelete(function() { p.removeService(id) })
                    }
                }
            } }

            ServiceIcon {
                id: rowIcon
                type: stype
                size: Theme.iconSizeMedium
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                anchors {
                    left: rowIcon.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: name
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Logic.typeLabel(stype) + (away ? " · " + qsTr("outside") : "") + " · " + summary
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: healthy ? (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                                   : Theme.errorColor
                }
            }

            // Other services open their web page (browser or inside Soarr); the rest their own pages
            onClicked: Logic.opensOnly(Services.get(sid)) ? app.openOther(Services.get(sid))
                                            : pageStack.push(Qt.resolvedUrl(Logic.pageFor(stype)), { service: Services.get(sid) })
        }

        VerticalScrollDecorator { }
    }

    RemorsePopup {
        id: serverRemorse
        onCanceled: page.finishServer(page.pendingServer, false)
    }

    ServerPanel {
        id: serverPanel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: page.hasServerInfo
        info: page.serverInfo
        lead: app.lookShort
        onWake: page.wake(host, true)
        leadFull: app.lookSentence
        expandedHeight: page.height * 0.7
        onOpened: page.loadServer(0)            // opening it: always fresh (an issue fixed meanwhile is gone)
    }
}
