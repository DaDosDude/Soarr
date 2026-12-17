import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Prowlarr.js" as Prowlarr
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../js/Nzbget.js" as Nzbget
import "../../js/Sab.js" as Sab
import "../../js/Torrent.js" as Torrent

// Search all of Prowlarr's indexers at once. A result's menu: "Grab with Prowlarr" (its own download client), or
// "Send to <downloader>": the release's link straight to one of the user's downloaders of the right kind.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var results: []
    property bool searching: false
    property string searchError: ""
    property string lastTerm: ""
    property int generation: 0

    function search(term) {
        term = String(term || "").trim()
        if (term.length < 2) return
        lastTerm = term
        var gen = ++generation
        searching = true
        searchError = ""
        Prowlarr.search(Api, service, term, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            searching = false
            searchError = ok ? "" : err
            results = ok ? d : []
        })
    }

    // The release's link to one of the user's downloaders (NZBGet / SABnzbd fetch the NZB, a torrent client the
    // torrent or magnet link)
    function send(r, dl) {
        var link = Prowlarr.linkFor(Api.webUrl(service), r)
        if (!link) return app.notify(qsTr("This result has no download link"))
        var done = app.reportFor(dl, qsTr("Sent to %1: %2").arg(dl.name).arg(r.title))
        if (dl.type === "nzbget") Nzbget.appendUrl(Api, dl, link, r.title, "", done)
        else if (dl.type === "sabnzbd") Sab.addUrl(Api, dl, link, r.title, "", done)
        else Torrent.add(Api, dl, false, link, null, false, done)
    }

    function grab(r) {
        Prowlarr.grab(Api, service, r, function(ok, st, d, err) {
            app.notify(ok ? qsTr("Sent to the download client: %1").arg(r.title) : err)
        })
    }

    function line(r) {
        var p = [r.indexer || "", Format.bytes(r.size || 0)]
        var age = r.ageHours !== undefined ? Format.age(r.ageHours) : ""
        if (age) p.push(age)
        if (r.protocol === "torrent" && r.seeders !== undefined) p.push(r.seeders === 1 ? qsTr("1 seeder") : qsTr("%1 seeders").arg(r.seeders))
        return p.filter(function(x) { return x }).join(" · ")
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.results

        header: Column {
            width: view.width
            PageHeader { title: qsTr("Search all indexers"); description: page.service.name }
            SearchField {
                id: field
                width: parent.width
                placeholderText: qsTr("Search releases")
                inputMethodHints: Qt.ImhNoAutoUppercase
                focus: true
                EnterKey.iconSource: "image://theme/icon-m-search"
                EnterKey.onClicked: { Qt.inputMethod.commit(); page.search(text); focus = false }
            }
        }

        ViewPlaceholder {
            enabled: !page.searching && page.results.length === 0 && page.lastTerm.length > 0
            text: page.searchError ? qsTr("Search failed") : qsTr("Nothing found")
            hintText: page.searchError
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            readonly property var release: modelData
            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Grab with Prowlarr")
                        onClicked: page.grab(row.release)
                    }
                    Repeater {
                        model: Prowlarr.downloadersFor(Services.services, row.release)
                        MenuItem {
                            text: qsTr("Send to %1").arg(modelData.name)
                            onClicked: page.send(row.release, modelData)
                        }
                    }
                }
            }
            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.title || ""
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: page.line(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
            }
            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.searching
    }
}
