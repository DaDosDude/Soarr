import QtQuick 2.0
import Sailfish.Silica 1.0

// Restore one backup: its password. Restoring overwrites everything (servers and settings). RestorePage underneath
// does the restoring.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var file
    property alias password: passField.text
    canAccept: passField.text.length > 0
    onAcceptBlocked: { Qt.inputMethod.commit(); if (canAccept) accept() }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader { title: dialog.file ? dialog.file.name : ""; acceptText: qsTr("Restore") }

            PasswordField {
                id: passField
                width: parent.width
                label: qsTr("The backup's password")
                placeholderText: qsTr("Password")
                focus: true
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: if (dialog.canAccept) dialog.accept()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Services.services.length ? Theme.errorColor : Theme.secondaryHighlightColor
                text: Services.services.length
                      ? qsTr("Restoring overwrites everything: the servers and settings on this phone now are replaced by the backup's.")
                      : qsTr("Restores the backup's servers and settings.")
            }
        }
        VerticalScrollDecorator { }
    }
}
