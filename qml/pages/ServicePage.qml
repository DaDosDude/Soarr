import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Logic.js" as Logic

// Phase-1 placeholder per service: connection status + version.
// Replaced per type by the feature pages in phase 2-4.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property bool loading: true
    property bool ok: false
    property string version: ""
    property string summary: ""
    property int generation: 0

    function alive(gen) {
        return typeof page !== "undefined" && page && gen === page.generation
    }

    function refresh() {
        var gen = ++generation
        loading = true
        Logic.test(Api, service, function(success, msg) {
            if (!alive(gen)) return     // popped, or a newer refresh
            loading = false
            ok = success
            version = msg
        })
        Logic.summary(Api, service, function(success, text) {
            if (alive(gen)) summary = text
        })
    }

    Component.onCompleted: refresh()

    // `service` is a copy: pick up edits made from this page, leave if removed.
    Connections {
        target: Services
        onServicesChanged: {
            var s = Services.get(page.service.id)
            if (!s.id) {
                page.generation++
                if (pageStack.currentPage === page) pageStack.pop()
                return
            }
            if (JSON.stringify(s) !== JSON.stringify(page.service)) {
                page.service = s
                page.refresh()
            }
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        PullDownMenu {
            MenuItem {
                text: qsTr("Edit")
                onClicked: pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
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
                ServiceIcon {      // the service's icon, left of the title
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: Logic.typeLabel(page.service.type)
            }
            DetailItem { label: qsTr("URL"); value: page.service.url }
            DetailItem {
                label: qsTr("Status")
                value: page.loading ? qsTr("Connecting…") : page.version
            }
            DetailItem {
                label: qsTr("Now")
                value: page.summary
                visible: page.ok && page.summary.length > 0
            }
        }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading
    }
}
