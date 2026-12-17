import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Downloads Sonarr/Radarr are tracking. Refreshes every 5 s while visible.
// Rows are kept across refreshes (ListModel of ids, synced in place): replacing the
// model destroyed the delegates, and with them a running remorse timer (the remove
// never happened) and any open context menu.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var records: []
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
        Arr.queue(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            inFlight = false
            loading = false
            loadError = ok ? "" : err
            if (ok) {
                setRecords(d.records || [])
                app.store.setQueueCount(service.id, d.totalRecords !== undefined ? d.totalRecords : records.length)
            }
        })
    }

    function setRecords(list) {
        var map = {}
        list.forEach(function(r) { map[r.id] = r })
        byId = map
        records = list
        // remove gone rows, then insert/move so the order matches
        for (var i = rows.count - 1; i >= 0; i--)
            if (!map[rows.get(i).rid]) rows.remove(i)
        for (var n = 0; n < list.length; n++) {
            var id = list[n].id
            if (n < rows.count && rows.get(n).rid === id) continue
            var j = -1
            for (var k = n + 1; k < rows.count; k++) if (rows.get(k).rid === id) { j = k; break }
            if (j >= 0) rows.move(j, n, 1)
            else rows.insert(n, { rid: id })
        }
    }

    function remove(id, blocklist) {
        var gen = generation, svc = service
        Arr.removeFromQueue(Api, svc, id, blocklist, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.store.touched(svc)
            if (alive(gen)) setRecords(records.filter(function(r) { return r.id !== id }))
        })
    }

    function progress(r) {
        return r.size > 0 ? 1 - (r.sizeleft || 0) / r.size : 0
    }

    function statusLine(r) {
        var parts = []
        var s = r.trackedDownloadState === "importPending" ? qsTr("Import pending")
              : r.trackedDownloadState === "importing" ? qsTr("Importing")
              : r.trackedDownloadState === "failedPending" ? qsTr("Failed")
              : ({ downloading: qsTr("Downloading"), paused: qsTr("Paused"), queued: qsTr("Queued"),
                   completed: qsTr("Completed"), delay: qsTr("Delayed"), failed: qsTr("Failed"),
                   warning: qsTr("Warning") })[r.status] || r.status || ""
        if (s) parts.push(s)
        if (r.timeleft && r.status === "downloading") parts.push(Format.duration(Format.timespan(r.timeleft)))
        if (r.size) parts.push(Format.bytes(r.size))
        if (r.downloadClient) parts.push(r.downloadClient)
        return parts.join(" · ")
    }

    function messages(r) {
        var out = []
        var m = r.statusMessages || []
        for (var i = 0; i < m.length; i++)
            out = out.concat(m[i].messages || [])
        if (r.errorMessage) out.push(r.errorMessage)
        return out.join("\n")
    }

    Component.onCompleted: load()

    Timer {
        interval: 5000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }

    ListModel { id: rows }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: rows

        header: PageHeader {
            title: qsTr("Queue")
            description: page.service.name
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.records.length === 0
            text: page.loadError ? qsTr("Can't load the queue") : qsTr("Nothing in the queue")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var rec: page.byId[rid] || ({})
            contentHeight: col.height + 2 * Theme.paddingMedium
            readonly property string msg: page.messages(rec)
            readonly property bool problem: rec.trackedDownloadStatus === "warning"
                                            || rec.trackedDownloadStatus === "error"

            menu: Component {
                ContextMenu {
                    // Stuck (import pending or blocked, or a problem): import it by hand, choosing what it is
                    MenuItem {
                        visible: Arr.canManualImport(page.service) && !!row.rec.downloadId
                        text: qsTr("Manual import…")
                        onClicked: pageStack.push(Qt.resolvedUrl("ManualImportPage.qml"),
                                                  { service: page.service, downloadId: row.rec.downloadId,
                                                    title: Arr.queueTitle(page.service, row.rec) })
                    }
                    MenuItem {
                        text: qsTr("Remove")
                        onClicked: {
                            // The menu (and its context: page, rid) is gone when the countdown ends: capture now.
                            var p = page, id = rid
                            row.remorseAction(qsTr("Removing"), function() { p.remove(id, false) })
                        }
                    }
                    MenuItem {
                        text: qsTr("Remove and blocklist")
                        onClicked: {
                            // The menu (and its context: page, rid) is gone when the countdown ends: capture now.
                            var p = page, id = rid
                            row.remorseAction(qsTr("Removing"), function() { p.remove(id, true) })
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
                    text: Arr.queueTitle(page.service, rec)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: rec.title || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
                ThinProgress {
                    width: parent.width
                    value: page.progress(rec)
                }
                Label {
                    width: parent.width
                    text: page.statusLine(rec)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryHighlightColor
                }
                Label {
                    width: parent.width
                    visible: row.msg.length > 0
                    text: row.msg
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.problem ? Theme.errorColor : Theme.secondaryColor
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
