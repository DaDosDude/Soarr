import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Unraid.js" as Unraid
import "../../js/Format.js" as Format
import "../../components"

// Unraid: the array and its disks, the Docker containers and the VMs (every 15 s while shown); a container's or
// VM's menu starts or stops it. Each part is asked on its own: one that fails shows its own error, the rest stays.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var arr: null
    property string arrayError: ""
    property var dockers: []
    property string dockerError: ""
    property var machines: []
    property string vmError: ""
    property bool loading: true
    property int generation: 0
    readonly property var rows: dockers.map(function(c) { return { kind: "docker", id: c.id, name: c.name, state: c.state, detail: c.status || c.image } })
                                .concat(machines.map(function(v) { return { kind: "vm", id: v.id, name: v.name, state: v.state, detail: qsTr("VM") } }))

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }
    function load() {
        var gen = generation, left = 3
        function done() { if (--left === 0 && alive(gen)) loading = false }
        Unraid.array(Api, service, function(ok, a, err) { if (!alive(gen)) return; arrayError = ok ? "" : err; if (ok) arr = a; done() })
        Unraid.containers(Api, service, function(ok, l, err) { if (!alive(gen)) return; dockerError = ok ? "" : err; if (ok) dockers = l; done() })
        Unraid.vms(Api, service, function(ok, l, err) { if (!alive(gen)) return; vmError = ok ? "" : err; if (ok) machines = l; done() })
    }
    function act(r, start) {
        var svc = service
        Unraid.act(Api, svc, r.kind, r.id, start, function(ok, st, d, err) {
            app.notify(ok ? (start ? qsTr("Starting %1").arg(r.name) : qsTr("Stopping %1").arg(r.name)) : err)
            if (ok && typeof page !== "undefined" && page) page.load()
        })
    }

    Component.onCompleted: load()
    Timer {
        interval: 15000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.rows

        header: Column {
            width: list.width
            PageHeader {
                title: page.service.name
                ServiceIcon { type: page.service.type; size: Theme.iconSizeMedium; x: Theme.horizontalPageMargin; anchors.verticalCenter: parent.verticalCenter }
                description: Unraid.arrayLine(page.arr)
            }
            Label {
                x: Theme.horizontalPageMargin
                width: list.width - 2 * Theme.horizontalPageMargin
                visible: [page.arrayError, page.dockerError, page.vmError].some(function(e) { return !!e })
                text: [page.arrayError ? qsTr("Array: %1").arg(page.arrayError) : "", page.dockerError ? qsTr("Docker: %1").arg(page.dockerError) : "",
                       page.vmError ? qsTr("VMs: %1").arg(page.vmError) : ""].filter(function(x) { return !!x }).join("\n")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.errorColor
            }
            SectionHeader { text: qsTr("Disks"); visible: !!page.arr && page.arr.disks.length > 0 }
            Repeater {
                model: page.arr ? page.arr.disks : []
                Column {
                    x: Theme.horizontalPageMargin
                    width: list.width - 2 * Theme.horizontalPageMargin
                    Label {
                        width: parent.width
                        text: [modelData.name, modelData.total > 0 ? qsTr("%1 free of %2").arg(Format.bytes(modelData.free)).arg(Format.bytes(modelData.total))
                                                                   : Format.bytes(modelData.size),
                               modelData.temp ? modelData.temp + " °C" : ""].filter(function(x) { return !!x }).join(" · ")
                        font.pixelSize: Theme.fontSizeSmall
                        truncationMode: TruncationMode.Fade
                        color: /ok/i.test(String(modelData.status)) || !modelData.status ? Theme.primaryColor : Theme.errorColor
                    }
                    ThinProgress { width: parent.width; visible: modelData.total > 0; value: modelData.total > 0 ? modelData.used / modelData.total : 0 }
                    Item { width: 1; height: Theme.paddingSmall }
                }
            }
            SectionHeader { text: qsTr("Docker and VMs"); visible: page.rows.length > 0 }
        }

        PullDownMenu {
            MenuItem { text: qsTr("Edit service"); onClicked: pageStack.push(Qt.resolvedUrl("../ServiceDialog.qml"), { service: page.service }) }
            MenuItem { text: qsTr("Open web interface"); onClicked: app.openWebUi(page.service) }
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.rows.length === 0 && !page.arr
            text: qsTr("Can't load from Unraid")
            hintText: page.arrayError
        }

        delegate: ListItem {
            id: row
            readonly property var r: modelData
            readonly property bool on: Unraid.isRunning(r.state)
            contentHeight: col.height + 2 * Theme.paddingMedium
            menu: Component {
                ContextMenu {
                    MenuItem { visible: !row.on; text: qsTr("Start"); onClicked: page.act(row.r, true) }
                    MenuItem {
                        visible: row.on
                        text: qsTr("Stop")
                        onClicked: { var p = page, r = row.r; row.remorseAction(qsTr("Stopping"), function() { p.act(r, false) }) }
                    }
                }
            }
            Column {
                id: col
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    text: row.r.name
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : (row.on ? Theme.primaryColor : Theme.secondaryColor)
                }
                Label {
                    width: parent.width
                    text: (row.on ? qsTr("running") : String(row.r.state).toLowerCase()) + (row.r.detail ? " · " + row.r.detail : "")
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
