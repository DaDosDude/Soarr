import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Comics.js" as Comics
import "../../js/Mylar.js" as Mylar

// A comic series from Discover → Comics: cover, year, publisher, issues and description from ComicVine. Add it to
// the user's Mylar3 (ComicVine's volume id is Mylar3's comic id), or open it there when it is in the library.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var seed: ({})                  // the tile: {volumeId, title, poster, inLibrary, libraryItem}
    property string serviceId: ""            // the Mylar3 Discover adds to
    readonly property var service: Services.services.length >= 0 ? Services.get(serviceId) : ({})
    property var info: null
    property bool loading: true
    property string loadError: ""
    property bool adding: false
    property bool added: !!seed.inLibrary

    Component.onCompleted: Comics.details(Api, seed.volumeId, function(ok, d, err) {
        if (typeof page === "undefined" || !page) return
        loading = false
        loadError = ok ? "" : err
        if (ok) info = d
    })

    function add() {
        if (!service.id) return app.notify(qsTr("Add a Mylar3 service to add comics"))
        var svc = service, title = (info && info.title) || seed.title
        adding = true
        Mylar.add(Api, svc, seed.volumeId, function(ok, st, d, err) {
            if (typeof page !== "undefined" && page) { page.adding = false; if (ok) page.added = true }
            app.notify(ok ? qsTr("Added %1 to %2").arg(title).arg(svc.name) : err)
            if (ok) app.store.touched(svc)
        })
    }

    function openInMylar() {
        pageStack.push(Qt.resolvedUrl("MylarComicPage.qml"), { service: service, comicId: seed.volumeId,
                                                               comic: seed.libraryItem || ({ name: seed.title }) })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        PullDownMenu {
            visible: !!(page.info && page.info.url)
            MenuItem {
                text: qsTr("Open on ComicVine")
                onClicked: Qt.openUrlExternally(page.info.url)
            }
        }

        Column {
            id: col
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: (page.info && page.info.title) || page.seed.title || ""
                description: page.info && page.info.year ? String(page.info.year) : ""
            }
            Item {
                width: parent.width
                height: Math.max(cover.height, facts.height)
                PosterImage {
                    id: cover
                    x: Theme.horizontalPageMargin
                    width: Theme.itemSizeHuge * 1.4
                    height: Math.round(width * 1.5)
                    source: (page.info && page.info.poster) || page.seed.poster || ""
                }
                Column {
                    id: facts
                    anchors { left: cover.right; leftMargin: Theme.paddingLarge; right: parent.right; rightMargin: Theme.horizontalPageMargin }
                    spacing: Theme.paddingSmall
                    InfoLabel { label: qsTr("Publisher"); value: page.info ? page.info.publisher : "" }
                    InfoLabel { label: qsTr("Issues"); value: page.info && page.info.issues ? String(page.info.issues) : "" }
                    InfoLabel { label: qsTr("Latest"); value: page.info ? page.info.lastIssue : "" }
                    InfoLabel { label: qsTr("In library"); value: page.added ? qsTr("Yes") : ""; visible: page.added }
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!page.service.id && !page.added
                enabled: !page.adding
                text: qsTr("Add to %1").arg(page.service.name || "Mylar3")
                onClicked: page.add()
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!page.service.id && page.added && !!page.seed.inLibrary
                text: qsTr("Open in %1").arg(page.service.name || "Mylar3")
                onClicked: page.openInMylar()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !page.service.id
                text: qsTr("Add a Mylar3 service to add comics.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.loadError || (page.info ? page.info.description || page.info.deck : "")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: page.loadError ? Theme.errorColor : Theme.highlightColor
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: page.loading
                visible: running
            }
        }
        VerticalScrollDecorator { }
    }
}
