import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"
import "components"
import "js/Qbit.js" as Qbit
import "js/Logic.js" as Logic
import "js/Discover.js" as Discover
import "js/Summary.js" as Summary

ApplicationWindow {
    id: app
    initialPage: Component { DashboardPage { } }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations

    // Pages report action results here: app.notify(text)
    function notify(text) { if (text) notifier.show(text) }
    // Callback helper for fire-and-forget actions: shows okText or the error.
    function report(okText) {
        return function(ok, status, data, error) { app.notify(ok ? okText : error) }
    }
    // Same for actions on a Sonarr/Radarr server: on success every screen refreshes
    // its counts (app.store.touched).
    function reportFor(service, okText) {
        var svc = service
        return function(ok, status, data, error) {
            app.notify(ok ? okText : error)
            if (ok) store.touched(svc)
        }
    }

    // Magnet links tapped elsewhere and .torrent / .nzb files opened from the downloads (Links: C++
    // LinkHandler, fed over D-Bus or the command line). Torrents go to a torrent client (qBittorrent, Transmission,
    // Deluge, rTorrent), NZBs to NZBGet or SABnzbd: an open
    // add dialog of that kind takes them; else that downloader's page opens with its add dialog (several
    // services: pick one first; none: say so).
    function openLinks() {
        var uris = Links.takePending()
        if (!uris.length) return
        app.activate()
        var nzbs = uris.filter(function(u) { return Qbit.isNzb(u) })
        var torrents = uris.filter(function(u) { return !Qbit.isNzb(u) })
        if (torrents.length) handOver(["qbittorrent", "transmission", "deluge", "rtorrent"], torrents,
                                      qsTr("Add a torrent client (qBittorrent, Transmission, Deluge or rTorrent) to open magnet links and torrent files"))
        if (nzbs.length) handOver(["nzbget", "sabnzbd"], nzbs, qsTr("Add an NZBGet or SABnzbd service to open NZB files"))
    }

    function handOver(types, uris, noneText) {
        if (typeof types === "string") types = [types]
        var top = pageStack.currentPage
        if (top && top.addLinks && types.indexOf(top.downloader) >= 0) return top.addLinks(uris)
        var list = Services.services.filter(function(s) { return types.indexOf(s.type) >= 0 })
        if (!list.length) return notify(noneText)
        if (list.length === 1) return openAddOn(list[0], uris)
        var keys = list.map(function(s) { return s.id }), labels = {}
        list.forEach(function(s) { labels[s.id] = s.name })
        var p = pageStack.push(Qt.resolvedUrl("components/OptionPage.qml"),
                               { title: qsTr("Add to"), keys: keys, labels: labels, current: "" })
        // The picker closes itself after `picked`: open the downloader once it is gone, or that pop would close it
        p.picked.connect(function(id) { app.pendingAdd = { id: id, uris: uris, picker: p } })
    }

    property var pendingAdd: null
    function runPendingAdd() {
        if (!pendingAdd || pageStack.busy || pageStack.currentPage === pendingAdd.picker) return
        var p = pendingAdd
        pendingAdd = null
        openAddOn(Services.get(p.id), p.uris)
    }
    Connections {      // checked just after the stack settles, not while it is changing
        target: pageStack
        onBusyChanged: if (app.pendingAdd) pendingAddTimer.restart()
        onCurrentPageChanged: if (app.pendingAdd) pendingAddTimer.restart()
    }
    Timer { id: pendingAddTimer; interval: 1; onTriggered: app.runPendingAdd() }

    // Opens (or reuses) that service's downloader page, then its add dialog with the links / files.
    function openAddOn(svc, uris) {
        var page = pageStack.currentPage
        if (!page || !page.openAdd || !page.service || page.service.id !== svc.id)
            page = pageStack.push(Qt.resolvedUrl("pages/" + Logic.pageFor(svc.type)), { service: svc },
                                  PageStackAction.Immediate)
        page.openAdd(uris.join("\n"))
    }

    Connections {
        target: Links
        onPendingChanged: app.openLinks()
        onActivateRequested: app.activate()
    }
    Component.onCompleted: { openStart(); openLinks(); lookCheck() }

    // "Since you last looked" (Summary.js): when Soarr opens or comes to the front, what the *arrs did since the
    // last time (setting lastLooked, ms): a short message, and the same in the server bar (lookShort / lookSentence)
    // until the next time. The last look moves to now only when a server answered (else: next time, from the same
    // moment). The cover counts from the same moment while Soarr is in the background (its "Seen" moves it too).
    property string lookShort: ""
    property string lookSentence: ""
    property bool looking: false
    function lookCheck() {
        if (!Services.setupDone || looking) return
        var last = Number(Services.setting("lastLooked", 0)), now = Date.now()
        if (!(last > 0)) return Services.setSetting("lastLooked", now)       // first time: from now on
        looking = true
        Summary.load(Api, Services.services, last, function(s) {
            looking = false
            if (!s.answered) return
            var text = Summary.sentence(s, last, now)
            lookShort = Summary.short(s)            // "" when nothing new: the bar's line from last time goes
            lookSentence = text
            if (text) notify(text)
            Services.setSetting("lastLooked", now)
        })
    }
    Connections {
        target: Qt.application
        onActiveChanged: if (Qt.application.active) app.lookCheck()
    }

    // Discover's tabs (movies, series, music): only the ones switched on that have a service to add to
    readonly property var discoverKinds: Discover.kinds(Services.services, Services.onlineDiscover && Services.hasTmdbKey,
                                                        Services.onlineMusic, Services.onlineBooks, Services.onlineComics,
                                                        Services.onlineManga)
    readonly property bool discoverOn: discoverKinds.length > 0

    // Discover is attached to the overview (DashboardPage): it goes there as soon as the overview is active
    property bool goDiscover: false
    property bool goAddServer: false          // first start without services: Add server right after the welcome
    property Item dashboardPage: null         // set by DashboardPage, always the bottom page

    // Pull-down shortcuts shared by the overview, Discover and Calendar
    function goServices() { if (dashboardPage) pageStack.pop(dashboardPage) }
    function openDiscover() {
        if (!dashboardPage) return
        if (pageStack.currentPage === dashboardPage) return pageStack.navigateForward()
        goDiscover = true                      // DashboardPage goes forward once it is active again
        pageStack.pop(dashboardPage)
    }
    // Downloads: attached after Discover, or after the overview when Discover is off
    property bool goDownloads: false
    function openDownloads() {
        if (!dashboardPage) return
        goDownloads = true
        var top = pageStack.currentPage
        if (top && top.goOn && top.status === PageStatus.Active) top.goOn()    // the overview or Discover
        else pageStack.pop(dashboardPage)                                       // it goes on once active
    }
    function openCalendar() { pageStack.push(Qt.resolvedUrl("pages/arr/CalendarPage.qml")) }
    // A managed service's web interface (its page's "Open web interface"): in the browser or inside Soarr, as set
    // for that service (webUi), else as set for all of them in Settings or at first start (webUiIn, webUiLogins)
    function openWebUi(service) {
        var svc = Services.get(service.id).id ? Services.get(service.id) : service
        if (svc.webUi === "app" || svc.webUi === "browser")
            return openOther(svc, { openIn: svc.webUi, keepLogins: svc.webUi === "app" && !!svc.keepLogins })
        openOther(svc, { openIn: Services.setting("webUiIn", "browser") === "app" ? "app" : "browser",
                         keepLogins: String(Services.setting("webUiLogins", false)) === "true" })
    }
    // Other services (Plex, Home Assistant, …): their web page in the browser or inside Soarr (service.openIn).
    // A .local name or an outside address is tried first: only then does webUrl know where to go.
    property bool openingOther: false
    // how: {openIn, keepLogins} in place of the service's own (openWebUi)
    function openOther(service, how) {
        var svc = Services.get(service.id).id ? Services.get(service.id) : service
        if (how) { svc.openIn = how.openIn; svc.keepLogins = how.keepLogins }
        function go() {
            if (svc.openIn === "app") pageStack.push(Qt.resolvedUrl("pages/web/WebServicePage.qml"), { service: svc })
            else Qt.openUrlExternally(Api.webUrl(svc) + Logic.webPath(svc.type))
        }
        if (Logic.hostOf(svc.url).slice(-6) !== ".local" && !svc.outside) return go()
        if (openingOther) return
        openingOther = true
        Logic.test(Api, svc, function() { openingOther = false; go() })
    }
    function openSettings() { pageStack.push(Qt.resolvedUrl("pages/SettingsPage.qml")) }
    function showDiscover() {
        goDiscover = true
        var top = pageStack.currentPage
        if (top && top.syncDiscover && top.status === PageStatus.Active) {
            top.syncDiscover()
            goDiscover = false
            pageStack.navigateForward(PageStackAction.Immediate)
        }
    }

    // First start: the welcome dialog. Then the chosen start page (Settings) on top of the overview,
    // so back still leads there.
    function openStart() {
        if (!Services.setupDone)
            return pageStack.push(Qt.resolvedUrl("pages/WelcomeDialog.qml"), {}, PageStackAction.Immediate)
        var start = Services.startPage
        if (start === "calendar")
            pageStack.push(Qt.resolvedUrl("pages/arr/CalendarPage.qml"), {}, PageStackAction.Immediate)
        else if (start === "discover" && discoverOn)
            showDiscover()
        else if (start.indexOf("service:") === 0) {
            var svc = Services.get(start.substring(8))
            if (svc.id)
                pageStack.push(Qt.resolvedUrl("pages/" + Logic.pageFor(svc.type)), { service: svc }, PageStackAction.Immediate)
        }
    }

    // Shared Sonarr/Radarr state: queue counts etc. (see components/ArrStore.qml)
    property QtObject store: ArrStore { }


    Notifier { id: notifier }
}
