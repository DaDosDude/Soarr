import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../js/Music.js" as Music
import "../js/Books.js" as Books
import "../js/Comics.js" as Comics
import "../js/Manga.js" as Manga
import "../components"

// App-wide settings: start page, online discovery (TMDB) and its key, music discovery (ListenBrainz) and its genres,
// book discovery (Open Library) and its genres, manga discovery (AniList) and its genres, comic discovery (ComicVine)
// with its publishers and the user's key.
Page {
    id: page
    allowedOrientations: Orientation.All

    property string genresText: Services.setting("musicGenres", "[]")
    property string bookGenresText: Services.setting("bookGenres", "[]")
    property string comicPublishersText: Services.setting("comicPublishers", "[]")
    property string mangaGenresText: Services.setting("mangaGenres", "[]")
    property string webUiIn: Services.setting("webUiIn", "browser") === "app" ? "app" : "browser"
    readonly property var hiddenServices: Services.services.filter(function(s) { return !!s.hidden })

    // Back up settings: the dialog collects the password, this page writes the file (off the UI thread)
    property bool backingUp: false
    function openBackup() {
        var d = pageStack.push(Qt.resolvedUrl("BackupDialog.qml"))
        d.accepted.connect(function() { page.runBackup(d.password) })
        return d
    }
    function runBackup(password) {
        backingUp = true
        Services.exportBackup(password, function(ok, result) {
            if (typeof page !== "undefined" && page) page.backingUp = false
            app.notify(ok ? qsTr("Saved in Downloads: %1").arg(result) : result)
        })
    }
    function webUiLogins() { return webUiLoginsSwitch }     // tests

    // "dashboard", "calendar", "discover", "service:<id>"
    readonly property var startKeys: ["dashboard", "calendar"].concat(app.discoverOn ? ["discover"] : []).concat(
        Services.services.map(function(s) { return "service:" + s.id }))
    readonly property var startLabels: {
        var l = { dashboard: qsTr("Services overview"), calendar: qsTr("Calendar"), discover: qsTr("Discover") }
        Services.services.forEach(function(s) { l["service:" + s.id] = s.name || Logic.typeLabel(s.type) })
        return l
    }
    property alias tmdbKeyText: keyField.text

    function saveComicVineKey() {
        Qt.inputMethod.commit()
        if (!cvKeyField.text.trim()) return
        Services.setComicVineKey(cvKeyField.text)
        cvKeyField.text = ""
        cvKeyField.focus = false
        app.notify(qsTr("ComicVine key saved"))
    }

    function saveKey() {
        Qt.inputMethod.commit()
        if (!keyField.text.trim()) return
        Services.setTmdbKey(keyField.text)
        keyField.text = ""
        keyField.focus = false
        app.notify(qsTr("TMDB key saved"))
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Settings") }

            NavItem {
                width: parent.width
                text: qsTr("About Soarr")
                icon: "image://theme/icon-m-about"
                onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml"))
            }

            SectionHeader { text: qsTr("Start") }
            ChoiceButton {
                id: startButton
                width: parent.width
                label: qsTr("Start page")
                keys: page.startKeys
                labels: page.startLabels
                // A removed service: back to the overview
                value: page.startKeys.indexOf(Services.startPage) >= 0 ? Services.startPage : "dashboard"
                onPicked: Services.startPage = key
            }

            // Where "Open web interface" opens Sonarr, Radarr, the downloaders… (other services: each its own)
            // Services left off the overview (Edit service → "Show on the overview"): a tap opens that, to show it again
            SectionHeader {
                text: qsTr("Hidden from the overview")
                visible: page.hiddenServices.length > 0
            }
            Repeater {
                model: page.hiddenServices
                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeSmall
                    onClicked: pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"), { service: modelData })
                    ServiceIcon {
                        id: hiddenIcon
                        type: modelData.type
                        size: Theme.iconSizeSmallPlus
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Label {
                        anchors {
                            left: hiddenIcon.right; leftMargin: Theme.paddingMedium
                            right: parent.right; rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData.name
                        color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                        truncationMode: TruncationMode.Fade
                    }
                }
            }

            // Every service tested at once (also for support: a screenshot of it)
            SectionHeader { text: qsTr("Connections") }
            BackgroundItem {
                id: connItem
                width: parent.width
                enabled: Services.services.length > 0
                onClicked: pageStack.push(Qt.resolvedUrl("ConnectionsPage.qml"))
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Test all connections")
                    color: !connItem.enabled ? Theme.secondaryColor : connItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
            }

            TextSwitch {
                text: qsTr("Wake servers automatically")
                description: qsTr("When a server with a MAC address for Wake-on-LAN doesn't answer, send it a wake-up "
                                  + "(at most every 5 minutes). Off: only by hand, from the server's menu or the server bar.")
                checked: String(Services.setting("wolAuto", false)) === "true"
                onCheckedChanged: Services.setSetting("wolAuto", checked)
            }

            // Backup: all settings (every server with its keys and logins, and everything here) in a password-protected file
            SectionHeader { text: qsTr("Backup") }
            BackgroundItem {
                id: backupItem
                width: parent.width
                enabled: Services.services.length > 0 && !page.backingUp
                onClicked: page.openBackup()
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.backingUp ? qsTr("Backing up…") : qsTr("Back up settings…")
                    color: !backupItem.enabled ? Theme.secondaryColor : backupItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
            }
            BackgroundItem {
                id: restoreItem
                width: parent.width
                onClicked: pageStack.push(Qt.resolvedUrl("RestorePage.qml"))
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Restore settings…")
                    color: restoreItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
            }

            SectionHeader { text: qsTr("Web interfaces") }
            ChoiceButton {
                id: webUiButton
                width: parent.width
                label: qsTr("Open web interfaces in")
                keys: ["browser", "app"]
                labels: ({ browser: qsTr("Browser"), app: qsTr("Soarr") })
                value: page.webUiIn
                onPicked: { Services.setSetting("webUiIn", key); page.webUiIn = key }
            }
            TextSwitch {
                id: webUiLoginsSwitch
                visible: page.webUiIn === "app"
                text: qsTr("Remember logins")
                description: checked ? qsTr("Cookies and site data are kept, so you stay logged in")
                                     : qsTr("Private: history, cookies and logins are removed when the page closes")
                checked: String(Services.setting("webUiLogins", false)) === "true"
                onCheckedChanged: Services.setSetting("webUiLogins", checked)
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("For \"Open web interface\" on the services' pages, unless a service has its own setting "
                           + "(Edit service). Other services (Plex, Home Assistant…) each have their own.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }

            SectionHeader { text: qsTr("Discover") }
            TextSwitch {
                id: onlineSwitch
                text: qsTr("Discover online (TMDB)")
                description: qsTr("Soarr then also talks to TMDB (themoviedb.org) for lists of trending, popular and "
                                  + "top rated movies and series, and their posters. Movies show when you have a Radarr, "
                                  + "series when you have a Sonarr. Off: Soarr only talks to your own servers.")
                automaticCheck: false
                checked: Services.onlineDiscover
                onClicked: Services.onlineDiscover = !Services.onlineDiscover
            }

            Column {
                width: parent.width
                visible: Services.onlineDiscover

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Services.hasTmdbKey ? Theme.secondaryHighlightColor : Theme.errorColor
                    text: Services.ownTmdbKey ? qsTr("Uses your own TMDB key (saved encrypted).")
                          : Services.builtinTmdbKey ? qsTr("Uses Soarr's TMDB key: nothing to set up. "
                                                           + "Optional: your own key instead.")
                          : qsTr("TMDB needs an API key: free with an account at themoviedb.org, "
                                 + "under Settings → API. The API key or the read access token both work.")
                }
                Item { width: 1; height: Theme.paddingMedium }
                TextField {
                    id: keyField
                    width: parent.width
                    label: Services.builtinTmdbKey ? qsTr("Own TMDB API key (optional)") : qsTr("TMDB API key")
                    placeholderText: Services.ownTmdbKey ? qsTr("New TMDB API key") : label
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                    EnterKey.enabled: text.trim().length > 0
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: page.saveKey()
                }
                ButtonLayout {
                    Button {
                        text: qsTr("Save key")
                        enabled: keyField.text.trim().length > 0
                        onClicked: page.saveKey()
                    }
                    Button {
                        text: qsTr("Remove key")
                        visible: Services.ownTmdbKey
                        onClicked: remorse.execute(qsTr("Removing TMDB key"), function() { Services.setTmdbKey("") })
                    }
                }
            }

            TextSwitch {
                id: musicSwitch
                text: qsTr("Discover music online (ListenBrainz)")
                description: qsTr("Soarr then also talks to ListenBrainz (listenbrainz.org, no account needed) for lists "
                                  + "of trending artists, top albums, artists similar to yours and popular artists in "
                                  + "the genres you pick. Shows when you have a Lidarr; pictures and adding go through it.")
                automaticCheck: false
                checked: Services.onlineMusic
                onClicked: Services.onlineMusic = !Services.onlineMusic
            }
            ValueButton {
                visible: Services.onlineMusic
                label: qsTr("Music genres")
                value: {
                    var g = Music.parseGenres(page.genresText)
                    return g.length ? g.map(Music.genreLabel).join(", ") : qsTr("none")
                }
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), { picked: Music.parseGenres(page.genresText) })
                    p.changed.connect(function(list) { page.genresText = JSON.stringify(list) })
                }
            }

            TextSwitch {
                id: booksSwitch
                text: qsTr("Discover books online (Open Library)")
                description: qsTr("Soarr then also talks to Open Library (openlibrary.org, no account needed) for lists "
                                  + "of trending books and popular books in the genres you pick, their covers "
                                  + "(covers.openlibrary.org) and descriptions. Shows when you have a Chaptarr; adding "
                                  + "goes through it, as ebook or audiobook.")
                automaticCheck: false
                checked: Services.onlineBooks
                onClicked: Services.onlineBooks = !Services.onlineBooks
            }
            ValueButton {
                visible: Services.onlineBooks
                label: qsTr("Book genres")
                value: {
                    var g = Books.parseGenres(page.bookGenresText)
                    return g.length ? g.map(Books.genreLabel).join(", ") : qsTr("none")
                }
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), {
                        picked: Books.parseGenres(page.bookGenresText), genreList: Books.genres(), settingKey: "bookGenres",
                        hint: qsTr("Each genre you pick adds a row of popular books to Discover → Books.") })
                    p.changed.connect(function(list) { page.bookGenresText = JSON.stringify(list) })
                }
            }

            TextSwitch {
                id: mangaSwitch
                text: qsTr("Discover manga online (AniList)")
                description: qsTr("Soarr then also talks to AniList (anilist.co, no account needed) for lists of trending, "
                                  + "popular and top rated manga and the genres you pick, their covers and descriptions. "
                                  + "Shows when you have a Tankarr; adding goes through it.")
                automaticCheck: false
                checked: Services.onlineManga
                onClicked: Services.onlineManga = !Services.onlineManga
            }
            ValueButton {
                visible: Services.onlineManga
                label: qsTr("Manga genres")
                value: {
                    var g = Manga.parseGenres(page.mangaGenresText)
                    return g.length ? g.map(Manga.genreLabel).join(", ") : qsTr("none")
                }
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), {
                        picked: Manga.parseGenres(page.mangaGenresText), genreList: Manga.genres(), settingKey: "mangaGenres",
                        hint: qsTr("Each genre you pick adds a row of popular manga to Discover → Manga.") })
                    p.changed.connect(function(list) { page.mangaGenresText = JSON.stringify(list) })
                }
            }

            TextSwitch {
                id: comicsSwitch
                text: qsTr("Discover comics online (ComicVine)")
                description: qsTr("Soarr then also talks to ComicVine (comicvine.gamespot.com) with your own API key for "
                                  + "lists of new issues this week, next week and new series, their covers and "
                                  + "descriptions. Shows when you have a Mylar3; adding goes through it.")
                automaticCheck: false
                checked: Services.onlineComics
                onClicked: Services.onlineComics = !Services.onlineComics
            }
            ValueButton {
                visible: Services.onlineComics
                label: qsTr("Comic publishers")
                value: {
                    var p = Comics.parsePublishers(page.comicPublishersText)
                    return p.length ? p.map(Comics.publisherLabel).join(", ") : qsTr("none")
                }
                onClicked: {
                    var p = pageStack.push(Qt.resolvedUrl("arr/MusicGenresPage.qml"), {
                        picked: Comics.parsePublishers(page.comicPublishersText), genreList: Comics.publishers(),
                        settingKey: "comicPublishers", title: qsTr("Publishers"),
                        hint: qsTr("Each publisher you pick adds a row of its new comics to Discover → Comics.") })
                    p.changed.connect(function(list) { page.comicPublishersText = JSON.stringify(list) })
                }
            }
            Column {
                width: parent.width
                visible: Services.onlineComics

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Services.hasComicVineKey ? Theme.secondaryHighlightColor : Theme.errorColor
                    text: Services.hasComicVineKey ? qsTr("Uses your ComicVine key (saved encrypted).")
                          : qsTr("ComicVine needs your own API key: free with an account at comicvine.gamespot.com, "
                                 + "on its API page (the same key Mylar3 uses).")
                }
                Item { width: 1; height: Theme.paddingMedium }
                TextField {
                    id: cvKeyField
                    width: parent.width
                    label: qsTr("ComicVine API key")
                    placeholderText: Services.hasComicVineKey ? qsTr("New ComicVine API key") : label
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                    EnterKey.enabled: text.trim().length > 0
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: page.saveComicVineKey()
                }
                ButtonLayout {
                    Button {
                        text: qsTr("Save key")
                        enabled: cvKeyField.text.trim().length > 0
                        onClicked: page.saveComicVineKey()
                    }
                    Button {
                        text: qsTr("Remove key")
                        visible: Services.hasComicVineKey
                        onClicked: remorse.execute(qsTr("Removing ComicVine key"), function() { Services.setComicVineKey("") })
                    }
                }
            }

        }

        VerticalScrollDecorator { }
    }

    RemorsePopup { id: remorse }
}
