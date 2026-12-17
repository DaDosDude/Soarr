import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr

// Delete several (the library's selection): whether their files go too. The library page does the deleting, after
// a countdown that can still stop it.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All
    property int count: 0
    property var service
    property alias deleteFiles: filesSwitch.checked

    Column {
        width: parent.width
        spacing: Theme.paddingMedium
        DialogHeader { title: qsTr("Remove %1 from %2").arg(dialog.count).arg(dialog.service ? dialog.service.name : "")
                       acceptText: qsTr("Remove") }
        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * Theme.horizontalPageMargin
            wrapMode: Text.Wrap
            color: Theme.highlightColor
            text: qsTr("They are removed from the server's library; it stops looking for them.")
        }
        TextSwitch {
            id: filesSwitch
            text: qsTr("Also delete their files")
            description: checked ? qsTr("The files on the server are deleted too. This can't be undone.") : ""
        }
    }
}
