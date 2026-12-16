import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../js/Music.js" as Music
import "../js/Books.js" as Books
import "../components"

// App-wide settings: start page, online discovery (TMDB) and its key, music discovery (ListenBrainz) and its genres,
// book discovery (Open Library) and its genres.
Page {
    id: page
    allowedOrientations: Orientation.All

    property string genresText: Services.setting("musicGenres", "[]")
    property string bookGenresText: Services.setting("bookGenres", "[]")
    property string webUiIn: Services.setting("webUiIn", "browser") === "app" ? "app" : "browser"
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

        }

        VerticalScrollDecorator { }
    }

    RemorsePopup { id: remorse }
}
