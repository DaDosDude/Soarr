import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../components"

// Test all connections (Settings): every service tested at once (the same test as in its dialog), with whether it
// answered at home or through its outside address, how fast, and what went wrong. Meant for support too: "send a
// screenshot of this".
Page {
    id: page
    allowedOrientations: Orientation.All

    property var results: ({})          // service id -> {ok, message, ms, away, running}
    property int generation: 0
    readonly property int running: Object.keys(results).filter(function(k) { return results[k].running }).length

    function setResult(id, r) {
        var c = {}
        for (var k in results) c[k] = results[k]
        c[id] = r
        results = c
    }

    function testAll() {
        var gen = ++generation
        Services.services.forEach(function(svc) {
            var started = Date.now()
            page.setResult(svc.id, { running: true })
            Logic.test(Api, svc, function(ok, message) {
                if (typeof page === "undefined" || !page || gen !== page.generation) return
                page.setResult(svc.id, { running: false, ok: ok, message: message || "", ms: Date.now() - started,
                                         away: ok && Api.isAway(svc) })
            })
        })
    }

    Component.onCompleted: testAll()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: Services.services
        header: PageHeader {
            title: qsTr("Connections")
            description: page.running ? qsTr("Testing %1…").arg(page.running) : ""
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Test again")
                enabled: page.running === 0
                onClicked: page.testAll()
            }
        }

        ViewPlaceholder {
            enabled: Services.services.length === 0
            text: qsTr("No services yet")
        }

        delegate: ListItem {
            id: row
            readonly property var r: page.results[modelData.id] || ({ running: true })
            contentHeight: Math.max(Theme.itemSizeMedium, col.height + 2 * Theme.paddingMedium)
            ServiceIcon {
                id: icon
                type: modelData.type
                size: Theme.iconSizeMedium
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                id: col
                anchors {
                    left: icon.right; leftMargin: Theme.paddingLarge
                    right: state.left; rightMargin: Theme.paddingMedium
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
                    text: row.r.running ? qsTr("Testing…")
                        : row.r.ok ? [row.r.message, row.r.away ? qsTr("outside") : qsTr("home"), qsTr("%1 ms").arg(row.r.ms)].join(" · ")
                        : row.r.message
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.r.running || row.r.ok ? Theme.secondaryHighlightColor : Theme.errorColor
                }
                Label {
                    width: parent.width
                    text: Api.webUrl(modelData)
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeTiny
                    color: Theme.secondaryColor
                }
            }
            Item {
                id: state
                width: Theme.iconSizeMedium
                height: width
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                BusyIndicator {
                    anchors.centerIn: parent
                    size: BusyIndicatorSize.Small
                    running: !!row.r.running
                }
                Icon {
                    anchors.centerIn: parent
                    visible: !row.r.running
                    source: row.r.ok ? "image://theme/icon-m-acknowledge" : "image://theme/icon-m-dismiss"
                    color: row.r.ok ? Theme.highlightColor : Theme.errorColor
                }
            }
        }
        VerticalScrollDecorator { }
    }
}
