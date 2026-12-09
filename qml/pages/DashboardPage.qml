import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../js/Downloads.js" as Downloads

Page {
    id: page
    allowedOrientations: Orientation.All

    // Bumped on rebuild: answers for an earlier list are dropped
    // (a service may have been edited while its request was in flight).
    property int generation: 0
    // sid -> true while a summary request is out; a slow or unreachable
    // server must not pile up a request per timer tick.
    property var pending: ({})
    // Attached to the right (swipe right-to-left): Discover when it is on (Downloads then hangs off Discover),
    // else Downloads when there is a downloader.
    readonly property bool discoverOn: (Services.onlineDiscover && Services.hasTmdbKey) || Services.onlineMusic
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
        if (setupQueue.length) return setupNext.restart()       // Add server: the next service's dialog
        goOn()
    }
    Connections {
        target: Services
        onPrefsChanged: if (page.status === PageStatus.Active) page.syncDiscover()
        onServicesChanged: if (page.status === PageStatus.Active) page.syncDiscover()
    }

    readonly property bool hasArr: Services.services.some(function(s) { return s.type === "sonarr" || s.type === "radarr" || s.type === "lidarr" })

    function rebuild() {
        generation++
        pending = {}
        svcModel.clear()
        var list = Services.services.slice(0)
        // Stable sort by category, keeps the user's order inside a category.
        list = list.map(function(s, i) { return { s: s, i: i } })
        list.sort(function(a, b) {
            return (Logic.categoryIndex(a.s.type) - Logic.categoryIndex(b.s.type)) || (a.i - b.i)
        })
        for (var i = 0; i < list.length; i++) {
            var s = list[i].s
            svcModel.append({
                sid: s.id, stype: s.type, name: s.name || Logic.typeLabel(s.type),
                category: Logic.categoryLabel(s.type),
                summary: qsTr("Connecting…"), healthy: true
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
                }
            })
        })(i, Services.get(sid), generation)
    }

    function svcSummary(i) { return svcModel.get(i).summary }   // tests

    // Add server: the dialog picks the address and services; saving and the follow-up happen here
    // (a dialog that closes on accept must not own the work)
    property var setupQueue: []          // ids of new services still to get their API key / login
    property int setupTotal: 0
    function openAddServer() {
        var d = pageStack.push(Qt.resolvedUrl("ServerDialog.qml"))
        d.accepted.connect(function() { page.addServer(d.collect()) })
        return d
    }
    function addServer(list) {
        var ids = list.map(function(s) { return Services.save(s) })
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
        id: setupNext
        interval: 50
        onTriggered: page.nextSetup()
    }
    function removeService(id) { Services.remove(id) }

    Component.onCompleted: { app.dashboardPage = page; rebuild() }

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

    SilicaListView {
        id: view
        anchors.fill: parent
        model: ListModel { id: svcModel }

        header: PageHeader { title: "Soarr" }

        section.property: "category"
        section.delegate: SectionHeader { text: section }

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: app.openSettings()
            }
            MenuItem {
                text: qsTr("Add service")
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
                text: qsTr("Downloads")
                visible: page.hasDownloaders
                onClicked: app.openDownloads()
            }
            MenuItem {
                text: qsTr("Refresh")
                visible: svcModel.count > 0
                onClicked: page.refresh()
            }
        }

        ViewPlaceholder {
            enabled: svcModel.count === 0
            text: qsTr("No services yet")
            hintText: qsTr("Pull down and pick Add server: enter its address once and tick what runs on it")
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

            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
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
                    text: Logic.typeLabel(stype) + " · " + summary
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: healthy ? (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                                   : Theme.errorColor
                }
            }

            onClicked: pageStack.push(Qt.resolvedUrl(Logic.pageFor(stype)), { service: Services.get(sid) })
        }

        VerticalScrollDecorator { }
    }
}
