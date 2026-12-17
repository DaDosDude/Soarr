import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Downloads.js" as Downloads
import "../../js/Logic.js" as Logic
import "../../js/Torrent.js" as Torrent
import "../../js/Rows.js" as Rows
import "../../components"

// Downloads: what all downloaders are busy with, in one list (a section per downloader), with pause/resume
// and delete. Attached to the right of Discover, or of the overview when Discover is off (DashboardPage).
// At the top one line per downloader (speed, what is left, or why it can't be reached); a tap opens its page.
// Refreshes every 3 s while visible; rows are synced in place (Rows.sync), so menus and remorse survive it.
Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var downloaders: Services.services.filter(Downloads.isDownloader)
    property var info: ({})          // service id -> {status, paused, error, items, loaded}
    property var byRid: ({})         // rid -> item
    property var v5: ({})            // torrent client's service id -> says "Stop"/"Start" (Torrent.wording)
    property var inFlight: ({})
    property int generation: 0
    readonly property bool loaded: downloaders.every(function(s) { return !!(info[s.id] && info[s.id].loaded) })
    readonly property bool allPaused: downloaders.length > 0 && downloaders.every(function(s) {
        return !!(info[s.id] && (info[s.id].paused || (info[s.id].loaded && !info[s.id].error && !info[s.id].items.length)))
    })
    readonly property int count: rows.count

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() { downloaders.forEach(function(s) { loadOne(s) }) }

    function loadOne(svc) {
        if (inFlight[svc.id]) return
        setFlight(svc.id, true)
        var gen = generation
        if (Torrent.isTorrent(svc.type) && v5[svc.id] === undefined)
            Torrent.wording(Api, svc, function(isV5) {
                if (!alive(gen)) return
                var c = copy(v5); c[svc.id] = isV5; v5 = c
            })
        Downloads.load(Api, svc, function(ok, d, err) {
            if (!alive(gen)) return
            setFlight(svc.id, false)
            var c = copy(info)
            var old = c[svc.id] || { items: [] }
            c[svc.id] = ok ? { status: d.status, paused: d.paused, error: "", items: d.items, loaded: true }
                           : { status: "", paused: false, error: err, items: old.items, loaded: true }
            info = c
            rebuild()
        })
    }

    function copy(o) { var c = {}; for (var k in o) c[k] = o[k]; return c }
    function setFlight(id, on) { var c = copy(inFlight); if (on) c[id] = true; else delete c[id]; inFlight = c }

    function rebuild() {
        var map = {}, ids = []
        downloaders.forEach(function(s) {
            ;((info[s.id] && info[s.id].items) || []).forEach(function(it) { map[it.rid] = it; ids.push(it.rid) })
        })
        byRid = map
        Rows.sync(rows, ids, function(rid) { return { sid: map[rid].sid } })
    }

    function reload() {
        generation++
        inFlight = {}
        load()
    }

    function svcOf(it) { return Services.get(it.sid) }

    // Action callback: report errors, refresh that downloader here and its row on the overview
    function after(svc, okText) {
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (okText) app.notify(okText)
            app.store.touched(svc)
            if (typeof page !== "undefined" && page) page.loadOne(svc)
        }
    }

    function pause(it) { var s = svcOf(it); Downloads.pause(Api, s, it, v5[s.id] !== false, after(s, "")) }
    function resume(it) { var s = svcOf(it); Downloads.resume(Api, s, it, v5[s.id] !== false, after(s, "")) }
    function remove(it) { var s = svcOf(it); Downloads.remove(Api, s, it, after(s, qsTr("Deleted"))) }

    // Every downloader at once (torrent clients: their unfinished torrents only)
    function setAll(pausing) {
        downloaders.forEach(function(s) {
            var ids = ((info[s.id] && info[s.id].items) || []).map(function(it) { return it.id })
            ;(pausing ? Downloads.pauseAll : Downloads.resumeAll)(Api, s, ids, v5[s.id] !== false, after(s, ""))
        })
        app.notify(pausing ? qsTr("Downloads paused") : qsTr("Downloads resumed"))
    }

    function openDownloader(sid) {
        var s = Services.get(sid)
        if (s.id) pageStack.push(Qt.resolvedUrl("../" + Logic.pageFor(s.type)), { service: s })
    }

    Component.onCompleted: load()

    Timer {
        interval: 3000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }
    onStatusChanged: if (status === PageStatus.Active) load()

    Connections {
        target: Services
        onServicesChanged: { page.info = ({}); page.v5 = ({}); page.reload(); page.rebuild() }
    }

    ListModel { id: rows }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: rows

        header: Column {
            width: view.width
            PageHeader { title: qsTr("Downloads") }
            Repeater {
                model: page.downloaders
                BackgroundItem {
                    id: head
                    readonly property var i: page.info[modelData.id] || ({})
                    width: view.width
                    height: Theme.itemSizeSmall
                    onClicked: page.openDownloader(modelData.id)
                    Column {
                        anchors {
                            left: parent.left; leftMargin: Theme.horizontalPageMargin
                            right: parent.right; rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        Label {
                            width: parent.width
                            text: modelData.name || Logic.typeLabel(modelData.type)
                            font.pixelSize: Theme.fontSizeSmall
                            truncationMode: TruncationMode.Fade
                            color: head.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                        Label {
                            width: parent.width
                            text: head.i.error ? head.i.error : head.i.loaded ? head.i.status : qsTr("Connecting…")
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Fade
                            color: head.i.error ? Theme.errorColor : Theme.secondaryHighlightColor
                        }
                    }
                }
            }
        }

        section.property: "sid"
        section.delegate: SectionHeader {
            text: { var s = Services.get(section); return s.name || Logic.typeLabel(s.type) }
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Services")
                onClicked: app.goServices()
            }
            MenuItem {
                text: page.allPaused ? qsTr("Resume all") : qsTr("Pause all")
                visible: page.downloaders.length > 0
                onClicked: page.setAll(!page.allPaused)
            }
        }

        ViewPlaceholder {
            enabled: page.downloaders.length === 0 || (page.loaded && rows.count === 0)
            text: page.downloaders.length === 0 ? qsTr("No downloaders") : qsTr("Nothing downloading")
            hintText: page.downloaders.length === 0 ? qsTr("Add NZBGet, SABnzbd, qBittorrent, Transmission, Deluge or rTorrent on the overview") : ""
        }

        delegate: ListItem {
            id: row
            readonly property var it: page.byRid[rid] || ({})
            contentHeight: col.height + 2 * Theme.paddingMedium

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: row.it.paused ? qsTr("Resume") : qsTr("Pause")
                        onClicked: row.it.paused ? page.resume(row.it) : page.pause(row.it)
                    }
                    MenuItem {
                        text: qsTr("Delete")
                        onClicked: {
                            // The menu and its names are gone when the countdown ends: capture now
                            var p = page, x = row.it
                            row.remorseAction(qsTr("Deleting"), function() { p.remove(x) })
                        }
                    }
                    MenuItem {
                        text: qsTr("Open %1").arg(Services.get(row.it.sid).name || "")
                        onClicked: page.openDownloader(row.it.sid)
                    }
                }
            }

            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                spacing: Theme.paddingSmall / 2

                Label {
                    width: parent.width
                    text: row.it.name || ""
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor
                                           : (row.it.paused ? Theme.secondaryColor : Theme.primaryColor)
                }
                ThinProgress {
                    width: parent.width
                    value: row.it.progress || 0
                    opacity: row.it.paused ? 0.5 : 1
                }
                Label {
                    width: parent.width
                    text: row.it.line || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryHighlightColor
                }
            }

            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.downloaders.length > 0 && !page.loaded
    }
}
