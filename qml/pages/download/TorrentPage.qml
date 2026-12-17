import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Qbit.js" as Qbit
import "../../js/Torrent.js" as Torrent
import "../../js/Format.js" as Format
import "../../js/Rows.js" as Rows
import "../../components"

// A torrent client (qBittorrent, Transmission, Deluge, rTorrent; Torrent.js): torrent list with filter and sort,
// start/stop, recheck, delete (± files), alternative speed (not Deluge, rTorrent), speed limit, add magnet. Refreshes every 3 s while
// visible; rows are a ListModel of hashes synced in place (Rows.sync), so remorse timers and menus survive it.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var all: []            // as received
    property var byHash: ({})
    property var transfer: null
    property bool alt: false
    property bool v5: true          // "Stop"/"Start" (qBittorrent ≥ 5, Transmission) or "Pause"/"Resume" (Torrent.wording)
    readonly property bool hasAlt: Torrent.hasAltSpeed(service.type)
    property string filter: Services.setting("qbit.filter", "all")
    property string sort: Services.setting("qbit.sort", "added")
    property int shown: 0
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
        Torrent.torrents(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok && !d) failed = failed || qsTr("Unexpected answer (is this address the service's own?)")
            else if (ok) setTorrents(d); else failed = failed || err
            done()
        })
        Torrent.transfer(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok && d) { transfer = d; if (d.alt !== undefined) alt = !!d.alt } else if (!ok) failed = failed || err
            done()
        })
    }

    // Once per page: API flavour and alternative speed state.
    function loadOnce() {
        var gen = generation
        Torrent.wording(Api, service, function(isV5) { if (alive(gen)) v5 = isV5 })
        loadAlt()
    }

    function loadAlt() {
        if (!hasAlt) return
        var gen = generation
        Torrent.altSpeed(Api, service, function(ok, st, d) {
            if (alive(gen) && ok) alt = Number(d) === 1
        })
    }

    function reload() {
        generation++
        inFlight = false
        load()
    }

    function setTorrents(list) {
        var map = {}
        list.forEach(function(t) { map[t.hash] = t })
        byHash = map
        all = list
        apply()
    }

    function apply() {
        var l = Qbit.sortList(all.filter(function(t) { return Qbit.matches(t, page.filter) }), sort)
        shown = l.length
        Rows.sync(rows, l.map(function(t) { return t.hash }))
    }

    function setFilter(k) { filter = k; Services.setSetting("qbit.filter", k); apply() }
    function setSort(k) { sort = k; Services.setSetting("qbit.sort", k); apply() }

    function after(okText) {
        var svc = service
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (okText) app.notify(okText)
            app.store.touched(svc)
            if (typeof page !== "undefined" && page) page.reload()
        }
    }

    function start(hashes) { Torrent.start(Api, service, v5, hashes, after("")) }
    function stop(hashes) { Torrent.stop(Api, service, v5, hashes, after("")) }
    function recheck(hash) { Torrent.recheck(Api, service, [hash], after(qsTr("Recheck started"))) }
    function remove(hash, withFiles) {
        Torrent.remove(Api, service, [hash], withFiles, after(withFiles ? qsTr("Deleted with files") : qsTr("Deleted")))
    }
    function toggleAlt() {
        var svc = service
        Torrent.toggleAltSpeed(Api, svc, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (typeof page === "undefined" || !page) return
            page.alt = !page.alt
            app.notify(page.alt ? qsTr("Alternative speed on") : qsTr("Alternative speed off"))
            page.loadAlt()
            page.reload()
        })
    }
    function setLimit(bps) {
        Torrent.setLimit(Api, service, bps, after(bps > 0 ? qsTr("Speed limit %1").arg(Format.speed(bps))
                                                       : qsTr("Speed limit off")))
    }
    function add(urls, files, stopped) {
        Torrent.add(Api, service, v5, urls, files, stopped, after(qsTr("Torrent added")))
    }

    function openLimits() {
        var c = Format.speedLimitChoices()
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Speed limit"), keys: c.keys, labels: c.labels,
                                 current: Format.speedLimitKey(transfer ? transfer.dl_rate_limit : 0) })
        p.picked.connect(function(key) { page.setLimit(Number(key)) })
        return p
    }

    // The dialog only collects the input; this page sends it (the dialog is gone by then).
    // prefill: links / torrent files, one per line (tapped in a browser, opened from the downloads);
    // without it the clipboard's magnet link.
    function openAdd(prefill) {
        var d = pageStack.push(Qt.resolvedUrl("AddTorrentDialog.qml"), { v5: v5, prefill: prefill || "" })
        d.accepted.connect(function() { page.add(d.urls, d.files, d.stopped) })
        return d
    }

    Component.onCompleted: { loadOnce(); load() }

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
                page.loadOnce()
            }
        }
    }

    ListModel { id: rows }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: rows
        currentIndex: -1

        header: Column {
            width: view.width
            PageHeader {
                title: page.service.name
                ServiceIcon {      // the service's icon, left of the title
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: Qbit.transferLine(page.transfer, page.alt)
            }
            Row {
                width: parent.width
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Show")
                    keys: Qbit.filters
                    labels: Qbit.filterLabels(page.v5)
                    value: page.filter
                    onPicked: page.setFilter(key)
                }
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Sort by")
                    keys: Qbit.sorts
                    labels: Qbit.sortLabels
                    value: page.sort
                    onPicked: page.setSort(key)
                }
            }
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
                visible: page.hasAlt
                text: page.alt ? qsTr("Alternative speed off") : qsTr("Alternative speed on")
                onClicked: page.toggleAlt()
            }
            MenuItem {
                text: qsTr("Speed limit…")
                onClicked: page.openLimits()
            }
            MenuItem {
                text: page.v5 ? qsTr("Stop all") : qsTr("Pause all")
                visible: page.all.length > 0
                onClicked: page.stop(["all"])
            }
            MenuItem {
                text: page.v5 ? qsTr("Start all") : qsTr("Resume all")
                visible: page.all.length > 0
                onClicked: page.start(["all"])
            }
            MenuItem {
                text: qsTr("Add magnet link…")
                onClicked: page.openAdd()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && rows.count === 0
            text: page.loadError ? qsTr("Can't reach %1").arg(page.service.name)
                                 : (page.all.length ? qsTr("No torrents match the filter") : qsTr("No torrents"))
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var t: page.byHash[rid] || ({})
            readonly property bool stopped: Qbit.isStopped(t)
            contentHeight: col.height + 2 * Theme.paddingMedium

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Details")
                        onClicked: pageStack.push(Qt.resolvedUrl("DownloadDetailsPage.qml"), { service: page.service, itemId: rid, title: row.t.name || "" })
                    }
                    MenuItem {
                        text: row.stopped ? (page.v5 ? qsTr("Start") : qsTr("Resume"))
                                          : (page.v5 ? qsTr("Stop") : qsTr("Pause"))
                        onClicked: row.stopped ? page.start([rid]) : page.stop([rid])
                    }
                    MenuItem {
                        text: qsTr("Recheck")
                        onClicked: page.recheck(rid)
                    }
                    MenuItem {
                        text: qsTr("Delete")
                        onClicked: {
                            // The menu (and its context: page, rid) is gone when the countdown ends: capture now.
                            var p = page, h = rid
                            row.remorseAction(qsTr("Deleting"), function() { p.remove(h, false) })
                        }
                    }
                    MenuItem {
                        text: qsTr("Delete with files")
                        onClicked: {
                            // The menu (and its context: page, rid) is gone when the countdown ends: capture now.
                            var p = page, h = rid
                            row.remorseAction(qsTr("Deleting with files"), function() { p.remove(h, true) })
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
                    text: row.t.name || ""
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor
                                           : (row.stopped ? Theme.secondaryColor : Theme.primaryColor)
                }
                ThinProgress {
                    width: parent.width
                    value: row.t.progress || 0
                    opacity: row.stopped ? 0.5 : 1
                }
                Label {
                    width: parent.width
                    text: Qbit.line(row.t)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Qbit.has(Qbit.ERRORED, row.t.state) ? Theme.errorColor : Theme.secondaryHighlightColor
                }
                Label {
                    width: parent.width
                    text: Qbit.detailLine(row.t)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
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
