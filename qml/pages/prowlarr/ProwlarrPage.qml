import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Prowlarr.js" as Prowlarr
import "../../js/Format.js" as Format

// Prowlarr: the indexers with their status (working, failing until …, disabled). A row's menu enables, disables or
// tests it. Pull-down: search across all indexers (most used, at the bottom), statistics, history, test all, web UI.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var list: []
    property bool loading: false
    property string loadError: ""
    property int generation: 0
    property var busyIds: ({})                 // indexer id -> true while an action runs

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        Prowlarr.indexers(Api, service, function(ok, st, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (ok) list = d
        })
    }

    function setBusy(id, on) {
        var b = {}
        for (var k in busyIds) b[k] = busyIds[k]
        if (on) b[id] = true; else delete b[id]
        busyIds = b
    }

    function toggle(x) {
        var svc = service
        setBusy(x.id, true)
        Prowlarr.setEnabled(Api, svc, x, !x.enable, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page) return
            page.setBusy(x.id, false)
            if (!ok) return app.notify(err)
            app.notify(x.enable ? qsTr("%1 disabled").arg(x.name) : qsTr("%1 enabled").arg(x.name))
            page.load()
        })
    }

    function test(x) {
        setBusy(x.id, true)
        Prowlarr.test(Api, service, x, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page) return
            page.setBusy(x.id, false)
            app.notify(ok ? qsTr("%1 works").arg(x.name) : qsTr("%1: %2").arg(x.name).arg(err))
            page.load()
        })
    }

    function testAll() {
        loading = true
        Prowlarr.testAll(Api, service, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page) return
            page.loading = false
            // 400 with the per-indexer results when one fails
            var res = Array.isArray(d) ? d : []
            var bad = res.filter(function(r) { return !r.isValid }).length
            if (!ok && !res.length) return app.notify(err)
            app.notify(bad ? qsTr("%1 of %2 indexers failed the test").arg(bad).arg(res.length)
                           : qsTr("All %1 indexers work").arg(res.length))
            page.load()
        })
    }

    function statusText(x) {
        if (!x.enable) return qsTr("Disabled")
        if (x.failing) return qsTr("Failing, paused until %1").arg(Format.dateTime(x.disabledTill))
        return ""
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.list

        PullDownMenu {
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: qsTr("Test all indexers")
                enabled: page.list.length > 0
                onClicked: page.testAll()
            }
            MenuItem {
                text: qsTr("History")
                onClicked: pageStack.push(Qt.resolvedUrl("ProwlarrHistoryPage.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Statistics")
                onClicked: pageStack.push(Qt.resolvedUrl("ProwlarrStatsPage.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Search all indexers")
                onClicked: pageStack.push(Qt.resolvedUrl("../IndexerSearchPage.qml"), { service: page.service })
            }
        }

        header: PageHeader {
            title: page.service.name
            ServiceIcon {      // the service's icon, left of the title
                type: page.service.type
                size: Theme.iconSizeMedium
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
            }
            description: page.loading && !page.list.length ? "" : (page.list.length === 1 ? qsTr("1 indexer") : qsTr("%1 indexers").arg(page.list.length))
        }

        ViewPlaceholder {
            enabled: !page.loading && page.list.length === 0
            text: page.loadError ? qsTr("Can't load indexers") : qsTr("No indexers")
            hintText: page.loadError || qsTr("Add indexers in Prowlarr's web interface")
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            opacity: modelData.enable ? 1 : 0.6
            readonly property bool busy: !!page.busyIds[modelData.id]

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: modelData.enable ? qsTr("Disable") : qsTr("Enable")
                        onClicked: page.toggle(modelData)
                    }
                    MenuItem {
                        text: qsTr("Test")
                        onClicked: page.test(modelData)
                    }
                }
            }

            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: busyMark.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.name
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Prowlarr.indexerLine(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: page.statusText(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                    color: modelData.failing ? Theme.errorColor : Theme.secondaryHighlightColor
                }
            }
            BusyIndicator {
                id: busyMark
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                size: BusyIndicatorSize.ExtraSmall
                running: row.busy
                visible: running
                width: running ? implicitWidth : 0
            }

            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.list.length === 0
    }
}
