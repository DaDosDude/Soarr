import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic

Page {
    id: page
    allowedOrientations: Orientation.All

    // Bumped on rebuild: answers for an earlier list are dropped
    // (a service may have been edited while its request was in flight).
    property int generation: 0
    // sid -> true while a summary request is out; a slow or unreachable
    // server must not pile up a request per timer tick.
    property var pending: ({})
    // Discover (only when on) is attached to the right: swipe right-to-left to get there
    readonly property bool discoverOn: Services.onlineDiscover && Services.hasTmdbKey
    function syncDiscover() {
        if (discoverOn && !canNavigateForward)
            pageStack.pushAttached(Qt.resolvedUrl("arr/DiscoverPage.qml"))
        else if (!discoverOn && canNavigateForward)
            pageStack.popAttached()
    }
    onStatusChanged: {
        if (status !== PageStatus.Active) return
        syncDiscover()
        if (app.goDiscover && discoverOn) {          // start page, or just switched on in the welcome dialog
            app.goDiscover = false
            pageStack.navigateForward(PageStackAction.Immediate)
        }
    }
    Connections {
        target: Services
        onPrefsChanged: if (page.status === PageStatus.Active) page.syncDiscover()
    }

    readonly property bool hasArr: Services.services.some(function(s) { return s.type === "sonarr" || s.type === "radarr" })

    function rebuild() {
        generation++
        pending = {}
        svcModel.clear()
        var list = Services.services.slice(0)
        // Stable sort by category, keeps the user's order inside a category.
        list = list.map(function(s, i) { return { s: s, i: i } })
        list.sort(function(a, b) {
            return (Logic.categoryIndex(a.s.type) - Logic.categoryIndex(b.s.type)) || (a.i - b.i)
        })
        for (var i = 0; i < list.length; i++) {
            var s = list[i].s
            svcModel.append({
                sid: s.id, stype: s.type, name: s.name || Logic.typeLabel(s.type),
                category: Logic.categoryLabel(s.type),
                summary: qsTr("Connecting…"), healthy: true
            })
        }
        refresh()
    }

    function refresh() {
        for (var i = 0; i < svcModel.count; i++)
            refreshRow(i)
    }

    function refreshRow(i) {
        var sid = svcModel.get(i).sid
        if (pending[sid])
            return
        pending[sid] = true;   // ";" needed: the next line starts with "("
        (function(idx, svc, gen) {
            Logic.summary(Api, svc, function(ok, text) {
                if (gen !== page.generation)
                    return
                delete page.pending[svc.id]
                if (idx < svcModel.count && svcModel.get(idx).sid === svc.id) {
                    svcModel.setProperty(idx, "summary", text)
                    svcModel.setProperty(idx, "healthy", ok)
                }
            })
        })(i, Services.get(sid), generation)
    }

    function svcSummary(i) { return svcModel.get(i).summary }   // tests

    Component.onCompleted: rebuild()

    Connections {
        target: Services
        onServicesChanged: page.rebuild()
    }

    // Queue count or an action on a server elsewhere in the app: update its row
    Connections {
        target: app.store
        onChanged: {
            for (var i = 0; i < svcModel.count; i++)
                if (svcModel.get(i).sid === sid) page.refreshRow(i)
        }
    }

    Timer {
        interval: 15000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.refresh()
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: ListModel { id: svcModel }

        header: PageHeader { title: "Soarr" }

        section.property: "category"
        section.delegate: SectionHeader { text: section }

        PullDownMenu {
            MenuItem {
                text: qsTr("About")
                onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml"))
            }
            MenuItem {
                text: qsTr("Settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("Add service")
                onClicked: pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"))
            }
            MenuItem {
                text: qsTr("Discover")
                visible: page.discoverOn
                onClicked: pageStack.navigateForward()
            }
            MenuItem {
                text: qsTr("Calendar")
                visible: page.hasArr
                onClicked: pageStack.push(Qt.resolvedUrl("arr/CalendarPage.qml"))
            }
            MenuItem {
                text: qsTr("Refresh")
                visible: svcModel.count > 0
                onClicked: page.refresh()
            }
        }

        ViewPlaceholder {
            enabled: svcModel.count === 0
            text: qsTr("No services yet")
            hintText: qsTr("Pull down to add Sonarr, Radarr, a downloader…")
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeMedium

            // Created when opened, not once per row.
            menu: Component { ContextMenu {
                MenuItem {
                    text: qsTr("Edit")
                    onClicked: pageStack.push(Qt.resolvedUrl("ServiceDialog.qml"), { service: Services.get(sid) })
                }
                MenuItem {
                    text: qsTr("Move up")
                    onClicked: Services.move(sid, -1)
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        var id = sid
                        row.remorseDelete(function() { Services.remove(id) })
                    }
                }
            } }

            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: name
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Logic.typeLabel(stype) + " · " + summary
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: healthy ? (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                                   : Theme.errorColor
                }
            }

            onClicked: pageStack.push(Qt.resolvedUrl(Logic.pageFor(stype)), { service: Services.get(sid) })
        }

        VerticalScrollDecorator { }
    }
}
