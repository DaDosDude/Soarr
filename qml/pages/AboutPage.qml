import QtQuick 2.0
import Sailfish.Silica 1.0

// About: version, author, project page, licence, privacy, and the credits third parties require (TMDB, the service
// icons' Apache-2.0 attribution).
Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property string projectUrl: "https://github.com/DaDosDude/Soarr"

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("About") }

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "../images/soarr.png"
                width: Theme.itemSizeExtraLarge
                height: width
                sourceSize.width: width
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Soarr"
                font.pixelSize: Theme.fontSizeExtraLarge
                color: Theme.highlightColor
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Qt.application.version.length > 0
                text: qsTr("Version %1").arg(Qt.application.version)
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("Manage your own media servers and downloaders from your Sailfish OS phone.")
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("By DosDude")
                color: Theme.highlightColor
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Project page")
                onClicked: Qt.openUrlExternally(page.projectUrl)
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "github.com/DaDosDude/Soarr"
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }

            SectionHeader { text: qsTr("Privacy") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Soarr talks to your own servers only. No analytics, no accounts, no tracking. "
                           + "The exceptions are Discover's lists, only when you switch them on in Settings: "
                           + "movies and series from TMDB, music from ListenBrainz, books from Open Library.")
            }

            SectionHeader { text: qsTr("License") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Free software under the GNU General Public License, version 3 or later. "
                           + "You may use, share and change it; changed versions you share stay under the same license.")
            }

            SectionHeader { text: qsTr("Credits") }
            Image {
                x: Theme.horizontalPageMargin
                source: "../images/tmdb.png"
                height: Theme.fontSizeLarge
                fillMode: Image.PreserveAspectFit
                sourceSize.height: height
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("This product uses the TMDB API but is not endorsed or certified by TMDB.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("The services Soarr works with are projects of their own; Soarr is not affiliated with them. "
                           + "Their icons come from dashboard-icons by Homarr Labs (Apache License 2.0) and only "
                           + "identify the services.")
            }
        }

        VerticalScrollDecorator { }
    }
}
