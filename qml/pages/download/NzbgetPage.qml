import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Nzbget.js" as Nzbget
import "../../js/Format.js" as Format
import "../../js/Rows.js" as Rows
import "../../components"

// NZBGet queue: pause/resume all or per item, move to top, delete, speed limit, history,
// add NZB files handed over from outside (openAdd).
// Refreshes every 3 s while visible. Rows are a ListModel of ids synced in place (Rows.sync),
// so a remorse countdown or an open context menu survives a refresh.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var srv: null       // NZBGet status() (not `status`: that is the Page's own)
    property var groups: []
    property var byId: ({})
    property var eta: ({})
    property bool loading: true
    property bool inFlight: false
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        if (inFlight) return
        inFlight = true
        var gen = generation, left = 2, failed = ""
        function done() {
            if (--left > 0) return
            inFlight = false
            loading = false
            loadError = failed
        }
        Nzbget.status(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok) srv = d; else failed = failed || err
            done()
            if (ok) eta = Nzbget.etas(groups, d.DownloadRate, d.DownloadPaused)
        })
        Nzbget.groups(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok) setGroups(d || []); else failed = failed || err
            done()
        })
    }

    // Drops pending answers (e.g. after an action, or the service was edited) and loads now.
    function reload() {
        generation++
        inFlight = false
        load()
    }

    function setGroups(list) {
        var map = {}
        list.forEach(function(g) { map[g.NZBID] = g })
        byId = map
        groups = list
        if (srv) eta = Nzbget.etas(list, srv.DownloadRate, srv.DownloadPaused)
        Rows.sync(rows, list.map(function(g) { return g.NZBID }))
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

    function pauseAll() { Nzbget.pauseAll(Api, service, after(qsTr("Downloads paused"))) }
    function resumeAll() { Nzbget.resumeAll(Api, service, after(qsTr("Downloads resumed"))) }
    function pause(id) { Nzbget.pause(Api, service, id, after("")) }
    function resume(id) { Nzbget.resume(Api, service, id, after("")) }
    function moveTop(id) { Nzbget.moveTop(Api, service, id, after("")) }
    function remove(id) { Nzbget.remove(Api, service, id, after(qsTr("Deleted"))) }
    function setLimit(bps) {
        Nzbget.setLimit(Api, service, bps, after(bps > 0 ? qsTr("Speed limit %1").arg(Format.speed(bps))
                                                         : qsTr("Speed limit off")))
    }

    // NZB files handed over (prefill: one per line, see Qbit.sortLinks). Categories load while the dialog
    // is open; the page sends the files on accept, one append each.
    function openAdd(prefill) {
        var d = pageStack.push(Qt.resolvedUrl("AddNzbDialog.qml"), { prefill: prefill || "" })
        d.accepted.connect(function() { page.addNzbs(d.files, d.category, d.paused) })
        Nzbget.categories(Api, service, function(ok, st, list) {
            if (ok && d && d.status !== undefined) d.categories = list
        })
        return d
    }

    function addNzbs(files, category, paused) {
        var svc = service, left = files.length, added = 0, failed = ""
        files.forEach(function(f) {
            Nzbget.append(Api, svc, f, category, paused, function(ok, st, d, err) {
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
                                 current: Format.speedLimitKey(srv ? srv.DownloadLimit : 0) })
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
            description: page.srv ? Nzbget.statusLine(page.srv) : ""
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
                onClicked: pageStack.push(Qt.resolvedUrl("NzbgetHistoryPage.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Speed limit…")
                onClicked: page.openLimits()
            }
            MenuItem {
                text: page.srv && page.srv.DownloadPaused ? qsTr("Resume all") : qsTr("Pause all")
                enabled: !!page.srv
                onClicked: page.srv.DownloadPaused ? page.resumeAll() : page.pauseAll()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && rows.count === 0
            text: page.loadError ? qsTr("Can't reach NZBGet") : qsTr("Nothing in the queue")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var g: page.byId[rid] || ({})
            readonly property bool paused: Nzbget.isPaused(g)
            contentHeight: col.height + 2 * Theme.paddingMedium

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Details and log")
                        onClicked: pageStack.push(Qt.resolvedUrl("DownloadDetailsPage.qml"), { service: page.service, itemId: String(rid), title: row.g.NZBName || "" })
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
                    text: row.g.NZBName || ""
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor
                                           : (row.paused ? Theme.secondaryColor : Theme.primaryColor)
                }
                ThinProgress {
                    width: parent.width
                    value: Nzbget.progress(row.g)
                    opacity: row.paused ? 0.5 : 1
                }
                Label {
                    width: parent.width
                    text: Nzbget.line(row.g, page.eta[rid] || 0)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.g.Health !== undefined && row.g.Health < (row.g.CriticalHealth || 0)
                           ? Theme.errorColor : Theme.secondaryHighlightColor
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
