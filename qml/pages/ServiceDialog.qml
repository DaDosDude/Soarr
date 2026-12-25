import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../components"

Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var service: ({})
    property string step: ""                 // Add server: "1 of 3" (the services of that server, one by one)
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
    // Deluge: its web interface's password only, no username
    readonly property bool passwordOnly: currentType.auth === "password"
    // Jackett: its API key, and the admin password of its web interface (only when one is set); Tracearr: the
    // key goes as its Authorization header, so no basic auth
    readonly property bool adminPassword: currentType.type === "jackett"
    readonly property bool noBasicAuth: currentType.type === "tracearr"
    // Other services (Plex, Home Assistant, …): no key or login here, only where they open
    readonly property bool other: currentType.auth === "none"
    property string openIn: service.openIn === "app" ? "app" : "browser"
    property bool keepLogins: !!service.keepLogins
    // The others: where "Open web interface" opens this one ("settings": as set in Settings for all)
    property string webUi: service.webUi === "app" || service.webUi === "browser" ? service.webUi : "settings"
    readonly property bool inApp: other ? openIn === "app" : webUi === "app"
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

    // Where its web interface opens, as chosen here (not saved yet), else as in Settings
    function webUiInApp() {
        if (webUi === "app" || webUi === "browser") return webUi === "app"
        return Services.setting("webUiIn", "browser") === "app"
    }
    function webUiLogins() {
        return webUi === "app" ? keepLogins : String(Services.setting("webUiLogins", false)) === "true"
    }

    // The service's web UI on the page with the API key, in the browser or inside Soarr (as its web interface
    // opens); to copy the key and paste it here (back from the in-app page lands here again).
    // A .local name is looked up first (the browser can't), by a quick request to the service.
    function openWeb() {
        var svc = collect()
        if (!svc.url) { urlField.forceActiveFocus(); return }
        var path = Logic.info(svc.type).keyPage || ""
        var go = function() {
            if (!webUiInApp()) return Qt.openUrlExternally(Api.webUrl(svc) + path)
            svc.keepLogins = webUiLogins()
            pageStack.push(Qt.resolvedUrl("web/WebServicePage.qml"), { service: svc, path: path })
        }
        if (Logic.hostOf(svc.url).slice(-6) !== ".local") return go()
        opening = true
        Logic.test(Api, svc, function() {
            if (typeof dialog === "undefined" || !dialog) return
            opening = false
            go()
        })
    }
    property bool opening: false
    readonly property string clipKey: Logic.looksLikeKey(Clipboard.text) ? String(Clipboard.text).trim() : ""

    function collect() {
        // The keyboard can still hold the last word as uncommitted pre-edit
        // text, which is not in `text` yet.
        Qt.inputMethod.commit()
        return {
            id: service.id || "",
            type: currentType.type,
            name: nameField.text.trim() || currentType.label,
            url: fullUrl,
            apiKey: usesApiKey ? apiKeyField.text.trim() : "",
            username: passwordOnly || adminPassword || noBasicAuth ? "" : userField.text,
            password: noBasicAuth ? "" : passField.text,
            insecure: insecureSwitch.checked,
            hidden: !shownSwitch.checked,
            outside: outsideField.text.trim(),
            openIn: other ? openIn : "browser",
            webUi: other || webUi === "settings" ? "" : webUi,
            keepLogins: inApp && keepLogins
        }
    }

    // A new service typed as a bare address gets the usual port; a saved one keeps its address as it was
    // (e.g. no port behind a reverse proxy), unless the user typed a new address.
    readonly property string fullUrl: service.id && urlField.text.trim() === String(service.url || "").trim()
                                      ? urlField.text.trim() : Logic.withDefaultPort(urlField.text, currentType.type)
    property alias urlText: urlField.text
    property alias outsideText: outsideField.text
    property alias apiKeyText: apiKeyField.text
    // Tautulli's and Unraid's key is optional: without it Soarr only opens their web page (Logic.opensOnly)
    canAccept: urlField.text.trim().length > 0 && (!usesApiKey || apiKeyField.text.trim().length > 0 || currentType.type === "tautulli" || currentType.type === "unraid")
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
                title: dialog.step ? qsTr("%1 (%2)").arg(dialog.service.name || dialog.currentType.label).arg(dialog.step)
                     : dialog.service.id ? qsTr("Edit service") : qsTr("Add service")
                acceptText: qsTr("Save")
            }

            ChoiceButton {
                id: typeButton
                width: parent.width
                label: qsTr("Type")
                serviceIcons: true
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
            Label {
                readonly property string full: dialog.fullUrl
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: full !== urlField.text.trim()
                text: qsTr("Saved as %1 (the usual port; type another one after a colon)").arg(full)
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }
            // rTorrent: which address (it is often not ruTorrent's page itself)
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: dialog.currentType.type === "rtorrent"
                text: qsTr("rTorrent's XML-RPC address, e.g. ruTorrent's address or its own port. Soarr adds /RPC2 "
                           + "unless the address ends with it.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }

            TextField {
                id: outsideField
                width: parent.width
                label: qsTr("Outside address (optional)")
                placeholderText: qsTr("Outside address, e.g. nas.internal")
                text: dialog.service.outside || ""
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: (dialog.usesApiKey ? apiKeyField : dialog.other ? outsideField
                                     : dialog.passwordOnly ? passField : userField).focus = true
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
                EnterKey.onClicked: (dialog.noBasicAuth ? apiKeyField : dialog.passwordOnly || dialog.adminPassword ? passField : userField).focus = true
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: dialog.usesApiKey && text.length > 0
                text: Logic.keyHint(dialog.currentType.type)
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }
            Item { width: 1; height: Theme.paddingMedium; visible: dialog.usesApiKey }
            // Other services: where a tap on the overview opens them
            ChoiceButton {
                width: parent.width
                visible: dialog.other
                label: qsTr("Open in")
                keys: ["browser", "app"]
                labels: ({ browser: qsTr("Browser"), app: qsTr("Soarr") })
                value: dialog.openIn
                onPicked: dialog.openIn = key
            }
            // The others: where their web interface opens; by default as in Settings
            ChoiceButton {
                id: webUiButton
                width: parent.width
                visible: !dialog.other
                label: qsTr("Open web interface in")
                keys: ["settings", "browser", "app"]
                labels: ({ settings: Services.setting("webUiIn", "browser") === "app" ? qsTr("As in Settings (Soarr)")
                                                                                     : qsTr("As in Settings (browser)"),
                           browser: qsTr("Browser"), app: qsTr("Soarr") })
                value: dialog.webUi
                onPicked: dialog.webUi = key
            }
            TextSwitch {
                visible: dialog.inApp
                text: qsTr("Remember logins")
                description: dialog.keepLogins ? qsTr("Cookies and site data are kept, so you stay logged in")
                                               : qsTr("Private: history, cookies and logins are removed when the page closes")
                checked: dialog.keepLogins
                onCheckedChanged: dialog.keepLogins = checked
            }
            Item { width: 1; height: Theme.paddingMedium }

            // Open the web UI to copy the key; back here, paste it (offered while the clipboard holds a key)
            Flow {
                visible: !dialog.other
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingMedium
                Button {
                    text: dialog.opening ? qsTr("Opening…") : qsTr("Open web UI")
                    enabled: !dialog.opening
                    onClicked: dialog.openWeb()
                }
                Button {
                    visible: dialog.usesApiKey && dialog.clipKey.length > 0 && dialog.clipKey !== apiKeyField.text.trim()
                    text: qsTr("Paste API key")
                    onClicked: apiKeyField.text = dialog.clipKey
                }
            }
            Item { width: 1; height: Theme.paddingMedium }

            TextField {
                id: userField
                width: parent.width
                visible: !dialog.other && !dialog.passwordOnly && !dialog.adminPassword && !dialog.noBasicAuth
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
                visible: !dialog.other && !dialog.noBasicAuth
                label: dialog.adminPassword ? qsTr("Admin password (only if one is set)")
                     : dialog.usesApiKey ? qsTr("Basic auth password (optional)")
                     : dialog.passwordOnly ? qsTr("Password (of its web interface)") : qsTr("Password")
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

            TextSwitch {
                id: shownSwitch
                text: qsTr("Show on the overview")
                description: checked ? "" : qsTr("Hidden from the overview only; still used for downloads, Discover and the "
                                                 + "server information. Show it again in Settings.")
                checked: !dialog.service.hidden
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
