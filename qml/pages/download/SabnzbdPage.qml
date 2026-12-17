import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Sab.js" as Sab
import "../../js/Format.js" as Format
import "../../js/Rows.js" as Rows
import "../../components"

// SABnzbd queue: pause/resume all or per item, move to top, delete, speed limit, history,
// add NZB files handed over from outside (openAdd). Same structure as NzbgetPage.
// Refreshes every 3 s while visible. Rows are a ListModel of ids synced in place (Rows.sync),
// so a remorse countdown or an open context menu survives a refresh.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var srv: null       // SABnzbd queue object without its slots (not `status`: the Page's own)
    property var slots: []
    property var byId: ({})
    property bool loading: true
    property bool inFlight: false
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        if (inFlight) return
        inFlight = true
        var gen = generation
        Sab.queue(Api, service, function(ok, st, q, err) {
            if (!alive(gen)) return
            inFlight = false
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            srv = q
            setSlots(q.slots || [])
        })
    }

    // Drops pending answers (e.g. after an action, or the service was edited) and loads now.
    function reload() {
        generation++
        inFlight = false
        load()
    }

    function setSlots(list) {
        var map = {}
        list.forEach(function(x) { map[x.nzo_id] = x })
        byId = map
        slots = list
        Rows.sync(rows, list.map(function(x) { return x.nzo_id }))
    }

    // Action callback: report errors, refresh this page and the Dashboard row.
    function after(okText) {
        var svc = service
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (okText) app.notify(okText)
            app.store.touched(svc)
            if (typeof page !== "undefined" && page) page.reload()
        }
    }

    function pauseAll() { Sab.pauseAll(Api, service, after(qsTr("Downloads paused"))) }
    function resumeAll() { Sab.resumeAll(Api, service, after(qsTr("Downloads resumed"))) }
    function pause(id) { Sab.pause(Api, service, id, after("")) }
    function resume(id) { Sab.resume(Api, service, id, after("")) }
    function moveTop(id) { Sab.moveTop(Api, service, id, after("")) }
    function remove(id) { Sab.remove(Api, service, id, after(qsTr("Deleted"))) }
    function setLimit(bps) {
        Sab.setLimit(Api, service, bps, after(bps > 0 ? qsTr("Speed limit %1").arg(Format.speed(bps))
                                                         : qsTr("Speed limit off")))
    }

    // NZB files handed over (prefill: one per line, see Qbit.sortLinks). Categories load while the dialog
    // is open; the page sends the files on accept, one append each.
    function openAdd(prefill) {
        var d = pageStack.push(Qt.resolvedUrl("AddNzbDialog.qml"), { prefill: prefill || "", downloader: "sabnzbd" })
        d.accepted.connect(function() { page.addNzbs(d.files, d.category, d.paused) })
        Sab.categories(Api, service, function(ok, st, list) {
            if (ok && d && d.status !== undefined) d.categories = list
        })
        return d
    }

    function addNzbs(files, category, paused) {
        var svc = service, left = files.length, added = 0, failed = ""
        files.forEach(function(f) {
            Sab.append(Api, svc, f, category, paused, function(ok, st, d, err) {
                if (ok) added++; else failed = failed || err
                if (--left > 0) return
                if (failed) app.notify(failed)
                else app.notify(added === 1 ? qsTr("NZB added") : qsTr("%n NZBs added", "", added))
                app.store.touched(svc)
                if (typeof page !== "undefined" && page) page.reload()
            })
        })
    }

    function openLimits() {
        var c = Format.speedLimitChoices()
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Speed limit"), keys: c.keys, labels: c.labels,
                                 current: Format.speedLimitKey(Sab.limit(srv)) })
        p.picked.connect(function(key) { page.setLimit(Number(key)) })
        return p
    }

    Component.onCompleted: load()

    Timer {
        interval: 3000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }

    // `service` is a copy: follow edits, leave when it is removed.
    Connections {
        target: Services
        onServicesChanged: {
            var s = Services.get(page.service.id)
            if (!s.id) {
                page.generation++
                var below = pageStack.previousPage(page)
                if (below) pageStack.pop(below)
                return
            }
            if (JSON.stringify(s) !== JSON.stringify(page.service)) {
                page.service = s
                page.reload()
            }
        }
    }

    ListModel { id: rows }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: rows

        header: PageHeader {
            title: page.service.name
            ServiceIcon {      // the service's icon, left of the title
                type: page.service.type
                size: Theme.iconSizeMedium
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
            }
            description: page.srv ? Sab.statusLine(page.srv) : ""
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Edit service")
                onClicked: pageStack.push(Qt.resolvedUrl("../ServiceDialog.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: qsTr("History")
                onClicked: pageStack.push(Qt.resolvedUrl("SabnzbdHistoryPage.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Speed limit…")
                onClicked: page.openLimits()
            }
            MenuItem {
                text: page.srv && page.srv.paused ? qsTr("Resume all") : qsTr("Pause all")
                enabled: !!page.srv
                onClicked: page.srv.paused ? page.resumeAll() : page.pauseAll()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && rows.count === 0
            text: page.loadError ? qsTr("Can't reach SABnzbd") : qsTr("Nothing in the queue")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var g: page.byId[rid] || ({})
            readonly property bool paused: Sab.isPaused(g)
            contentHeight: col.height + 2 * Theme.paddingMedium

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Details")
                        onClicked: pageStack.push(Qt.resolvedUrl("DownloadDetailsPage.qml"), { service: page.service, itemId: String(rid), title: row.g.filename || "" })
                    }
                    MenuItem {
                        text: row.paused ? qsTr("Resume") : qsTr("Pause")
                        onClicked: row.paused ? page.resume(rid) : page.pause(rid)
                    }
                    MenuItem {
                        text: qsTr("Move to top")
                        visible: rows.count > 1
                        onClicked: page.moveTop(rid)
                    }
                    MenuItem {
                        text: qsTr("Delete")
                        onClicked: {
                            // The menu (and its context: page, rid) is gone when the countdown ends: capture now.
                            var p = page, id = rid
                            row.remorseAction(qsTr("Deleting"), function() { p.remove(id) })
                        }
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
                    text: row.g.filename || ""
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor
                                           : (row.paused ? Theme.secondaryColor : Theme.primaryColor)
                }
                ThinProgress {
                    width: parent.width
                    value: Sab.progress(row.g)
                    opacity: row.paused ? 0.5 : 1
                }
                Label {
                    width: parent.width
                    text: Sab.line(row.g, page.srv && page.srv.paused)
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
        running: page.loading
    }
}
