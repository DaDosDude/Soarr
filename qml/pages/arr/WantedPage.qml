import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format

// Missing monitored episodes (Sonarr) or movies (Radarr), paged.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    readonly property bool sonarr: Arr.isSonarr(service)
    readonly property bool lidarr: Arr.isLidarr(service)        // records are albums (with artist)
    readonly property bool chaptarr: Arr.isChaptarr(service)    // records are books (with author)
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
        Arr.wanted(Api, service, next, function(ok, recs, tot, err) {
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
        if (lidarr) return r.artist ? r.artist.artistName : ""
        if (chaptarr) return r.author ? r.author.authorName : ""
        return sonarr ? (r.series ? r.series.title : "") : r.title
    }

    function subtitle(r) {
        if (lidarr) return r.title + (Arr.albumLine(r) ? " · " + Arr.albumLine(r) : "")
        if (chaptarr) return r.title + (Arr.bookLine(r) ? " · " + Arr.bookLine(r) : "")
        if (!sonarr) return [r.year, r.studio].filter(function(x) { return x }).join(" · ")
        if (Arr.isWhisparr(service))
            return (r.title || "") + (Arr.episodeDate(r) ? " · " + Format.relativeDate(Arr.episodeDate(r)) : "")
        return Arr.episodeCode(r.seasonNumber, r.episodeNumber) + " · " + (r.title || "")
               + (r.airDateUtc ? " · " + Format.relativeDate(r.airDateUtc) : "")
    }

    function search(r) {
        if (sonarr) Arr.searchEpisodes(Api, service, [r.id], app.reportFor(service, qsTr("Search started")))
        else if (lidarr) Arr.searchAlbums(Api, service, [r.id], app.reportFor(service, qsTr("Search started")))
        else if (chaptarr) Arr.searchBooks(Api, service, [r.id], app.reportFor(service, qsTr("Search started")))
        else Arr.searchItem(Api, service, r.id, app.reportFor(service, qsTr("Search started")))
    }

    function interactive(r) {
        pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), {
            service: service,
            query: sonarr ? { episodeId: r.id } : lidarr ? { albumId: r.id } : chaptarr ? { bookId: r.id } : { movieId: r.id },
            media: sonarr ? (r.series || null) : lidarr || chaptarr ? null : r,
            title: sonarr ? title(r) + " " + (Arr.isWhisparr(service) ? r.title || "" : Arr.episodeLabel(service, r))
                 : lidarr || chaptarr ? title(r) + " – " + r.title : r.title
        })
    }

    Component.onCompleted: reload()

    RemorsePopup { id: remorse }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.records

        header: PageHeader {
            title: qsTr("Wanted")
            description: page.total ? qsTr("%n missing", "", page.total) : page.service.name
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Search all missing")
                visible: page.records.length > 0
                onClicked: remorse.execute(qsTr("Searching all missing"), function() {
                    Arr.searchAllMissing(Api, page.service, app.reportFor(page.service, qsTr("Search started")))
                })
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.reload()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.records.length === 0
            text: page.loadError ? qsTr("Can't load wanted items") : qsTr("Nothing missing")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeMedium

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Search")
                        onClicked: page.search(modelData)
                    }
                    MenuItem {
                        text: qsTr("Interactive search")
                        onClicked: page.interactive(modelData)
                    }
                }
            }

            Column {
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
                    text: page.subtitle(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }

            onClicked: openMenu()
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
