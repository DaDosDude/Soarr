import QtQuick 2.0
import Sailfish.Silica 1.0

// First start: what Soarr talks to, and whether Discover may use TMDB (movies, series), ListenBrainz (music) and
// Open Library (books). Asked once; all off unless switched on; changeable later in Settings.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All
    property alias online: onlineSwitch.checked
    property alias music: musicSwitch.checked
    property alias books: booksSwitch.checked

    // Discover on: it is the start page, so go there once the dialog is gone (app.goDiscover)
    onAccepted: {
        Services.onlineDiscover = online
        Services.onlineMusic = music
        Services.onlineBooks = books
        Services.setupDone = true
        app.goDiscover = app.discoverOn         // only when there is something to show (a matching service)
        app.goAddServer = !Services.services.length
    }
    onRejected: Services.setupDone = true      // back: Soarr stays offline-only (Add server from the pull-down)

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader { acceptText: Services.services.length ? qsTr("Start") : qsTr("Next") }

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
                text: qsTr("Soarr talks to your own servers: your *arr services and downloaders. No analytics, "
                           + "no accounts, nothing else.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Discover shows what is popular and coming soon. Only if you switch it on here, Soarr "
                           + "asks an outside service for those lists. You can change this later in Settings.")
            }
            TextSwitch {
                id: onlineSwitch
                text: qsTr("Discover online (TMDB)")
                description: qsTr("Movies and series from TMDB (themoviedb.org), added through your Radarr and Sonarr.")
            }
            TextSwitch {
                id: musicSwitch
                text: qsTr("Discover music online (ListenBrainz)")
                description: qsTr("Artists and albums from ListenBrainz (listenbrainz.org, no account needed), "
                                  + "added through your Lidarr.")
            }
            TextSwitch {
                id: booksSwitch
                text: qsTr("Discover books online (Open Library)")
                description: qsTr("Books and their covers from Open Library (openlibrary.org, no account needed), "
                                  + "added through your Chaptarr as ebook or audiobook.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !Services.services.length
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Next: your server. Its address once, then tick what runs on it (Sonarr, Radarr, Lidarr, Whisparr, Chaptarr, "
                           + "NZBGet, SABnzbd, qBittorrent, Prowlarr, Bazarr, and others to open such as Plex or Home Assistant); "
                           + "after that each one's API key or login. "
                           + "Has it got an address for outside your home too (VPN, reverse proxy)? Tick that and enter it as well.")
            }
        }
    }
}
