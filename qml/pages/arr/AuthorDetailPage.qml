import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Chaptarr: one author (facts, overview) and their books, newest first. Each book is an ebook or an audiobook;
// a row's menu monitors, searches or opens the interactive search. Authors can have hundreds of books
// (editions, translations): the filter shows one kind, the monitored or the missing ones.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var item              // author; refreshed from the server on open
    property var books: []
    property bool booksLoading: true
    property string booksError: ""
    property string filter: "all"  // all | ebook | audiobook | monitored | missing
    property bool overviewOpen: false
    property int generation: 0
    readonly property var st: Arr.stats(item)
    readonly property bool both: Arr.authorKinds(item).length > 1
    readonly property var shown: books.filter(function(b) {
        switch (filter) {
        case "ebook": case "audiobook": return b.mediaType === filter
        case "monitored": return !!b.monitored
        case "missing": return Arr.bookState(b) === "missing"
        }
        return true
    })
    readonly property var filterKeys: ["all", "ebook", "audiobook", "monitored", "missing"]
    readonly property var filterLabels: ({ all: qsTr("All books"), ebook: qsTr("Ebooks"), audiobook: qsTr("Audiobooks"),
                                           monitored: qsTr("Monitored"), missing: qsTr("Missing") })
    readonly property var stateLabels: ({ downloaded: qsTr("Downloaded"), missing: qsTr("Missing"),
                                          unmonitored: qsTr("Unmonitored"), unaired: qsTr("Not out yet") })

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        booksLoading = true
        Arr.loadItem(Api, service, item.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok) setItem(d)
            else app.notify(err)
        })
        Arr.loadBooks(Api, service, item.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            booksLoading = false
            booksError = ok ? "" : err
            if (ok) books = d
        })
    }

    function setItem(d) {
        item = d
        app.store.putItem(service.id, d)
    }

    // PUT returns the updated author.
    function updated(gen) {
        var svcId = service.id
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svcId, d)
        }
    }

    function toggleMonitored() {
        Arr.setMonitored(Api, service, item, !item.monitored, updated(generation))
    }

    function setBookMonitored(bookId, monitored) {
        var gen = generation
        Arr.setBooksMonitored(Api, service, [bookId], monitored, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (!alive(gen)) return
            books = books.map(function(b) {
                if (b.id !== bookId) return b
                var c = Arr.copy(b)
                c.monitored = monitored
                return c
            })
            Arr.loadItem(Api, service, item.id, function(ok2, st2, d2) {     // the counts follow what is monitored
                if (ok2 && alive(gen)) setItem(d2)
            })
        })
    }

    function interactive(b) {
        pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), {
            service: service, query: { bookId: b.id }, media: null,
            title: item.title + " – " + b.title + (b.mediaType ? " (" + Arr.mediaTypeLabel(b.mediaType) + ")" : "")
        })
    }

    function askDelete() {
        var kinds = Arr.authorKinds(item)
        var d = pageStack.push(Qt.resolvedUrl("DeleteMediaDialog.qml"), { title: item.title, kinds: kinds })
        d.accepted.connect(function() { page.remove(d.deleteFiles, d.exclude, kinds.length > 1 ? d.kind : "both") })
    }

    // kind "ebook" / "audiobook": only that kind goes, the author stays with the other one
    function remove(deleteFiles, exclude, kind) {
        var id = item.id, title = item.title, svc = service, gen = generation
        Arr.deleteItem(Api, service, id, deleteFiles, exclude, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.store.touched(svc)
            if (kind === "ebook" || kind === "audiobook") {
                app.notify(kind === "ebook" ? qsTr("Deleted the ebooks of %1").arg(title) : qsTr("Deleted the audiobooks of %1").arg(title))
                if (alive(gen)) { page.filter = "all"; load(); return }
                // The page is gone: the library still needs the author as it is now
                Arr.loadItem(Api, svc, id, function(ok2, st2, d2) { if (ok2) app.store.putItem(svc.id, d2) })
                return
            }
            app.notify(qsTr("Deleted %1").arg(title))
            app.store.removeItem(svc.id, id)
            if (typeof page !== "undefined" && page && pageStack.currentPage === page) pageStack.pop()
        }, kind)
    }

    // Edit profiles and monitoring per kind: options first, then the dialog; the page saves.
    property bool optionsLoading: false
    function askEdit() {
        if (optionsLoading) return
        optionsLoading = true
        Arr.addOptions(Api, service, function(ok, o, err) {
            if (typeof page === "undefined" || !page) return
            page.optionsLoading = false
            if (!ok) return app.notify(err)
            var d = pageStack.push(Qt.resolvedUrl("AuthorEditDialog.qml"), { service: page.service, author: page.item, options: o })
            d.accepted.connect(function() { page.save(d.item()) })
        })
    }

    function save(a) {
        var gen = generation, svc = service
        Arr.saveItem(Api, service, a, false, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Saved"))
            app.store.touched(svc)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svc.id, d)
        })
    }

    // Which kinds the author is kept as: "Ebooks · Audiobooks"
    function kindsText() {
        return Arr.authorKinds(item).map(function(k) { return k === "ebook" ? qsTr("Ebooks") : qsTr("Audiobooks") }).join(" · ")
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.shown

        PullDownMenu {
            MenuItem {
                text: qsTr("Delete…")
                onClicked: page.askDelete()
            }
            MenuItem {
                text: qsTr("Edit…")
                onClicked: page.askEdit()
            }
            MenuItem {
                // Turns every kind the author is kept as on or off; one kind at a time: Edit…
                text: page.item.monitored ? (page.both ? qsTr("Unmonitor ebooks and audiobooks") : qsTr("Unmonitor author"))
                                          : (page.both ? qsTr("Monitor ebooks and audiobooks") : qsTr("Monitor author"))
                onClicked: page.toggleMonitored()
            }
            MenuItem {
                text: qsTr("Refresh and scan")
                onClicked: Arr.refreshItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Refresh started")))
            }
            MenuItem {
                text: qsTr("Search monitored books")
                onClicked: Arr.searchItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Search started")))
            }
        }

        header: Column {
            width: view.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.item.title
                description: page.item.monitored ? page.kindsText() : qsTr("Unmonitored")
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                PosterImage {
                    id: poster
                    width: Math.round(parent.width / 3)
                    height: Math.round(width * 1.5)
                    source: Arr.poster(Api, page.service, page.item, false)
                }

                Column {
                    width: parent.width - poster.width - parent.spacing
                    spacing: Theme.paddingSmall

                    InfoLabel { label: qsTr("Status"); value: page.item.status === "ended" ? qsTr("Ended")
                                                              : page.item.status === "continuing" ? qsTr("Active") : "" }
                    InfoLabel { label: qsTr("Genres"); value: (page.item.genres || []).slice(0, 3).join(", ") }
                    InfoLabel {
                        label: qsTr("Books")
                        value: qsTr("%1 of %2 (%3 total)").arg(page.st.have).arg(page.st.want).arg(page.st.total)
                        valueColor: page.item.monitored && page.st.have < page.st.want ? Theme.errorColor : Theme.highlightColor
                    }
                    InfoLabel { label: qsTr("On disk"); value: page.st.size ? Format.bytes(page.st.size) : "" }
                    InfoLabel {
                        label: qsTr("Next book")
                        value: page.item.nextBook && page.item.nextBook.releaseDate
                               ? page.item.nextBook.title + " · " + Format.relativeDate(Arr.nextDate(page.service, page.item)) : ""
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.item.overview || ""
                wrapMode: Text.Wrap
                maximumLineCount: page.overviewOpen ? 1000 : 4
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                MouseArea {
                    anchors.fill: parent
                    onClicked: page.overviewOpen = !page.overviewOpen
                }
            }

            ChoiceButton {
                width: parent.width
                label: page.booksLoading ? qsTr("Books") : qsTr("Books: %1 of %2").arg(page.shown.length).arg(page.books.length)
                keys: page.filterKeys
                labels: page.filterLabels
                value: page.filter
                onPicked: page.filter = key
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !page.booksLoading && page.shown.length === 0
                text: page.booksError || (page.books.length ? qsTr("No books here") : qsTr("No books"))
                wrapMode: Text.Wrap
                color: page.booksError ? Theme.errorColor : Theme.secondaryHighlightColor
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.booksLoading
                visible: running
            }
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeLarge
            readonly property string bookState: Arr.bookState(modelData)   // not "state": Item has one
            opacity: modelData.monitored ? 1 : 0.6

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: modelData.monitored ? qsTr("Unmonitor book") : qsTr("Monitor book")
                        onClicked: page.setBookMonitored(modelData.id, !modelData.monitored)
                    }
                    MenuItem {
                        text: qsTr("Search book")
                        onClicked: Arr.searchBooks(Api, page.service, [modelData.id],
                                                   app.reportFor(page.service, qsTr("Search started")))
                    }
                    MenuItem {
                        text: qsTr("Interactive search")
                        onClicked: page.interactive(modelData)
                    }
                }
            }

            PosterImage {
                id: cover
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: row.contentHeight - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: Arr.poster(Api, page.service, modelData, true, "cover")
            }

            Column {
                anchors {
                    left: cover.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.title
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Arr.bookLine(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    text: page.stateLabels[row.bookState] || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.bookState === "missing" ? Theme.errorColor
                           : (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                }
            }

            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }
}
