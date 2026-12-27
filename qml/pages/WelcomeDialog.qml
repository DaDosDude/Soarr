import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Comics.js" as Comics
import "../js/Music.js" as Music
import "../js/Books.js" as Books
import "../js/Manga.js" as Manga

// First start: what Soarr talks to, and whether Discover may use TMDB (movies, series), ListenBrainz (music) and
// Open Library (books), ComicVine (comics, with the user's own key) and AniList (manga); and where the services' web interfaces open. Asked once; all off unless switched on;
// changeable later in Settings.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All
    property alias online: onlineSwitch.checked
    property alias music: musicSwitch.checked
    property alias books: booksSwitch.checked
    property alias comics: comicsSwitch.checked
    property alias manga: mangaSwitch.checked
    property var mangaGenres: Manga.parseGenres(Services.setting("mangaGenres", "[]"))
    property var publishers: Comics.parsePublishers(Services.setting("comicPublishers", "[]"))
    property var musicGenres: Music.parseGenres(Services.setting("musicGenres", "[]"))
    property var bookGenres: Books.parseGenres(Services.setting("bookGenres", "[]"))
    property alias webUiInApp: webUiSwitch.checked
    property alias webUiLogins: webUiLoginsSwitch.checked

    // Restored from a backup: the switches show the restored settings, so accepting keeps them (instead of writing
    // this dialog's defaults over them)
    function takeRestored() {
        onlineSwitch.checked = Services.onlineDiscover
        musicSwitch.checked = Services.onlineMusic
        booksSwitch.checked = Services.onlineBooks
        comicsSwitch.checked = Services.onlineComics
        mangaSwitch.checked = Services.onlineManga
        mangaGenres = Manga.parseGenres(Services.setting("mangaGenres", "[]"))
        publishers = Comics.parsePublishers(Services.setting("comicPublishers", "[]"))
        musicGenres = Music.parseGenres(Services.setting("musicGenres", "[]"))
        bookGenres = Books.parseGenres(Services.setting("bookGenres", "[]"))
        webUiSwitch.checked = Services.setting("webUiIn", "browser") === "app"
        webUiLoginsSwitch.checked = String(Services.setting("webUiLogins", false)) === "true"
    }

    // Discover on: it is the start page, so go there once the dialog is gone (app.goDiscover)
    onAccepted: {
        Services.onlineDiscover = online
        Services.onlineMusic = music
        Services.onlineBooks = books
        Services.onlineComics = comics
        Services.onlineManga = manga
        Services.setSetting("webUiIn", webUiInApp ? "app" : "browser")
        Services.setSetting("webUiLogins", webUiInApp && webUiLogins)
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
            ValueButton {
                visible: musicSwitch.checked
                label: qsTr("Music genres")
                value: dialog.musicGenres.length ? dialog.musicGenres.map(Music.genreLabel).join(", ") : qsTr("none")
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), { picked: dialog.musicGenres })
                    p.changed.connect(function(list) { dialog.musicGenres = list })
                }
            }
            TextSwitch {
                id: booksSwitch
                text: qsTr("Discover books online (Open Library)")
                description: qsTr("Books and their covers from Open Library (openlibrary.org, no account needed), "
                                  + "added through your Chaptarr as ebook or audiobook.")
            }
            ValueButton {
                visible: booksSwitch.checked
                label: qsTr("Book genres")
                value: dialog.bookGenres.length ? dialog.bookGenres.map(Books.genreLabel).join(", ") : qsTr("none")
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), {
                        picked: dialog.bookGenres, genreList: Books.genres(), settingKey: "bookGenres",
                        hint: qsTr("Each genre you pick adds a row of popular books to Discover → Books.") })
                    p.changed.connect(function(list) { dialog.bookGenres = list })
                }
            }
            TextSwitch {
                id: mangaSwitch
                text: qsTr("Discover manga online (AniList)")
                description: qsTr("Manga, manhwa and their covers from AniList (anilist.co, no account needed), added "
                                  + "through your Tankarr.")
            }
            ValueButton {
                visible: mangaSwitch.checked
                label: qsTr("Manga genres")
                value: dialog.mangaGenres.length ? dialog.mangaGenres.map(Manga.genreLabel).join(", ") : qsTr("none")
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), {
                        picked: dialog.mangaGenres, genreList: Manga.genres(), settingKey: "mangaGenres",
                        hint: qsTr("Each genre you pick adds a row of popular manga to Discover → Manga.") })
                    p.changed.connect(function(list) { dialog.mangaGenres = list })
                }
            }
            TextSwitch {
                id: comicsSwitch
                text: qsTr("Discover comics online (ComicVine)")
                description: qsTr("New comics and series from ComicVine (comicvine.gamespot.com) with your own free "
                                  + "API key (enter it in Settings), added through your Mylar3.")
            }
            ValueButton {
                visible: comicsSwitch.checked
                label: qsTr("Comic publishers")
                value: dialog.publishers.length ? dialog.publishers.map(Comics.publisherLabel).join(", ") : qsTr("none")
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), {
                        picked: dialog.publishers, genreList: Comics.publishers(), settingKey: "comicPublishers",
                        title: qsTr("Publishers"),
                        hint: qsTr("Each publisher you pick adds a row of its new comics to Discover → Comics.") })
                    p.changed.connect(function(list) { dialog.publishers = list })
                }
            }
            SectionHeader { text: qsTr("Web interfaces") }
            TextSwitch {
                id: webUiSwitch
                text: qsTr("Open web interfaces inside Soarr")
                description: qsTr("Sonarr, Radarr, the downloaders and the others open inside Soarr instead of the browser.")
            }
            TextSwitch {
                id: webUiLoginsSwitch
                visible: webUiSwitch.checked
                text: qsTr("Remember logins")
                description: checked ? qsTr("Cookies and site data are kept, so you stay logged in")
                                     : qsTr("Private: history, cookies and logins are removed when the page closes")
            }
            // A new phone: the servers from a Soarr backup in Downloads, instead of entering them again
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !Services.services.length && Services.backupFiles().length > 0
                text: qsTr("Restore from a backup")
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("RestorePage.qml"))
                    p.restored.connect(dialog.takeRestored)
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !Services.services.length
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Next: your server. Its address once, then tick what runs on it (Sonarr, Radarr, Lidarr, Whisparr, Chaptarr, Mylar3, Tankarr, "
                           + "NZBGet, SABnzbd, qBittorrent, Transmission, Deluge, rTorrent, Prowlarr, Jackett, Bazarr, Seerr, Tautulli, Tracearr, Proxmox, Unraid, and others to open such as Plex or Home Assistant); "
                           + "after that each one's API key or login. "
                           + "Has it got an address for outside your home too (VPN, reverse proxy)? Tick that and enter it as well.")
            }
        }
    }
}
