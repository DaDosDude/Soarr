import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Bazarr.js" as Bazarr

// Bazarr's subtitle history for episodes or movies (kind), newest first, paged.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string kind: "episodes"
    readonly property bool episodes: kind === "episodes"
    property var records: []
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
        Bazarr.history(Api, service, kind, next, function(ok, recs, tot, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            pageNo = next
            records = records.concat(recs)
            more = recs.length >= Bazarr.PAGE && records.length < tot
        })
    }

    function title(r) {
        return episodes ? (r.seriesTitle || "") + (r.episode_number ? " " + r.episode_number : "") : (r.title || "")
    }

    Component.onCompleted: reload()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records
        header: PageHeader {
            title: page.episodes ? qsTr("Episode subtitles") : qsTr("Movie subtitles")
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
                    text: [Bazarr.actionLabel(modelData.action), Bazarr.languages(modelData.language ? [modelData.language] : []),
                           modelData.provider || "", modelData.score ? qsTr("score %1").arg(modelData.score) : ""]
                          .filter(function(x) { return x }).join(" · ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryHighlightColor
                }
                Label {
                    width: parent.width
                    text: modelData.timestamp || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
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
