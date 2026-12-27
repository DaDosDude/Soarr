import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Mylar.js" as Mylar
import "../../js/Format.js" as Format

// Mylar3's lists: wanted issues (search one, skip one; pull-down: search all wanted), this week's issues of the
// comics in the library, and what was sent to a downloader (history). A row opens its comic.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property string view: "wanted"           // wanted | upcoming | history
    property var rows: []
    property bool loading: false
    property string loadError: ""
    property bool searching: false
    property int generation: 0
    readonly property string base: Api.webUrl(service)

    function load() {
        var gen = ++generation
        loading = true
        var fn = view === "history" ? Mylar.history : view === "upcoming" ? Mylar.upcoming : Mylar.wanted
        fn(Api, service, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            loading = false
            loadError = ok ? "" : err
            rows = ok ? d : []
        })
    }
    function setView(v) { view = v; rows = []; load() }
    Component.onCompleted: load()

    function searchAll() {
        var svc = service
        searching = true
        app.notify(qsTr("Searching for all wanted issues"))
        Mylar.searchWanted(Api, svc, function(ok, st, d, err) {
            if (typeof page !== "undefined" && page) { page.searching = false; if (ok) page.load() }
            app.notify(ok ? qsTr("Search for wanted issues done") : err)
            if (ok) app.store.touched(svc)
        })
    }

    function issueAction(r, wanting) {
        var svc = service, name = (r.ComicName || "") + " " + Mylar.issueNo(r.Issue_Number || r.IssueNumber)
        ;(wanting ? Mylar.want : Mylar.skip)(Api, svc, r.IssueID, function(ok, st, d, err) {
            app.notify(ok ? (wanting ? qsTr("Searching for %1").arg(name) : qsTr("Skipped: %1").arg(name)) : err)
            if (ok) app.store.touched(svc)
            if (ok && typeof page !== "undefined" && page) page.load()
        })
    }

    function title(r) { return [r.DisplayComicName || r.ComicName || "", Mylar.issueNo(r.Issue_Number || r.IssueNumber)].filter(function(x) { return !!x }).join(" ") }
    function line(r) {
        if (view === "history")
            return [Mylar.statusLabel(r.Status), r.Provider || "", r.Size > 0 ? Format.bytes(Number(r.Size)) : "",
                    r.DateAdded ? Format.relativeDate(String(r.DateAdded).replace(" ", "T")) : ""].filter(function(x) { return !!x }).join(" · ")
        return [r.IssueName || "", r.IssueDate || r.ReleaseDate || "", view === "upcoming" ? Mylar.statusLabel(r.Status) : ""]
               .filter(function(x) { return !!x && x !== "0000-00-00" }).join(" · ")
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.rows

        PullDownMenu {
            busy: page.searching
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
            MenuItem {
                text: qsTr("Search all wanted")
                visible: page.view === "wanted"
                enabled: !page.searching && page.rows.length > 0
                onClicked: page.searchAll()
            }
        }

        header: Column {
            width: list.width
            PageHeader {
                title: page.view === "history" ? qsTr("History") : page.view === "upcoming" ? qsTr("This week") : qsTr("Wanted")
                description: page.service.name
            }
            ChoiceButton {
                width: parent.width
                label: qsTr("Show")
                keys: ["wanted", "upcoming", "history"]
                labels: ({ wanted: qsTr("Wanted"), upcoming: qsTr("This week"), history: qsTr("History") })
                value: page.view
                onPicked: page.setView(key)
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.rows.length === 0
            text: page.loadError ? qsTr("Can't load from Mylar3")
                : page.view === "wanted" ? qsTr("Nothing wanted") : page.view === "upcoming" ? qsTr("Nothing this week")
                : qsTr("Nothing downloaded yet")
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            readonly property var r: modelData
            contentHeight: Theme.itemSizeLarge
            menu: page.view === "wanted" ? wantedMenu : null
            Component {
                id: wantedMenu
                ContextMenu {
                    MenuItem { text: qsTr("Search"); onClicked: page.issueAction(row.r, true) }
                    MenuItem { text: qsTr("Skip"); onClicked: page.issueAction(row.r, false) }
                    MenuItem {
                        text: qsTr("Open comic")
                        onClicked: pageStack.push(Qt.resolvedUrl("MylarComicPage.qml"), { service: page.service, comicId: String(row.r.ComicID),
                                                                                          comic: { name: row.r.ComicName } })
                    }
                }
            }
            onClicked: page.view === "wanted" ? openMenu()
                     : pageStack.push(Qt.resolvedUrl("MylarComicPage.qml"), { service: page.service, comicId: String(row.r.ComicID),
                                                                              comic: { name: row.r.DisplayComicName || row.r.ComicName } })
            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: Mylar.cover(page.base, page.service, row.r.ComicID)
            }
            Column {
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: page.title(row.r)
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: page.line(row.r)
                    visible: text.length > 0
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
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
