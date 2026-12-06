import QtQuick 2.0
import Sailfish.Silica 1.0

// Asks how to delete; the page underneath does the API call (dialogs that
// close on accept must not own async calls).
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property string title
    property alias deleteFiles: filesSwitch.checked
    property alias exclude: excludeSwitch.checked

    Column {
        width: parent.width

        DialogHeader { acceptText: qsTr("Delete") }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * Theme.horizontalPageMargin
            text: qsTr("Delete %1?").arg(dialog.title)
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeLarge
            color: Theme.highlightColor
        }

        Item { width: 1; height: Theme.paddingLarge }

        TextSwitch {
            id: filesSwitch
            text: qsTr("Also delete files from disk")
            description: qsTr("Can't be undone")
        }
        TextSwitch {
            id: excludeSwitch
            text: qsTr("Exclude from import lists")
            description: qsTr("Import lists won't add it again")
        }
    }
}
