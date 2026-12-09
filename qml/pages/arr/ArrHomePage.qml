import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Logic.js" as Logic
import "../../components"

// Sonarr / Radarr / Lidarr overview, attached to the right of the library (MediaListPage):
// version, health, queue / wanted / history / add.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    readonly property bool sonarr: Arr.isSonarr(service)
    readonly property bool lidarr: Arr.isLidarr(service)
    property string version: ""
    property string loadError: ""
    property var health: []
    readonly property int queueCount: app.store.queueCounts[service.id] !== undefined ? app.store.queueCounts[service.id] : -1
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function refresh() {
        var gen = ++generation
        Api.call(service, "GET", Arr.base(service) + "/system/status", null, function(ok, st, d, err) {
            if (!alive(gen)) return
            loadError = ok ? "" : err
            version = ok && d ? (d.appName || Logic.typeLabel(service.type)) + " " + d.version : ""
        })
        Api.call(service, "GET", Arr.base(service) + "/health", null, function(ok, st, d) {
            if (alive(gen)) health = ok && d ? d : []
        })
        refreshQueue()
    }

    function refreshQueue() { app.store.refreshQueue(service) }

    function open(file, props) {
        var p = props || {}
        p.service = service
        pageStack.push(Qt.resolvedUrl(file), p)
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 15000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.refreshQueue()
    }

    // `service` is a copy: pick up edits. Removal: the library page leaves.
    Connections {
        target: Services
        onServicesChanged: {
            var s = Services.get(page.service.id)
            if (!s.id) {
                page.generation++
                return
            }
            if (JSON.stringify(s) !== JSON.stringify(page.service)) {
                page.service = s
                page.refresh()
            }
        }
    }

    RemorsePopup { id: remorse }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Edit service")
                onClicked: pageStack.push(Qt.resolvedUrl("../ServiceDialog.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: page.sonarr ? qsTr("Search all missing episodes") : page.lidarr ? qsTr("Search all missing albums")
                                                                     : qsTr("Search all missing movies")
                onClicked: remorse.execute(qsTr("Searching all missing"), function() {
                    Arr.searchAllMissing(Api, page.service, app.reportFor(page.service, qsTr("Search started")))
                })
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.refresh()
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: page.service.name
                description: page.version || Logic.typeLabel(page.service.type)
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.loadError.length > 0
                text: page.loadError
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }

            Column {
                width: parent.width
                spacing: Theme.paddingSmall
                Repeater {
                model: page.health
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * Theme.horizontalPageMargin
                    text: modelData.message
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: modelData.type === "error" ? Theme.errorColor : Theme.secondaryHighlightColor
                }
                }
            }

            Item { width: 1; height: Theme.paddingMedium; visible: page.health.length > 0 }

            NavItem {
                width: parent.width
                text: qsTr("Queue")
                icon: "image://theme/icon-m-cloud-download"
                counter: page.queueCount
                onClicked: page.open("QueuePage.qml")
            }
            NavItem {
                width: parent.width
                text: qsTr("Wanted")
                icon: "image://theme/icon-m-search"
                onClicked: page.open("WantedPage.qml")
            }
            NavItem {
                width: parent.width
                text: qsTr("Calendar")
                icon: "image://theme/icon-m-date"
                onClicked: page.open("CalendarPage.qml", { services: [page.service] })
            }
            NavItem {
                width: parent.width
                text: qsTr("History")
                icon: "image://theme/icon-m-time"
                onClicked: page.open("HistoryPage.qml")
            }
            NavItem {
                width: parent.width
                text: page.sonarr ? qsTr("Add series") : page.lidarr ? qsTr("Add artist") : qsTr("Add movie")
                icon: "image://theme/icon-m-add"
                onClicked: page.open("AddMediaPage.qml")
            }
        }

        VerticalScrollDecorator { }
    }
}
