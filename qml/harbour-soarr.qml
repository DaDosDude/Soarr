import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"
import "components"
import "js/Qbit.js" as Qbit
import "js/Logic.js" as Logic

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
    // LinkHandler, fed over D-Bus or the command line). Torrents go to qBittorrent, NZBs to NZBGet: an open
    // add dialog of that kind takes them; else that downloader's page opens with its add dialog (several
    // services: pick one first; none: say so).
    function openLinks() {
        var uris = Links.takePending()
        if (!uris.length) return
        app.activate()
        var nzbs = uris.filter(function(u) { return Qbit.isNzb(u) })
        var torrents = uris.filter(function(u) { return !Qbit.isNzb(u) })
        if (torrents.length) handOver("qbittorrent", torrents,
                                      qsTr("Add a qBittorrent service to open magnet links and torrent files"))
        if (nzbs.length) handOver("nzbget", nzbs, qsTr("Add an NZBGet service to open NZB files"))
    }

    function handOver(type, uris, noneText) {
        var top = pageStack.currentPage
        if (top && top.addLinks && top.downloader === type) return top.addLinks(uris)
        var list = Services.services.filter(function(s) { return s.type === type })
        if (!list.length) return notify(noneText)
        if (list.length === 1) return openAddOn(list[0], uris)
        var keys = list.map(function(s) { return s.id }), labels = {}
        list.forEach(function(s) { labels[s.id] = s.name })
        var p = pageStack.push(Qt.resolvedUrl("components/OptionPage.qml"),
                               { title: qsTr("Add to"), keys: keys, labels: labels, current: "" })
        p.picked.connect(function(id) { app.openAddOn(Services.get(id), uris) })
    }

    // Opens (or reuses) that service's downloader page, then its add dialog with the links / files.
    function openAddOn(svc, uris) {
        var page = pageStack.currentPage
        if (!page || !page.openAdd || !page.service || page.service.id !== svc.id)
            page = pageStack.push(Qt.resolvedUrl(svc.type === "nzbget" ? "pages/download/NzbgetPage.qml"
                                                                       : "pages/download/QbittorrentPage.qml"),
                                  { service: svc }, PageStackAction.Immediate)
        page.openAdd(uris.join("\n"))
    }

    Connections {
        target: Links
        onPendingChanged: app.openLinks()
        onActivateRequested: app.activate()
    }
    Component.onCompleted: { openStart(); openLinks() }

    // Discover is attached to the overview (DashboardPage): it goes there as soon as the overview is active
    property bool goDiscover: false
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
        else if (start === "discover")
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
