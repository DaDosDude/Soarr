import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format

// Episodes of one season. Tap a row for search / interactive search / monitor.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var series
    property int seasonNumber
    property var detailPage: null   // SeriesDetailPage: reloads its counts when we change something
    property var episodes: []
    property bool loading: true
    property string loadError: ""
    property int generation: 0

    readonly property var stateLabels: ({
        downloaded: qsTr("Downloaded"), unaired: qsTr("Not aired yet"),
        missing: qsTr("Missing"), unmonitored: qsTr("Unmonitored")
    })

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        Arr.loadEpisodes(Api, service, series.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            var n = seasonNumber
            episodes = Arr.sortEpisodes(d.filter(function(e) { return e.seasonNumber === n }))
        })
    }

    function setMonitored(ids, monitored) {
        var gen = generation
        Arr.setEpisodesMonitored(Api, service, ids, monitored, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (!alive(gen)) return
            episodes = episodes.map(function(e) {
                if (ids.indexOf(e.id) < 0) return e
                var c = Arr.copy(e)
                c.monitored = monitored
                return c
            })
            if (detailPage) detailPage.needsReload = true
        })
    }

    // Interactive search title: "S01E02"; Whisparr v2 scenes by their title
    function episodeName(e) { return Arr.isWhisparr(service) ? (e.title || Arr.episodeLabel(service, e)) : Arr.episodeLabel(service, e) }

    function allIds() { return episodes.map(function(e) { return e.id }) }

    function interactive(query, title) {
        pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), { service: service, query: query, title: title, media: series })
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.episodes

        header: PageHeader {
            title: Arr.seasonLabel(page.seasonNumber, page.service)
            description: page.series.title
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Unmonitor all")
                visible: page.episodes.length > 0
                onClicked: page.setMonitored(page.allIds(), false)
            }
            MenuItem {
                text: qsTr("Monitor all")
                visible: page.episodes.length > 0
                onClicked: page.setMonitored(page.allIds(), true)
            }
            MenuItem {
                text: qsTr("Interactive search season")
                onClicked: page.interactive({ seriesId: page.series.id, seasonNumber: page.seasonNumber },
                                            page.series.title + " · " + Arr.seasonLabel(page.seasonNumber, page.service))
            }
            MenuItem {
                text: qsTr("Search season")
                onClicked: Arr.searchSeason(Api, page.service, page.series.id, page.seasonNumber,
                                            app.reportFor(page.service, qsTr("Search started")))
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.episodes.length === 0
            text: page.loadError ? qsTr("Can't load episodes") : qsTr("No episodes")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeMedium
            readonly property string epState: Arr.episodeState(modelData)
            opacity: modelData.monitored ? 1 : 0.6

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Search")
                        onClicked: Arr.searchEpisodes(Api, page.service, [modelData.id], app.reportFor(page.service, qsTr("Search started")))
                    }
                    MenuItem {
                        text: qsTr("Interactive search")
                        onClicked: page.interactive({ episodeId: modelData.id },
                                                    page.series.title + " " + page.episodeName(modelData))
                    }
                    MenuItem {
                        text: modelData.monitored ? qsTr("Unmonitor") : qsTr("Monitor")
                        onClicked: page.setMonitored([modelData.id], !modelData.monitored)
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
                    text: (modelData.episodeNumber ? modelData.episodeNumber + ". " : "") + (modelData.title || qsTr("TBA"))
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: (Arr.episodeDate(modelData) ? Format.relativeDate(Arr.episodeDate(modelData)) + " · " : "")
                          + page.stateLabels[row.epState]
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.epState === "missing" ? Theme.errorColor
                           : (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                }
            }

            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.episodes.length === 0
    }
}
