import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Tautulli.js" as Tautulli
import "../../js/Format.js" as Format
import "../../components"

// Tautulli (Plex statistics): what is playing now (every 10 s while shown; a stream can be stopped, with a message),
// the watch history and the most watched of the last 30 days. Pictures through Tautulli's image proxy.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string view: "now"            // now | history | stats
    property var now: null                 // Tautulli.activity
    property var history: []
    property int historyTotal: 0
    property int historyPage: 0
    property var stats: []
    property bool loading: false
    property string loadError: ""
    property int generation: 0
    readonly property string base: Api.webUrl(service)

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = generation
        if (view === "now") {
            loading = !now
            Tautulli.activity(Api, service, function(ok, a, err) {
                if (!alive(gen)) return
                loading = false
                loadError = ok ? "" : err
                if (ok) now = a
            })
        } else if (view === "history") {
            loading = true
            Tautulli.history(Api, service, historyPage + 1, function(ok, recs, total, err) {
                if (!alive(gen)) return
                loading = false
                loadError = ok ? "" : err
                if (!ok) return
                historyPage++
                historyTotal = total
                history = history.concat(recs)
            })
        } else {
            loading = true
            Tautulli.homeStats(Api, service, 30, function(ok, list, err) {
                if (!alive(gen)) return
                loading = false
                loadError = ok ? "" : err
                if (ok) stats = list.filter(function(s) { return s.rows && s.rows.length })
            })
        }
    }

    function setView(v) {
        generation++
        view = v
        history = []; historyPage = 0; historyTotal = 0
        loadError = ""
        load()
    }

    function stop(s) {
        var svc = service, name = Tautulli.title(s)
        Tautulli.terminate(Api, svc, s, qsTr("Stopped from Soarr"), function(ok, st, d, err) {
            app.notify(ok ? qsTr("Stopped: %1").arg(name) : err)
            if (ok && typeof page !== "undefined" && page) page.load()
        })
    }

    Component.onCompleted: load()

    Timer {
        interval: 10000
        repeat: true
        running: page.view === "now" && page.status === PageStatus.Active && Qt.application.active
        onTriggered: page.load()
    }

    readonly property var rows: view === "now" ? (now ? now.sessions : []) : view === "history" ? history : []

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.rows

        header: Column {
            width: list.width
            PageHeader {
                title: page.service.name
                ServiceIcon {
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: page.view === "now" && page.now ? Tautulli.summary(page.now)
                           : page.view === "history" && page.historyTotal ? qsTr("%1 plays").arg(page.historyTotal) : ""
            }
            ChoiceButton {
                width: parent.width
                label: qsTr("Show")
                keys: ["now", "history", "stats"]
                labels: ({ now: qsTr("Now playing"), history: qsTr("History"), stats: qsTr("Most watched (30 days)") })
                value: page.view
                onPicked: page.setView(key)
            }
            // Most watched: one section per list Tautulli keeps (movies, shows, music, users, platforms…)
            Repeater {
                model: page.view === "stats" ? page.stats : []
                Column {
                    width: list.width
                    SectionHeader { text: modelData.stat_title || modelData.stat_id }
                    Repeater {
                        model: modelData.rows
                        Label {
                            x: Theme.horizontalPageMargin
                            width: list.width - 2 * Theme.horizontalPageMargin
                            text: (modelData.title || modelData.friendly_name || modelData.user || modelData.platform || "")
                                  + " · " + (modelData.total_plays !== undefined ? (modelData.total_plays === 1 ? qsTr("1 play") : qsTr("%1 plays").arg(modelData.total_plays))
                                             : modelData.users_watched !== undefined ? qsTr("%1 viewers").arg(modelData.users_watched) : "")
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Edit service")
                onClicked: pageStack.push(Qt.resolvedUrl("../ServiceDialog.qml"), { service: page.service })
            }
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.setView(page.view)
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && (page.view === "stats" ? page.stats.length === 0 : page.rows.length === 0)
            text: page.loadError ? qsTr("Can't load from Tautulli") : page.view === "now" ? qsTr("Nothing playing")
                : page.view === "history" ? qsTr("Nothing watched yet") : qsTr("No statistics yet")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var s: modelData
            contentHeight: Math.max(Theme.itemSizeLarge, col.height + 2 * Theme.paddingMedium)
            menu: page.view === "now" ? stopMenu : null
            Component {
                id: stopMenu
                ContextMenu {
                    MenuItem {
                        text: qsTr("Stop stream")
                        onClicked: {
                            // The menu (and its context) is gone when the countdown ends: capture now
                            var p = page, x = row.s
                            row.remorseAction(qsTr("Stopping"), function() { p.stop(x) })
                        }
                    }
                }
            }
            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: Tautulli.image(page.base, page.service, row.s.grandparent_thumb || row.s.thumb, 200)
            }
            Column {
                id: col
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                spacing: Theme.paddingSmall / 2
                Label {
                    width: parent.width
                    text: Tautulli.title(row.s)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                ThinProgress {
                    width: parent.width
                    visible: page.view === "now"
                    value: (Number(row.s.progress_percent) || 0) / 100
                }
                Label {
                    width: parent.width
                    text: page.view === "now" ? Tautulli.stateLabel(row.s) + " · " + Tautulli.streamLine(row.s)
                        : [row.s.friendly_name || row.s.user || "", row.s.player || row.s.platform || "",
                           row.s.date ? Format.relativeDate(new Date(row.s.date * 1000).toISOString()) : "",
                           row.s.percent_complete !== undefined ? row.s.percent_complete + " %" : ""].filter(function(x) { return !!x }).join(" · ")
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.s.transcode_decision === "transcode" ? Theme.highlightColor : Theme.secondaryColor
                }
            }
            onClicked: if (page.view === "now") openMenu()
        }

        footer: Item {
            width: list.width
            height: page.view === "history" && page.history.length < page.historyTotal ? Theme.itemSizeLarge : 0
            Button {
                anchors.centerIn: parent
                visible: parent.height > 0 && !page.loading
                text: qsTr("Load more")
                onClicked: page.load()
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
