import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Discover.js" as Discover
import "../../js/Logic.js" as Logic
import "../../js/Downloads.js" as Downloads
import "../../js/Music.js" as Music
import "../../js/Books.js" as Books
import "../../js/Comics.js" as Comics
import "../../js/Mylar.js" as Mylar
import "../../js/Manga.js" as Manga
import "../../js/Tankarr.js" as Tankarr
import "../../components"

// Discover (TMDB, only with online discovery on): rows of what is trending, coming soon and top rated, for
// movies or series (one tap at the top). Attached to the right of the services overview (DashboardPage).
// A tap opens the title's detail page (TmdbDetailPage), where it can be added to Radarr/Sonarr.
// The search field finds any movie/series through the user's own Radarr/Sonarr lookup (not TMDB); while it
// has text, its results replace the rows.
// Music (ListenBrainz, only with "Discover music online" on): artists and albums; pictures, details and adding
// through the user's Lidarr (Music.js). Books (Open Library, only with "Discover books online" on): covers and
// details from Open Library, adding through the user's Chaptarr as ebook or audiobook (Books.js, BookDetailPage).
// Comics (ComicVine, the user's key): publisher rows, adding through Mylar3 (Comics.js). Manga (AniList): trending,
// popular, top rated and genre rows, adding through Tankarr (Manga.js, MangaDetailPage); "Recently downloaded" from
// the series Tankarr last added files to.
// Each tab is there only while its switch in Settings is on and its service is there.
Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var kinds: app.discoverKinds        // only what is switched on and has a service
    readonly property bool discoverOn: kinds.length > 0
    readonly property var radarrs: Services.services.filter(function(s) { return s.type === "radarr" })
    readonly property var sonarrs: Services.services.filter(function(s) { return s.type === "sonarr" })
    readonly property var lidarrs: Services.services.filter(function(s) { return s.type === "lidarr" })
    readonly property var chaptarrs: Services.services.filter(function(s) { return s.type === "chaptarr" })
    readonly property var mylars: Services.services.filter(function(s) { return s.type === "mylar3" })
    readonly property var tankarrs: Services.services.filter(function(s) { return s.type === "tankarr" })
    property string pickedKind: Services.setting("discoverKind", "movies")
    readonly property string kind: kinds.indexOf(pickedKind) >= 0 ? pickedKind : (kinds.length ? kinds[0] : "movies")
    property string radarrId: radarrs.length ? radarrs[0].id : ""
    property string sonarrId: sonarrs.length ? sonarrs[0].id : ""
    property string lidarrId: lidarrs.length ? lidarrs[0].id : ""
    property string chaptarrId: chaptarrs.length ? chaptarrs[0].id : ""
    property string mylarId: mylars.length ? mylars[0].id : ""
    property string tankarrId: tankarrs.length ? tankarrs[0].id : ""
    readonly property bool movies: kind === "movies"
    readonly property bool music: kind === "music"
    readonly property bool books: kind === "books"
    readonly property bool comics: kind === "comics"
    readonly property bool manga: kind === "manga"
    readonly property var servers: manga ? tankarrs : comics ? mylars : books ? chaptarrs : music ? lidarrs : movies ? radarrs : sonarrs
    // Where adding goes (may be empty: then the rows are browse-only)
    // Re-read when any service changes (Edit server keeps the id but changes the address)
    readonly property var service: Services.services.length >= 0
                                   ? Services.get(manga ? tankarrId : comics ? mylarId : books ? chaptarrId : music ? lidarrId : movies ? radarrId : sonarrId) : ({})
    // Comics: Mylar3's library (not an *arr: not in app.store), loaded here for marking
    property var comicLibrary: []
    // Manga: Tankarr's library (not an *arr either), for marking
    property var mangaLibrary: []
    readonly property var library: comics ? comicLibrary : manga ? mangaLibrary : service.id ? app.store.library(service.id).items : []
    // Music: the genre rows (picked on the Music tab or in Settings) and whether "similar" has artists to go by
    property var genres: Music.parseGenres(Services.setting("musicGenres", "[]"))
    // A bool: changes only when it flips, so saving some service doesn't rebuild (and reload) all music rows
    readonly property bool hasLidarr: !!service.id
    readonly property var musicRows: music ? Music.rows(genres, hasLidarr) : []
    // Books: the genre rows (picked on the Books tab or in Settings)
    property var bookGenres: Books.parseGenres(Services.setting("bookGenres", "[]"))
    readonly property var bookRows: books ? Books.rows(bookGenres) : []
    // Comics: a row per picked publisher (on the Comics tab, in Settings or at first start)
    property var comicPublishers: Comics.parsePublishers(Services.setting("comicPublishers", "[]"))
    readonly property var comicRows: comics ? Comics.rows(comicPublishers) : []
    // Manga: a row per picked genre (on the Manga tab, in Settings or at first start)
    property var mangaGenres: Manga.parseGenres(Services.setting("mangaGenres", "[]"))
    readonly property var mangaRows: manga ? Manga.rows(mangaGenres) : []
    function pickMangaGenres() {
        var p = pageStack.push(Qt.resolvedUrl("MusicGenresPage.qml"), {
            picked: mangaGenres, genreList: Manga.genres(), settingKey: "mangaGenres",
            hint: qsTr("Each genre you pick adds a row of popular manga to Discover → Manga.") })
        p.changed.connect(function(list) { page.mangaGenres = list })
    }
    function pickPublishers() {
        var p = pageStack.push(Qt.resolvedUrl("MusicGenresPage.qml"), {
            picked: comicPublishers, genreList: Comics.publishers(), settingKey: "comicPublishers", title: qsTr("Publishers"),
            hint: qsTr("Each publisher you pick adds a row of its new comics to Discover → Comics.") })
        p.changed.connect(function(list) { page.comicPublishers = list })
    }
    function pickBookGenres() {
        var p = pageStack.push(Qt.resolvedUrl("MusicGenresPage.qml"), {
            picked: bookGenres, genreList: Books.genres(), settingKey: "bookGenres",
            hint: qsTr("Each genre you pick adds a row of popular books to Discover → Books.") })
        p.changed.connect(function(list) { page.bookGenres = list })
    }
    function rereadGenres() {
        var s = Services.setting("musicGenres", "[]")
        if (s !== JSON.stringify(genres)) genres = Music.parseGenres(s)
        var b = Services.setting("bookGenres", "[]")
        if (b !== JSON.stringify(bookGenres)) bookGenres = Books.parseGenres(b)
        var mg = Services.setting("mangaGenres", "[]")
        if (mg !== JSON.stringify(mangaGenres)) mangaGenres = Manga.parseGenres(mg)
        var c = Services.setting("comicPublishers", "[]")
        if (c !== JSON.stringify(comicPublishers)) comicPublishers = Comics.parsePublishers(c)
    }
    function pickGenres() {
        var p = pageStack.push(Qt.resolvedUrl("MusicGenresPage.qml"), { picked: genres })
        p.changed.connect(function(list) { page.genres = list })
    }
    readonly property real posterWidth: Math.round((width - Theme.horizontalPageMargin) / (isPortrait ? 3.3 : 5.5))

    // Search (Radarr/Sonarr lookup)
    property string searchText: ""
    readonly property bool searchOn: searchText.trim().length >= 2
    property string searchedFor: ""          // kind + server + term of the results shown
    property var results: []
    property bool searching: false
    property string searchError: ""
    property int searchGen: 0
    property var addOptions: null            // {id, value}: Radarr/Sonarr add options, for titles without TMDB id

    function row(i) { return rows.itemAt(i) }        // tests
    function musicRow(i) { return musicRepeater.itemAt(i) }
    function bookRow(i) { return bookRepeater.itemAt(i) }
    function comicRow(i) { return comicRepeater.itemAt(i) }
    function mangaRow(i) { return mangaRepeater.itemAt(i) }
    function recentRow() { return recentRepeater.itemAt(0) }

    // Downloads hangs off Discover (swipe right-to-left again), when there is a downloader
    readonly property bool hasDownloaders: Services.services.some(Downloads.isDownloader)
    function syncDownloads() {
        if (hasDownloaders && !canNavigateForward) pageStack.pushAttached(Qt.resolvedUrl("../download/DownloadsPage.qml"))
        else if (!hasDownloaders && canNavigateForward) pageStack.popAttached()
    }
    function goOn() {
        if (app.goDownloads && canNavigateForward) {
            app.goDownloads = false
            pageStack.navigateForward(PageStackAction.Immediate)
        }
    }
    onStatusChanged: if (status === PageStatus.Active) { syncDownloads(); goOn(); rereadGenres() }

    function setKind(k) {
        if (k === kind) return
        pickedKind = k
        Services.setSetting("discoverKind", k)
        loadLibrary()
        if (searchOn) search()
    }

    function search() {
        var term = searchText.trim()
        var gen = ++searchGen
        if (term.length < 2 || !service.id) {
            results = []; searching = false; searchError = ""; searchedFor = ""
            return
        }
        var key = kind + "|" + service.id + "|" + term
        if (key === searchedFor && !searchError) return
        searching = true
        searchError = ""
        var find = books ? function(a, s, t, l, cb) { Books.search(a, s, t, l, cb) }
                 : comics ? function(a, s, t, l, cb) { Comics.search(a, t, l, cb) }
                 : manga ? function(a, s, t, l, cb) { Manga.search(a, t, l, cb) } : Discover.searchItems
        find(Api, service, term, library, function(ok, items, err) {
            if (typeof page === "undefined" || !page || gen !== page.searchGen) return
            searching = false
            searchError = ok ? "" : err
            searchedFor = key
            results = items
        })
    }

    // A search result without TMDB id: its library page, or the add dialog straight away
    function openArr(x) {
        var svc = service
        if (x.libraryItem)
            return pageStack.push(Qt.resolvedUrl(Arr.detailPage(svc)), { service: svc, item: x.libraryItem })
        function ask(opts) {
            var d = pageStack.push(Qt.resolvedUrl("MediaOptionsDialog.qml"), { service: svc, item: x.arrItem, options: opts })
            d.accepted.connect(function() { page.add(svc, x, d.payload()) })
        }
        if (addOptions && addOptions.id === svc.id) return ask(addOptions.value)
        searching = true
        Arr.addOptions(Api, svc, function(ok, o, err) {
            if (typeof page === "undefined" || !page) return
            searching = false
            if (!ok) return app.notify(err)
            addOptions = { id: svc.id, value: o }
            ask(o)
        })
    }

    function add(svc, x, payload) {
        Arr.add(Api, svc, payload, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Added %1").arg(d.title || d.artistName || x.title))
            app.store.putItem(svc.id, d)
            app.store.touched(svc)
            if (typeof page === "undefined" || !page) return
            page.results = page.results.map(function(r) {
                if (r.key !== x.key) return r
                var c = {}
                for (var k in r) c[k] = r[k]
                c.inLibrary = true; c.libraryItem = d
                return c
            })
        })
    }

    onLibraryChanged: if (results.length) results = books ? Books.markOwned(results, library)
                                                  : comics ? Comics.markOwned(results, library)
                                                  : manga ? Manga.markOwned(results, library) : Discover.markOwned(results, library)

    function loadLibrary() {                         // to mark what is there
        if (!service.id) return
        var sid = service.id
        if (manga) return Tankarr.library(Api, service, function(ok, st, d) {
            if (typeof page !== "undefined" && page && ok && page.service.id === sid) page.mangaLibrary = d
        })
        if (!comics) return app.store.loadLibrary(service, 300000)
        Mylar.library(Api, service, function(ok, st, d) {
            if (typeof page !== "undefined" && page && ok && page.service.id === sid) page.comicLibrary = d
        })
    }

    // Refresh (pull-down): every row anew, and the library at once (not only when it is older than 5 minutes)
    function refresh() {
        if (service.id && !comics && !manga) app.store.loadLibrary(service, 0)
        for (var r = 0; r < recentRepeater.count; r++) recentRepeater.itemAt(r).reload()
        reload()
    }

    function reload() {
        loadLibrary()
        for (var i = 0; i < rows.count; i++) rows.itemAt(i).reload()
        for (var j = 0; j < musicRepeater.count; j++) musicRepeater.itemAt(j).reload()
        for (var b = 0; b < bookRepeater.count; b++) bookRepeater.itemAt(b).reload()
        for (var c = 0; c < comicRepeater.count; c++) comicRepeater.itemAt(c).reload()
        for (var m = 0; m < mangaRepeater.count; m++) mangaRepeater.itemAt(m).reload()
    }

    // Music: the artist's page in Lidarr, or the add dialog (an album adds its artist)
    function openMusic(x) {
        var svc = service
        if (!svc.id) return app.notify(qsTr("Add a Lidarr service to add artists"))
        if (x.libraryItem) return openArr({ key: x.key, title: x.title, libraryItem: x.libraryItem })
        searching = true
        Music.lookup(Api, svc, x, function(ok, v, err) {
            if (typeof page === "undefined" || !page) return
            searching = false
            if (!ok) return app.notify(err)
            if (!v.arrItem) return app.notify(qsTr("Lidarr doesn't know this artist"))
            var a = v.arrItem
            openArr({ key: x.key, title: a.title || x.title, arrItem: a, libraryItem: a.id > 0 ? a : null })
        })
    }

    // A title: its detail page (summary, trailers, cast; add or open the library copy from there)
    function open(x) {
        if (comics && x.recent)                          // "Recently downloaded": the comic in Mylar3
            return pageStack.push(Qt.resolvedUrl("../mylar/MylarComicPage.qml"), { service: service, comicId: x.volumeId,
                                                                                  comic: { name: x.title } })
        if (comics) return pageStack.push(Qt.resolvedUrl("../mylar/ComicDetailPage.qml"), { seed: x, serviceId: service.id || "" })
        if (manga && x.recent)                           // "Recently downloaded": the series in Tankarr
            return pageStack.push(Qt.resolvedUrl("../tankarr/TankarrSeriesPage.qml"), { service: service, seriesId: x.seriesId,
                                                                                       info: x.libraryItem })
        if (manga) return pageStack.push(Qt.resolvedUrl("../tankarr/MangaDetailPage.qml"), { seed: x, serviceId: service.id || "" })
        if (x.recent) return openArr(x)                  // "Recently downloaded": its library page
        if (books) return pageStack.push(Qt.resolvedUrl("BookDetailPage.qml"), { seed: x, searchServiceId: service.id || "" })
        if (music && !x.arrItem) return openMusic(x)     // a row tile; search results carry the Lidarr artist
        if (!x.tmdbId) return openArr(x)
        return pageStack.push(Qt.resolvedUrl("TmdbDetailPage.qml"),
                              { kind: kind, tmdbId: x.tmdbId, seed: x, serviceId: service.id || "" })
    }

    // The Radarr (movies) or Sonarr (series) that Discover adds to
    function openServer() {
        return pageStack.push(Qt.resolvedUrl("../" + Logic.pageFor(service.type)), { service: service })
    }

    function pickServer() {
        var list = servers, keys = [], labels = {}
        list.forEach(function(s) { keys.push(s.id); labels[s.id] = s.name })
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Add to"), keys: keys, labels: labels, current: service.id })
        p.picked.connect(function(id) {
            if (page.manga) page.tankarrId = id
            else if (page.comics) page.mylarId = id
            else if (page.books) page.chaptarrId = id
            else if (page.music) page.lidarrId = id
            else if (page.movies) page.radarrId = id
            else page.sonarrId = id
            page.loadLibrary()
            if (page.searchOn) page.search()
        })
    }

    Component.onCompleted: loadLibrary()
    // The tab or server can change without setKind/pickServer (a tab appears or goes when services change)
    onServiceChanged: loadLibrary()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: app.openSettings()
            }
            MenuItem {
                text: qsTr("Services")
                onClicked: app.goServices()
            }
            MenuItem {
                text: qsTr("Calendar")
                visible: page.radarrs.length + page.sonarrs.length + page.lidarrs.length + page.chaptarrs.length > 0
                onClicked: app.openCalendar()
            }
            MenuItem {
                text: qsTr("Add to: %1").arg(page.service.name || "")
                visible: page.servers.length > 1
                onClicked: page.pickServer()
            }
            MenuItem {
                text: qsTr("Downloads")
                visible: page.hasDownloaders
                onClicked: app.openDownloads()
            }
            MenuItem {          // not the bottom (first) item: that stays "Go to …"
                text: qsTr("Refresh")
                visible: page.discoverOn
                onClicked: page.refresh()
            }
            MenuItem {
                text: page.manga ? qsTr("Go to Tankarr") : page.comics ? qsTr("Go to Mylar3") : page.books ? qsTr("Go to Chaptarr") : page.music ? qsTr("Go to Lidarr")
                    : page.movies ? qsTr("Go to Radarr") : qsTr("Go to Sonarr")
                visible: !!page.service.id
                onClicked: page.openServer()
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Discover") }

            // Movies | Series | Music: one tap (only the ones switched on; no bar for just one)
            Row {
                id: kindSwitch
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.kinds.length > 1
                Repeater {
                    model: page.kinds.map(function(k) {
                        return [k, { movies: qsTr("Movies"), series: qsTr("Series"), music: qsTr("Music"), books: qsTr("Books"),
                                     comics: qsTr("Comics"), manga: qsTr("Manga") }[k]]
                    })
                    BackgroundItem {
                        id: kindButton
                        readonly property bool current: page.kind === modelData[0]
                        width: kindSwitch.width / page.kinds.length
                        height: Theme.itemSizeSmall
                        onClicked: page.setKind(modelData[0])
                        // Selected: filled in its colour (yellow movies, blue series, as on the actor page),
                        // bold white text. The other: no colour at all, grey text.
                        readonly property color kindColor: modelData[0] === "movies" ? "#f5c518"
                                                         : modelData[0] === "music" ? "#e8743b"
                                                         : modelData[0] === "books" ? "#4caf7d"
                                                         : modelData[0] === "comics" ? "#b072d8"
                                                         : modelData[0] === "manga" ? "#e8578a" : "#3d8bfd"
                        Rectangle {
                            anchors.fill: parent
                            visible: kindButton.current
                            color: Theme.rgba(kindButton.kindColor, 0.3)
                        }
                        Label {
                            anchors.centerIn: parent
                            text: modelData[1]
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: kindButton.current
                            color: kindButton.current ? Theme.primaryColor
                                 : kindButton.highlighted ? Theme.highlightColor : Theme.rgba(Theme.secondaryColor, 0.6)
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(3, Math.round(Theme.paddingSmall * 0.75))
                            visible: kindButton.current
                            color: kindButton.kindColor
                        }
                    }
                }
            }

            SearchField {
                id: searchField
                width: parent.width
                visible: page.discoverOn
                placeholderText: page.manga ? qsTr("Search manga") : page.comics ? qsTr("Search comics") : page.books ? qsTr("Search books") : page.music ? qsTr("Search artists")
                                 : page.movies ? qsTr("Search movies") : qsTr("Search series")
                inputMethodHints: Qt.ImhNoAutoUppercase
                onTextChanged: { page.searchText = text; debounce.restart() }
                EnterKey.iconSource: "image://theme/icon-m-search"
                EnterKey.onClicked: {
                    Qt.inputMethod.commit()
                    debounce.stop()
                    page.search()
                    focus = false
                }
                Timer {
                    id: debounce
                    interval: 700
                    onTriggered: page.search()
                }
            }

            // Search results: a grid of posters
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.discoverOn && page.searchOn && !page.searching
                         && (!page.service.id || page.searchError.length > 0 || (page.results.length === 0 && page.searchedFor === page.kind + "|" + page.service.id + "|" + page.searchText.trim()))
                text: !page.service.id ? (page.manga ? qsTr("Add a Tankarr service to search manga")
                                          : page.comics ? qsTr("Add a Mylar3 service to search comics")
                                          : page.books ? qsTr("Add a Chaptarr service to search books")
                                          : page.music ? qsTr("Add a Lidarr service to search artists")
                                          : page.movies ? qsTr("Add a Radarr service to search movies")
                                                        : qsTr("Add a Sonarr service to search series"))
                      : page.searchError ? page.searchError : qsTr("Nothing found")
                wrapMode: Text.Wrap
                color: page.searchError ? Theme.errorColor : Theme.secondaryHighlightColor
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Medium
                running: page.discoverOn && page.searching
                visible: running
            }
            Grid {
                id: resultGrid
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.discoverOn && page.searchOn
                readonly property int cols: page.isPortrait ? 3 : 5
                readonly property real cellWidth: Math.floor((width - (cols - 1) * spacing) / cols)
                readonly property int titleLine: Math.ceil(Theme.fontSizeExtraSmall * 1.3)
                columns: cols
                spacing: Theme.paddingMedium
                Repeater {
                    model: page.searchOn ? page.results : []
                    BackgroundItem {
                        id: cell
                        width: resultGrid.cellWidth
                        height: poster.height + 2 * resultGrid.titleLine + Theme.paddingMedium
                        onClicked: page.open(modelData)
                        PosterImage {
                            id: poster
                            width: parent.width
                            height: Math.round(width * (page.music ? 1 : 1.5))
                            source: modelData.poster || ""
                            Rectangle {
                                visible: !!modelData.inLibrary
                                x: Theme.paddingSmall
                                y: Theme.paddingSmall
                                width: Math.min(libText.implicitWidth + 2 * Theme.paddingSmall, parent.width - 2 * Theme.paddingSmall)
                                height: libText.implicitHeight + Theme.paddingSmall
                                radius: height / 2
                                color: Theme.rgba(Theme.highlightBackgroundColor, 0.9)
                                Label {
                                    id: libText
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - 2 * Theme.paddingSmall)
                                    text: modelData.badge || qsTr("In library")      // books: "Author in library"
                                    truncationMode: TruncationMode.Fade
                                    font.pixelSize: Theme.fontSizeTiny
                                    color: "white"
                                }
                            }
                        }
                        Label {
                            anchors { left: poster.left; right: poster.right; top: poster.bottom; topMargin: Theme.paddingSmall }
                            text: modelData.title + (modelData.year ? " (" + modelData.year + ")" : "")
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            lineHeight: resultGrid.titleLine
                            lineHeightMode: Text.FixedHeight
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: cell.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                }
            }

            // What the tab's own server imported lately (rebuilt when the tab or server changes); hidden when empty
            Repeater {
                id: recentRepeater
                model: page.discoverOn && page.service.id ? [page.kind + "|" + page.service.id] : []
                DiscoverRow {
                    visible: !page.searchOn && (items.length > 0 || loading)
                    title: qsTr("Recently downloaded")
                    kind: page.kind
                    list: "recent"
                    library: []
                    posterWidth: page.posterWidth
                    ratio: page.music ? 1 : 1.5
                    source: function(p, lib, cb) {
                        if (p > 1) return cb(true, [], false, "")
                        if (page.comics) Comics.recentItems(Api, page.service, Api.webUrl(page.service), cb)
                        else if (page.manga) Manga.recentItems(Api, page.service, cb)
                        else Discover.recentItems(Api, page.service, cb)
                    }
                    mark: function(items) { return items }
                    onPicked: page.open(item)
                }
            }

            Repeater {
                id: rows
                model: page.discoverOn && !page.music && !page.books && !page.comics && !page.manga ? Discover.ROWS : []
                DiscoverRow {
                    visible: !page.searchOn
                    title: Discover.listLabels()[modelData]
                    kind: page.kind
                    list: modelData
                    library: page.library
                    posterWidth: page.posterWidth
                    onPicked: page.open(item)
                }
            }

            // Music: the genres (one row each), then the rows
            ValueButton {
                visible: page.music && !page.searchOn
                label: qsTr("Genres")
                value: page.genres.length ? page.genres.map(Music.genreLabel).join(", ") : qsTr("none")
                onClicked: page.pickGenres()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.music && !page.searchOn && !page.service.id
                text: qsTr("Add a Lidarr service for pictures and to add artists.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
            }
            Repeater {
                id: musicRepeater
                model: page.musicRows
                DiscoverRow {
                    visible: !page.searchOn
                    title: Music.rowLabel(modelData)
                    kind: "music"
                    list: modelData
                    library: page.library
                    posterWidth: page.posterWidth
                    ratio: 1
                    needsLibrary: modelData === "similar"
                    emptyText: modelData === "similar" && !library.length
                               ? qsTr("Add artists to your Lidarr to see similar ones here.")
                               : qsTr("ListenBrainz has nothing for this list right now.")
                    source: function(p, lib, cb) { Music.items(Api, modelData, p, lib, cb) }
                    mark: Music.markOwned
                    art: function(x, cb) {
                        if (!page.service.id) return cb("")
                        var rowLife = life                  // this row (rebuilt when the rows change)
                        Music.lookup(Api, page.service, x, function(ok, v) {
                            if (!rowLife.dead) cb(ok && v ? v.poster : "")
                        })
                    }
                    onPicked: page.open(item)
                }
            }

            // Books: the genres (one row each), then the rows
            ValueButton {
                visible: page.books && !page.searchOn
                label: qsTr("Genres")
                value: page.bookGenres.length ? page.bookGenres.map(Books.genreLabel).join(", ") : qsTr("none")
                onClicked: page.pickBookGenres()
            }
            Repeater {
                id: bookRepeater
                model: page.bookRows
                DiscoverRow {
                    visible: !page.searchOn
                    title: Books.rowLabel(modelData)
                    kind: "books"
                    list: modelData
                    library: page.library
                    posterWidth: page.posterWidth
                    emptyText: qsTr("Open Library has nothing for this list right now.")
                    source: function(p, lib, cb) { Books.items(Api, modelData, p, lib, cb) }
                    mark: Books.markOwned
                    onPicked: page.open(item)
                }
            }

            // Comics: the publishers (one row each), then ComicVine's rows; covers from ComicVine
            ValueButton {
                visible: page.comics && !page.searchOn
                label: qsTr("Publishers")
                value: page.comicPublishers.length ? page.comicPublishers.map(Comics.publisherLabel).join(", ") : qsTr("none")
                onClicked: page.pickPublishers()
            }
            Repeater {
                id: comicRepeater
                model: page.comicRows
                DiscoverRow {
                    visible: !page.searchOn
                    title: Comics.rowLabel(modelData)
                    kind: "comics"
                    list: modelData
                    library: page.library
                    posterWidth: page.posterWidth
                    emptyText: qsTr("ComicVine has nothing for this list right now.")
                    source: function(p, lib, cb) { Comics.items(Api, modelData, p, lib, cb) }
                    mark: Comics.markOwned
                    onPicked: page.open(item)
                }
            }

            // Manga: the genres (one row each), then AniList's rows; covers from AniList
            ValueButton {
                visible: page.manga && !page.searchOn
                label: qsTr("Genres")
                value: page.mangaGenres.length ? page.mangaGenres.map(Manga.genreLabel).join(", ") : qsTr("none")
                onClicked: page.pickMangaGenres()
            }
            Repeater {
                id: mangaRepeater
                model: page.mangaRows
                DiscoverRow {
                    visible: !page.searchOn
                    title: Manga.rowLabel(modelData)
                    kind: "manga"
                    list: modelData
                    library: page.library
                    posterWidth: page.posterWidth
                    emptyText: qsTr("AniList has nothing for this list right now.")
                    source: function(p, lib, cb) { Manga.items(Api, modelData, p, lib, cb) }
                    mark: Manga.markOwned
                    onPicked: page.open(item)
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !page.discoverOn
                text: qsTr("Discover is off. Turn on \"Discover online (TMDB)\", \"Discover music online (ListenBrainz)\", "
                           + "\"Discover books online (Open Library)\", \"Discover comics online (ComicVine)\" or "
                           + "\"Discover manga online (AniList)\" in Settings; it shows what you can add to your Radarr, "
                           + "Sonarr, Lidarr, Chaptarr, Mylar3 or Tankarr.")
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
            }
        }

        VerticalScrollDecorator { }
    }
}
