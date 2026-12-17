import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Proxmox.js" as Proxmox
import "../../components"

// Proxmox VE: its nodes and the VMs and containers on them (every 10 s while shown). A guest's menu starts it, or
// shuts it down, reboots or stops it (after a countdown: a stop cuts it off like pulling the plug).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var res: null               // Proxmox.resources (not "data": every Item has that)
    property bool loading: true
    property string loadError: ""
    property int generation: 0

    function load() {
        var gen = generation
        Proxmox.resources(Api, service, function(ok, r, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            loading = false
            loadError = ok ? "" : err
            if (ok) res = r
        })
    }
    function act(g, action, okText) {
        var svc = service
        Proxmox.act(Api, svc, g, action, function(ok, st, d, err) {
            app.notify(ok ? okText : err)
            if (ok && typeof page !== "undefined" && page) page.load()
        })
    }

    Component.onCompleted: load()
    Timer {
        interval: 10000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.res ? page.res.guests : []

        header: Column {
            width: list.width
            PageHeader {
                title: page.service.name
                ServiceIcon { type: page.service.type; size: Theme.iconSizeMedium; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter }
                description: page.res ? Proxmox.summary(page.res) : ""
            }
            SectionHeader { text: qsTr("Nodes"); visible: !!page.res && page.res.nodes.length > 0 }
            Repeater {
                model: page.res ? page.res.nodes : []
                Column {
                    x: Theme.horizontalPageMargin
                    width: list.width - 2 * Theme.horizontalPageMargin
                    Label { text: modelData.node; color: Theme.highlightColor }
                    Label {
                        width: parent.width
                        text: Proxmox.nodeLine(modelData)
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: modelData.status === "online" ? Theme.secondaryColor : Theme.errorColor
                    }
                    ThinProgress { width: parent.width; value: modelData.maxmem ? (modelData.mem || 0) / modelData.maxmem : 0 }
                    Item { width: 1; height: Theme.paddingMedium }
                }
            }
            SectionHeader { text: qsTr("VMs and containers"); visible: !!page.res && page.res.guests.length > 0 }
        }

        PullDownMenu {
            MenuItem { text: qsTr("Edit service"); onClicked: pageStack.push(Qt.resolvedUrl("../ServiceDialog.qml"), { service: page.service }) }
            MenuItem { text: qsTr("Open web interface"); onClicked: app.openWebUi(page.service) }
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
        }

        ViewPlaceholder {
            enabled: !page.loading && (!page.res || page.res.guests.length === 0)
            text: page.loadError ? qsTr("Can't reach Proxmox") : qsTr("No VMs or containers")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var g: modelData
            readonly property bool on: Proxmox.running(g)
            contentHeight: col.height + 2 * Theme.paddingMedium
            menu: Component {
                ContextMenu {
                    MenuItem {
                        visible: !row.on
                        text: qsTr("Start")
                        onClicked: page.act(row.g, "start", qsTr("Starting %1").arg(row.g.name))
                    }
                    MenuItem {
                        visible: row.on
                        text: qsTr("Shut down")
                        onClicked: { var p = page, g = row.g; row.remorseAction(qsTr("Shutting down"), function() { p.act(g, "shutdown", qsTr("Shutting down %1").arg(g.name)) }) }
                    }
                    MenuItem {
                        visible: row.on
                        text: qsTr("Reboot")
                        onClicked: { var p = page, g = row.g; row.remorseAction(qsTr("Rebooting"), function() { p.act(g, "reboot", qsTr("Rebooting %1").arg(g.name)) }) }
                    }
                    MenuItem {
                        visible: row.on
                        text: qsTr("Stop (hard)")
                        onClicked: { var p = page, g = row.g; row.remorseAction(qsTr("Stopping"), function() { p.act(g, "stop", qsTr("Stopped %1").arg(g.name)) }) }
                    }
                }
            }
            Column {
                id: col
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    text: row.g.vmid + " · " + (row.g.name || "")
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : (row.on ? Theme.primaryColor : Theme.secondaryColor)
                }
                Label {
                    width: parent.width
                    text: Proxmox.guestLine(row.g) + (page.res && page.res.nodes.length > 1 ? " · " + row.g.node : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.on ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
            onClicked: openMenu()
        }
        VerticalScrollDecorator { }
    }

    BusyIndicator { anchors.centerIn: parent; size: BusyIndicatorSize.Large; running: page.loading }
}
