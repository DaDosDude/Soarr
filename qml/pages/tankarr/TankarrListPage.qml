import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Tankarr.js" as Tankarr
import "../../js/Format.js" as Format

// Tankarr's lists: wanted (per series what is missing; pull-down: search all wanted) and the queue (jobs running or
// waiting, and torrents). A wanted series opens its page. A torrent's menu: import it now (when finished; "the pages
// are English" when Tankarr couldn't tell their language), retry it (when it failed).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string view: "wanted"           // wanted | queue
    property var rows: []
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    function load() {
        var gen = ++generation
        loading = true
        if (view === "queue") {
            Tankarr.queue(Api, service, function(ok, st, d, err) {
                if (typeof page === "undefined" || !page || gen !== page.generation) return
                loading = false
                loadError = ok ? "" : err
                rows = ok ? d.torrents.map(function(t) { return { kind: "torrent", x: t } })
                                       .concat(d.jobs.map(function(j) { return { kind: "job", x: j } })) : []
            })
        } else {
            Tankarr.wanted(Api, service, function(ok, st, d, err) {
                if (typeof page === "undefined" || !page || gen !== page.generation) return
                loading = false
                loadError = ok ? "" : err
                rows = ok ? d.map(function(w) { return { kind: "wanted", x: w } }) : []
            })
        }
    }
    function setView(v) { view = v; rows = []; load() }
    Component.onCompleted: load()
    Timer {
        interval: 10000
        repeat: true
        running: page.view === "queue" && page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }

    function searchAll() {
        var svc = service
        Tankarr.searchWanted(Api, svc, function(ok, st, d, err) {
            app.notify(ok ? qsTr("Searching for all wanted") : err)
        })
    }

    property var busy: ({})                  // torrent id -> true while importing / retrying
    function torrentAction(t, retry, english) {
        var svc = service, id = t.id, b = {}
        for (var k in busy) b[k] = busy[k]
        b[id] = true; busy = b
        var done = function(ok, st, d, err) {
            // A big import outlasts the request; Tankarr goes on with it
            var still = !ok && !retry && st === 0 && /timed out/i.test(err || "")
            app.notify(still ? qsTr("Tankarr is still importing %1; it shows in the library when done").arg(t.title || "")
                       : ok ? (retry ? qsTr("Retrying %1") : qsTr("Imported %1")).arg(t.title || "") : err)
            if (ok) app.store.touched(svc)
            if (typeof page === "undefined" || !page) return
            var c = {}
            for (var x in page.busy) if (String(x) !== String(id)) c[x] = page.busy[x]
            page.busy = c
            page.load()
        }
        if (retry) Tankarr.retryTorrent(Api, svc, id, done)
        else Tankarr.importTorrent(Api, svc, id, !!english, done)
    }

    function title(r) {
        if (r.kind === "wanted") return r.x.manga.title || ""
        return r.x.title || r.x.name || r.x.release_title || r.x.manga_title || r.x.kind || r.x.type || qsTr("Job")
    }
    function line(r) {
        if (r.kind === "wanted") {
            var c = r.x.chapters
            var names = c.slice(0, 3).map(Tankarr.unitName).join(", ") + (c.length > 3 ? " …" : "")
            return (c.length === 1 ? qsTr("1 missing") : qsTr("%1 missing").arg(c.length)) + (names ? ": " + names : "")
        }
        // A torrent: Tankarr's status (not qBittorrent's "stalledUP" and the like), progress (0..1), size, the series,
        // Tankarr's message (why it failed, or what it is doing); a job: its status
        if (r.kind === "torrent" && busy[r.x.id]) return qsTr("Working…")
        var x = r.x, p = x.progress !== undefined && x.progress !== null ? Math.round(Number(x.progress) * (x.progress <= 1 ? 100 : 1)) + " %" : ""
        return [Tankarr.statusLabel(x.status || x.state), p, x.size_bytes > 0 ? Format.bytes(x.size_bytes) : "",
                x.manga_title && x.manga_title !== title(r) ? x.manga_title : "",
                /^(failed|import_failed|importing)$/.test(x.status || "") ? x.message || "" : ""]
               .filter(function(v) { return !!v }).join(" · ")
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.rows

        PullDownMenu {
            MenuItem { text: qsTr("Refresh"); onClicked: page.load() }
            MenuItem {
                text: qsTr("Search all wanted")
                visible: page.view === "wanted"
                enabled: page.rows.length > 0
                onClicked: page.searchAll()
            }
        }

        header: Column {
            width: list.width
            PageHeader { title: page.view === "queue" ? qsTr("Queue") : qsTr("Wanted"); description: page.service.name }
            ChoiceButton {
                width: parent.width
                label: qsTr("Show")
                keys: ["wanted", "queue"]
                labels: ({ wanted: qsTr("Wanted"), queue: qsTr("Queue") })
                value: page.view
                onPicked: page.setView(key)
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.rows.length === 0
            text: page.loadError ? qsTr("Can't load from Tankarr") : page.view === "queue" ? qsTr("Nothing in the queue") : qsTr("Nothing wanted")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var r: modelData
            contentHeight: Theme.itemSizeLarge
            readonly property bool canImport: row.r.kind === "torrent" && Tankarr.canImport(row.r.x) && !page.busy[row.r.x.id]
            readonly property bool canRetry: row.r.kind === "torrent" && Tankarr.canRetry(row.r.x) && !page.busy[row.r.x.id]
            menu: canImport || canRetry ? actions : null
            Component {
                id: actions
                ContextMenu {
                    MenuItem {
                        visible: row.canImport && !Tankarr.needsLanguage(row.r.x)
                        text: qsTr("Import now")
                        onClicked: page.torrentAction(row.r.x, false)
                    }
                    MenuItem {
                        visible: row.canImport && Tankarr.needsLanguage(row.r.x)
                        text: qsTr("Import, the pages are English")
                        onClicked: page.torrentAction(row.r.x, false, true)
                    }
                    MenuItem { visible: row.canRetry; text: qsTr("Retry"); onClicked: page.torrentAction(row.r.x, true) }
                }
            }
            onClicked: if (row.r.kind === "torrent" && (canImport || canRetry)) openMenu()
            else if (row.r.kind === "wanted")
                pageStack.push(Qt.resolvedUrl("TankarrSeriesPage.qml"), { service: page.service, seriesId: row.r.x.manga.id, info: row.r.x.manga })
            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                visible: row.r.kind === "wanted" || !!row.r.x.manga_cover_url
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: visible ? Math.round(height * 2 / 3) : 0
                source: row.r.kind === "wanted" ? (row.r.x.manga.cover_url || "") : (row.r.x.manga_cover_url || "")
            }
            Column {
                anchors {
                    left: thumb.right; leftMargin: thumb.visible ? Theme.paddingLarge : Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: page.title(row.r)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: page.line(row.r)
                    visible: text.length > 0
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.r.kind === "wanted" && row.r.x.no_sources ? Theme.errorColor : Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.rows.length === 0
    }
}
