import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Manga.js" as Manga
import "../../js/Tankarr.js" as Tankarr

// A manga from Discover → Manga: cover, year, status, volumes, score, genres, authors and description from AniList.
// The same series in the user's Tankarr (its catalogue search, matched on the AniList id): add it, or open it when
// it is in the library.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var seed: ({})                  // the tile: {anilistId, title, poster, inLibrary, libraryItem}
    property string serviceId: ""            // the Tankarr Discover adds to
    readonly property var service: Services.services.length >= 0 ? Services.get(serviceId) : ({})
    property var info: null
    property bool loading: true
    property string loadError: ""
    property var match: null                 // Tankarr's catalogue entry for it (null: not found / not looked up yet)
    property bool matching: false
    property string matchError: ""
    property bool adding: false
    property bool added: false
    readonly property bool inLibrary: added || !!(match && match.in_library)

    function alive() { return typeof page !== "undefined" && page }

    Component.onCompleted: Manga.details(Api, seed.anilistId, function(ok, d, err) {
        if (!alive()) return
        loading = false
        loadError = ok ? "" : err
        if (!ok) return
        info = d
        if (service.id) lookUp()
    })

    function lookUp() {
        matching = true
        Manga.tankarrMatch(Api, service, info, seed.anilistId, function(ok, hit, err) {
            if (!alive()) return
            matching = false
            matchError = ok ? (hit ? "" : qsTr("Tankarr's catalogue doesn't have this title")) : err
            match = hit
        })
    }

    function add() {
        if (!match) return
        var svc = service, title = (info && info.title) || seed.title
        adding = true
        Tankarr.add(Api, svc, match, "all", "automatic", true, function(ok, st, d, err) {
            if (alive()) { page.adding = false; if (ok) page.added = true }
            app.notify(ok ? qsTr("Added %1 to %2").arg(title).arg(svc.name) : err)
            if (ok) app.store.touched(svc)
        })
    }

    function openInTankarr() {
        var id = match && match.library_manga_id
        if (!id) return app.notify(qsTr("Open it from Tankarr's library"))
        pageStack.push(Qt.resolvedUrl("TankarrSeriesPage.qml"), { service: service, seriesId: id, info: { title: match.title } })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        PullDownMenu {
            visible: !!(page.info && page.info.url)
            MenuItem {
                text: qsTr("Open on AniList")
                onClicked: Qt.openUrlExternally(page.info.url)
            }
        }

        Column {
            id: col
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: (page.info && page.info.title) || page.seed.title || ""
                description: page.info ? [page.info.kind, page.info.year ? String(page.info.year) : ""].filter(function(x) { return !!x }).join(" · ") : ""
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
                    InfoLabel { label: qsTr("Authors"); value: page.info ? page.info.authors.join(", ") : "" }
                    InfoLabel { label: qsTr("Status"); value: page.info ? Manga.statusLabel(page.info.status) : "" }
                    InfoLabel { label: qsTr("Volumes"); value: page.info && page.info.volumes ? String(page.info.volumes) : "" }
                    InfoLabel { label: qsTr("Score"); value: page.info && page.info.rating ? "★ " + page.info.rating : "" }
                    InfoLabel { label: qsTr("In library"); value: page.inLibrary ? qsTr("Yes") : ""; visible: page.inLibrary }
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!page.service.id && !page.inLibrary && !!page.match
                enabled: !page.adding
                text: qsTr("Add to %1").arg(page.service.name || "Tankarr")
                onClicked: page.add()
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!page.service.id && page.inLibrary && !!(page.match && page.match.library_manga_id)
                text: qsTr("Open in %1").arg(page.service.name || "Tankarr")
                onClicked: page.openInTankarr()
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Small
                running: page.matching
                visible: running
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: !page.service.id ? qsTr("Add a Tankarr service to add manga.") : page.matchError
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !!page.info && page.info.genres.length > 0
                text: page.info ? page.info.genres.join(" · ") : ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.loadError || (page.info ? page.info.description : "")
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
