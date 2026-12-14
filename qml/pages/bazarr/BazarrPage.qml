import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Bazarr.js" as Bazarr

// Bazarr: wanted subtitles (episodes, movies) with their counts, history, providers, and Bazarr's own health issues.
// Pull-down: search all wanted (most used, at the bottom), web UI.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var badges: null               // {episodes, movies, providers, status}
    property var issues: []
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        Bazarr.badges(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (ok && d && typeof d === "object") badges = d
        })
        Bazarr.health(Api, service, function(ok, st, d) {
            if (alive(gen) && ok) issues = d
        })
    }

    function open(file, props) {
        var p = { service: service }
        for (var k in props) p[k] = props[k]
        pageStack.push(Qt.resolvedUrl(file), p)
    }

    onStatusChanged: if (status === PageStatus.Active && badges) load()     // back from a list: counts may have changed
    Component.onCompleted: load()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
            MenuItem {
                text: qsTr("Search all wanted")
                onClicked: remorse.execute(qsTr("Searching all wanted subtitles"), function() {
                    Bazarr.searchAllWanted(Api, page.service, app.reportFor(page.service, qsTr("Search started")))
                })
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: page.service.name
                ServiceIcon {      // the service's icon, left of the title
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: qsTr("Subtitles")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.loadError.length > 0
                text: page.loadError
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }

            SectionHeader { text: qsTr("Wanted") }
            NavItem {
                width: parent.width
                text: qsTr("Episodes")
                icon: "image://theme/icon-m-video"
                counter: page.badges ? page.badges.episodes || 0 : -1
                onClicked: page.open("BazarrWantedPage.qml", { kind: "episodes" })
            }
            NavItem {
                width: parent.width
                text: qsTr("Movies")
                icon: "image://theme/icon-m-media"
                counter: page.badges ? page.badges.movies || 0 : -1
                onClicked: page.open("BazarrWantedPage.qml", { kind: "movies" })
            }

            SectionHeader { text: qsTr("History") }
            NavItem {
                width: parent.width
                text: qsTr("Episodes")
                icon: "image://theme/icon-m-time"
                onClicked: page.open("BazarrHistoryPage.qml", { kind: "episodes" })
            }
            NavItem {
                width: parent.width
                text: qsTr("Movies")
                icon: "image://theme/icon-m-time"
                onClicked: page.open("BazarrHistoryPage.qml", { kind: "movies" })
            }

            SectionHeader { text: qsTr("Providers") }
            NavItem {
                width: parent.width
                text: qsTr("Subtitle providers")
                icon: "image://theme/icon-m-cloud-download"
                counter: page.badges && page.badges.providers ? page.badges.providers : -1     // ones with trouble
                onClicked: page.open("BazarrProvidersPage.qml", {})
            }

            SectionHeader {
                visible: page.issues.length > 0
                text: qsTr("Issues")
            }
            Repeater {
                model: page.issues
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * Theme.horizontalPageMargin
                    height: implicitHeight + Theme.paddingMedium
                    text: (modelData.object ? modelData.object + ": " : "") + (modelData.issue || "")
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    RemorsePopup { id: remorse }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && !page.badges
    }
}
