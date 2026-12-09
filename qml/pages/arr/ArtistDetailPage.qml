import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Lidarr: one artist (facts, overview) and its albums, newest first. An album row opens its tracks
// (AlbumPage); its menu monitors, searches or opens the interactive search. Same structure as SeriesDetailPage.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var item              // artist; refreshed from the server on open
    property var albums: []
    property bool albumsLoading: true
    property string albumsError: ""
    property bool needsReload: false
    property bool overviewOpen: false
    property int generation: 0
    readonly property var st: Arr.stats(item)

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        Arr.loadItem(Api, service, item.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok) setItem(d)
            else app.notify(err)
        })
        Arr.loadAlbums(Api, service, item.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            albumsLoading = false
            albumsError = ok ? "" : err
            if (ok) albums = d
        })
    }

    function setItem(d) {
        item = d
        app.store.putItem(service.id, d)
    }

    // PUT returns the updated artist.
    function updated(gen) {
        var svcId = service.id
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svcId, d)
        }
    }

    function toggleMonitored() {
        Arr.setMonitored(Api, service, item, !item.monitored, updated(generation))
    }

    function setAlbumMonitored(albumId, monitored) {
        var gen = generation
        Arr.setAlbumsMonitored(Api, service, [albumId], monitored, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (!alive(gen)) return
            albums = albums.map(function(a) {
                if (a.id !== albumId) return a
                var c = Arr.copy(a)
                c.monitored = monitored
                return c
            })
            load()          // the artist's counts follow what is monitored
        })
    }

    function interactive(a) {
        pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), {
            service: service, query: { albumId: a.id }, media: null, title: item.title + " – " + a.title
        })
    }

    // Edit profiles, folder, monitoring: options first, then the dialog; the page saves.
    property bool optionsLoading: false
    function askEdit() {
        if (optionsLoading) return
        optionsLoading = true
        Arr.addOptions(Api, service, function(ok, o, err) {
            if (typeof page === "undefined" || !page) return
            page.optionsLoading = false
            if (!ok) return app.notify(err)
            var d = pageStack.push(Qt.resolvedUrl("MediaOptionsDialog.qml"),
                                   { service: page.service, item: page.item, options: o, editing: true })
            d.accepted.connect(function() { page.save(d.edit()) })
        })
    }

    function save(e) {
        var gen = generation, svc = service
        Arr.saveItem(Api, service, e.item, e.moveFiles, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(e.moveFiles ? qsTr("Saved, moving files") : qsTr("Saved"))
            app.store.touched(svc)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svc.id, d)
        })
    }

    function askDelete() {
        var d = pageStack.push(Qt.resolvedUrl("DeleteMediaDialog.qml"), { title: item.title })
        d.accepted.connect(function() { page.remove(d.deleteFiles, d.exclude) })
    }

    function remove(deleteFiles, exclude) {
        var id = item.id, title = item.title, svc = service
        Arr.deleteItem(Api, service, id, deleteFiles, exclude, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.store.touched(svc)
            app.notify(qsTr("Deleted %1").arg(title))
            app.store.removeItem(svc.id, id)
            if (typeof page !== "undefined" && page && pageStack.currentPage === page) pageStack.pop()
        })
    }

    function statusText() {
        switch (item.status) {
        case "continuing": return qsTr("Active")
        case "ended": return qsTr("Ended")
        case "deleted": return qsTr("Removed from MusicBrainz")
        }
        return item.status || ""
    }

    onStatusChanged: {
        if (status === PageStatus.Active && needsReload) {
            needsReload = false
            load()
        }
    }
    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.albums

        PullDownMenu {
            MenuItem {
                text: qsTr("Delete…")
                onClicked: page.askDelete()
            }
            MenuItem {
                text: qsTr("Edit…")
                onClicked: page.askEdit()
            }
            MenuItem {
                text: page.item.monitored ? qsTr("Unmonitor artist") : qsTr("Monitor artist")
                onClicked: page.toggleMonitored()
            }
            MenuItem {
                text: qsTr("Refresh and scan")
                onClicked: Arr.refreshItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Refresh started")))
            }
            MenuItem {
                text: qsTr("Search monitored albums")
                onClicked: Arr.searchItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Search started")))
            }
        }

        header: Column {
            width: view.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.item.title
                description: page.item.monitored ? (page.item.disambiguation || "") : qsTr("Unmonitored")
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                PosterImage {
                    id: poster
                    width: Math.round(parent.width / 3)
                    height: Math.round(width * 1.5)
                    source: Arr.poster(Api, page.service, page.item, false)
                }

                Column {
                    width: parent.width - poster.width - parent.spacing
                    spacing: Theme.paddingSmall

                    InfoLabel { label: qsTr("Type"); value: page.item.artistType || "" }
                    InfoLabel { label: qsTr("Status"); value: page.statusText() }
                    InfoLabel { label: qsTr("Genres"); value: (page.item.genres || []).slice(0, 3).join(", ") }
                    InfoLabel {
                        label: qsTr("Tracks")
                        value: qsTr("%1 of %2 (%3 total)").arg(page.st.have).arg(page.st.want).arg(page.st.total)
                        valueColor: page.item.monitored && page.st.have < page.st.want ? Theme.errorColor : Theme.highlightColor
                    }
                    InfoLabel { label: qsTr("On disk"); value: page.st.size ? Format.bytes(page.st.size) : "" }
                    InfoLabel {
                        label: qsTr("Next album")
                        value: page.item.nextAlbum && page.item.nextAlbum.releaseDate
                               ? page.item.nextAlbum.title + " · " + Format.relativeDate(page.item.nextAlbum.releaseDate) : ""
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.item.overview || ""
                wrapMode: Text.Wrap
                maximumLineCount: page.overviewOpen ? 1000 : 4
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                MouseArea {
                    anchors.fill: parent
                    onClicked: page.overviewOpen = !page.overviewOpen
                }
            }

            SectionHeader { text: qsTr("Albums") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !page.albumsLoading && page.albums.length === 0
                text: page.albumsError || qsTr("No albums")
                wrapMode: Text.Wrap
                color: page.albumsError ? Theme.errorColor : Theme.secondaryHighlightColor
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.albumsLoading
                visible: running
            }
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeLarge
            readonly property var s: Arr.stats(modelData)
            opacity: modelData.monitored ? 1 : 0.6

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: modelData.monitored ? qsTr("Unmonitor album") : qsTr("Monitor album")
                        onClicked: page.setAlbumMonitored(modelData.id, !modelData.monitored)
                    }
                    MenuItem {
                        text: qsTr("Search album")
                        onClicked: Arr.searchAlbums(Api, page.service, [modelData.id],
                                                    app.reportFor(page.service, qsTr("Search started")))
                    }
                    MenuItem {
                        text: qsTr("Interactive search")
                        onClicked: page.interactive(modelData)
                    }
                }
            }

            PosterImage {
                id: cover
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: row.contentHeight - Theme.paddingMedium
                width: height
                source: Arr.poster(Api, page.service, modelData, true, "cover")
            }

            Column {
                anchors {
                    left: cover.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.title
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Arr.albumLine(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    text: qsTr("%1 of %2 tracks").arg(row.s.have).arg(row.s.want)
                          + (row.s.size ? " · " + Format.bytes(row.s.size) : "")
                          + (modelData.monitored ? "" : " · " + qsTr("Unmonitored"))
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: modelData.monitored && row.s.have < row.s.want ? Theme.errorColor
                           : (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                }
            }

            onClicked: pageStack.push(Qt.resolvedUrl("AlbumPage.qml"), {
                service: page.service, artist: page.item, album: modelData, detailPage: page
            })
        }

        VerticalScrollDecorator { }
    }
}
