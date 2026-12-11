import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// One movie: poster, facts, file, overview; search, monitor, delete.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var item
    property bool overviewOpen: false
    property int generation: 0

    readonly property var file: item && item.movieFile ? item.movieFile : null

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        Arr.loadItem(Api, service, item.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok) setItem(d)
            else app.notify(err)
        })
    }

    function setItem(d) {
        item = d
        app.store.putItem(service.id, d)
    }

    function toggleMonitored() {
        var gen = generation, svcId = service.id
        Arr.setMonitored(Api, service, item, !item.monitored, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svcId, d)
        })
    }

    // Edit profile, folder, monitoring…: options first, then the dialog; the page saves.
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
        // Only svc in the callback: the page can be gone by then
        Arr.deleteItem(Api, svc, id, deleteFiles, exclude, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.store.touched(svc)
            app.notify(qsTr("Deleted %1").arg(title))
            app.store.removeItem(svc.id, id)
            if (typeof page !== "undefined" && page && pageStack.currentPage === page) pageStack.pop()
        })
    }

    function statusText() {
        if (item.hasFile) return qsTr("Downloaded")
        if (!item.isAvailable) {
            switch (item.status) {
            case "announced": return qsTr("Announced")
            case "inCinemas": return qsTr("In cinemas")
            }
            return qsTr("Not available yet")
        }
        return item.monitored ? qsTr("Missing") : qsTr("Not downloaded")
    }

    function rating() {
        var r = item.ratings || {}
        var parts = []
        if (r.imdb && r.imdb.value) parts.push("IMDb " + r.imdb.value)
        if (r.tmdb && r.tmdb.value) parts.push("TMDb " + r.tmdb.value)
        if (!parts.length && r.value) parts.push(String(r.value))   // Radarr v3: {votes, value}
        return parts.join(" · ")
    }

    Component.onCompleted: load()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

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
                text: page.item.monitored ? qsTr("Unmonitor") : qsTr("Monitor")
                onClicked: page.toggleMonitored()
            }
            MenuItem {
                text: qsTr("Refresh and scan")
                onClicked: Arr.refreshItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Refresh started")))
            }
            MenuItem {
                text: qsTr("Interactive search")
                onClicked: pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), {
                    service: page.service, query: { movieId: page.item.id }, media: page.item,
                    title: page.item.title + (page.item.year ? " (" + page.item.year + ")" : "")
                })
            }
            MenuItem {
                text: qsTr("Search")
                onClicked: Arr.searchItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Search started")))
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.item.title
                description: [Arr.kindLine(page.service, page.item), page.item.monitored ? "" : qsTr("Unmonitored")]
                             .filter(function(x) { return x }).join(" · ")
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

                    InfoLabel { label: qsTr("Year"); value: page.item.year || "" }
                    InfoLabel {
                        label: qsTr("Status")
                        value: page.statusText()
                        valueColor: page.item.monitored && !page.item.hasFile && page.item.isAvailable
                                    ? Theme.errorColor : Theme.highlightColor
                    }
                    InfoLabel { label: qsTr("Quality"); value: page.file ? Arr.qualityName(page.file.quality) : "" }
                    InfoLabel { label: qsTr("Size"); value: page.item.sizeOnDisk ? Format.bytes(page.item.sizeOnDisk) : "" }
                    InfoLabel { label: qsTr("Runtime"); value: Format.runtime(page.item.runtime) }
                    InfoLabel { label: qsTr("Rating"); value: page.rating() }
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

            Column {
                width: parent.width

                DetailItem { label: qsTr("In cinemas"); value: Format.date(page.item.inCinemas); visible: !!page.item.inCinemas }
                DetailItem { label: qsTr("Digital"); value: Format.date(page.item.digitalRelease); visible: !!page.item.digitalRelease }
                DetailItem { label: qsTr("Physical"); value: Format.date(page.item.physicalRelease); visible: !!page.item.physicalRelease }
                // Whisparr v3: one release date, the studio as studioTitle, performers by name
                DetailItem {
                    label: page.item.itemType === "scene" ? qsTr("Released") : qsTr("Release")
                    value: Format.date(String(page.item.releaseDate || "").substring(0, 10))   // a calendar date
                    visible: Arr.isWhisparr3(page.service) && !!page.item.releaseDate
                }
                DetailItem {
                    label: qsTr("Studio")
                    value: page.item.studio || page.item.studioTitle || ""
                    visible: value !== ""
                }
                DetailItem {
                    label: qsTr("Performers")
                    value: (page.item.performerNames || []).join(", ")
                    visible: value !== ""
                }
                DetailItem {
                    label: qsTr("Genres")
                    value: (page.item.genres || []).join(", ")
                    visible: (page.item.genres || []).length > 0
                }
                DetailItem {
                    label: qsTr("File")
                    value: page.file ? (page.file.relativePath || "") : ""
                    visible: !!page.file
                }
                DetailItem { label: qsTr("Path"); value: page.item.path || ""; visible: !!page.item.path }
                DetailItem { label: qsTr("Added"); value: Format.date(page.item.added); visible: !!page.item.added }
            }
        }

        VerticalScrollDecorator { }
    }
}
