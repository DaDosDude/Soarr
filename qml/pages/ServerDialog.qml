import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic

// Add server: the address once, then tick the services that run on it (their usual port filled in, editable).
// The page underneath saves them and opens each one's dialog for its API key or login (DashboardPage.addServer).
// Afterwards every service is on its own: its address and port can be changed in its own dialog.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    readonly property var types: Services.serviceTypes
    readonly property string host: Logic.parseServer(addressField.text).host
    readonly property bool https: Logic.parseServer(addressField.text).scheme === "https://"
    property var picked: ({})                 // type -> port (string), for the ticked ones
    readonly property var picks: {
        var out = []
        types.forEach(function(t) {
            if (picked[t.type] !== undefined) out.push({ type: t.type, port: Number(picked[t.type]) || 0 })
        })
        return out
    }
    readonly property string clash: Logic.portClash(picks)
    readonly property bool portsOk: picks.every(function(p) { return p.port > 0 && p.port < 65536 })

    property alias addressText: addressField.text
    property alias outsideText: outsideField.text

    // Tick or untick a service; port (text as typed) left out: the one it had, else the usual one
    function pick(type, on, port) {
        var c = {}
        for (var k in picked) c[k] = picked[k]
        if (on) c[type] = port !== undefined ? String(port) : (c[type] || String(Logic.defaultPort(type)))
        else delete c[type]
        picked = c
    }

    // Already set up on this server (same host, same type): shown, not ticked
    function existing(type) {
        var h = host.toLowerCase()
        return !!h && Services.services.some(function(s) { return s.type === type && Logic.hostOf(s.url) === h })
    }

    function collect() {
        Qt.inputMethod.commit()
        return Logic.serverServices(addressField.text, outsideField.text, https && insecureSwitch.checked, picks,
                                    Services.services)
    }

    canAccept: host.length > 0 && picks.length > 0 && clash === "" && portsOk
    onAcceptBlocked: { Qt.inputMethod.commit(); if (canAccept) accept() }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: qsTr("Add server")
                acceptText: qsTr("Next")
            }

            TextField {
                id: addressField
                width: parent.width
                label: qsTr("Server address")
                placeholderText: qsTr("Server address, e.g. nas.local or 192.168.1.10")
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                focus: true
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: outsideField.focus = true
            }

            TextField {
                id: outsideField
                width: parent.width
                label: qsTr("Outside address (optional)")
                placeholderText: qsTr("Outside address, e.g. nas.internal")
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Used when the server address doesn't answer within 2 seconds, e.g. away from home over "
                           + "a VPN. Start the address with https:// for HTTPS.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }

            TextSwitch {
                id: insecureSwitch
                visible: dialog.https
                text: qsTr("Accept invalid certificates")
                description: qsTr("Only for self-signed HTTPS on your own network")
            }

            SectionHeader { text: qsTr("Services on this server") }

            Repeater {
                model: dialog.types
                Column {
                    width: column.width
                    readonly property string type: modelData.type
                    readonly property bool on: dialog.picked[type] !== undefined
                    readonly property bool there: dialog.existing(type)

                    TextSwitch {
                        text: modelData.label
                        automaticCheck: false
                        checked: parent.on
                        description: parent.there ? qsTr("Already added for this server")
                                   : parent.on ? "" : qsTr("Port %1").arg(Logic.defaultPort(parent.type))
                        onClicked: dialog.pick(parent.type, !parent.on)
                    }
                    TextField {
                        visible: parent.on
                        x: Theme.itemSizeExtraSmall
                        width: parent.width - x
                        label: qsTr("Port")
                        placeholderText: label
                        text: parent.on ? dialog.picked[parent.type] : ""
                        inputMethodHints: Qt.ImhDigitsOnly
                        onTextChanged: if (parent.on && text !== dialog.picked[parent.type]) dialog.pick(parent.type, true, text)
                        EnterKey.iconSource: "image://theme/icon-m-enter-close"
                        EnterKey.onClicked: focus = false
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: dialog.clash ? qsTr("Same port twice (%1): change one of them.").arg(dialog.clash)
                    : dialog.host && dialog.picks.length ? qsTr("Next: the API key or login of each service.")
                    : ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: dialog.clash ? Theme.errorColor : Theme.secondaryHighlightColor
            }
        }

        VerticalScrollDecorator { }
    }
}
