import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Discover.js" as Discover
import "../../components"

// A person from a cast list (TMDB): photo, biography and what they worked on, newest first. A yellow
// block in front marks a movie, a blue one a series; titles in the library are marked. Tap: its detail
// page, where it can be added.
Page {
    id: page
    allowedOrientations: Orientation.All

    property int personId: 0
    property var seed: ({})          // name, photo from the cast list
    property var person: null
    property string filter: "all"    // all | movies | series
    property bool loading: true
    property string loadError: ""
    property bool bioOpen: false
    property int generation: 0

    readonly property color movieColor: "#f5c518"
    readonly property color seriesColor: "#3d8bfd"

    readonly property var radarrs: Services.services.filter(function(s) { return s.type === "radarr" })
    readonly property var sonarrs: Services.services.filter(function(s) { return s.type === "sonarr" })
    readonly property var movieLibrary: radarrs.length ? app.store.library(radarrs[0].id).items : []
    readonly property var seriesLibrary: sonarrs.length ? app.store.library(sonarrs[0].id).items : []
    readonly property var credits: person ? Discover.markCredits(person.credits, movieLibrary, seriesLibrary) : []
    readonly property var shown: filter === "all" ? credits : credits.filter(function(c) { return c.kind === page.filter })

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        loadError = ""
        Discover.tmdbPerson(Api, personId, Discover.tmdbLanguage(Qt.locale().name), function(ok, p, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (ok) person = p
        })
        if (radarrs.length) app.store.loadLibrary(radarrs[0], 300000)
        if (sonarrs.length) app.store.loadLibrary(sonarrs[0], 300000)
    }

    function count(kind) { return credits.filter(function(c) { return c.kind === kind }).length }

    function lifeLine() {
        if (!person) return ""
        var parts = []
        if (person.department) parts.push(person.department)
        if (person.born) parts.push(person.died ? person.born.substring(0, 4) + "–" + person.died.substring(0, 4)
                                                : qsTr("born %1").arg(Qt.formatDate(new Date(person.born + "T12:00:00"), Qt.DefaultLocaleShortDate)))
        if (person.place) parts.push(person.place)
        return parts.join(" · ")
    }

    function open(c) {
        return pageStack.push(Qt.resolvedUrl("TmdbDetailPage.qml"),
                              { kind: c.kind, tmdbId: c.tmdbId, seed: { title: c.title, poster: c.poster, year: c.year } })
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.shown

        header: Column {
            width: view.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.person ? page.person.name : (page.seed.name || "")
            }
            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge
                PosterImage {
                    id: photo
                    width: Math.round(parent.width / 3)
                    height: Math.round(width * 1.5)
                    source: (page.person && page.person.photo) || page.seed.photo || ""
                }
                Column {
                    width: parent.width - photo.width - parent.spacing
                    spacing: Theme.paddingSmall
                    Label {
                        width: parent.width
                        text: page.lifeLine()
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.highlightColor
                    }
                    Label {
                        width: parent.width
                        visible: !!page.person
                        text: (page.count("movies") === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(page.count("movies")))
                              + " · " + qsTr("%1 series").arg(page.count("series"))
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryHighlightColor
                    }
                }
            }

            BackgroundItem {        // biography: a few lines, tap for all
                id: bioButton
                width: parent.width
                visible: !!page.person && page.person.biography.length > 0
                height: bio.height + 2 * Theme.paddingSmall
                onClicked: page.bioOpen = !page.bioOpen
                Label {
                    id: bio
                    x: Theme.horizontalPageMargin
                    y: Theme.paddingSmall
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: page.person ? page.person.biography : ""
                    wrapMode: Text.Wrap
                    maximumLineCount: page.bioOpen ? 1000 : 5
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                    color: bioButton.highlighted ? Theme.highlightColor : Theme.secondaryHighlightColor
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.loadError.length > 0
                text: page.loadError
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }

            Row {           // All | Movies | Series, one tap; the coloured line says which
                width: parent.width
                visible: !!page.person
                Repeater {
                    model: [["all", qsTr("All")], ["movies", qsTr("Movies")], ["series", qsTr("Series")]]
                    BackgroundItem {
                        id: filterButton
                        readonly property bool current: page.filter === modelData[0]
                        width: parent.width / 3
                        height: Theme.itemSizeSmall
                        onClicked: page.filter = modelData[0]
                        Label {
                            anchors.centerIn: parent
                            text: modelData[1]
                            font.bold: filterButton.current
                            color: filterButton.current || filterButton.highlighted ? Theme.highlightColor : Theme.secondaryColor
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Theme.paddingSmall / 2
                            color: !filterButton.current ? Theme.rgba(Theme.secondaryColor, 0.3)
                                 : modelData[0] === "movies" ? page.movieColor
                                 : modelData[0] === "series" ? page.seriesColor : Theme.highlightColor
                        }
                    }
                }
            }
        }

        delegate: BackgroundItem {
            id: credit
            width: view.width
            height: Math.max(thumb.height, texts.height) + 2 * Theme.paddingSmall
            onClicked: page.open(modelData)

            Rectangle {         // yellow: movie, blue: series
                id: block
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.paddingSmall
                height: thumb.height
                color: modelData.kind === "movies" ? page.movieColor : page.seriesColor
            }
            PosterImage {
                id: thumb
                anchors { left: block.right; leftMargin: Theme.paddingSmall; verticalCenter: parent.verticalCenter }
                width: Theme.itemSizeSmall * 0.8
                height: Math.round(width * 1.5)
                source: modelData.poster
            }
            Column {
                id: texts
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.title
                    truncationMode: TruncationMode.Fade
                    color: credit.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [modelData.year || qsTr("Not out yet"), modelData.kind === "movies" ? qsTr("Movie") : qsTr("Series"),
                           modelData.inLibrary ? qsTr("In library") : ""].filter(function(p) { return p }).join(" · ")
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: modelData.inLibrary ? Theme.highlightColor : Theme.secondaryHighlightColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: modelData.role
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && !page.person
    }
}
