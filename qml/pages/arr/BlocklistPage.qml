import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format

// Blocklist: releases the *arr won't grab again, newest first, paged (thousands is normal). A row's menu takes one
// off the list (it may be grabbed again).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    readonly property bool sonarr: Arr.isSonarr(service)
    property var records: []
    property int total: 0
    property int pageNo: 0
    property bool more: false
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function reload() {
        generation++         // drops the answer of a load still in flight
        loading = false
        records = []
        pageNo = 0
        more = false
        loadMore()
    }

    function loadMore() {
        if (loading) return
        var gen = generation
        var next = pageNo + 1
        loading = true
        Arr.blocklist(Api, service, next, function(ok, recs, tot, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            pageNo = next
            total = tot
            records = records.concat(recs)
            more = Arr.hasMore(records.length, tot, recs.length)
        })
    }

    function title(r) {
        if (sonarr && r.series) return Arr.queueTitle(service, r)
        if (r.movie) return r.movie.title
        if (r.artist || r.author) return Arr.queueTitle(service, r)
        return r.sourceTitle || ""
    }

    function remove(rec) {
        var svc = service
        Arr.removeBlocklist(Api, svc, rec.id, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Removed from the blocklist"))
            if (typeof page === "undefined" || !page) return
            page.records = page.records.filter(function(r) { return r.id !== rec.id })
            page.total = Math.max(0, page.total - 1)
        })
    }

    Component.onCompleted: reload()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records

        header: PageHeader {
            title: qsTr("Blocklist")
            description: page.total > 0 ? page.service.name + " · " + page.total : page.service.name
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.reload()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.records.length === 0
            text: page.loadError ? qsTr("Can't load the blocklist") : qsTr("Nothing blocklisted")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Remove from blocklist")
                        onClicked: {
                            // The menu (and its context) is gone when the countdown ends: capture now
                            var p = page, rec = modelData
                            row.remorseAction(qsTr("Removing"), function() { p.remove(rec) })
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
                    text: page.title(modelData)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [Format.relativeDate(modelData.date), Arr.qualityName(modelData.quality), modelData.indexer || ""]
                          .filter(function(x) { return x }).join(" · ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryHighlightColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: Arr.blocklistReason(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.errorColor
                }
                Label {
                    width: parent.width
                    text: modelData.sourceTitle || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
            }
        }

        footer: Item {
            width: view.width
            height: page.more || (page.loading && page.records.length > 0) ? Theme.itemSizeLarge : 0
            Button {
                anchors.centerIn: parent
                visible: page.more && !page.loading
                text: qsTr("Load more")
                onClicked: page.loadMore()
            }
            BusyIndicator {
                anchors.centerIn: parent
                running: page.loading && page.records.length > 0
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
