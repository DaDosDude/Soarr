import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Lidarr: the tracks of one album (per disc when there are more), with the cover on top.
// Pull-down: monitor, search, interactive search for the album. Same role as SeasonPage.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var artist
    property var album
    property var detailPage: null   // ArtistDetailPage: reloads its counts when we change something
    property var tracks: []
    property bool loading: true
    property string loadError: ""
    property int generation: 0
    readonly property bool discs: tracks.some(function(t) { return t.mediumNumber > 1 })

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        Arr.loadTracks(Api, service, album.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (ok) tracks = d
        })
    }

    function setMonitored(monitored) {
        var gen = generation
        Arr.setAlbumsMonitored(Api, service, [album.id], monitored, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (!alive(gen)) return
            var c = Arr.copy(album)
            c.monitored = monitored
            album = c
            if (detailPage) detailPage.needsReload = true
        })
    }

    function interactive() {
        pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), {
            service: service, query: { albumId: album.id }, media: null, title: artist.title + " – " + album.title
        })
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.tracks

        header: Column {
            width: view.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.album.title
                description: page.artist.title
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                PosterImage {
                    id: cover
                    width: Math.round(parent.width / 2.5)
                    height: width
                    source: Arr.poster(Api, page.service, page.album, 500, "cover")
                }
                Column {
                    width: parent.width - cover.width - parent.spacing
                    spacing: Theme.paddingSmall
                    InfoLabel { label: qsTr("Type"); value: page.album.albumType || "" }
                    InfoLabel { label: qsTr("Released"); value: page.album.releaseDate ? Format.relativeDate(page.album.releaseDate) : "" }
                    InfoLabel {
                        label: qsTr("Tracks")
                        value: qsTr("%1 of %2").arg(Arr.stats(page.album).have).arg(Arr.stats(page.album).want)
                    }
                    InfoLabel { label: qsTr("Length"); value: page.album.duration ? Format.runtime(Math.round(page.album.duration / 60000)) : "" }
                    InfoLabel { label: qsTr("Monitored"); value: page.album.monitored ? qsTr("Yes") : qsTr("No") }
                }
            }
            Item { width: 1; height: Theme.paddingSmall }
        }

        section.property: page.discs ? "mediumNumber" : ""
        section.delegate: SectionHeader { text: qsTr("Disc %1").arg(section) }

        PullDownMenu {
            MenuItem {
                text: page.album.monitored ? qsTr("Unmonitor album") : qsTr("Monitor album")
                onClicked: page.setMonitored(!page.album.monitored)
            }
            MenuItem {
                text: qsTr("Interactive search")
                onClicked: page.interactive()
            }
            MenuItem {
                text: qsTr("Search album")
                onClicked: Arr.searchAlbums(Api, page.service, [page.album.id], app.reportFor(page.service, qsTr("Search started")))
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.tracks.length === 0
            text: page.loadError ? qsTr("Can't load tracks") : qsTr("No tracks")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeSmall

            Label {
                id: num
                x: Theme.horizontalPageMargin
                width: Theme.itemSizeExtraSmall * 0.6
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.trackNumber || ""
                horizontalAlignment: Text.AlignRight
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
            }
            Label {
                anchors {
                    left: num.right; leftMargin: Theme.paddingMedium
                    right: len.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                text: modelData.title || ""
                truncationMode: TruncationMode.Fade
                color: modelData.hasFile ? (row.highlighted ? Theme.highlightColor : Theme.primaryColor)
                     : (page.album.monitored ? Theme.errorColor : Theme.secondaryColor)
            }
            Label {
                id: len
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                text: Arr.trackTime(modelData.duration)
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.tracks.length === 0
    }
}
