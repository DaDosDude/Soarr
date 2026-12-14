import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Prowlarr.js" as Prowlarr
import "../../js/Format.js" as Format

// Prowlarr's history: searches, RSS checks and grabs, newest first, paged.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var records: []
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
    }

    function loadMore() {
        if (loading) return
        var gen = generation, next = pageNo + 1
        loading = true
        Prowlarr.history(Api, service, next, function(ok, recs, tot, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            pageNo = next
            total = tot
            records = records.concat(recs)
            more = recs.length >= Prowlarr.PAGE && records.length < tot
        })
    }

    Component.onCompleted: reload()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records
        header: PageHeader { title: qsTr("History"); description: page.service.name }

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.reload()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.records.length === 0
            text: page.loadError ? qsTr("Can't load history") : qsTr("No history yet")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: Prowlarr.historyText(modelData) || Prowlarr.historyLabel(modelData)
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeSmall
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [Prowlarr.historyLabel(modelData), (modelData.data && modelData.data.source) || "",
                           Format.relativeDate(modelData.date)].filter(function(x) { return x }).join(" · ")
                          + (modelData.successful === false ? " · " + qsTr("failed") : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: modelData.successful === false ? Theme.errorColor : Theme.secondaryColor
                }
            }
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
