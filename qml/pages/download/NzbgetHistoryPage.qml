import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Nzbget.js" as Nzbget
import "../../js/Format.js" as Format
import "../../js/Rows.js" as Rows

// NZBGet history: download again, retry failed parts, delete. Loaded once (it can be long);
// pull down to refresh. Actions update the list in place (ListModel of ids, Rows.sync), so a
// second remorse countdown survives the first delete.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var items: []
    property var byId: ({})
    property bool loading: true
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        loadError = ""
        Nzbget.history(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (ok) setItems((d || []).filter(function(h) { return h.Kind !== "DUP" }))
        })
    }

    function setItems(list) {
        var map = {}
        list.forEach(function(h) { map[h.NZBID] = h })
        byId = map
        items = list
        Rows.sync(rows, list.map(function(h) { return h.NZBID }))
    }

    function drop(id) { setItems(items.filter(function(h) { return h.NZBID !== id })) }

    function act(fn, id, okText, removes) {
        var svc = service, gen = generation
        fn(Api, svc, id, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(okText)
            app.store.touched(svc)
            if (removes && alive(gen)) drop(id)
        })
    }

    function redownload(id) { act(Nzbget.redownload, id, qsTr("Downloading again"), true) }
    function retryFailed(id) { act(Nzbget.retryFailed, id, qsTr("Retrying failed parts"), true) }
    function remove(id) { act(Nzbget.removeHistory, id, qsTr("Deleted from history"), true) }

    function when(h) {
        return h.HistoryTime ? Format.relativeDate(new Date(h.HistoryTime * 1000).toISOString()) : ""
    }

    Component.onCompleted: load()

    ListModel { id: rows }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: rows

        header: PageHeader {
            title: qsTr("History")
            description: page.service.name
        }

        PullDownMenu {
            busy: page.loading
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.items.length === 0
            text: page.loadError ? qsTr("Can't load the history") : qsTr("No history")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var h: page.byId[rid] || ({})
            readonly property var st: Nzbget.historyStatus(h)
            contentHeight: col.height + 2 * Theme.paddingMedium

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Details and log")
                        onClicked: pageStack.push(Qt.resolvedUrl("DownloadDetailsPage.qml"), { service: page.service, itemId: String(rid), title: row.h.Name || "" })
                    }
                    MenuItem {
                        text: qsTr("Download again")
                        onClicked: page.redownload(rid)
                    }
                    MenuItem {
                        text: qsTr("Retry failed parts")
                        visible: row.st.kind === "failure"
                        onClicked: page.retryFailed(rid)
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
                Label {
                    width: parent.width
                    text: row.h.Name || ""
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [row.st.text, Format.bytes((row.h.FileSizeMB || 0) * Nzbget.MB),
                           page.when(row.h), row.h.Category || ""].filter(function(p) { return p }).join(" · ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.st.kind === "failure" ? Theme.errorColor
                         : row.st.kind === "success" ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }

            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.items.length === 0
    }
}
