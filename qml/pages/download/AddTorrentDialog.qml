import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Qbit.js" as Qbit

// Add torrents: magnet links or URLs (one per line) and torrent files handed over from outside
// (a .torrent opened from the downloads, or carried in a link from the Android link helper).
// Only collects the input: the page underneath sends it on accept (a dialog that closes must not
// own async calls).
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property bool v5: true
    property string urls: ""
    property var files: []          // Qbit.sortLinks() files: { name, path } or { name, data }
    property bool stopped: false
    property alias input: field.text
    property string prefill: ""
    readonly property string downloader: "qbittorrent"   // app.openLinks() hands torrents to an open dialog (any torrent client's)

    function clean(text) {
        return String(text || "").split(/\s+/).filter(function(u) { return u.length > 0 }).join("\n")
    }

    // Links and files arriving while the dialog is open join it
    function addLinks(list) {
        var sorted = Qbit.sortLinks(list)
        var have = Qbit.sortLinks(clean(field.text).split("\n")).links
        var add = sorted.links.filter(function(l) { return have.indexOf(l) < 0 })
        if (add.length) field.text = (clean(field.text) ? clean(field.text) + "\n" : "") + add.join("\n")
        var known = {}
        files.forEach(function(f) { known[f.path || f.data] = true })
        var more = sorted.files.filter(function(f) { return !known[f.path || f.data] })
        if (more.length) files = files.concat(more)
    }

    function collect() {
        // The last word can still be uncommitted pre-edit text.
        Qt.inputMethod.commit()
        urls = clean(field.text)
        stopped = stoppedSwitch.checked
    }

    canAccept: clean(field.text).length > 0 || files.length > 0
    onAcceptBlocked: { collect(); if (urls) accept() }
    onAccepted: collect()

    // Prefill with what was handed over (tapped / opened elsewhere), else the clipboard's magnet link
    Component.onCompleted: {
        var c = String(Clipboard.text || "")
        if (prefill) addLinks(prefill.split("\n"))
        else if (c.indexOf("magnet:") === 0) field.text = c
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.files.length && !dialog.input ? qsTr("Add torrent file") : qsTr("Add torrent")
                acceptText: qsTr("Add")
            }

            Repeater {
                model: dialog.files
                ListItem {
                    id: fileItem
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    menu: Component {
                        ContextMenu {
                            MenuItem {
                                text: qsTr("Remove")
                                onClicked: {
                                    var i = index
                                    dialog.files = dialog.files.filter(function(f, j) { return j !== i })
                                }
                            }
                        }
                    }
                    Label {
                        anchors {
                            left: parent.left; leftMargin: Theme.horizontalPageMargin
                            right: parent.right; rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData.name
                        truncationMode: TruncationMode.Fade
                        color: fileItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                    onClicked: openMenu()
                }
            }

            TextArea {
                id: field
                width: parent.width
                label: qsTr("Magnet links or URLs, one per line")
                placeholderText: dialog.files.length ? qsTr("More magnet links or URLs (optional)")
                                                     : "magnet:?xt=urn:btih:…"
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }

            TextSwitch {
                id: stoppedSwitch
                text: dialog.v5 ? qsTr("Add stopped") : qsTr("Add paused")
                description: qsTr("Don't start downloading yet")
            }
        }

        VerticalScrollDecorator { }
    }
}
