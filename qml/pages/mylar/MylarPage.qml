import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Mylar.js" as Mylar

// Mylar3: the comics in the library (cover through Mylar3, year, publisher, issues, paused). A tap opens a comic;
// the search field filters by name. Pull-down: web interface, wanted / this week / history, refresh, add a comic
// (most used, at the bottom).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var all: []
    property bool loading: false
    property string loadError: ""
    property string filter: ""
    property int generation: 0
    readonly property string base: Api.webUrl(service)

    function load() {
        var gen = ++generation
        loading = true
        Mylar.library(Api, service, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            loading = false
            loadError = ok ? "" : err
            if (ok) { all = d; apply() }
        })
    }

    // The view's model is a ListModel changed in place: a new model would rebuild the header with the search
    // field in it, which then loses focus
    function apply() {
        var t = filter.trim().toLowerCase()
        rows.clear()
        all.forEach(function(c, i) {
            if (!t || String(c.name || "").toLowerCase().indexOf(t) >= 0) rows.append({ idx: i })
        })
    }
    onFilterChanged: apply()
    onStatusChanged: if (status === PageStatus.Active && all.length) load()      // back from a comic: changes show
    Component.onCompleted: load()

    ListModel { id: rows }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: rows

        PullDownMenu {
            MenuItem {
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                text: qsTr("History")
                onClicked: pageStack.push(Qt.resolvedUrl("MylarListPage.qml"), { service: page.service, view: "history" })
            }
            MenuItem {
                text: qsTr("This week")
                onClicked: pageStack.push(Qt.resolvedUrl("MylarListPage.qml"), { service: page.service, view: "upcoming" })
            }
            MenuItem {
                text: qsTr("Wanted")
                onClicked: pageStack.push(Qt.resolvedUrl("MylarListPage.qml"), { service: page.service, view: "wanted" })
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
            MenuItem {
                text: qsTr("Add comic")
                onClicked: pageStack.push(Qt.resolvedUrl("MylarAddPage.qml"), { service: page.service })
            }
        }

        header: Column {
            width: view.width
            PageHeader {
                title: page.service.name
                ServiceIcon {
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: page.loading && !page.all.length ? ""
                           : page.all.length === 1 ? qsTr("1 comic") : qsTr("%1 comics").arg(page.all.length)
            }
            SearchField {
                width: parent.width
                visible: page.all.length > 8
                placeholderText: qsTr("Filter")
                inputMethodHints: Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
                onTextChanged: page.filter = text
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && rows.count === 0
            text: page.loadError ? qsTr("Can't load comics") : page.filter ? qsTr("Nothing found") : qsTr("No comics yet")
            hintText: page.loadError || (page.filter ? "" : qsTr("Pull down to add one"))
        }

        delegate: ListItem {
            id: row
            readonly property var c: page.all[model.idx] || ({})
            contentHeight: Theme.itemSizeExtraLarge
            onClicked: pageStack.push(Qt.resolvedUrl("MylarComicPage.qml"), { service: page.service, comicId: row.c.id, comic: row.c })

            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: Mylar.cover(page.base, page.service, row.c.id)
            }
            Column {
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: row.c.name || ""
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Mylar.comicLine(row.c)
                    visible: text.length > 0
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: [row.c.status && row.c.status !== "Active" ? Mylar.statusLabel(row.c.status) : "",
                           row.c.latestIssue ? qsTr("Latest %1").arg(Mylar.issueNo(row.c.latestIssue)) : ""]
                          .filter(function(x) { return !!x }).join(" · ")
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.c.status === "Paused" || row.c.status === "Error" ? Theme.highlightColor : Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && !page.all.length
    }
}
