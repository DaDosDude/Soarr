import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Discover.js" as Discover
import "../../components"

// Discover (TMDB, only with online discovery on): rows of what is trending, coming soon and top rated, for
// movies or series (one tap at the top). Attached to the right of the services overview (DashboardPage).
// Titles in the library are marked and open their page; others open the add dialog of Radarr/Sonarr.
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
    property var options: ({})          // service id -> add options (profiles, folders), loaded once
    property bool busy: false
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function row(i) { return rows.itemAt(i) }        // tests

    function setKind(k) {
        if (k === kind) return
        kind = k
        Services.setSetting("discoverKind", k)
        loadLibrary()
    }

    function loadLibrary() { if (service.id) app.store.loadLibrary(service, 300000) }   // to mark what is there

    function reload() {
        generation++
        busy = false
        loadLibrary()
        for (var i = 0; i < rows.count; i++) rows.itemAt(i).reload()
    }

    function open(x) {
        var svc = service
        if (x.inLibrary && x.libraryItem)
            return pageStack.push(Qt.resolvedUrl(movies ? "MovieDetailPage.qml" : "SeriesDetailPage.qml"),
                                  { service: svc, item: x.libraryItem })
        if (!svc.id)
            return app.notify(movies ? qsTr("Add a Radarr service to add movies") : qsTr("Add a Sonarr service to add series"))
        busy = true
        var gen = generation
        Discover.lookupForAdd(Api, svc, x.tmdbId, function(ok, item, err) {
            if (!alive(gen)) return
            busy = false
            if (!ok) return app.notify(err)
            if (item.id > 0) {          // in the library after all (not loaded yet): its page
                app.store.putItem(svc.id, item)
                return pageStack.push(Qt.resolvedUrl(page.movies ? "MovieDetailPage.qml" : "SeriesDetailPage.qml"),
                                      { service: svc, item: item })
            }
            askAdd(svc, item)
        })
    }

    function askAdd(svc, item) {
        withOptions(svc, function(opts) {
            var d = pageStack.push(Qt.resolvedUrl("MediaOptionsDialog.qml"), { service: svc, item: item, options: opts })
            d.accepted.connect(function() { page.add(svc, item, d.payload()) })
        })
    }

    function withOptions(svc, cb) {
        if (options[svc.id]) return cb(options[svc.id])
        busy = true
        var gen = generation
        Arr.addOptions(Api, svc, function(ok, o, err) {
            if (!alive(gen)) return
            busy = false
            if (!ok) return app.notify(err)
            var all = {}
            for (var k in options) all[k] = options[k]
            all[svc.id] = o
            options = all
            cb(o)
        })
    }

    // Runs here, not in the dialog: the dialog is gone when the answer comes. The library update marks
    // the title in every row.
    function add(svc, item, payload) {
        Arr.add(Api, svc, payload, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Added %1").arg(d.title || item.title))
            app.store.putItem(svc.id, d)
            app.store.touched(svc)
        })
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
                onClicked: pageStack.push(Qt.resolvedUrl("../SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("Add to: %1").arg(page.service.name || "")
                visible: (page.movies ? page.radarrs : page.sonarrs).length > 1
                onClicked: page.pickServer()
            }
            MenuItem {
                text: qsTr("Refresh")
                visible: page.discoverOn
                onClicked: page.reload()
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Discover")
                description: page.discoverOn ? (page.movies ? qsTr("Movies") : qsTr("Series")) : ""
            }

            // Movies | Series: one tap
            Row {
                id: kindSwitch
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.discoverOn
                Repeater {
                    model: [["movies", qsTr("Movies")], ["series", qsTr("Series")]]
                    BackgroundItem {
                        readonly property bool current: page.kind === modelData[0]
                        width: kindSwitch.width / 2
                        height: Theme.itemSizeSmall
                        onClicked: page.setKind(modelData[0])
                        Rectangle {          // the selected one stands out
                            anchors.fill: parent
                            visible: parent.current
                            color: Theme.rgba(Theme.highlightBackgroundColor, 0.25)
                        }
                        Label {
                            anchors.centerIn: parent
                            text: modelData[1]
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: parent.current
                            color: parent.current || parent.highlighted ? Theme.highlightColor : Theme.secondaryColor
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(2, Math.round(Theme.paddingSmall / 2))
                            color: parent.current ? Theme.highlightColor : Theme.rgba(Theme.secondaryColor, 0.3)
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

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.busy
    }
}
