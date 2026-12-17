import QtQuick 2.0
import Sailfish.Silica 1.0

// Back up settings: the password that protects the backup file (twice). The page underneath writes the file
// (Services.exportBackup); this dialog only collects the password.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property alias password: passField.text
    property alias repeat: repeatField.text
    readonly property bool matches: passField.text.length >= 6 && passField.text === repeatField.text
    canAccept: matches
    onAcceptBlocked: { Qt.inputMethod.commit(); if (canAccept) accept() }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader { title: qsTr("Back up settings"); acceptText: qsTr("Back up") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Saves all of Soarr's settings in one file in Downloads: every server with its API keys "
                           + "and logins, and everything set in Settings. A password protects it: you need it to "
                           + "restore the backup, on this phone or another one. It can't be recovered.")
            }
            PasswordField {
                id: passField
                width: parent.width
                label: qsTr("Password (at least 6 characters)")
                placeholderText: qsTr("Password")
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: repeatField.focus = true
            }
            PasswordField {
                id: repeatField
                width: parent.width
                label: passField.text.length && repeatField.text.length && passField.text !== repeatField.text
                       ? qsTr("Not the same password") : qsTr("Password again")
                placeholderText: qsTr("Password again")
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: if (dialog.canAccept) dialog.accept()
            }
        }
        VerticalScrollDecorator { }
    }
}
