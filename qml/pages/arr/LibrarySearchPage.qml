import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../components"

// One search over every library (Sonarr, Radarr, Lidarr, Whisparr, Chaptarr): the titles found, under their
// service, from the libraries Soarr holds (app.store; loaded here when older than 5 minutes). Typing sends no
// requests. A tap opens the item's page.
Page {
    id: page
    allowedOrientations: Orientation.All

    property string search: ""
    readonly property var arrs: Services.services.filter(function(s) { return Arr.isArr(s) })
    readonly property bool loading: arrs.some(function(s) { return app.store.library(s.id).loading })
    readonly property var failed: arrs.filter(function(s) {
        var l = app.store.library(s.id)
        return !!l.error && !l.items.length
    })
    property int found: 0
    readonly property int perService: 50

    Component.onCompleted: arrs.forEach(function(s) { app.store.loadLibrary(s, 300000) })

    // The view's model is a ListModel changed in place: a new model would rebuild the header with the
    // SearchField in it, which then loses focus (the keyboard closes after every keystroke)
    function apply() {
        var t = search.trim().toLowerCase()
        results.clear()
        found = 0
        if (!t) return
        arrs.forEach(function(svc) {
            var hits = app.store.library(svc.id).items.filter(function(x) {
                return String(x.title || "").toLowerCase().indexOf(t) >= 0
                       || String(x.sortTitle || "").toLowerCase().indexOf(t) >= 0
            })
            hits.sort(function(a, b) { return Arr.sortKey(a) < Arr.sortKey(b) ? -1 : Arr.sortKey(a) > Arr.sortKey(b) ? 1 : 0 })
            found += hits.length
            hits.slice(0, page.perService).forEach(function(x) {
                results.append({ sid: svc.id, section: svc.name || "", itemId: x.id })
            })
        })
    }
    onSearchChanged: applyTimer.restart()
    Timer { id: applyTimer; interval: 200; onTriggered: page.apply() }
    Connections {
        target: app.store
        onLibrariesChanged: if (page.search.trim()) applyTimer.restart()
    }

    function itemOf(sid, id) {
        var list = app.store.library(sid).items
        for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i]
        return null
    }
    function open(sid, id) {
        var svc = Services.get(sid), item = itemOf(sid, id)
        if (svc.id && item) pageStack.push(Qt.resolvedUrl(Arr.detailPage(svc)), { service: svc, item: item })
    }

    ListModel { id: results }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: results

        header: Column {
            width: view.width
            PageHeader { title: qsTr("Search libraries") }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Series, movies, artists, authors")
                inputMethodHints: Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
                onTextChanged: page.search = text
                Component.onCompleted: forceActiveFocus()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.failed.length > 0
                text: qsTr("Not searched (couldn't load): %1").arg(page.failed.map(function(s) { return s.name }).join(", "))
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.errorColor
            }
        }

        section.property: "section"
        section.delegate: SectionHeader { text: section }

        ViewPlaceholder {
            enabled: results.count === 0 && !page.loading
            text: page.arrs.length === 0 ? qsTr("No libraries")
                  : page.search.trim() ? qsTr("Nothing found") : qsTr("Search all your libraries")
            hintText: page.arrs.length === 0 ? qsTr("Add Sonarr, Radarr, Lidarr, Whisparr or Chaptarr first")
                      : page.search.trim() ? "" : qsTr("Type part of a title")
        }

        delegate: ListItem {
            id: row
            readonly property var svc: Services.get(model.sid)
            readonly property var entry: page.itemOf(model.sid, model.itemId) || ({})
            contentHeight: Theme.itemSizeLarge
            onClicked: page.open(model.sid, model.itemId)

            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: Arr.isLidarr(row.svc) ? height : Math.round(height * 2 / 3)
                source: Arr.poster(Api, row.svc, row.entry, true)
            }
            Column {
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: row.entry.title || ""
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [row.entry.year || "", row.entry.monitored === false ? qsTr("Unmonitored") : ""]
                          .filter(function(x) { return !!x }).join(" · ")
                    visible: text.length > 0
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }

        footer: Label {
            x: Theme.horizontalPageMargin
            width: view.width - 2 * Theme.horizontalPageMargin
            height: visible ? implicitHeight + Theme.paddingLarge : 0
            visible: page.found > results.count
            text: qsTr("Showing the first %1 per library: type more to narrow it down").arg(page.perService)
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryHighlightColor
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && results.count === 0
    }
}
