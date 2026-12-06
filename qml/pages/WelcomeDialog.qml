import QtQuick 2.0
import Sailfish.Silica 1.0

// First start: what Soarr talks to, and whether it may use TMDB for Discover. Asked once;
// changeable later in Settings.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All
    property alias online: onlineSwitch.checked

    // Discover on: it is the start page, so go there once the dialog is gone (app.goDiscover)
    onAccepted: { Services.onlineDiscover = online; Services.setupDone = true; app.goDiscover = online }
    onRejected: Services.setupDone = true      // back: Soarr stays offline-only

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader { acceptText: qsTr("Start") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Welcome to Soarr")
                font.pixelSize: Theme.fontSizeExtraLarge
                color: Theme.highlightColor
                wrapMode: Text.Wrap
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: qsTr("Soarr talks to your own servers: Sonarr, Radarr, your downloaders. No analytics, "
                           + "no accounts, nothing else.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Discover shows what is popular and coming soon. For that Soarr can ask TMDB "
                           + "(themoviedb.org). Without it, movie lists come from your Radarr and there are "
                           + "no series lists.")
            }
            TextSwitch {
                id: onlineSwitch
                text: qsTr("Discover online (TMDB)")
                description: qsTr("You can change this later in Settings.")
            }
        }
    }
}
