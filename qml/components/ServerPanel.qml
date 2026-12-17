import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Format.js" as Format
import "../js/ServerInfo.js" as ServerInfo
import "../js/Logic.js" as Logic

// The bar at the bottom of the overview: one line (the fullest disk's free space, issues). A tap opens it upwards:
// disk space per disk, the issues the *arrs report, and what the downloaders downloaded per day (ServerInfo.js).
Item {
    id: panel
    property var info: null                 // ServerInfo.load's answer
    property string lead: ""                // "3 imported · 1 failed" since the last look (app.lookShort), first in the bar
    property string leadFull: ""            // the same with "since yesterday", on top when opened
    signal wake(string host)                // Wake-on-LAN by hand (servers with a MAC address)
    // The servers with a MAC address for Wake-on-LAN (setting "wol.<host>")
    readonly property var wakeHosts: {
        var out = []
        Services.services.forEach(function(s) {
            var h = Logic.hostOf(s.url)
            if (h && out.indexOf(h) < 0 && String(Services.setting("wol." + h, "") || "")) out.push(h)
        })
        return out
    }
    property bool loading: false
    property bool expanded: false
    signal opened()                         // the user opened it: load fresh data
    property real expandedHeight: Theme.itemSizeExtraLarge * 6
    readonly property real barHeight: Theme.itemSizeSmall
    readonly property var colors: [Theme.highlightColor, "#7e57c2", "#26a69a", "#ef6c00"]

    height: expanded ? expandedHeight : barHeight
    clip: true
    Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.InOutQuad } }

    // Solid: the service list must not show through (a dark or light base, then the ambience's tint)
    Rectangle {
        anchors.fill: parent
        color: Theme.colorScheme === Theme.DarkOnLight ? "white" : "black"
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.rgba(Theme.highlightDimmerColor, 0.6)
    }
    Rectangle {
        width: parent.width
        height: Math.max(1, Theme.paddingSmall / 4)
        color: Theme.rgba(Theme.highlightColor, 0.4)
    }

    BackgroundItem {
        id: bar
        width: parent.width
        height: panel.barHeight
        onClicked: { panel.expanded = !panel.expanded; if (panel.expanded) panel.opened() }

        Icon {
            id: arrow
            x: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            source: panel.expanded ? "image://theme/icon-m-down" : "image://theme/icon-m-up"
        }
        Label {
            anchors {
                left: arrow.right; leftMargin: Theme.paddingMedium
                right: busy.left; rightMargin: Theme.paddingMedium
                verticalCenter: parent.verticalCenter
            }
            text: qsTr("Server") + (panel.lead ? " · " + panel.lead : "")
                  + (panel.info && ServerInfo.summary(panel.info) ? " · " + ServerInfo.summary(panel.info) : "")
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeSmall
            color: panel.info && panel.info.issues.some(function(i) { return i.type === "error" }) ? Theme.errorColor
                 : bar.highlighted ? Theme.highlightColor : Theme.primaryColor
        }
        BusyIndicator {
            id: busy
            anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
            size: BusyIndicatorSize.ExtraSmall
            running: panel.loading
        }
    }

    SilicaFlickable {
        anchors { top: bar.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: panel.expanded || panel.height > panel.barHeight
        contentHeight: details.height + Theme.paddingLarge
        clip: true

        Column {
            id: details
            width: parent.width

            SectionHeader { text: qsTr("Since you last looked"); visible: panel.leadFull.length > 0 }
            Label {
                x: Theme.horizontalPageMargin
                width: details.width - 2 * Theme.horizontalPageMargin
                visible: panel.leadFull.length > 0
                text: panel.leadFull
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
            }

            SectionHeader { text: qsTr("Wake-on-LAN"); visible: panel.wakeHosts.length > 0 }
            Repeater {
                model: panel.wakeHosts
                BackgroundItem {
                    width: details.width
                    height: Theme.itemSizeSmall
                    onClicked: panel.wake(modelData)
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Wake %1").arg(modelData)
                        truncationMode: TruncationMode.Fade
                        color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }

            SectionHeader { text: qsTr("Disk space") }
            Label {
                x: Theme.horizontalPageMargin
                visible: !!panel.info && panel.info.disks.length === 0
                text: qsTr("No disk information")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
            }
            Repeater {
                model: panel.info ? panel.info.disks : []
                Column {
                    x: Theme.horizontalPageMargin
                    width: details.width - 2 * Theme.horizontalPageMargin
                    spacing: Theme.paddingSmall
                    Label {
                        width: parent.width
                        text: modelData.places.join(", ")
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                    }
                    Rectangle {
                        width: parent.width
                        height: Theme.paddingSmall
                        radius: height / 2
                        visible: modelData.total > 0
                        color: Theme.rgba(Theme.primaryColor, 0.15)
                        Rectangle {
                            height: parent.height
                            radius: parent.radius
                            width: parent.width * Math.min(1, modelData.used / modelData.total)
                            color: modelData.free / modelData.total < 0.1 ? Theme.errorColor : Theme.highlightColor
                        }
                    }
                    Label {
                        width: parent.width
                        text: modelData.total > 0 ? qsTr("%1 free of %2").arg(Format.bytes(modelData.free)).arg(Format.bytes(modelData.total))
                                                  : qsTr("%1 free").arg(Format.bytes(modelData.free))
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.highlightColor
                    }
                    Item { width: 1; height: Theme.paddingSmall }      // space below each disk
                }
            }

            SectionHeader {
                visible: !!panel.info && panel.info.issues.length > 0
                text: qsTr("Issues")
            }
            Repeater {
                model: panel.info ? panel.info.issues : []
                Label {
                    x: Theme.horizontalPageMargin
                    width: details.width - 2 * Theme.horizontalPageMargin
                    height: implicitHeight + Theme.paddingMedium          // space below each issue
                    text: modelData.service + ": " + modelData.message
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: modelData.type === "error" ? Theme.errorColor : Theme.secondaryHighlightColor
                }
            }

            SectionHeader {
                visible: !!panel.info && panel.info.history.clients.length > 0
                text: panel.info ? qsTr("Downloaded, last 2 weeks: %1").arg(Format.bytes(panel.info.history.total)) : ""
            }
            // Bars per day, stacked per downloader
            Item {
                id: chart
                x: Theme.horizontalPageMargin
                width: details.width - 2 * Theme.horizontalPageMargin
                height: Theme.itemSizeExtraLarge * 1.2
                visible: !!panel.info && panel.info.history.clients.length > 0
                readonly property var clients: panel.info ? panel.info.history.clients : []
                readonly property var days: panel.info ? panel.info.history.days : []
                readonly property real maxDay: {
                    var m = 0
                    for (var i = 0; i < days.length; i++) {
                        var s = 0
                        for (var c = 0; c < clients.length; c++) s += clients[c].bytes[i]
                        m = Math.max(m, s)
                    }
                    return m
                }
                readonly property real labelHeight: Theme.fontSizeTiny * 1.6
                Row {
                    anchors.fill: parent
                    spacing: Theme.paddingSmall / 2
                    Repeater {
                        model: chart.days.length
                        Item {
                            id: dayCol
                            readonly property int day: index
                            width: (chart.width - (chart.days.length - 1) * Theme.paddingSmall / 2) / Math.max(1, chart.days.length)
                            height: chart.height
                            Column {
                                anchors { bottom: dayLabel.top; bottomMargin: Theme.paddingSmall / 2 }
                                width: parent.width
                                Repeater {
                                    model: chart.clients.length
                                    Rectangle {
                                        // top to bottom: last client first, so the first one sits at the bottom
                                        readonly property var c: chart.clients[chart.clients.length - 1 - index]
                                        width: parent.width
                                        height: chart.maxDay > 0 ? (chart.height - chart.labelHeight - Theme.paddingSmall)
                                                                   * c.bytes[dayCol.day] / chart.maxDay : 0
                                        color: panel.colors[(chart.clients.length - 1 - index) % panel.colors.length]
                                    }
                                }
                            }
                            Label {
                                id: dayLabel
                                anchors.bottom: parent.bottom
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                // a day letter every other day, ending on today
                                text: (chart.days.length - 1 - dayCol.day) % 2 === 0
                                      ? Qt.formatDate(new Date(chart.days[dayCol.day] + "T12:00:00"), "ddd").substring(0, 2) : ""
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                            }
                        }
                    }
                }
            }
            Flow {
                x: Theme.horizontalPageMargin
                width: details.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge
                visible: chart.visible
                Repeater {
                    model: chart.clients
                    Row {
                        spacing: Theme.paddingSmall
                        Rectangle {
                            width: Theme.paddingMedium; height: width; radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: panel.colors[index % panel.colors.length]
                        }
                        Label { text: modelData.name; font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor }
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: details.width - 2 * Theme.horizontalPageMargin
                height: implicitHeight + Theme.paddingMedium
                verticalAlignment: Text.AlignBottom
                visible: !!panel.info && panel.info.failed.length > 0
                text: panel.info ? qsTr("No answer from %1").arg(panel.info.failed.join(", ")) : ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.errorColor
            }
        }

        VerticalScrollDecorator { }
    }
}
