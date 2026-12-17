import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Books.js" as Books
import "../../js/Format.js" as Format
import "../../components"

// Discover → Books: one book. Cover, author, year and, from Open Library (opt-in), its description and subjects.
// Below: per Chaptarr a button for each kind it keeps ("Add as ebook", "Add as audiobook"); a kind without a root
// folder for it has no button, and without a Chaptarr there are none. Chaptarr finds the book by ISBN (from Open
// Library) or by title and author; a kind it already has shows that instead, and opens the author.
// seed: a row item ({olid, title, author, year, poster}) or a search result (also arrBook, from searchServiceId).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var seed
    property string searchServiceId: ""
    property var info: ({ description: "", subjects: [], published: "", isbns: [], authors: [] })
    property bool infoLoading: false
    // Re-read when services change
    readonly property var chaptarrs: Services.services.filter(function(s) { return Arr.isChaptarr(s) })
    // service id -> {loading, error, options, book, folders: {ebook, audiobook}}
    property var chaptarrStates: ({})
    property var life: ({ dead: false })
    Component.onDestruction: life.dead = true

    function setState(sid, patch) {
        var all = {}
        for (var k in chaptarrStates) all[k] = chaptarrStates[k]
        var cur = all[sid] || {}, next = {}
        for (var a in cur) next[a] = cur[a]
        for (var p in patch) next[p] = patch[p]
        all[sid] = next
        chaptarrStates = all
    }

    function author() { return seed.author || (info.authors && info.authors[0]) || "" }

    // One Chaptarr: its root folders and profiles, and the book as it knows it
    function resolve(svc) {
        var l = life, sid = svc.id
        setState(sid, { loading: true, error: "" })
        Arr.addOptions(Api, svc, function(ok, o, err) {
            if (l.dead) return
            if (!ok) return setState(sid, { loading: false, error: err })
            setState(sid, { options: o, folders: Books.kindsOf(o.folders) })
            if (seed.arrBook && sid === searchServiceId) return setState(sid, { loading: false, book: seed.arrBook })
            Books.chaptarrBook(Api, svc, info.isbns, seed.title, author(), function(ok2, b, err2) {
                if (l.dead) return
                setState(sid, { loading: false, book: ok2 ? b : null, error: ok2 ? "" : err2 })
            })
        })
    }
    function resolveAll() { chaptarrs.forEach(resolve) }

    function load() {
        if (!seed.olid) return resolveAll()
        var l = life
        infoLoading = true
        Books.details(Api, seed.olid, function(ok, d, err) {
            if (l.dead) return
            infoLoading = false
            info = d
            if (!ok) app.notify(err)
            resolveAll()
        })
    }

    // The library author of a Chaptarr for "open": the author Chaptarr's own lookup gave (by Goodreads id or
    // name, Arr.markKnownAuthors), else by the name Open Library gives
    function libraryAuthor(svc) {
        var st = chaptarrStates[svc.id] || {}
        var lib = app.store.library(svc.id).items || []
        var known = Arr.markKnownAuthors([(st.book && st.book.author) || { authorName: author() }], lib)[0]
        if (known && known.id > 0) return known
        // Open Library's spelling, only when exactly one library author has it
        var n = Books.norm(author())
        var same = lib.filter(function(a) { return Books.norm(a.authorName || a.title) === n })
        return same.length === 1 ? same[0] : null
    }

    // Not in the loaded library yet (just added, or not loaded): load it, then open (openWhenLoaded)
    property string openWhenLoaded: ""
    function openAuthor(svc) {
        var a = libraryAuthor(svc)
        if (a) { openWhenLoaded = ""; return pageStack.push(Qt.resolvedUrl("AuthorDetailPage.qml"), { service: svc, item: a }) }
        openWhenLoaded = svc.id
        app.store.loadLibrary(svc, 0)
    }
    Connections {
        target: app.store
        onChanged: {
            if (sid !== page.openWhenLoaded || what !== "library" || pageStack.currentPage !== page) return
            var svc = Services.get(sid)
            page.openWhenLoaded = ""
            if (!svc.id) return
            if (page.libraryAuthor(svc)) page.openAuthor(svc)
            else app.notify(qsTr("%1 isn't in %2's library yet").arg(page.author()).arg(svc.name))
        }
    }

    function askAdd(svc, kind) {
        var st = chaptarrStates[svc.id]
        if (!st || !st.book || !st.options) return
        var d = pageStack.push(Qt.resolvedUrl("AuthorOptionsDialog.qml"),
                               { service: svc, item: { title: st.book.title }, options: st.options, fixedKind: kind })
        d.accepted.connect(function() { page.add(svc, kind, d.bookOptions()) })
    }

    // The page owns the request (the dialog is gone by then)
    function add(svc, kind, o) {
        var st = chaptarrStates[svc.id], l = life
        Books.addBook(Api, svc, Books.bookPayload(st.book, kind, o), function(ok, status, d, err) {
            if (!ok) return app.notify(err)
            app.notify(d.queued ? d.message : (kind === "ebook" ? qsTr("Added %1 as an ebook").arg(seed.title)
                                                                : qsTr("Added %1 as an audiobook").arg(seed.title)))
            app.store.touched(svc)
            app.store.loadLibrary(svc, 0)            // the author may be new
            if (l.dead) return
            if (d.queued) {                          // Chaptarr adds it later: no second add meanwhile
                var q = {}
                for (var k in (page.chaptarrStates[svc.id].queued || {})) q[k] = page.chaptarrStates[svc.id].queued[k]
                q[kind] = true
                return page.setState(svc.id, { queued: q })
            }
            var b = Arr.copy(page.chaptarrStates[svc.id].book)
            var key = kind === "ebook" ? "localEbookBooks" : "localAudiobookBooks"
            b[key] = (b[key] || []).concat([{ id: d.id, monitored: true, hasFiles: false, mediaType: kind }])
            page.setState(svc.id, { book: b })
        })
    }

    function buttonText(svc, kind) {
        var st = chaptarrStates[svc.id] || {}
        if (st.queued && st.queued[kind]) return kind === "ebook" ? qsTr("Ebook queued for import") : qsTr("Audiobook queued for import")
        var s = Books.kindState(st.book, kind)
        if (s === "files") return kind === "ebook" ? qsTr("Ebook downloaded: open author") : qsTr("Audiobook downloaded: open author")
        if (s === "wanted") return kind === "ebook" ? qsTr("Ebook wanted: open author") : qsTr("Audiobook wanted: open author")
        return kind === "ebook" ? qsTr("Add as ebook") : qsTr("Add as audiobook")
    }

    function pressed(svc, kind) {
        var st = chaptarrStates[svc.id] || {}
        if (st.queued && st.queued[kind]) return app.notify(qsTr("Chaptarr adds it when it can"))
        if (Books.kindState(st.book, kind)) openAuthor(svc)
        else askAdd(svc, kind)
    }

    Component.onCompleted: {
        chaptarrs.forEach(function(s) { app.store.loadLibrary(s, 300000) })
        load()
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            visible: !!page.seed.olid
            MenuItem {
                text: qsTr("Open Library page")
                onClicked: Qt.openUrlExternally("https://openlibrary.org/works/" + page.seed.olid)
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.seed.title || ""
                description: page.author()
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                PosterImage {
                    id: poster
                    width: Math.round(parent.width / 3)
                    height: Math.round(width * 1.5)
                    source: page.seed.olid ? String(page.seed.poster || "").replace("-M.jpg", "-L.jpg") : (page.seed.poster || "")
                }

                Column {
                    width: parent.width - poster.width - parent.spacing
                    spacing: Theme.paddingSmall
                    InfoLabel { label: qsTr("Author"); value: page.author() }
                    InfoLabel { label: qsTr("First published"); value: page.info.published || (page.seed.year ? "" + page.seed.year : "") }
                    InfoLabel { label: qsTr("Subjects"); value: (page.info.subjects || []).slice(0, 4).join(", ") }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.info.description || (page.seed.arrBook && page.seed.arrBook.overview) || ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.infoLoading
                visible: running
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.chaptarrs.length === 0
                text: qsTr("Add a Chaptarr service to add books.")
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
            }

            // Per Chaptarr: a button for each kind it keeps
            Repeater {
                model: page.chaptarrs
                Column {
                    id: block
                    width: column.width
                    spacing: Theme.paddingSmall
                    readonly property var svc: modelData
                    readonly property var st: page.chaptarrStates[modelData.id] || ({ loading: true })
                    readonly property var kinds: ["ebook", "audiobook"].filter(function(k) {
                        return !!(block.st.folders && block.st.folders[k])
                    })

                    SectionHeader { text: block.svc.name }
                    BusyIndicator {
                        anchors.horizontalCenter: parent.horizontalCenter
                        size: BusyIndicatorSize.Small
                        running: !!block.st.loading
                        visible: running
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        visible: !block.st.loading && (!!block.st.error || (block.st.folders && block.kinds.length === 0))
                        text: block.st.error ? block.st.error : qsTr("No root folder for books in %1").arg(block.svc.name)
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.errorColor
                    }
                    Repeater {
                        model: block.st.loading || !block.st.book ? [] : block.kinds
                        Button {
                            anchors.horizontalCenter: parent.horizontalCenter
                            preferredWidth: Theme.buttonWidthLarge
                            text: page.buttonText(block.svc, modelData)
                            onClicked: page.pressed(block.svc, modelData)
                        }
                    }
                }
            }
        }

        VerticalScrollDecorator { }
    }
}
