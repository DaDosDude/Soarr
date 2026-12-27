import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Mylar.js" as Mylar

// Add a comic to Mylar3: search by name (Mylar3 asks ComicVine with its own key, so the search goes only to the
// user's Mylar3), then add one. Results in the library are marked.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var results: []
    property var have: ({})                  // comic id -> true (the library)
    property bool searching: false
    property string searchError: ""
    property string lastTerm: ""
    property int generation: 0

    Component.onCompleted: Mylar.library(Api, service, function(ok, st, list) {
        if (typeof page === "undefined" || !page || !ok) return
        var h = {}
        list.forEach(function(c) { h[String(c.id)] = true })
        page.have = h
    })

    function search(term) {
        term = String(term || "").trim()
        if (term.length < 2) return
        lastTerm = term
        var gen = ++generation
        searching = true
        searchError = ""
        Mylar.find(Api, service, term, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            searching = false
            searchError = ok ? "" : err
            results = ok ? d : []
        })
    }

    function add(r) {
        var svc = service, id = String(r.comicid || r.id || "")
        if (!id) return app.notify(qsTr("This result has no ComicVine id"))
        Mylar.add(Api, svc, id, function(ok, st, d, err) {
            app.notify(ok ? qsTr("Added %1").arg(r.name || "") : err)
            if (ok) app.store.touched(svc)
            if (!ok || typeof page === "undefined" || !page) return
            var h = {}
            for (var k in page.have) h[k] = page.have[k]
            h[id] = true
            page.have = h
        })
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.results

        header: Column {
            width: view.width
            PageHeader { title: qsTr("Add comic"); description: page.service.name }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Comic name")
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
            readonly property bool owned: !!page.have[String(r.comicid || r.id || "")]
            contentHeight: col.height + 2 * Theme.paddingMedium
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
            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: (row.r.name || "") + (row.r.comicyear ? " (" + row.r.comicyear + ")" : "")
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: [row.r.publisher || "", row.r.issues ? (Number(row.r.issues) === 1 ? qsTr("1 issue") : qsTr("%1 issues").arg(row.r.issues)) : "",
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
