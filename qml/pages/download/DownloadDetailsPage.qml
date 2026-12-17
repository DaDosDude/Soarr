import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Torrent.js" as Torrent
import "../../js/Nzbget.js" as Nzbget
import "../../js/Sab.js" as Sab
import "../../js/Format.js" as Format
import "../../components"

// One download's details, what its line doesn't show: a torrent's files, trackers and peers (qBittorrent,
// Transmission, Deluge); an NZBGet download's files and its own log (why post-processing failed or is stuck);
// a SABnzbd download's files, or a finished one's stage log. From the downloader pages' row menus.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string itemId
    property string title
    property var historySlot: null        // SABnzbd history: the slot (its stage log)
    property var details: ({ files: [], trackers: [], peers: [], log: [] })
    property bool loading: true
    property string loadError: ""
    property int generation: 0

    function load() {
        var gen = ++generation
        loading = true
        var got = function(ok, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            loading = false
            loadError = ok ? "" : err
            if (d) details = { files: d.files || [], trackers: d.trackers || [], peers: d.peers || [], log: d.log || [] }
        }
        if (Torrent.isTorrent(service.type)) Torrent.details(Api, service, itemId, got)
        else if (service.type === "nzbget") Nzbget.details(Api, service, itemId, got)
        else Sab.details(Api, service, itemId, historySlot, got)
    }
    Component.onCompleted: load()

    Timer {          // a torrent's peers and progress change by the second
        interval: 5000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active && Torrent.isTorrent(page.service.type)
        onTriggered: page.load()
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Details"); description: page.title }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !!page.loadError
                text: page.loadError
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }

            // Log first: it says what went wrong
            SectionHeader { text: qsTr("Log"); visible: page.details.log.length > 0 }
            Repeater {
                model: page.details.log
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * Theme.horizontalPageMargin
                    text: (modelData.time > 0 ? Qt.formatTime(new Date(modelData.time * 1000), "HH:mm") + "  " : "") + modelData.text
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: modelData.kind === "ERROR" ? Theme.errorColor
                         : modelData.kind === "WARNING" ? Theme.highlightColor : Theme.secondaryColor
                }
            }

            SectionHeader { text: qsTr("Files (%1)").arg(page.details.files.length); visible: page.details.files.length > 0 }
            Repeater {
                model: page.details.files
                Column {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * Theme.horizontalPageMargin
                    spacing: Theme.paddingSmall / 2
                    Label {
                        width: parent.width
                        text: modelData.name
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    ThinProgress { width: parent.width; value: modelData.progress || 0 }
                    Label {
                        text: Format.bytes(modelData.size) + " · " + Math.round((modelData.progress || 0) * 100) + " %"
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                    }
                    Item { width: 1; height: Theme.paddingSmall }
                }
            }

            SectionHeader { text: qsTr("Trackers"); visible: page.details.trackers.length > 0 }
            Repeater {
                model: page.details.trackers
                Column {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * Theme.horizontalPageMargin
                    Label {
                        width: parent.width
                        text: modelData.url
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    Label {
                        width: parent.width
                        text: [modelData.status,
                               modelData.seeds >= 0 ? Format.seedsPeers(modelData.seeds, modelData.peers) : "",
                               modelData.message].filter(function(x) { return !!x }).join(" · ")
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: /not working|error/i.test(modelData.status + modelData.message) ? Theme.errorColor : Theme.secondaryColor
                    }
                    Item { width: 1; height: Theme.paddingSmall }
                }
            }

            SectionHeader {
                text: qsTr("Peers (%1)").arg(page.details.peers.length)
                visible: Torrent.isTorrent(page.service.type) && !page.loading
            }
            Repeater {
                model: page.details.peers
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * Theme.horizontalPageMargin
                    text: [modelData.client || modelData.address, Math.round((modelData.progress || 0) * 100) + " %",
                           modelData.down > 0 ? "↓ " + Format.speed(modelData.down) : "",
                           modelData.up > 0 ? "↑ " + Format.speed(modelData.up) : ""].filter(function(x) { return !!x }).join(" · ")
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !page.loading && !page.loadError && !page.details.files.length && !page.details.log.length
                         && !page.details.trackers.length && !Torrent.isTorrent(page.service.type)
                text: qsTr("Nothing more to show for this download")
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
            }
        }
        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && !page.details.files.length && !page.details.log.length
    }
}
