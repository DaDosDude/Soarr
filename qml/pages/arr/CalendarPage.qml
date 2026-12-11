import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../components"

// What airs / comes out when: episodes (Sonarr) and movie release dates (Radarr) of the given servers,
// merged, one section per day. Yesterday up to four weeks ahead; more on request.
// Shown inside Soarr only: nothing goes to the device calendar.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var services: []           // *arr service maps; empty: all configured ones
    readonly property var servers: services.length ? services : Services.services.filter(function(s) {
        return Arr.isArr(s)
    })
    property var rows: []               // merged Arr.calendarRows of every server
    property var errors: []             // "Name: error" per server that failed
    property var start: null            // first day (local midnight)
    property var end: null              // day after the last loaded day
    property bool loading: false
    property int generation: 0
    readonly property int weeks: 4
    readonly property var showServer: serverNames()

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    // Server name in the rows only when two servers of one type are shown
    function serverNames() {
        var count = {}, out = {}
        servers.forEach(function(s) { count[s.type] = (count[s.type] || 0) + 1 })
        servers.forEach(function(s) { if (count[s.type] > 1) out[s.id] = s.name })
        return out
    }

    function midnight(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n) }

    function reload() {
        generation++
        rows = []
        errors = []
        start = addDays(midnight(new Date()), -1)
        end = start
        loading = false
        loadMore()
    }

    function loadMore() {
        if (loading) return
        // First load: yesterday + four weeks from today; then four weeks at a time
        var gen = generation, from = end, to = addDays(end, weeks * 7 + (end.getTime() === start.getTime() ? 1 : 0))
        var list = servers, left = list.length, found = [], failed = []
        if (!left) return
        loading = true
        list.forEach(function(svc) {
            Arr.calendar(Api, svc, from, to, function(ok, r, err) {
                if (!alive(gen)) return
                if (ok) found = found.concat(r)
                else failed.push(svc.name + ": " + err)
                if (--left) return
                loading = false
                rows = Arr.mergeCalendar(rows.concat(found))
                errors = failed
                end = to
                fill()
            })
        })
    }

    function fill() {
        calModel.clear()
        for (var i = 0; i < rows.length; i++)
            calModel.append({ idx: i, day: rows[i].day })
    }

    function dayLabel(key) {
        var p = key.split("-")
        var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]))
        var today = midnight(new Date())
        var diff = Math.round((d.getTime() - today.getTime()) / 86400000)
        if (diff === 0) return qsTr("Today")
        if (diff === 1) return qsTr("Tomorrow")
        if (diff === -1) return qsTr("Yesterday")
        return Qt.formatDate(d, diff > 0 && diff < 7 ? "dddd" : "dddd d MMMM")
    }

    function serviceOf(r) {
        for (var i = 0; i < servers.length; i++)
            if (servers[i].id === r.sid) return servers[i]
        return null
    }

    function detail(r) {
        var svc = serviceOf(r)
        if (!svc) return
        // The library copy is the fuller one (statistics); the detail page reloads it anyway
        var item = r.item, lib = app.store.library(svc.id).items
        for (var i = 0; i < lib.length; i++)
            if (lib[i].id === r.itemId) { item = lib[i]; break }
        pageStack.push(Qt.resolvedUrl(Arr.detailPage(svc)),
                       { service: svc, item: item })
    }

    function search(r) {
        var svc = serviceOf(r)
        if (!svc) return
        var done = app.reportFor(svc, qsTr("Search started"))
        if (r.kind === "episode") Arr.searchEpisodes(Api, svc, [r.id], done)
        else if (r.kind === "album") Arr.searchAlbums(Api, svc, [r.id], done)
        else if (r.kind === "book") Arr.searchBooks(Api, svc, [r.id], done)
        else Arr.searchItem(Api, svc, r.id, done)
    }

    function stateText(r) {
        switch (r.state) {
        case "downloaded": return qsTr("Downloaded")
        case "missing": return qsTr("Missing")
        case "unmonitored": return qsTr("Not monitored")
        }
        return r.time >= 0 ? Qt.formatTime(new Date(r.time), "hh:mm") : ""
    }

    Component.onCompleted: reload()

    Connections {
        target: Services
        onServicesChanged: page.reload()
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: ListModel { id: calModel }

        header: Column {
            width: view.width
            PageHeader {
                title: qsTr("Calendar")
                description: page.servers.length === 1 ? page.servers[0].name : ""
            }
            Repeater {
                model: page.rows.length ? page.errors : []
                Label {
                    x: Theme.horizontalPageMargin
                    width: view.width - 2 * Theme.horizontalPageMargin
                    text: modelData
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.errorColor
                }
            }
        }

        section.property: "day"
        section.delegate: SectionHeader { text: page.dayLabel(section) }

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: app.openSettings()
            }
            MenuItem {
                text: qsTr("Services")
                onClicked: app.goServices()
            }
            MenuItem {
                text: qsTr("Discover")
                visible: app.discoverOn
                onClicked: app.openDiscover()
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.reload()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.rows.length === 0
            text: page.servers.length === 0 ? qsTr("No Sonarr, Radarr, Lidarr or Whisparr")
                  : page.errors.length ? qsTr("Can't load the calendar") : qsTr("Nothing coming up")
            hintText: page.servers.length === 0 ? qsTr("Add one on the start page")
                      : page.errors.length ? page.errors.join("\n")
                      : page.end ? qsTr("Nothing until %1").arg(Qt.formatDate(page.addDays(page.end, -1), "d MMMM")) : ""
        }

        delegate: ListItem {
            id: row
            readonly property var r: page.rows[idx] || ({})
            contentHeight: Theme.itemSizeLarge

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: row.r.kind === "episode" ? qsTr("Open series") : row.r.kind === "album" ? qsTr("Open artist")
                              : row.r.kind === "book" ? qsTr("Open author") : qsTr("Open movie")
                        onClicked: page.detail(row.r)
                    }
                    MenuItem {
                        text: qsTr("Search")
                        visible: row.r.state !== "downloaded"
                        onClicked: page.search(row.r)
                    }
                }
            }

            PosterImage {
                id: poster
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.itemSizeLarge - 2 * Theme.paddingSmall
                width: Math.round(height * 2 / 3)
                source: page.serviceOf(row.r) ? Arr.poster(Api, page.serviceOf(row.r), row.r.item, true) : ""
            }

            Column {
                anchors {
                    left: poster.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: row.r.title || ""
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: row.r.subtitle || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    text: [page.stateText(row.r), page.showServer[row.r.sid] || ""]
                          .filter(function(x) { return x }).join(" · ")
                    visible: text.length > 0
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.r.state === "missing" ? Theme.errorColor
                           : row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }

            onClicked: page.detail(r)
        }

        footer: Item {
            width: view.width
            height: page.servers.length && page.errors.length < page.servers.length ? Theme.itemSizeLarge : 0
            Button {
                anchors.centerIn: parent
                visible: !page.loading && parent.height > 0
                text: qsTr("Load %n more weeks", "", page.weeks)
                onClicked: page.loadMore()
            }
            BusyIndicator {
                anchors.centerIn: parent
                running: page.loading && page.rows.length > 0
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
