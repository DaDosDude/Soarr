import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Mylar.js" as Mylar
import "../../js/Format.js" as Format

// One comic in Mylar3: its cover and details, its issues (newest first) with their status. An issue's menu: want
// it (and search at once) or skip it. Pull-down: delete (from Mylar3, or with its files; after a countdown),
// pause / resume, want all missing issues or those from an issue on (Mylar.wantMany: one search), refresh.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string comicId
    property var comic: ({})                 // from the library while the comic loads
    property var issues: []
    property bool loading: false
    property string loadError: ""
    property var busy: ({})                  // issue id -> true while an action runs
    readonly property string base: Api.webUrl(service)
    readonly property bool paused: comic.status === "Paused"

    function alive() { return typeof page !== "undefined" && page }

    function load() {
        loading = true
        Mylar.comic(Api, service, comicId, function(ok, st, d, err) {
            if (!alive()) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            if (d.comic && d.comic.id) comic = d.comic
            issues = d.issues.concat(d.annuals)
        })
    }
    Component.onCompleted: load()

    function setBusy(id, on) {
        var b = {}
        for (var k in busy) b[k] = busy[k]
        if (on) b[id] = true; else delete b[id]
        busy = b
    }

    // An action on an issue, then the comic again (its status changed)
    function issueAction(it, wanting) {
        var svc = service, name = (comic.name || "") + " " + Mylar.issueNo(it.number)
        setBusy(it.id, true)
        ;(wanting ? Mylar.want : Mylar.skip)(Api, svc, it.id, function(ok, st, d, err) {
            if (!alive()) return
            page.setBusy(it.id, false)
            if (!ok) return app.notify(err)
            app.notify(wanting ? qsTr("Searching for %1").arg(name) : qsTr("Skipped: %1").arg(name))
            page.load()
        })
    }

    function comicAction(fn, okText) {
        var svc = service
        fn(Api, svc, comicId, function(ok, st, d, err) {
            app.notify(ok ? okText : err)
            if (ok) app.store.touched(svc)
            if (ok && alive()) page.load()
        })
    }

    // All skipped issues wanted (from < 0), or those from issue number `from` on; then one search
    function wantMany(from) {
        var svc = service
        Mylar.wantMany(Api, svc, comicId, issues, from, function(ok, count, err) {
            if (!ok) return app.notify(err)
            app.notify(count === 1 ? qsTr("1 issue wanted, searching") : qsTr("%1 issues wanted, searching").arg(count))
            if (alive()) page.load()
        }, function(ok, err) {
            if (!ok) app.notify(err)
            else if (alive()) page.load()
        })
    }
    function pickFrom() {
        var keys = [], labels = {}
        issues.slice(0).sort(function(a, b) { return Mylar.issueValue(a.number) - Mylar.issueValue(b.number) }).forEach(function(i) {
            var k = String(Mylar.issueValue(i.number))
            if (keys.indexOf(k) >= 0 || Mylar.issueValue(i.number) < 0) return
            keys.push(k)
            labels[k] = [Mylar.issueNo(i.number), i.name || "", i.status === "Downloaded" ? qsTr("(have it)") : ""]
                        .filter(function(x) { return !!x }).join("  ")
        })
        if (!keys.length) return app.notify(qsTr("No issues yet"))
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Want from issue"), keys: keys, labels: labels })
        p.picked.connect(function(key) { page.wantMany(Number(key)) })
    }

    function remove(withFiles) {
        var svc = service, id = comicId, name = comic.name || ""
        remorse.execute(withFiles ? qsTr("Deleting with files") : qsTr("Deleting"), function() {
            Mylar.remove(Api, svc, id, withFiles, function(ok, st, d, err) {
                app.notify(ok ? qsTr("Deleted: %1").arg(name) : err)
                if (ok) app.store.touched(svc)
                if (ok && alive() && pageStack.currentPage === page) pageStack.pop()
            })
        })
    }

    RemorsePopup { id: remorse }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.issues

        PullDownMenu {
            MenuItem {
                text: qsTr("Delete with files")
                onClicked: page.remove(true)
            }
            MenuItem {
                text: qsTr("Delete")
                onClicked: page.remove(false)
            }
            MenuItem {
                text: page.paused ? qsTr("Resume") : qsTr("Pause")
                onClicked: page.paused ? page.comicAction(Mylar.resume, qsTr("Resumed"))
                                       : page.comicAction(Mylar.pause, qsTr("Paused"))
            }
            MenuItem {
                text: qsTr("Want from issue…")
                enabled: page.issues.length > 0
                onClicked: page.pickFrom()
            }
            MenuItem {
                text: qsTr("Want all missing")
                enabled: page.issues.some(function(i) { return i.status === "Skipped" })
                onClicked: page.wantMany(-1)
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.comicAction(Mylar.refresh, qsTr("Refreshing"))
            }
        }

        header: Column {
            width: view.width
            PageHeader { title: page.comic.name || ""; description: page.comic.year ? String(page.comic.year) : "" }
            Item {
                width: parent.width
                height: cover.height + Theme.paddingLarge
                PosterImage {
                    id: cover
                    x: Theme.horizontalPageMargin
                    width: Theme.itemSizeHuge
                    height: Math.round(width * 1.5)
                    source: Mylar.cover(page.base, page.service, page.comicId)
                }
                Column {
                    anchors { left: cover.right; leftMargin: Theme.paddingLarge; right: parent.right; rightMargin: Theme.horizontalPageMargin }
                    spacing: Theme.paddingSmall
                    InfoLabel { label: qsTr("Publisher"); value: page.comic.publisher || "" }
                    InfoLabel { label: qsTr("Issues"); value: page.comic.totalIssues ? String(page.comic.totalIssues) : "" }
                    InfoLabel { label: qsTr("Latest"); value: Mylar.issueNo(page.comic.latestIssue) }
                    InfoLabel { label: qsTr("Status"); value: Mylar.statusLabel(page.comic.status) }
                }
            }
            SectionHeader { text: qsTr("Issues"); visible: page.issues.length > 0 }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.issues.length === 0
            text: page.loadError ? qsTr("Can't load the issues") : qsTr("No issues yet")
            hintText: page.loadError || qsTr("Mylar3 may still be loading them from ComicVine")
        }

        delegate: ListItem {
            id: row
            readonly property var it: modelData
            contentHeight: Theme.itemSizeMedium
            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: row.it.status === "Downloaded" ? qsTr("Search again") : qsTr("Want and search")
                        onClicked: page.issueAction(row.it, true)
                    }
                    MenuItem {
                        visible: row.it.status === "Wanted"
                        text: qsTr("Skip")
                        onClicked: page.issueAction(row.it, false)
                    }
                }
            }
            onClicked: openMenu()
            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: mark.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: [Mylar.issueNo(row.it.number), row.it.name || ""].filter(function(x) { return !!x }).join("  ")
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [row.it.issueDate || row.it.releaseDate || "", Mylar.statusLabel(row.it.status)]
                          .filter(function(x) { return !!x && x !== "0000-00-00" }).join(" · ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.it.status === "Wanted" ? Theme.highlightColor : Theme.secondaryColor
                }
            }
            BusyIndicator {
                id: mark
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                size: BusyIndicatorSize.ExtraSmall
                running: !!page.busy[row.it.id]
                visible: running
                width: running ? implicitWidth : 0
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.issues.length === 0
    }
}
