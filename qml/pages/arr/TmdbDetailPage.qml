import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Discover.js" as Discover
import "../../js/Seerr.js" as Seerr
import "../../components"

// A movie or series from TMDB (Discover, or a person's credits): summary, facts, trailers (open in the
// browser) and cast (tap: that person's page). Add to Radarr/Sonarr from here, or open the library copy.
// The add runs on this page, not in the dialog: the dialog is gone when the answer comes.
Page {
    id: page
    allowedOrientations: Orientation.All

    property string kind: "movies"          // "movies" | "series"
    property int tmdbId: 0
    property var seed: ({})                  // what the list already knew (title, poster, year, overview)
    property string serviceId: ""            // Radarr/Sonarr to add to; empty: the first of that kind

    readonly property bool movies: kind === "movies"
    readonly property var servers: Services.services.filter(function(s) { return s.type === (page.movies ? "radarr" : "sonarr") })
    readonly property var service: Services.get(serviceId || (servers.length ? servers[0].id : ""))
    readonly property var library: service.id ? app.store.library(service.id).items : []
    readonly property var libraryItem: Discover.owned(library)[tmdbId] || null
    property var details: null
    property var arrItem: null              // the title as the user's Radarr/Sonarr knows it (ratings, ids, add)
    property var options: null
    property bool loading: true
    property bool busy: false
    property string loadError: ""
    property int generation: 0

    readonly property string title: details ? details.title : (seed.title || "")
    readonly property real castWidth: Math.round((width - Theme.horizontalPageMargin) / (isPortrait ? 3.6 : 6.5))

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        loadError = ""
        Discover.tmdbDetails(Api, kind, tmdbId, Discover.tmdbLanguage(Qt.locale().name), function(ok, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (ok) details = d
        })
        if (service.id) {
            app.store.loadLibrary(service, 300000)
            lookUp(gen)
        }
    }

    // Radarr/Sonarr's view of the title: more ratings (IMDb, Rotten Tomatoes, Metacritic) and the add payload.
    // Quiet on failure: the page works without it, and adding reports its own error.
    function lookUp(gen) {
        var svc = service
        Discover.lookupForAdd(Api, svc, tmdbId, function(ok, item) {
            if (!alive(gen) || !ok) return
            arrItem = item
            if (item.id > 0) app.store.putItem(svc.id, item)
        })
    }

    function facts() {
        var d = details || {}, parts = []
        var y = d.year || seed.year
        if (y) parts.push(y)
        if (d.runtime) parts.push(qsTr("%1 min").arg(d.runtime))
        if (d.seasons) parts.push(d.seasons === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(d.seasons))
        return parts.join(" · ")
    }

    function ratingList() { return Discover.ratings(details, arrItem) }
    function linkList() { return Discover.links(details, arrItem) }

    function openLibrary() {
        pageStack.push(Qt.resolvedUrl(movies ? "MovieDetailPage.qml" : "SeriesDetailPage.qml"),
                       { service: service, item: libraryItem })
    }

    function openPerson(c) {
        return pageStack.push(Qt.resolvedUrl("TmdbPersonPage.qml"),
                              { personId: c.id, seed: { name: c.name, photo: c.photo } })
    }

    // Radarr/Sonarr looks the title up by its TMDB id; then the usual add dialog
    function startAdd() {
        var svc = service
        if (!svc.id)
            return app.notify(movies ? qsTr("Add a Radarr service to add movies") : qsTr("Add a Sonarr service to add series"))
        busy = true
        var gen = generation
        if (arrItem && !(arrItem.id > 0) && svc.id === service.id) return withOptions(svc, function(opts) { page.askAdd(svc, arrItem, opts) })
        Discover.lookupForAdd(Api, svc, tmdbId, function(ok, item, err) {
            if (!alive(gen)) return
            if (!ok) { busy = false; return app.notify(err) }
            if (item.id > 0) {          // in the library after all (not loaded yet)
                busy = false
                app.store.putItem(svc.id, item)
                return
            }
            withOptions(svc, function(opts) { page.askAdd(svc, item, opts) })
        })
    }

    function askAdd(svc, item, opts) {
        var d = pageStack.push(Qt.resolvedUrl("MediaOptionsDialog.qml"), { service: svc, item: item, options: opts })
        d.accepted.connect(function() { page.add(svc, item, d.payload()) })
    }

    function withOptions(svc, cb) {
        if (options && options.id === svc.id) { busy = false; return cb(options.value) }
        var gen = generation
        Arr.addOptions(Api, svc, function(ok, o, err) {
            if (!alive(gen)) return
            busy = false
            if (!ok) return app.notify(err)
            options = { id: svc.id, value: o }
            cb(o)
        })
    }

    function add(svc, item, payload) {
        Arr.add(Api, svc, payload, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Added %1").arg(d.title || item.title))
            app.store.putItem(svc.id, d)
            app.store.touched(svc)
        })
    }

    // Seerr (Overseerr / Jellyseerr): request the title there instead of adding it straight to Radarr/Sonarr
    readonly property var seerrs: Services.services.filter(function(x) { return x.type === "seerr" })
    property bool requesting: false
    function requestInSeerr() {
        var svc = seerrs[0], name = (details && details.title) || seed.title || ""
        requesting = true
        Seerr.requestTitle(Api, svc, kind, tmdbId, function(ok, st, d, err) {
            if (typeof page !== "undefined" && page) page.requesting = false
            app.notify(ok ? qsTr("Requested in %1: %2").arg(svc.name).arg(name) : err)
            if (ok) app.store.touched(svc)
        })
    }

    function pickServer() {
        var keys = [], labels = {}
        servers.forEach(function(s) { keys.push(s.id); labels[s.id] = s.name })
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Add to"), keys: keys, labels: labels, current: service.id })
        p.picked.connect(function(id) {
            page.serviceId = id
            page.arrItem = null
            app.store.loadLibrary(Services.get(id), 300000)
            page.lookUp(page.generation)
        })
    }

    Component.onCompleted: load()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            visible: page.servers.length > 1
            MenuItem {
                text: qsTr("Add to: %1").arg(page.service.name || "")
                onClicked: page.pickServer()
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            Item {          // backdrop with the title over it; no backdrop: just the header
                width: parent.width
                height: backdrop.visible ? Math.round(width * 9 / 16) : header.height
                PosterImage {
                    id: backdrop
                    anchors.fill: parent
                    visible: !!(page.details && page.details.backdrop)
                    source: page.details ? page.details.backdrop : ""
                    color: "transparent"
                }
                Rectangle {
                    anchors.fill: parent
                    visible: backdrop.visible
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Theme.rgba("black", 0.55) }
                        GradientStop { position: 0.45; color: "transparent" }
                    }
                }
                PageHeader {
                    id: header
                    title: page.title
                    description: page.movies ? qsTr("Movie") : qsTr("Series")
                }
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                PosterImage {
                    id: poster
                    width: Math.round(parent.width / 3)
                    height: Math.round(width * 1.5)
                    source: (page.details && page.details.poster) || page.seed.poster || ""
                }
                Column {
                    width: parent.width - poster.width - parent.spacing
                    spacing: Theme.paddingSmall
                    Label {
                        width: parent.width
                        text: page.facts()
                        wrapMode: Text.Wrap
                        color: Theme.highlightColor
                    }
                    Flow {          // TMDB 8.1 · IMDb 8.4 · Rotten Tomatoes 92% · Metacritic 79
                        width: parent.width
                        spacing: Theme.paddingSmall
                        Repeater {
                            model: page.details ? page.ratingList() : []
                            Rectangle {
                                width: chip.implicitWidth + 2 * Theme.paddingSmall
                                height: chip.implicitHeight + Theme.paddingSmall
                                radius: Theme.paddingSmall
                                color: Theme.rgba(Theme.highlightBackgroundColor, 0.2)
                                Label {
                                    id: chip
                                    anchors.centerIn: parent
                                    text: modelData.source + " <b>" + modelData.text + "</b>"
                                    textFormat: Text.StyledText
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                    color: Theme.highlightColor
                                }
                            }
                        }
                    }
                    Label {
                        width: parent.width
                        visible: text.length > 0
                        text: page.details ? page.details.genres.join(", ") : ""
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryHighlightColor
                    }
                    Label {
                        width: parent.width
                        visible: text.length > 0
                        text: !page.details || !page.details.makers.length ? ""
                              : (page.movies ? qsTr("Directed by %1") : qsTr("Created by %1")).arg(page.details.makers.join(", "))
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryColor
                    }
                    Label {
                        width: parent.width
                        visible: text.length > 0
                        text: page.details ? page.details.status : ""
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                    }
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthLarge
                enabled: !page.busy
                text: page.libraryItem ? qsTr("In library: open")
                      : page.service.id ? qsTr("Add to %1").arg(page.service.name)
                      : (page.movies ? qsTr("Add to Radarr") : qsTr("Add to Sonarr"))
                onClicked: page.libraryItem ? page.openLibrary() : page.startAdd()
            }
            // Seerr: ask for it the way the people using the media server do (it adds it when approved)
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthLarge
                visible: !page.libraryItem && page.seerrs.length > 0
                enabled: !page.requesting
                text: page.requesting ? qsTr("Requesting…") : qsTr("Request in %1").arg(page.seerrs.length ? page.seerrs[0].name : "")
                onClicked: page.requestInSeerr()
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.details ? page.details.tagline : ""
                wrapMode: Text.Wrap
                font.italic: true
                color: Theme.highlightColor
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: (page.details && page.details.overview) || page.seed.overview || ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.loadError.length > 0
                text: page.loadError
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.errorColor
            }

            SectionHeader {
                text: qsTr("Trailers")
                visible: !!page.details && page.details.trailers.length > 0
            }
            Repeater {
                model: page.details ? page.details.trailers : []
                BackgroundItem {
                    id: trailerItem
                    width: column.width
                    height: Theme.itemSizeSmall
                    onClicked: Qt.openUrlExternally(modelData.url)
                    Image {
                        id: playIcon
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        source: "image://theme/icon-m-play?" + (trailerItem.highlighted ? Theme.highlightColor : Theme.primaryColor)
                    }
                    Label {
                        anchors {
                            left: playIcon.right; leftMargin: Theme.paddingMedium
                            right: parent.right; rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData.name + " · " + modelData.site
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeSmall
                        color: trailerItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }

            SectionHeader {
                text: qsTr("Cast")
                visible: castView.count > 0
            }
            SilicaListView {
                id: castView
                width: parent.width
                height: count > 0 ? Math.round(page.castWidth * 1.5) + 3 * Theme.fontSizeExtraSmall + Theme.paddingMedium : 0
                orientation: ListView.Horizontal
                model: page.details ? page.details.cast : []
                header: Item { width: Theme.horizontalPageMargin; height: 1 }
                footer: Item { width: Theme.horizontalPageMargin; height: 1 }
                spacing: Theme.paddingMedium
                delegate: BackgroundItem {
                    id: castItem
                    width: page.castWidth
                    height: castView.height
                    onClicked: page.openPerson(modelData)
                    PosterImage {
                        id: photo
                        width: parent.width
                        height: Math.round(width * 1.5)
                        source: modelData.photo
                    }
                    Label {
                        id: castName
                        anchors { left: photo.left; right: photo.right; top: photo.bottom; topMargin: Theme.paddingSmall }
                        text: modelData.name
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: castItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                    Label {
                        anchors { left: photo.left; right: photo.right; top: castName.bottom }
                        text: modelData.character
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }
                HorizontalScrollDecorator { }
            }

            SectionHeader {
                text: qsTr("Links")
                visible: linkRepeater.count > 0
            }
            Repeater {
                id: linkRepeater
                model: page.details ? page.linkList() : []
                BackgroundItem {
                    id: linkItem
                    width: column.width
                    height: Theme.itemSizeSmall
                    onClicked: Qt.openUrlExternally(modelData.url)
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.name
                        color: linkItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: linkRepeater.count > 0
                text: qsTr("Trailers and links open in your browser.")
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: (page.loading && !page.details) || page.busy
    }
}
