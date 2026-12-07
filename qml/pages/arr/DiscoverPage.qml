import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Discover.js" as Discover
import "../../js/Logic.js" as Logic
import "../../components"

// Discover (TMDB, only with online discovery on): rows of what is trending, coming soon and top rated, for
// movies or series (one tap at the top). Attached to the right of the services overview (DashboardPage).
// A tap opens the title's detail page (TmdbDetailPage), where it can be added to Radarr/Sonarr.
Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property bool discoverOn: Services.onlineDiscover && Services.hasTmdbKey
    readonly property var radarrs: Services.services.filter(function(s) { return s.type === "radarr" })
    readonly property var sonarrs: Services.services.filter(function(s) { return s.type === "sonarr" })
    property string kind: Services.setting("discoverKind", "movies")
    property string radarrId: radarrs.length ? radarrs[0].id : ""
    property string sonarrId: sonarrs.length ? sonarrs[0].id : ""
    readonly property bool movies: kind === "movies"
    // Where adding goes (may be empty: then the rows are browse-only)
    readonly property var service: Services.get(movies ? radarrId : sonarrId)
    readonly property var library: service.id ? app.store.library(service.id).items : []
    readonly property real posterWidth: Math.round((width - Theme.horizontalPageMargin) / (isPortrait ? 3.3 : 5.5))

    function row(i) { return rows.itemAt(i) }        // tests

    function setKind(k) {
        if (k === kind) return
        kind = k
        Services.setSetting("discoverKind", k)
        loadLibrary()
    }

    function loadLibrary() { if (service.id) app.store.loadLibrary(service, 300000) }   // to mark what is there

    function reload() {
        loadLibrary()
        for (var i = 0; i < rows.count; i++) rows.itemAt(i).reload()
    }

    // A title: its detail page (summary, trailers, cast; add or open the library copy from there)
    function open(x) {
        return pageStack.push(Qt.resolvedUrl("TmdbDetailPage.qml"),
                              { kind: kind, tmdbId: x.tmdbId, seed: x, serviceId: service.id || "" })
    }

    // The Radarr (movies) or Sonarr (series) that Discover adds to
    function openServer() {
        return pageStack.push(Qt.resolvedUrl("../" + Logic.pageFor(service.type)), { service: service })
    }

    function pickServer() {
        var list = movies ? radarrs : sonarrs, keys = [], labels = {}
        list.forEach(function(s) { keys.push(s.id); labels[s.id] = s.name })
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Add to"), keys: keys, labels: labels, current: service.id })
        p.picked.connect(function(id) {
            if (page.movies) page.radarrId = id
            else page.sonarrId = id
            page.loadLibrary()
        })
    }

    Component.onCompleted: loadLibrary()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: app.openSettings()
            }
            MenuItem {
                text: qsTr("Services")
                onClicked: app.goServices()
            }
            MenuItem {
                text: qsTr("Calendar")
                visible: page.radarrs.length + page.sonarrs.length > 0
                onClicked: app.openCalendar()
            }
            MenuItem {
                text: qsTr("Add to: %1").arg(page.service.name || "")
                visible: (page.movies ? page.radarrs : page.sonarrs).length > 1
                onClicked: page.pickServer()
            }
            MenuItem {
                text: page.movies ? qsTr("Go to Radarr") : qsTr("Go to Sonarr")
                visible: !!page.service.id
                onClicked: page.openServer()
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Discover") }

            // Movies | Series: one tap
            Row {
                id: kindSwitch
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.discoverOn
                Repeater {
                    model: [["movies", qsTr("Movies")], ["series", qsTr("Series")]]
                    BackgroundItem {
                        id: kindButton
                        readonly property bool current: page.kind === modelData[0]
                        width: kindSwitch.width / 2
                        height: Theme.itemSizeSmall
                        onClicked: page.setKind(modelData[0])
                        // Selected: filled in its colour (yellow movies, blue series, as on the actor page),
                        // bold white text. The other: no colour at all, grey text.
                        readonly property color kindColor: modelData[0] === "movies" ? "#f5c518" : "#3d8bfd"
                        Rectangle {
                            anchors.fill: parent
                            visible: kindButton.current
                            color: Theme.rgba(kindButton.kindColor, 0.3)
                        }
                        Label {
                            anchors.centerIn: parent
                            text: modelData[1]
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: kindButton.current
                            color: kindButton.current ? Theme.primaryColor
                                 : kindButton.highlighted ? Theme.highlightColor : Theme.rgba(Theme.secondaryColor, 0.6)
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(3, Math.round(Theme.paddingSmall * 0.75))
                            visible: kindButton.current
                            color: kindButton.kindColor
                        }
                    }
                }
            }

            Repeater {
                id: rows
                model: page.discoverOn ? Discover.ROWS : []
                DiscoverRow {
                    title: Discover.listLabels()[modelData]
                    kind: page.kind
                    list: modelData
                    library: page.library
                    posterWidth: page.posterWidth
                    onPicked: page.open(item)
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !page.discoverOn
                text: qsTr("Discover is off. Turn on \"Discover online (TMDB)\" in Settings.")
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
            }
        }

        VerticalScrollDecorator { }
    }
}
