import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format

// Manual import of a download the *arr couldn't import by itself (from the queue; Arr.canManualImport): its files
// with what the *arr matched them to and why it didn't import them. A tap selects a file (or, without a match, asks
// what it is: series → season → episodes; the movie; artist → album → track; author → book, whose edition of the
// file's kind is taken); the row's menu changes the match. Pull-down: import the selected files (the ManualImport
// command, "auto": moved or copied as the *arr is set up to).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string downloadId
    property string title
    property var items: []
    property var selected: ({})          // index -> true
    property bool loading: true
    property string loadError: ""
    property bool importing: false
    readonly property bool sonarr: Arr.isSonarr(service)
    readonly property bool lidarr: Arr.isLidarr(service)
    readonly property bool chaptarr: Arr.isChaptarr(service)
    readonly property string chooseText: sonarr ? qsTr("Choose series and episodes…") : lidarr ? qsTr("Choose album and track…")
                                         : chaptarr ? qsTr("Choose book…") : qsTr("Choose movie…")
    readonly property string unmatchedText: sonarr ? qsTr("Not matched: tap to choose the series and episodes")
                                            : lidarr ? qsTr("Not matched: tap to choose the album and track")
                                            : chaptarr ? qsTr("Not matched: tap to choose the book")
                                            : qsTr("Not matched: tap to choose the movie")
    readonly property var chosen: items.filter(function(it, i) { return page.selected[i] && Arr.importMatched(page.service, it) })

    function permanent(it) { return (it.rejections || []).some(function(r) { return r.type === "permanent" }) }

    function load() {
        loading = true
        Arr.manualImportList(Api, service, downloadId, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page) return
            loading = false
            loadError = ok ? "" : err
            var list = ok && Array.isArray(d) ? d : []
            var sel = {}
            list.forEach(function(it, i) { if (Arr.importMatched(page.service, it) && !page.permanent(it)) sel[i] = true })
            items = list
            selected = sel
        })
    }
    Component.onCompleted: {
        load()
        app.store.loadLibrary(service, 300000)          // to pick a series or movie from
    }

    function toggle(i) {
        if (!Arr.importMatched(service, items[i])) return choose(i)
        var c = {}
        for (var k in selected) c[k] = selected[k]
        if (c[i]) delete c[i]; else c[i] = true
        selected = c
    }
    function setMatch(i, patch) {
        var list = items.slice(0), it = {}
        for (var k in list[i]) it[k] = list[i][k]
        for (var p in patch) it[p] = patch[p]
        list[i] = it
        items = list
        var c = {}
        for (var s in selected) c[s] = selected[s]
        c[i] = true
        selected = c
    }

    // A picker closes itself after `picked`: the next one opens once it is gone (else its pop would close that too)
    property var _next: null
    function after(picker, fn) { _next = { picker: picker, fn: fn }; nextTimer.restart() }
    Timer {
        id: nextTimer
        interval: 50
        repeat: true
        onTriggered: {
            if (!page._next) return stop()
            if (pageStack.busy || pageStack.currentPage === page._next.picker) return
            var f = page._next.fn
            page._next = null
            stop()
            f()
        }
    }

    function libraryOptions() {
        var items = app.store.library(service.id).items.slice(0)
        items.sort(function(a, b) { return String(a.sortTitle || a.title).localeCompare(String(b.sortTitle || b.title)) })
        var keys = [], labels = {}
        items.forEach(function(x) {
            keys.push(String(x.id))
            labels[String(x.id)] = x.title + (x.year ? " (" + x.year + ")" : "")
        })
        return { keys: keys, labels: labels, byId: function(id) { return items.filter(function(x) { return String(x.id) === id })[0] } }
    }

    function choose(i) {
        var o = libraryOptions()
        if (!o.keys.length) return app.notify(qsTr("The library isn't loaded yet; try again in a moment"))
        var it = items[i]
        var now = sonarr ? it.series : lidarr ? it.artist : chaptarr ? it.author : it.movie
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: sonarr ? qsTr("Which series?") : lidarr ? qsTr("Which artist?")
                                        : chaptarr ? qsTr("Which author?") : qsTr("Which movie?"),
                                 keys: o.keys, labels: o.labels, current: now && now.id ? String(now.id) : "" })
        p.picked.connect(function(key) {
            var item = o.byId(key)
            if (!item) return
            if (page.sonarr) page.after(p, function() { page.chooseSeason(i, item) })
            else if (page.lidarr) page.after(p, function() { page.chooseAlbum(i, item) })
            else if (page.chaptarr) page.after(p, function() { page.chooseBook(i, item) })
            else page.setMatch(i, { movie: item })
        })
        return p
    }

    // Lidarr: the artist's album, then the track on the release the file goes to (Arr.importRelease)
    function chooseAlbum(i, artist) {
        Arr.loadAlbums(Api, service, artist.id, function(ok, st, albums, err) {
            if (typeof page === "undefined" || !page) return
            if (!ok) return app.notify(err)
            if (!Array.isArray(albums) || !albums.length) return app.notify(qsTr("%1 has no albums").arg(artist.title))
            var keys = [], labels = {}
            albums.forEach(function(a) {
                keys.push(String(a.id))
                labels[String(a.id)] = a.title + (a.releaseDate ? " (" + String(a.releaseDate).substring(0, 4) + ")" : "")
            })
            var it = page.items[i]
            var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                                   { title: artist.title, keys: keys, labels: labels,
                                     current: it.album && it.album.id ? String(it.album.id) : "" })
            p.picked.connect(function(key) {
                var album = albums.filter(function(a) { return String(a.id) === key })[0]
                if (album) page.after(p, function() { page.chooseTrack(i, artist, album) })
            })
        })
    }

    function chooseTrack(i, artist, album) {
        var it = items[i], release = Arr.importRelease(album, it)
        if (!release) return app.notify(qsTr("%1 has no release to import to").arg(album.title))
        Arr.loadReleaseTracks(Api, service, release, function(ok, st, tracks, err) {
            if (typeof page === "undefined" || !page) return
            if (!ok) return app.notify(err)
            if (!tracks.length) return app.notify(qsTr("%1 has no tracks").arg(album.title))
            var keys = [], labels = {}
            tracks.forEach(function(t) {
                keys.push(String(t.id))
                labels[String(t.id)] = (t.mediumNumber > 1 ? t.mediumNumber + "-" : "") + (t.trackNumber || t.absoluteTrackNumber || "")
                                       + ". " + (t.title || "")
            })
            var cur = it.album && it.album.id === album.id && it.tracks && it.tracks.length ? String(it.tracks[0].id) : ""
            var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                                   { title: album.title, keys: keys, labels: labels, current: cur })
            p.picked.connect(function(key) {
                var track = tracks.filter(function(t) { return String(t.id) === key })[0]
                // The release chosen here stays: Lidarr may not switch it to another one while importing
                if (track) page.setMatch(i, { artist: artist, album: album, albumReleaseId: release, tracks: [track],
                                              disableReleaseSwitching: true })
            })
        })
    }

    // Chaptarr: the author's book of the file's kind (ebook or audiobook); its edition of that kind goes with it
    function chooseBook(i, author) {
        var kind = Arr.fileKind(items[i])
        Arr.loadBooks(Api, service, author.id, function(ok, st, books, err) {
            if (typeof page === "undefined" || !page) return
            if (!ok) return app.notify(err)
            var fit = books.filter(function(b) { return !kind || !b.mediaType || b.mediaType === kind })
            if (!fit.length) return app.notify(qsTr("%1 has no books of this kind").arg(author.title))
            var keys = [], labels = {}
            fit.forEach(function(b) {
                keys.push(String(b.id))
                labels[String(b.id)] = b.title + (b.releaseDate ? " (" + String(b.releaseDate).substring(0, 4) + ")" : "")
            })
            var it = page.items[i]
            var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                                   { title: author.title, keys: keys, labels: labels,
                                     current: it.book && it.book.id ? String(it.book.id) : "" })
            p.picked.connect(function(key) {
                var book = fit.filter(function(b) { return String(b.id) === key })[0]
                if (!book) return
                Arr.loadEditions(Api, page.service, book.id, function(ok2, st2, eds, err2) {
                    if (typeof page === "undefined" || !page) return
                    if (!ok2) return app.notify(err2)
                    var e = Arr.importEdition(eds, kind || book.mediaType || "")
                    if (!e) return app.notify(qsTr("%1 has no edition of this kind").arg(book.title))
                    page.setMatch(i, { author: author, book: book, editionId: e.id, edition: e, disableReleaseSwitching: true })
                })
            })
        })
    }

    function chooseSeason(i, series) {
        Arr.loadEpisodes(Api, service, series.id, function(ok, st, eps, err) {
            if (typeof page === "undefined" || !page) return
            if (!ok) return app.notify(err)
            var seasons = []
            ;(eps || []).forEach(function(e) { if (seasons.indexOf(e.seasonNumber) < 0) seasons.push(e.seasonNumber) })
            seasons.sort(function(a, b) { return a - b })
            var keys = seasons.map(function(n) { return String(n) }), labels = {}
            seasons.forEach(function(n) { labels[String(n)] = Arr.seasonLabel(n, page.service) })
            var it = page.items[i]
            var cur = it.series && it.series.id === series.id && it.seasonNumber !== undefined ? String(it.seasonNumber) : ""
            var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                                   { title: series.title, keys: keys, labels: labels, current: cur })
            p.picked.connect(function(key) {
                var season = Number(key)
                page.after(p, function() {
                    var inSeason = eps.filter(function(e) { return e.seasonNumber === season })
                    inSeason.sort(function(a, b) { return a.episodeNumber - b.episodeNumber })
                    var pre = {}
                    ;((it.series && it.series.id === series.id && it.episodes) || []).forEach(function(e) { pre[e.id] = true })
                    var d = pageStack.push(Qt.resolvedUrl("EpisodesDialog.qml"),
                                           { title: series.title + " · " + Arr.seasonLabel(season, page.service),
                                             episodes: inSeason, chosen: pre })
                    d.accepted.connect(function() {
                        page.setMatch(i, { series: series, seasonNumber: season,
                                           episodes: inSeason.filter(function(e) { return d.chosen[e.id] }) })
                    })
                })
            })
        })
    }

    function doImport() {
        var files = chosen
        if (!files.length) return
        importing = true
        var svc = service
        Arr.manualImport(Api, svc, files, function(ok, st, d, err) {
            if (typeof page !== "undefined" && page) page.importing = false
            if (!ok) return app.notify(err)
            app.reportFor(svc, files.length === 1 ? qsTr("Importing 1 file") : qsTr("Importing %1 files").arg(files.length))(true)
            if (typeof page !== "undefined" && page && pageStack.currentPage === page) pageStack.pop()
        })
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.items

        header: PageHeader { title: qsTr("Manual import"); description: page.title }

        PullDownMenu {
            busy: page.importing
            MenuItem {
                text: qsTr("Reload")
                onClicked: page.load()
            }
            MenuItem {
                text: page.chosen.length === 1 ? qsTr("Import 1 file") : qsTr("Import %1 files").arg(page.chosen.length)
                enabled: page.chosen.length > 0 && !page.importing
                onClicked: page.doImport()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.items.length === 0
            text: page.loadError ? qsTr("Couldn't look at the download") : qsTr("No files to import")
            hintText: page.loadError || qsTr("The download's folder has no files the server can import")
        }

        delegate: ListItem {
            id: row
            readonly property var it: modelData
            readonly property bool matched: Arr.importMatched(page.service, it)
            readonly property bool on: !!page.selected[index]
            contentHeight: col.height + 2 * Theme.paddingMedium
            onClicked: page.toggle(index)

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: page.chooseText
                        onClicked: page.choose(index)
                    }
                }
            }

            Icon {
                id: check
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                source: row.on ? "image://theme/icon-m-acknowledge" : "image://theme/icon-m-dismiss"
                opacity: row.on ? 1 : 0.3
            }
            Column {
                id: col
                anchors {
                    left: check.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                spacing: Theme.paddingSmall / 2
                Label {
                    width: parent.width
                    text: row.it.relativePath || row.it.name || row.it.path || ""
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: row.matched ? Arr.matchText(page.service, row.it) : page.unmatchedText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.matched ? Theme.secondaryHighlightColor : Theme.errorColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: [row.it.quality && row.it.quality.quality ? row.it.quality.quality.name : "",
                           row.it.size > 0 ? Format.bytes(row.it.size) : ""].filter(function(x) { return !!x }).join(" · ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: Arr.rejectionText(row.it)
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }
        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading
    }
}
