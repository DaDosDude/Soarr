import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../components"

Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var service: ({})
    readonly property var types: Services.serviceTypes
    // Type picked with a ChoiceButton → OptionPage (not ComboBox: its menu can open under the camera cutout)
    property string typeKey: service.type || (types.length ? types[0].type : "")
    readonly property var currentType: types[indexOfType(typeKey)] || types[0]
    readonly property var typeKeys: types.map(function(t) { return t.type })
    readonly property var typeLabels: {
        var l = {}
        types.forEach(function(t) { l[t.type] = t.label })
        return l
    }
    readonly property bool usesApiKey: currentType.auth === "apikey"
    property bool testing: false
    property bool testOk: false
    property string testMessage: ""
    property int testGen: 0
    readonly property alias typePicker: typeButton

    function indexOfType(t) {
        for (var i = 0; i < types.length; i++)
            if (types[i].type === t) return i
        return 0
    }

    function collect() {
        // The keyboard can still hold the last word as uncommitted pre-edit
        // text, which is not in `text` yet.
        Qt.inputMethod.commit()
        return {
            id: service.id || "",
            type: currentType.type,
            name: nameField.text.trim() || currentType.label,
            url: urlField.text.trim(),
            apiKey: usesApiKey ? apiKeyField.text.trim() : "",
            username: userField.text,
            password: passField.text,
            insecure: insecureSwitch.checked,
            outside: outsideField.text.trim()
        }
    }

    property alias urlText: urlField.text
    property alias outsideText: outsideField.text
    canAccept: urlField.text.trim().length > 0 && (!usesApiKey || apiKeyField.text.trim().length > 0)
    // Pre-edit text may be what's missing: commit and retry.
    onAcceptBlocked: { Qt.inputMethod.commit(); if (canAccept) accept() }
    onAccepted: Services.save(collect())

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.service.id ? qsTr("Edit service") : qsTr("Add service")
                acceptText: qsTr("Save")
            }

            ChoiceButton {
                id: typeButton
                width: parent.width
                label: qsTr("Type")
                enabled: !dialog.service.id         // fixed once saved
                keys: dialog.typeKeys
                labels: dialog.typeLabels
                value: dialog.typeKey
                onPicked: {
                    dialog.typeKey = key
                    dialog.testMessage = ""
                }
            }

            TextField {
                id: nameField
                width: parent.width
                label: qsTr("Name")
                placeholderText: dialog.currentType.label
                text: dialog.service.name || ""
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: urlField.focus = true
            }

            TextField {
                id: urlField
                width: parent.width
                label: qsTr("URL (incl. URL base)")
                placeholderText: dialog.currentType.example
                text: dialog.service.url || ""
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: outsideField.focus = true
            }

            TextField {
                id: outsideField
                width: parent.width
                label: qsTr("Outside address (optional)")
                placeholderText: qsTr("Outside address, e.g. nas.internal")
                text: dialog.service.outside || ""
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: (dialog.usesApiKey ? apiKeyField : userField).focus = true
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Used when the URL above doesn't answer within 2 seconds, e.g. away from home over a VPN. "
                           + "A host name (same port and URL base) or a full URL.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }
            Item { width: 1; height: Theme.paddingMedium }

            TextField {
                id: apiKeyField
                width: parent.width
                visible: dialog.usesApiKey
                label: qsTr("API key")
                placeholderText: label
                text: dialog.service.apiKey || ""
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: userField.focus = true
            }

            TextField {
                id: userField
                width: parent.width
                label: dialog.usesApiKey ? qsTr("Basic auth user (optional, proxy)") : qsTr("Username")
                placeholderText: label
                text: dialog.service.username || ""
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: passField.focus = true
            }

            TextField {
                id: passField
                width: parent.width
                label: dialog.usesApiKey ? qsTr("Basic auth password (optional)") : qsTr("Password")
                placeholderText: label
                text: dialog.service.password || ""
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }

            TextSwitch {
                id: insecureSwitch
                text: qsTr("Accept invalid certificates")
                description: qsTr("Only for self-signed HTTPS on your own network")
                checked: !!dialog.service.insecure
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: dialog.testing ? qsTr("Testing…") : qsTr("Test connection")
                // Not disabled on text length: that can be uncommitted pre-edit text.
                enabled: !dialog.testing
                onClicked: {
                    var svc = dialog.collect()
                    if (!svc.url) { urlField.forceActiveFocus(); return }
                    dialog.testing = true
                    dialog.testMessage = ""
                    var gen = ++dialog.testGen
                    Logic.test(Api, svc, function(ok, msg) {
                        // The dialog may be gone, or a newer test started.
                        if (typeof dialog === "undefined" || !dialog || gen !== dialog.testGen)
                            return
                        dialog.testing = false
                        dialog.testOk = ok
                        dialog.testMessage = msg
                    })
                }
            }

            Item { width: 1; height: Theme.paddingMedium }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: dialog.testMessage
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                color: dialog.testOk ? Theme.highlightColor : Theme.errorColor
            }
        }

        VerticalScrollDecorator { }
    }
}
