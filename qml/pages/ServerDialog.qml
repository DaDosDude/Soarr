import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../components"

// Add server: the address once, then tick the services that run on it (their usual port filled in, editable).
// The page underneath saves them and opens each one's dialog for its API key or login (DashboardPage.addServer).
// Edit server (editHost set): the same, filled in from the services on that host; the page underneath applies
// plan() (new address for all of them, new ticks added, unticked ones removed after a countdown).
// "Other web page" isn't a tick: any number of them, each with its name and port ("Add a web page").
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property string editHost: ""             // edit mode: the host whose services this is
    readonly property bool editing: editHost.length > 0
    property var initial: null               // edit mode: what it started as (Logic.serverState)
    // Edit mode: a service whose URL had no port (reverse proxy) may stay without one
    function portless(type) { return !!initial && initial.picked[type] === "" }

    readonly property var types: Services.serviceTypes
    // Not ticked on a server: web pages (added as many as needed) and Newznab indexers (mostly a public site)
    readonly property var tickTypes: types.filter(function(t) { return !Logic.isWebPage(t.type) && !Logic.info(t.type).notOnServer })
    // The web pages: [{id (saved ones, when editing), name, port (text), portless (had no port before)}]
    property var webPages: []
    function addWebPage() {
        var used = picks.map(function(p) { return p.port }), port = Logic.defaultPort("web")
        while (used.indexOf(port) >= 0) port++
        webPages = webPages.concat([{ id: "", name: "", port: String(port), portless: false }])
    }
    function setWebPage(i, field, value) {
        var c = webPages.slice(), e = {}
        for (var k in c[i]) e[k] = c[i][k]
        e[field] = value
        c[i] = e
        webPages = c
    }
    function removeWebPage(i) { var c = webPages.slice(); c.splice(i, 1); webPages = c }
    readonly property string host: Logic.parseServer(addressField.text).host
    readonly property bool https: Logic.parseServer(addressField.text).scheme === "https://"
    property var picked: ({})                 // type -> port (string), for the ticked ones
    readonly property var picks: {
        var out = []
        tickTypes.forEach(function(t) {
            if (picked[t.type] !== undefined) out.push({ type: t.type, port: Number(picked[t.type]) || 0 })
        })
        webPages.forEach(function(w) {
            out.push({ type: "web", port: Number(w.port) || 0, name: w.name, id: w.id, portless: w.portless && w.port === "" })
        })
        return out
    }
    readonly property string clash: Logic.portClash(picks)
    readonly property bool portsOk: picks.every(function(p) {
        if (Logic.isWebPage(p.type)) return (p.port > 0 && p.port < 65536) || !!p.portless
        return (p.port > 0 && p.port < 65536) || (p.port === 0 && portless(p.type) && picked[p.type] === "")
    })
    // New in this dialog (its API key/login dialog follows): a tick that wasn't there, a web page without id
    function isNew(p) { return Logic.isWebPage(p.type) ? !p.id : !wasThere(p.type) }

    property alias addressText: addressField.text
    property alias outsideText: outsideField.text
    property alias outsideOn: outsideSwitch.checked
    property alias reviewKeys: keysSwitch.checked
    property alias insecureOn: insecureSwitch.checked
    // Wake-on-LAN: the server's MAC address (optional; the page underneath keeps it as setting "wol.<host>")
    property alias macText: macField.text
    readonly property bool macOk: macField.text.trim() === "" || Api.isMac(macField.text)

    // Tick or untick a service; port (text as typed) left out: the one it had, else the usual one
    function pick(type, on, port) {
        var c = {}
        for (var k in picked) c[k] = picked[k]
        if (on) c[type] = port !== undefined ? String(port)
                        : c[type] !== undefined ? c[type]
                        : portless(type) ? "" : String(Logic.defaultPort(type))
        else delete c[type]
        picked = c
    }

    // Already set up on this server (same host, same type): shown, not ticked. Editing: only when the address
    // moves to another server that already has one (the services being edited don't count).
    function existing(type) {
        var h = host.toLowerCase()
        if (Logic.isWebPage(type)) return false      // any number of web pages
        if (!h || (editing && h === editHost.toLowerCase())) return false
        return Services.services.some(function(s) {
            var sh = Logic.hostOf(s.url)
            return s.type === type && sh === h && !(editing && sh === editHost.toLowerCase())
        })
    }
    function wasThere(type) {
        return editing && Logic.onHost(Services.services, editHost).some(function(s) { return s.type === type })
    }

    readonly property string outside: outsideSwitch.checked ? outsideField.text : ""
    // Certificates matter when the home or the outside address is https (the switch shows then)
    readonly property bool anyHttps: https || /^\s*https:/i.test(outside)

    function collect() {
        Qt.inputMethod.commit()
        return Logic.serverServices(addressField.text, outside, anyHttps && insecureSwitch.checked, picks,
                                    Services.services)
    }
    function plan() {
        Qt.inputMethod.commit()
        var p = Logic.serverPlan(editHost, addressField.text, outside, anyHttps && insecureSwitch.checked, picks,
                                 Services.services, initial)
        p.reviewKeys = keysSwitch.checked
        return p
    }
    readonly property var removing: Logic.onHost(Services.services, editHost).filter(function(s) {
        if (Logic.isWebPage(s.type)) return !webPages.some(function(w) { return w.id === s.id })
        return picked[s.type] === undefined
    })

    Component.onCompleted: {
        if (!editing) return
        var st = Logic.serverState(Services.services, editHost)
        if (!st) return
        initial = st
        addressField.text = st.address
        outsideField.text = st.outside
        outsideSwitch.checked = st.outside.length > 0
        insecureSwitch.checked = st.insecure
        picked = st.picked
        macField.text = Services.setting("wol." + editHost.toLowerCase(), "")
        webPages = st.webPages.map(function(w) { return { id: w.id, name: w.name, port: w.port, portless: w.port === "" } })
    }

    // A ticked type the server already has would become a second copy of it (adding, or editing onto another server)
    readonly property bool duplicates: picks.some(function(p) { return existing(p.type) })
    canAccept: host.length > 0 && (picks.length > 0 || editing) && clash === "" && portsOk && !duplicates && macOk
    onAcceptBlocked: { Qt.inputMethod.commit(); if (canAccept) accept() }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.editing ? qsTr("Edit server") : qsTr("Add server")
                acceptText: dialog.editing && !dialog.reviewKeys && !dialog.picks.some(function(p) { return dialog.isNew(p) })
                            ? qsTr("Save") : qsTr("Next")
            }

            TextField {
                id: addressField
                width: parent.width
                label: qsTr("Server address")
                placeholderText: qsTr("Server address, e.g. nas.local or 192.168.1.10")
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                focus: !dialog.editing
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }

            TextSwitch {
                id: outsideSwitch
                text: qsTr("Different address outside")
                description: qsTr("When the address above only works at home, e.g. away over a VPN")
            }
            TextField {
                id: outsideField
                visible: outsideSwitch.checked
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
                text: outsideSwitch.checked
                      ? qsTr("Used when the server address doesn't answer within 2 seconds. Start an address with "
                             + "https:// for HTTPS.")
                      : qsTr("Start the address with https:// for HTTPS.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }

            TextField {
                id: macField
                width: parent.width
                label: dialog.macOk ? qsTr("MAC address for Wake-on-LAN (optional)") : qsTr("Not a MAC address (aa:bb:cc:dd:ee:ff)")
                placeholderText: qsTr("MAC address for Wake-on-LAN, e.g. aa:bb:cc:dd:ee:ff")
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }

            TextSwitch {
                id: insecureSwitch
                visible: dialog.anyHttps
                text: qsTr("Accept invalid certificates")
                description: qsTr("Only for self-signed HTTPS on your own network")
            }

            SectionHeader { text: qsTr("Services on this server") }

            Repeater {
                model: dialog.tickTypes
                Column {
                    width: column.width
                    readonly property string type: modelData.type
                    // The other services (only opened, nothing managed) under their own heading
                    SectionHeader {
                        visible: modelData.category === "other" && (index === 0 || dialog.tickTypes[index - 1].category !== "other")
                        text: qsTr("Other services (opened, not managed)")
                    }
                    readonly property bool on: dialog.picked[type] !== undefined
                    readonly property bool there: dialog.existing(type)

                    TextSwitch {
                        id: tick
                        width: parent.width - Theme.iconSizeSmallPlus - Theme.horizontalPageMargin - Theme.paddingMedium
                        text: modelData.label
                        automaticCheck: false
                        checked: parent.on
                        description: parent.there ? qsTr("Already added for this server")
                                   : dialog.wasThere(parent.type) && !parent.on ? qsTr("Will be removed")
                                   : parent.on ? "" : qsTr("Port %1").arg(Logic.defaultPort(parent.type))
                        onClicked: if (!parent.there || parent.on) dialog.pick(parent.type, !parent.on)   // already there: untick only
                        ServiceIcon {
                            type: modelData.type
                            size: Theme.iconSizeSmallPlus
                            x: tick.width + Theme.paddingMedium
                            y: (Theme.itemSizeSmall - height) / 2
                        }
                    }
                    TextField {
                        visible: parent.on
                        x: Theme.itemSizeExtraSmall
                        width: parent.width - x
                        label: dialog.portless(parent.type) && !text ? qsTr("No port (as before)") : qsTr("Port")
                        placeholderText: dialog.portless(parent.type) ? qsTr("No port (as before)") : qsTr("Port")
                        text: parent.on ? dialog.picked[parent.type] : ""
                        inputMethodHints: Qt.ImhDigitsOnly
                        onTextChanged: if (parent.on && text !== dialog.picked[parent.type]) dialog.pick(parent.type, true, text)
                        EnterKey.iconSource: "image://theme/icon-m-enter-close"
                        EnterKey.onClicked: focus = false
                    }
                }
            }

            // Other web pages: as many as needed, each a name and a port
            Repeater {
                id: webRepeater
                model: dialog.webPages.length
                Item {
                    width: column.width
                    height: Math.max(nameField.height, portField.height)
                    readonly property var entry: dialog.webPages[index]
                    TextField {
                        id: nameField
                        width: parent.width * 0.55
                        label: qsTr("Web page")
                        placeholderText: qsTr("Name, e.g. Pi-hole")
                        text: parent.entry ? parent.entry.name : ""
                        onTextChanged: if (parent.entry && text !== parent.entry.name) dialog.setWebPage(index, "name", text)
                        EnterKey.iconSource: "image://theme/icon-m-enter-next"
                        EnterKey.onClicked: portField.focus = true
                    }
                    TextField {
                        id: portField
                        x: nameField.width
                        width: parent.width - nameField.width - removeButton.width - Theme.horizontalPageMargin
                        textLeftMargin: 0
                        label: parent.entry && parent.entry.portless && !text ? qsTr("No port") : qsTr("Port")
                        placeholderText: qsTr("Port")
                        text: parent.entry ? parent.entry.port : ""
                        inputMethodHints: Qt.ImhDigitsOnly
                        onTextChanged: if (parent.entry && text !== parent.entry.port) dialog.setWebPage(index, "port", text)
                        EnterKey.iconSource: "image://theme/icon-m-enter-close"
                        EnterKey.onClicked: focus = false
                    }
                    IconButton {
                        id: removeButton
                        x: parent.width - width - Theme.horizontalPageMargin + Theme.paddingMedium
                        y: (Theme.itemSizeSmall - height) / 2
                        icon.source: "image://theme/icon-m-remove"
                        onClicked: dialog.removeWebPage(index)
                    }
                }
            }
            BackgroundItem {
                id: addWebButton
                width: column.width
                height: Theme.itemSizeSmall
                onClicked: dialog.addWebPage()
                ServiceIcon {
                    id: webIcon
                    type: "web"
                    size: Theme.iconSizeSmallPlus
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                Label {
                    anchors {
                        left: webIcon.right; leftMargin: Theme.paddingMedium
                        right: parent.right; rightMargin: Theme.horizontalPageMargin
                        verticalCenter: parent.verticalCenter
                    }
                    text: dialog.webPages.length ? qsTr("Add another web page") : qsTr("Add a web page")
                    color: addWebButton.highlighted ? Theme.highlightColor : Theme.primaryColor
                    truncationMode: TruncationMode.Fade
                }
            }

            TextSwitch {
                id: keysSwitch
                visible: dialog.editing
                text: qsTr("Go through the API keys and logins")
                description: qsTr("After saving: each service's own screen in turn, to open its web interface and paste its key")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: dialog.clash ? qsTr("Same port twice (%1): change one of them.").arg(dialog.clash)
                    : dialog.duplicates ? qsTr("That server already has a service you ticked: untick it here.")
                    : dialog.editing && dialog.removing.length
                      ? qsTr("Removes %1 from Soarr.").arg(dialog.removing.map(function(s) { return s.name }).join(", "))
                    : dialog.editing ? ""
                    : dialog.host && dialog.picks.length ? qsTr("Next: the API key or login of each service.")
                    : ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: dialog.clash || (dialog.editing && dialog.removing.length) ? Theme.errorColor
                                                                                   : Theme.secondaryHighlightColor
            }
        }

        VerticalScrollDecorator { }
    }
}
