import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"

// Asks how to delete; the page underneath does the API call (dialogs that
// close on accept must not own async calls).
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property string title
    property alias deleteFiles: filesSwitch.checked
    // Excluding goes for the whole author: not offered when only one kind (ebooks / audiobooks) is deleted
    readonly property bool exclude: excludeSwitch.checked && kind === "both"
    // Chaptarr: an author kept as ebooks and audiobooks can lose one kind or both ("ebook" | "audiobook" | "both")
    property var kinds: []
    property string kind: "both"
    readonly property var kindLabels: ({ ebook: qsTr("Only the ebooks"), audiobook: qsTr("Only the audiobooks"),
                                         both: qsTr("Ebooks and audiobooks") })

    Column {
        width: parent.width

        DialogHeader { acceptText: qsTr("Delete") }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * Theme.horizontalPageMargin
            text: dialog.kind === "ebook" ? qsTr("Delete the ebooks of %1?").arg(dialog.title)
                  : dialog.kind === "audiobook" ? qsTr("Delete the audiobooks of %1?").arg(dialog.title)
                  : qsTr("Delete %1?").arg(dialog.title)
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeLarge
            color: Theme.highlightColor
        }

        Item { width: 1; height: Theme.paddingLarge }

        ChoiceButton {
            width: parent.width
            visible: dialog.kinds.length > 1
            label: qsTr("Delete")
            keys: dialog.kinds.concat(["both"])
            labels: dialog.kindLabels
            value: dialog.kind
            onPicked: dialog.kind = key
        }

        TextSwitch {
            id: filesSwitch
            text: qsTr("Also delete files from disk")
            description: qsTr("Can't be undone")
        }
        TextSwitch {
            id: excludeSwitch
            visible: dialog.kind === "both"
            text: qsTr("Exclude from import lists")
            description: qsTr("Import lists won't add it again")
        }
    }
}
