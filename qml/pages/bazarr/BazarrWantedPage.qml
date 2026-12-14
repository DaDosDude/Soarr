import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Bazarr.js" as Bazarr

// Episodes or movies missing subtitles (kind "episodes" | "movies"), paged. A row's menu searches that series' or
// movie's missing subtitles.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string kind: "episodes"
    readonly property bool episodes: kind === "episodes"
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
        Bazarr.wanted(Api, service, kind, next, function(ok, recs, tot, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            pageNo = next
            total = tot
            records = records.concat(recs)
            more = recs.length >= Bazarr.PAGE && records.length < tot
        })
    }

    function title(r) {
        return episodes ? (r.seriesTitle || "") + (r.episode_number ? " " + r.episode_number : "") : (r.title || "")
    }

    function search(r) {
        Bazarr.searchItem(Api, service, kind, r, app.reportFor(service,
            episodes ? qsTr("Searching subtitles for %1").arg(r.seriesTitle) : qsTr("Searching subtitles for %1").arg(r.title)))
    }

    Component.onCompleted: reload()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records
        header: PageHeader {
            title: page.episodes ? qsTr("Wanted episodes") : qsTr("Wanted movies")
            description: page.service.name + (page.total ? " · " + page.total : "")
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.reload()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.records.length === 0
            text: page.loadError ? qsTr("Can't load") : qsTr("No subtitles missing")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: page.episodes ? qsTr("Search the series' missing subtitles") : qsTr("Search missing subtitles")
                        onClicked: page.search(modelData)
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
                    visible: page.episodes && !!modelData.episodeTitle
                    text: modelData.episodeTitle || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    text: qsTr("Missing: %1").arg(Bazarr.languages(modelData.missing_subtitles))
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                    color: Theme.secondaryHighlightColor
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
