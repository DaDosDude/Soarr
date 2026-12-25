import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Tautulli.js" as Tautulli
import "../../js/Tracearr.js" as Tracearr
import "../../js/Format.js" as Format
import "../../components"

// Tautulli (Plex statistics) and Tracearr (Plex, Jellyfin, Emby): what is playing now (every 10 s while shown; a
// stream can be stopped, with a message), the watch history and the most watched of the last 30 days. Pictures
// through their image proxies. `lib`: Tautulli.js or Tracearr.js, which answer the same calls.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string view: "now"            // now | history | stats
    property var now: null                 // Tautulli.activity
    property var history: []
    property int historyTotal: 0             // -1: not known (Tracearr pages by a cursor)
    property var historyNext: null           // the next page (number or cursor); null: from the start
    property bool historyMore: true
    // Tautulli and Tracearr answer the same calls (Tautulli.js, Tracearr.js)
    readonly property bool tracearr: service.type === "tracearr"
    readonly property var lib: tracearr ? Tracearr : Tautulli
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
            lib.activity(Api, service, function(ok, a, err) {
                if (!alive(gen)) return
                loading = false
                loadError = ok ? "" : err
                if (ok) now = a
            })
        } else if (view === "history") {
            loading = true
            lib.history(Api, service, historyNext, function(ok, recs, total, err, next) {
                if (!alive(gen)) return
                loading = false
                loadError = ok ? "" : err
                if (!ok) return
                historyNext = next
                historyMore = next !== null
                historyTotal = total
                history = history.concat(recs)
            })
        } else {
            loading = true
            lib.homeStats(Api, service, 30, function(ok, list, err) {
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
        history = []; historyNext = null; historyMore = true; historyTotal = 0
        loadError = ""
        load()
    }

    function stop(s) {
        var svc = service, name = lib.title(s)
        lib.terminate(Api, svc, s, qsTr("Stopped from Soarr"), function(ok, st, d, err) {
            app.notify(ok ? qsTr("Stopped: %1").arg(name) : err)
            if (ok && typeof page !== "undefined" && page) page.load()
        })
    }

    // "dos · Plex for Android · yesterday · 87 %"
    function historyLine(s) {
        var p = lib.historyParts(s), when = lib.historyDate(s)
        return [p[0], p[1], when ? Format.relativeDate(when) : "", p[2]].filter(function(x) { return !!x }).join(" · ")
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
                description: page.view === "now" && page.now ? page.lib.summary(page.now)
                           : page.view === "history" && page.historyTotal > 0 ? qsTr("%1 plays").arg(page.historyTotal) : ""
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
            text: page.loadError ? qsTr("Can't load from %1").arg(page.service.name) : page.view === "now" ? qsTr("Nothing playing")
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
                source: page.lib.poster ? page.lib.poster(page.base, page.service, row.s, 200)
                                        : page.lib.image(page.base, page.service, row.s, 200)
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
                    text: page.lib.title(row.s)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                ThinProgress {
                    width: parent.width
                    visible: page.view === "now"
                    value: page.lib.progress(row.s)
                }
                Label {
                    width: parent.width
                    text: page.view === "now" ? page.lib.stateLabel(row.s) + " · " + page.lib.streamLine(row.s)
                        : page.historyLine(row.s)
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: page.lib.transcoding(row.s) ? Theme.highlightColor : Theme.secondaryColor
                }
            }
            onClicked: if (page.view === "now") openMenu()
        }

        footer: Item {
            width: list.width
            height: page.view === "history" && page.history.length > 0 && page.historyMore ? Theme.itemSizeLarge : 0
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
