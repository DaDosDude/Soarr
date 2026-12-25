import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Jackett.js" as Jackett

// Jackett: its configured indexers with their last error. A row's menu tests it; "Test all" tests them one after
// the other. Pull-down: search across all indexers (most used, at the bottom; IndexerSearchPage), web interface.
// Adding or setting up trackers stays in Jackett's web interface.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var list: []
    property bool loading: false
    property string loadError: ""
    property int generation: 0
    property var busyIds: ({})                 // indexer id -> true while it is tested
    property int testing: 0                    // "Test all": how many are left

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        Jackett.indexers(Api, service, function(ok, st, d, err) {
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

    // cb(ok) after the test; one notice per test unless quiet
    function test(x, quiet, cb) {
        setBusy(x.id, true)
        Jackett.test(Api, service, x.id, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page) return
            page.setBusy(x.id, false)
            if (!quiet) app.notify(ok ? qsTr("%1 works").arg(x.name) : qsTr("%1: %2").arg(x.name).arg(err))
            if (cb) cb(ok)
        })
    }

    // One after the other: Jackett searches once at each tracker
    function testAll() {
        var todo = list.slice(0), bad = 0, total = todo.length
        if (!total) return
        testing = total
        var next = function() {
            if (typeof page === "undefined" || !page) return
            if (!todo.length) {
                page.testing = 0
                app.notify(bad ? qsTr("%1 of %2 indexers failed the test").arg(bad).arg(total)
                               : qsTr("All %1 indexers work").arg(total))
                return page.load()
            }
            page.test(todo.shift(), true, function(ok) { if (!ok) bad++; page.testing = todo.length; next() })
        }
        next()
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.list

        PullDownMenu {
            busy: page.testing > 0
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
            MenuItem {
                text: qsTr("Test all indexers")
                enabled: page.list.length > 0 && page.testing === 0
                onClicked: page.testAll()
            }
            MenuItem {
                text: qsTr("Search all indexers")
                onClicked: pageStack.push(Qt.resolvedUrl("../IndexerSearchPage.qml"), { service: page.service })
            }
        }

        header: PageHeader {
            title: page.service.name
            ServiceIcon {
                type: page.service.type
                size: Theme.iconSizeMedium
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
            }
            description: page.testing > 0 ? qsTr("Testing, %1 left").arg(page.testing)
                       : page.loading && !page.list.length ? ""
                       : (page.list.length === 1 ? qsTr("1 indexer") : qsTr("%1 indexers").arg(page.list.length))
        }

        ViewPlaceholder {
            enabled: !page.loading && page.list.length === 0
            text: page.loadError ? qsTr("Can't load indexers") : qsTr("No indexers")
            hintText: page.loadError || qsTr("Add indexers in Jackett's web interface")
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            readonly property bool busy: !!page.busyIds[modelData.id]

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Test")
                        onClicked: page.test(modelData, false, null)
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
                    visible: text.length > 0
                    text: Jackett.indexerLine(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                    color: modelData.last_error ? Theme.errorColor : Theme.secondaryColor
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
