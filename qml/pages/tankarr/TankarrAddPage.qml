import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Tankarr.js" as Tankarr

// Add a series to Tankarr: search its catalogue (the search goes only to the user's Tankarr), pick how to monitor
// (all, future, existing, when complete, none) and in what units (automatic, volumes, chapters), then add; Tankarr
// searches for it at once. Series in the library are marked.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var results: []
    property bool searching: false
    property string searchError: ""
    property string lastTerm: ""
    property int generation: 0
    property string monitor: "all"
    property string unit: "automatic"
    property var added: ({})                 // result id -> true

    function search(term) {
        term = String(term || "").trim()
        if (term.length < 2) return
        lastTerm = term
        var gen = ++generation
        searching = true
        searchError = ""
        Tankarr.find(Api, service, term, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            searching = false
            searchError = ok ? "" : err
            results = ok ? d : []
        })
    }

    function add(r) {
        var svc = service
        Tankarr.add(Api, svc, r, monitor, unit, true, function(ok, st, d, err) {
            app.notify(ok ? qsTr("Added %1").arg(r.title || "") : err)
            if (ok) app.store.touched(svc)
            if (!ok || typeof page === "undefined" || !page) return
            var a = {}
            for (var k in page.added) a[k] = page.added[k]
            a[r.id] = true
            page.added = a
        })
    }

    readonly property var monitorLabels: {
        var l = {}
        Tankarr.MONITOR_MODES.forEach(function(m) { l[m] = Tankarr.monitorLabel(m) })
        return l
    }
    readonly property var unitLabels: {
        var l = {}
        Tankarr.UNITS.forEach(function(u) { l[u] = Tankarr.unitLabel(u) })
        return l
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.results

        header: Column {
            width: view.width
            PageHeader { title: qsTr("Add series"); description: page.service.name }
            Row {
                width: parent.width
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Monitor")
                    keys: Tankarr.MONITOR_MODES
                    labels: page.monitorLabels
                    value: page.monitor
                    onPicked: page.monitor = key
                }
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Download as")
                    keys: Tankarr.UNITS
                    labels: page.unitLabels
                    value: page.unit
                    onPicked: page.unit = key
                }
            }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Manga or comic title")
                inputMethodHints: Qt.ImhNoAutoUppercase
                focus: true
                text: page.lastTerm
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
            readonly property var r: modelData
            readonly property bool owned: !!r.in_library || !!page.added[r.id]
            contentHeight: Theme.itemSizeExtraLarge
            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: row.owned ? qsTr("In the library") : qsTr("Add to %1").arg(page.service.name)
                        enabled: !row.owned
                        onClicked: page.add(row.r)
                    }
                }
            }
            onClicked: openMenu()
            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: row.r.cover_url || ""
            }
            Column {
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: (row.r.title || "") + (row.r.year ? " (" + row.r.year + ")" : "")
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [row.r.work_type || "", (row.r.authors || []).slice(0, 2).join(", "),
                           row.r.volume_count ? qsTr("%1 volumes").arg(row.r.volume_count) : "",
                           row.owned ? qsTr("In library") : ""].filter(function(x) { return !!x }).join(" · ")
                    visible: text.length > 0
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.owned ? Theme.highlightColor : Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.searching
    }
}
