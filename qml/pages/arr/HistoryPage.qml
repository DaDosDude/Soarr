import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format

// Grabs, imports and failures, newest first, paged (history can hold 10k+ records).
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
        Arr.history(Api, service, next, function(ok, recs, tot, err) {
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
        if (sonarr && r.series)
            return r.series.title + (r.episode ? " " + Arr.episodeCode(r.episode.seasonNumber, r.episode.episodeNumber) : "")
        if (r.movie) return r.movie.title
        if (r.artist) return r.artist.artistName + (r.album ? " – " + r.album.title : "")
        return r.sourceTitle || ""
    }

    Component.onCompleted: reload()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records

        header: PageHeader {
            title: qsTr("History")
            description: page.service.name
        }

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
            readonly property bool failed: Arr.historyFailed(modelData.eventType)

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
                    text: [Arr.historyLabel(modelData.eventType), Format.relativeDate(modelData.date),
                           Arr.qualityName(modelData.quality)].filter(function(x) { return x }).join(" · ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.failed ? Theme.errorColor : Theme.secondaryHighlightColor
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
