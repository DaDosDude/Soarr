import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Seerr.js" as Seerr
import "../../js/Format.js" as Format
import "../../components"

// Seerr (Overseerr / Jellyseerr): the requests, pending first. Counts on top, a filter; a row's menu approves,
// declines or deletes. Titles come from Seerr (looked up per request, remembered); no posters (TMDB's image server).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string filter: Services.setting("seerr.filter", "pending")
    property var records: []
    property var titleOf: ({})           // request id -> {title, year}
    property var counts: null
    property int total: 0
    property int pageNo: 0
    property bool more: false
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function reload() {
        generation++
        loading = false
        records = []
        pageNo = 0
        more = false
        loadMore()
        var gen = generation
        Seerr.counts(Api, service, function(ok, st, d) { if (alive(gen) && ok) counts = d })
    }

    function loadMore() {
        if (loading) return
        var gen = generation, next = pageNo + 1
        loading = true
        Seerr.requests(Api, service, filter, next, function(ok, recs, tot, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            pageNo = next
            total = tot
            records = records.concat(recs)
            more = records.length < tot && recs.length > 0
            recs.forEach(function(r) {
                Seerr.title(Api, service, r, function(t) {
                    if (!alive(gen) || !t) return
                    var c = {}
                    for (var k in page.titleOf) c[k] = page.titleOf[k]
                    c[r.id] = t
                    page.titleOf = c
                })
            })
        })
    }

    function setFilter(k) { filter = k; Services.setSetting("seerr.filter", k); reload() }

    function act(fn, id, okText) {
        var svc = service
        fn(Api, svc, id, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.reportFor(svc, okText)(true)
            if (typeof page !== "undefined" && page) page.reload()
        })
    }

    function name(r) {
        var t = titleOf[r.id]
        return t ? t.title + (t.year ? " (" + t.year + ")" : "") : qsTr("TMDB %1").arg(r.media ? r.media.tmdbId : "")
    }

    Component.onCompleted: reload()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records

        header: Column {
            width: view.width
            PageHeader {
                title: page.service.name
                ServiceIcon {
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: page.counts ? qsTr("%1 pending · %2 approved · %3 available")
                                           .arg(page.counts.pending || 0).arg(page.counts.approved || 0).arg(page.counts.available || 0) : ""
            }
            ChoiceButton {
                width: parent.width
                label: qsTr("Show")
                keys: Seerr.FILTERS
                labels: Seerr.filterLabels()
                value: page.filter
                onPicked: page.setFilter(key)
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
                text: qsTr("Refresh")
                onClicked: page.reload()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.records.length === 0
            text: page.loadError ? qsTr("Can't load the requests") : qsTr("No requests")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var r: modelData
            contentHeight: col.height + 2 * Theme.paddingMedium
            menu: Component {
                ContextMenu {
                    MenuItem {
                        visible: row.r.status === 1
                        text: qsTr("Approve")
                        onClicked: page.act(Seerr.approve, row.r.id, qsTr("Approved: %1").arg(page.name(row.r)))
                    }
                    MenuItem {
                        visible: row.r.status === 1
                        text: qsTr("Decline")
                        onClicked: page.act(Seerr.decline, row.r.id, qsTr("Declined: %1").arg(page.name(row.r)))
                    }
                    MenuItem {
                        visible: !!row.r.canRemove || row.r.canRemove === undefined
                        text: qsTr("Delete request")
                        onClicked: {
                            // The menu (and its context) is gone when the countdown ends: capture now
                            var p = page, id = row.r.id, t = page.name(row.r)
                            row.remorseAction(qsTr("Deleting"), function() { p.act(Seerr.remove, id, qsTr("Deleted: %1").arg(t)) })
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
                    text: page.name(row.r)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Seerr.line(row.r, Format.relativeDate(row.r.createdAt))
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    text: Seerr.statusLabel(row.r)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Seerr.statusBad(row.r) ? Theme.errorColor
                         : row.r.status === 1 ? Theme.highlightColor : Theme.secondaryHighlightColor
                }
            }
            onClicked: openMenu()
        }

        footer: Item {
            width: view.width
            height: page.more ? Theme.itemSizeLarge : 0
            Button {
                anchors.centerIn: parent
                visible: page.more && !page.loading
                text: qsTr("Load more")
                onClicked: page.loadMore()
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.records.length === 0
    }
}
