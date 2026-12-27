import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Tankarr.js" as Tankarr

// One series in Tankarr: cover, details, its monitoring, and its books (volumes, or chapters) as Tankarr plans them,
// each with its chapter range and status. A book's menu: monitor it, ignore it, or leave it to the series'
// monitoring. Pull-down: delete (from Tankarr, or with its files; after a countdown), monitoring, refresh, search
// for what is missing (most used, at the bottom).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string seriesId
    property var info: ({})                  // from the library while the series loads
    property var plan: null                  // Tankarr.units
    property bool loading: false
    property string loadError: ""
    property var busy: ({})                  // volume -> true while an action runs

    function alive() { return typeof page !== "undefined" && page }

    function load() {
        loading = true
        Tankarr.series(Api, service, seriesId, function(ok, st, d) {
            if (alive() && ok) page.info = d
        })
        Tankarr.units(Api, service, seriesId, function(ok, st, d, err) {
            if (!alive()) return
            loading = false
            loadError = ok ? "" : err
            if (ok) plan = d
        })
    }
    Component.onCompleted: load()

    readonly property var books: plan ? plan.books : []

    function setBusy(k, on) {
        var b = {}
        for (var x in busy) b[x] = busy[x]
        if (on) b[k] = true; else delete b[k]
        busy = b
    }

    function setVolume(b, state) {
        var svc = service
        setBusy(b.volume, true)
        Tankarr.setVolume(Api, svc, seriesId, b.volume, state, function(ok, st, d, err) {
            if (!alive()) return
            page.setBusy(b.volume, false)
            if (!ok) return app.notify(err)
            app.store.touched(svc)
            page.load()
        })
    }

    function action(fn, okText) {
        var svc = service
        fn(Api, svc, seriesId, function(ok, st, d, err) {
            app.notify(ok ? okText : err)
            if (ok && alive()) page.load()
        })
    }

    function pickMonitoring() {
        var labels = {}
        Tankarr.MONITOR_MODES.forEach(function(m) { labels[m] = Tankarr.monitorLabel(m) })
        var p = pageStack.push(Qt.resolvedUrl("../../components/OptionPage.qml"),
                               { title: qsTr("Monitor"), keys: Tankarr.MONITOR_MODES, labels: labels, current: info.monitor_mode || "" })
        p.picked.connect(function(mode) {
            var svc = page.service
            Tankarr.setMonitoring(Api, svc, page.seriesId, mode, function(ok, st, d, err) {
                app.notify(ok ? qsTr("Monitoring: %1").arg(Tankarr.monitorLabel(mode)) : err)
                if (ok) app.store.touched(svc)
                if (ok && page.alive()) page.load()
            })
        })
    }

    function remove(withFiles) {
        var svc = service, id = seriesId, name = info.title || ""
        remorse.execute(withFiles ? qsTr("Deleting with files") : qsTr("Deleting"), function() {
            Tankarr.remove(Api, svc, id, withFiles, function(ok, st, d, err) {
                app.notify(ok ? qsTr("Deleted: %1").arg(name) : err)
                if (ok) app.store.touched(svc)
                if (ok && page.alive() && pageStack.currentPage === page) pageStack.pop()
            })
        })
    }

    RemorsePopup { id: remorse }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.books

        PullDownMenu {
            MenuItem { text: qsTr("Delete with files"); onClicked: page.remove(true) }
            MenuItem { text: qsTr("Delete"); onClicked: page.remove(false) }
            MenuItem { text: qsTr("Monitor: %1").arg(Tankarr.monitorLabel(page.info.monitor_mode)); onClicked: page.pickMonitoring() }
            MenuItem { text: qsTr("Refresh"); onClicked: page.action(Tankarr.refresh, qsTr("Refreshing")) }
            MenuItem { text: qsTr("Search missing"); onClicked: page.action(Tankarr.searchMissing, qsTr("Searching for missing")) }
        }

        header: Column {
            width: view.width
            PageHeader { title: page.info.title || ""; description: page.info.year ? String(page.info.year) : "" }
            Item {
                width: parent.width
                height: Math.max(cover.height, facts.height) + Theme.paddingLarge
                PosterImage {
                    id: cover
                    x: Theme.horizontalPageMargin
                    width: Theme.itemSizeHuge
                    height: Math.round(width * 1.5)
                    source: page.info.cover_url || ""
                }
                Column {
                    id: facts
                    anchors { left: cover.right; leftMargin: Theme.paddingLarge; right: parent.right; rightMargin: Theme.horizontalPageMargin }
                    spacing: Theme.paddingSmall
                    InfoLabel { label: qsTr("Authors"); value: (page.info.authors || []).join(", ") }
                    InfoLabel { label: qsTr("Status"); value: Tankarr.statusLabel(page.info.status) }
                    InfoLabel { label: qsTr("In library"); value: Tankarr.count(page.info) }
                    InfoLabel { label: qsTr("Monitor"); value: Tankarr.monitorLabel(page.info.monitor_mode) }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.info.last_check_error || page.info.primary_source_error || ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.errorColor
            }
            SectionHeader {
                visible: page.books.length > 0
                text: page.plan && page.plan.series_unit === "chapters" ? qsTr("Chapters") : qsTr("Volumes")
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.books.length === 0
            text: page.loadError ? qsTr("Can't load the volumes") : qsTr("No volumes known yet")
            hintText: page.loadError || qsTr("Tankarr fills this in once it knows the series' volumes or chapters")
        }

        delegate: ListItem {
            id: row
            readonly property var b: modelData
            contentHeight: Theme.itemSizeMedium
            menu: Component {
                ContextMenu {
                    MenuItem {
                        visible: row.b.volume_monitor_state !== "monitored"
                        text: qsTr("Monitor")
                        onClicked: page.setVolume(row.b, "monitored")
                    }
                    MenuItem {
                        visible: row.b.volume_monitor_state !== "ignored"
                        text: qsTr("Ignore")
                        onClicked: page.setVolume(row.b, "ignored")
                    }
                    MenuItem {
                        visible: row.b.volume_monitor_state !== "automatic"
                        text: qsTr("As the series")
                        onClicked: page.setVolume(row.b, "automatic")
                    }
                }
            }
            onClicked: if (row.b.volume) openMenu()
            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: mark.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: row.b.volume ? qsTr("Volume %1").arg(row.b.volume) : (row.b.key || "")
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : row.b.ignored ? Theme.secondaryColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Tankarr.bookLine(row.b) + (row.b.volume_monitor_state === "monitored" ? " · " + qsTr("monitored")
                                                     : row.b.volume_monitor_state === "ignored" ? "" : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.b.owned ? Theme.secondaryColor : row.b.ignored ? Theme.secondaryColor : Theme.highlightColor
                }
            }
            BusyIndicator {
                id: mark
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                size: BusyIndicatorSize.ExtraSmall
                running: !!page.busy[row.b.volume]
                visible: running
                width: running ? implicitWidth : 0
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.books.length === 0
    }
}
