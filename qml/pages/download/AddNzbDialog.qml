import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Qbit.js" as Qbit
import "../../components"

// Add NZB files handed over from outside (opened from the downloads, or carried in a link from the
// Android link helper) to NZBGet or SABnzbd (downloader), with a category. Only collects the input: the page underneath sends
// it on accept (a dialog that closes must not own async calls).
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var files: []          // Qbit.sortLinks() nzbs: { name, path } or { name, zdata }
    property var categories: []     // names from the server; filled in when loaded
    property string category: ""
    property bool paused: false
    property string prefill: ""
    property string downloader: "nzbget"   // or "sabnzbd"; app.openLinks() hands matching links to an open dialog

    // Files arriving while the dialog is open join it
    function addLinks(list) {
        var known = {}
        files.forEach(function(f) { known[f.path || f.zdata] = true })
        var more = Qbit.sortLinks(list).nzbs.filter(function(f) { return !known[f.path || f.zdata] })
        if (more.length) files = files.concat(more)
    }

    function categoryLabels() {
        var l = { "": qsTr("None") }
        categories.forEach(function(c) { l[c] = c })
        return l
    }

    canAccept: files.length > 0
    onAccepted: paused = pausedSwitch.checked

    Component.onCompleted: if (prefill) addLinks(prefill.split("\n"))

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.files.length > 1 ? qsTr("Add %n NZB files", "", dialog.files.length) : qsTr("Add NZB file")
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

            ChoiceButton {
                id: categoryButton
                width: parent.width
                label: qsTr("Category")
                keys: [""].concat(dialog.categories)
                labels: dialog.categoryLabels()
                value: dialog.category
                onPicked: dialog.category = key
            }

            TextSwitch {
                id: pausedSwitch
                text: qsTr("Add paused")
                description: qsTr("Don't start downloading yet")
            }
        }

        VerticalScrollDecorator { }
    }
}
