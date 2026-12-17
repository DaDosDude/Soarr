import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Sonarr / Radarr entry page: series or movies as a poster gallery or list, with
// search, filter and sort. The overview (queue, wanted, history, health) is attached
// to the right: swipe left.
// The list lives in app.store (loaded once, ~1.6 MB for 350 movies, refreshed quietly
// when reopened); detail and add pages update it there.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    readonly property bool sonarr: Arr.isSonarr(service)
    readonly property bool lidarr: Arr.isLidarr(service)
    readonly property bool chaptarr: Arr.isChaptarr(service)
    readonly property bool counted: sonarr || lidarr || chaptarr   // episodes / tracks / books, and a running/ended status
    readonly property var lib: app.store.libraries[service.id] || ({ items: [], loading: true, error: "", at: 0 })
    readonly property var all: lib.items
    property var shown: []
    readonly property bool loading: lib.loading
    readonly property string loadError: lib.error
    property string filter: "all"
    property string sort: "title"
    property string search: ""
    property int generation: 0
    property var overview: null     // attached ArrHomePage
    property Item searchField: null  // the SearchField in the view header
    readonly property int queueCount: app.store.queueCounts[service.id] !== undefined ? app.store.queueCounts[service.id] : -1
    property bool gallery: Services.setting("arrLibraryView", "gallery") === "gallery"
    // Poster columns: 3 in portrait, more in landscape
    readonly property int columns: Math.max(3, Math.floor(width / (Theme.itemSizeExtraLarge * 1.2)))

    readonly property var filters: counted ? ["all", "monitored", "unmonitored", "missing", "downloaded", "continuing", "ended"]
                                          : ["all", "monitored", "unmonitored", "missing", "downloaded"]
    readonly property var filterLabels: ({
        all: qsTr("All"), monitored: qsTr("Monitored"), unmonitored: qsTr("Unmonitored"),
        missing: qsTr("Missing"), downloaded: qsTr("Downloaded"),
        continuing: qsTr("Continuing"), ended: qsTr("Ended")
    })
    readonly property var sorts: lidarr || chaptarr ? ["title", "added", "size", "next"] : ["title", "added", "year", "size", "next"]
    readonly property var sortLabels: ({
        title: qsTr("Title"), added: qsTr("Recently added"), year: qsTr("Year"),
        size: qsTr("Size on disk"), next: sonarr ? qsTr("Next airing") : lidarr ? qsTr("Next album")
                                                                       : chaptarr ? qsTr("Next book") : qsTr("Next release")
    })
    readonly property var statusLabels: ({
        continuing: qsTr("Continuing"), ended: qsTr("Ended"), upcoming: qsTr("Upcoming"),
        deleted: qsTr("Removed from TheTVDB"), announced: qsTr("Announced"),
        inCinemas: qsTr("In cinemas"), released: qsTr("Released")
    })

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() { app.store.loadLibrary(service, 0) }

    // The view keeps one ListModel of indexes into `shown`. Assigning a new model
    // to a view makes Qt 5.6 rebuild its header, and the SearchField in it loses
    // focus: the keyboard closed after every keystroke.
    function apply() {
        var t = search.trim().toLowerCase()
        var svc = service, f = filter
        var list = Arr.sortList(svc, all.filter(function(i) { return Arr.matches(svc, i, f, t) }), sort)
        var typing = searchField && searchField.activeFocus
        rows.clear()
        shown = list
        var idx = []
        for (var i = 0; i < list.length; i++) idx.push({ idx: i })
        if (idx.length) rows.append(idx)
        // Views can also hand focus to their current item when rows change: take it back.
        if (typing && searchField && !searchField.activeFocus) searchField.forceActiveFocus()
    }

    function subtitle(item) {
        var parts = []
        if (item.year) parts.push(item.year)
        if (sonarr && item.network) parts.push(item.network)
        if ((lidarr || chaptarr) && item.genres && item.genres.length) parts.push(item.genres.slice(0, 2).join(", "))
        if (!counted && item.runtime) parts.push(Format.runtime(item.runtime))
        var next = Arr.nextDate(service, item)
        if (next) parts.push((counted ? qsTr("Next: %1") : qsTr("Out: %1")).arg(Format.relativeDate(next)))
        else if (statusLabels[item.status]) parts.push(statusLabels[item.status])
        return parts.join(" · ")
    }

    function setGallery(on) {
        gallery = on
        Services.setSetting("arrLibraryView", on ? "gallery" : "list")
    }

    // tests: open a picker as if tapped ("show" or "sort")
    function openPicker(which) {
        var h = view.headerItem
        for (var i = 0; h && i < h.children.length; i++) {
            var r = h.children[i]
            if (r.children && r.children.length === 2 && r.children[0].keys !== undefined)
                return (which === "sort" ? r.children[1] : r.children[0]).open()
        }
        return null
    }

    function meta(item) {
        var parts = []
        if (item.year) parts.push(item.year)
        var r = Arr.rating(item)
        if (r) parts.push("★ " + r)
        return parts.join(" · ")
    }

    function openItem(item) {
        if (selecting) return toggle(item.id)
        pageStack.push(Qt.resolvedUrl(Arr.detailPage(service)),
                       { service: service, item: item })
    }

    // --- Several at once (pull-down "Select several"): taps select; the pull-down then monitors, unmonitors,
    // searches or deletes the selection (the *arrs' editor endpoints)
    property bool selecting: false
    property var picked: ({})            // id -> true
    readonly property var pickedIds: Object.keys(picked).map(function(k) { return Number(k) })
    // The selected records (from the library: Chaptarr's calls need them whole)
    function pickedItems() { return all.filter(function(x) { return !!page.picked[x.id] }) }
    function toggle(id) {
        var c = {}
        for (var k in picked) c[k] = picked[k]
        if (c[id]) delete c[id]; else c[id] = true
        picked = c
    }
    function startSelecting() { picked = ({}); selecting = true }
    function stopSelecting() { selecting = false; picked = ({}) }
    function selectAllShown() {
        var c = {}
        shown.forEach(function(x) { c[x.id] = true })
        picked = c
    }
    function done(okText) {
        var svc = service
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.reportFor(svc, okText)(true)
            app.store.loadLibrary(svc, 0)
            if (typeof page !== "undefined" && page) page.stopSelecting()
        }
    }
    function monitorPicked(on) {
        var items = pickedItems()
        Arr.monitorMany(Api, service, items, on, done(on ? qsTr("Monitored: %1").arg(items.length) : qsTr("Unmonitored: %1").arg(items.length)))
    }
    function searchPicked() {
        var items = pickedItems()
        Arr.searchMany(Api, service, items, done(qsTr("Searching: %1").arg(items.length)))
    }
    // The dialog asks whether the files go too; the countdown here can still stop it
    function askDelete() {
        var d = pageStack.push(Qt.resolvedUrl("DeleteManyDialog.qml"), { count: pickedIds.length, service: service })
        d.accepted.connect(function() { page.deletePicked(d.deleteFiles) })
        return d
    }
    function deletePicked(withFiles) {
        var items = pickedItems(), svc = service, cb = done(qsTr("Removed: %1").arg(items.length))
        manyRemorse.execute(withFiles ? qsTr("Deleting %1 with their files").arg(items.length) : qsTr("Removing %1").arg(items.length),
                            function() { Arr.deleteMany(Api, svc, items, withFiles, cb) })
    }
    RemorsePopup { id: manyRemorse }

    onFilterChanged: apply()
    onSortChanged: apply()
    onSearchChanged: apply()
    onStatusChanged: {
        if (status === PageStatus.Active && !canNavigateForward)
            overview = pageStack.pushAttached(Qt.resolvedUrl("ArrHomePage.qml"), { service: service })
    }
    onAllChanged: apply()
    // Cached list shows at once; refresh it in the background if older than 30 s
    Component.onCompleted: { app.store.loadLibrary(service, 30000); apply() }

    // `service` is a copy: pick up edits, leave if removed.
    Connections {
        target: Services
        onServicesChanged: {
            var s = Services.get(page.service.id)
            if (!s.id) {
                page.generation++
                var below = pageStack.previousPage(page)
                if (below) pageStack.pop(below)
                return
            }
            if (JSON.stringify(s) !== JSON.stringify(page.service)) {
                page.service = s
                page.load()
            }
        }
    }

    ListModel { id: rows }

    SilicaGridView {
        id: view
        anchors.fill: parent
        model: rows
        currentIndex: -1
        cellWidth: page.gallery ? Math.floor(width / page.columns) : width
        cellHeight: page.gallery ? Math.round((cellWidth - 2 * Theme.paddingSmall) * 1.5) + Theme.paddingSmall
                                   + 2 * titleLine + metaLine + Theme.paddingLarge
                                 : Theme.itemSizeExtraLarge
        readonly property int titleLine: Math.ceil(Theme.fontSizeExtraSmall * 1.3)
        readonly property int metaLine: Math.ceil(Theme.fontSizeTiny * 1.4)

        header: Column {
            width: view.width

            PageHeader {
                title: page.selecting ? qsTr("%1 selected").arg(page.pickedIds.length) : page.service.name
                ServiceIcon {      // the service's icon, left of the title
                    type: page.service.type
                    size: Theme.iconSizeMedium
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
                description: (Arr.words(page.service).items)
                             + (page.loading && page.all.length === 0 ? ""
                                : " · " + (page.shown.length === page.all.length ? page.all.length
                                           : qsTr("%1 of %2").arg(page.shown.length).arg(page.all.length)))
            }
            SearchField {
                width: parent.width
                // If the header is ever rebuilt, keep the text
                Component.onCompleted: { text = page.search; page.searchField = this }
                placeholderText: qsTr("Search")
                inputMethodHints: Qt.ImhNoAutoUppercase
                onTextChanged: page.search = text
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }
            Row {
                width: parent.width
                ChoiceButton {
                    id: showButton
                    width: parent.width / 2
                    label: qsTr("Show")
                    keys: page.filters
                    labels: page.filterLabels
                    value: page.filter
                    onPicked: page.filter = key
                }
                ChoiceButton {
                    id: sortButton
                    width: parent.width / 2
                    label: qsTr("Sort by")
                    keys: page.sorts
                    labels: page.sortLabels
                    value: page.sort
                    onPicked: page.sort = key
                }
            }
        }

        PullDownMenu {
            // Selecting: what to do with the selection; "Done selecting" at the bottom (first)
            MenuItem {
                visible: page.selecting
                text: qsTr("Delete selected…")
                enabled: page.pickedIds.length > 0
                onClicked: page.askDelete()
            }
            MenuItem {
                visible: page.selecting
                text: qsTr("Search selected")
                enabled: page.pickedIds.length > 0
                onClicked: page.searchPicked()
            }
            MenuItem {
                visible: page.selecting
                text: qsTr("Unmonitor selected")
                enabled: page.pickedIds.length > 0
                onClicked: page.monitorPicked(false)
            }
            MenuItem {
                visible: page.selecting
                text: qsTr("Monitor selected")
                enabled: page.pickedIds.length > 0
                onClicked: page.monitorPicked(true)
            }
            MenuItem {
                visible: page.selecting
                text: qsTr("Select all shown")
                onClicked: page.selectAllShown()
            }
            MenuItem {
                visible: page.selecting
                text: qsTr("Done selecting")
                onClicked: page.stopSelecting()
            }
            MenuItem {
                visible: !page.selecting
                text: qsTr("Open web interface")
                onClicked: app.openWebUi(page.service)
            }
            MenuItem {
                visible: !page.selecting
                text: qsTr("Select several")
                onClicked: page.startSelecting()
            }
            MenuItem {
                visible: !page.selecting
                text: page.queueCount > 0 ? qsTr("Queue (%1)").arg(page.queueCount) : qsTr("Queue")
                onClicked: pageStack.push(Qt.resolvedUrl("QueuePage.qml"), { service: page.service })
            }
            MenuItem {
                visible: !page.selecting
                text: page.gallery ? qsTr("Show as list") : qsTr("Show as gallery")
                onClicked: page.setGallery(!page.gallery)
            }
            MenuItem {
                visible: !page.selecting
                text: Arr.words(page.service).add
                onClicked: pageStack.push(Qt.resolvedUrl("AddMediaPage.qml"), { service: page.service })
            }
            MenuItem {
                visible: !page.selecting
                text: qsTr("Refresh")
                onClicked: page.load()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.shown.length === 0
            text: page.loadError ? qsTr("Can't load the library")
                                 : (page.all.length ? qsTr("Nothing matches") : qsTr("Library is empty"))
            hintText: page.loadError
        }

        delegate: BackgroundItem {
            id: cell
            readonly property var entry: page.shown[index] || ({})
            width: view.cellWidth
            height: view.cellHeight
            readonly property bool chosen: page.selecting && !!page.picked[cell.entry.id]
            opacity: page.selecting ? (chosen ? 1 : 0.45) : (cell.entry.monitored ? 1 : 0.6)
            highlighted: down || chosen
            onClicked: page.openItem(cell.entry)
            Icon {         // selected: a check over the poster / at the row's end
                z: 2
                visible: cell.chosen
                source: "image://theme/icon-m-acknowledge"
                color: Theme.highlightColor
                anchors { right: parent.right; top: parent.top; margins: Theme.paddingMedium }
            }

            Loader {
                anchors.fill: parent
                sourceComponent: page.gallery ? posterCell : listRow
            }

            Component {
                id: posterCell
                Item {
                    PosterImage {
                        id: poster
                        x: Theme.paddingSmall
                        y: Theme.paddingSmall
                        width: parent.width - 2 * Theme.paddingSmall
                        height: Math.round(width * 1.5)
                        source: Arr.poster(Api, page.service, cell.entry, width > 260 ? 500 : true)

                        // "↓ 9/9 · 21 GB" (Sonarr) / "↓ 9 GB", "Missing" (Radarr)
                        Rectangle {
                            readonly property var badge: Arr.badge(page.service, cell.entry, Format.bytes)
                            x: Theme.paddingSmall
                            y: Theme.paddingSmall
                            width: Math.min(badgeText.implicitWidth + 2 * Theme.paddingSmall, parent.width - 2 * Theme.paddingSmall)
                            height: badgeText.implicitHeight + Theme.paddingSmall
                            radius: height / 2
                            color: badge.ok ? Theme.rgba("black", 0.65) : Theme.rgba(Theme.errorColor, 0.85)
                            Label {
                                id: badgeText
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 2 * Theme.paddingSmall)
                                text: parent.badge.text
                                truncationMode: TruncationMode.Fade
                                font.pixelSize: Theme.fontSizeTiny
                                color: "white"
                            }
                        }
                    }
                    Label {
                        id: name
                        anchors { left: poster.left; right: poster.right; top: poster.bottom; topMargin: Theme.paddingSmall }
                        text: cell.entry.title || ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        lineHeight: view.titleLine
                        lineHeightMode: Text.FixedHeight
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: cell.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                    Label {
                        anchors { left: poster.left; right: poster.right; top: name.bottom }
                        text: page.meta(cell.entry)
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeTiny
                        color: cell.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    }
                }
            }

            Component {
                id: listRow
                Item {
                    PosterImage {
                        id: thumb
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        height: parent.height - Theme.paddingMedium
                        width: Math.round(height * 2 / 3)
                        source: Arr.poster(Api, page.service, cell.entry, true)
                    }
                    Column {
                        anchors {
                            left: thumb.right; leftMargin: Theme.paddingLarge
                            right: parent.right; rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        Label {
                            width: parent.width
                            text: cell.entry.title || ""
                            truncationMode: TruncationMode.Fade
                            color: cell.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                        Label {
                            width: parent.width
                            text: page.subtitle(cell.entry)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Fade
                            color: cell.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                        }
                        Label {
                            width: parent.width
                            text: Arr.itemSummary(page.service, cell.entry)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Fade
                            color: Arr.itemOk(page.service, cell.entry)
                                   ? (cell.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                                   : Theme.errorColor
                        }
                    }
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.all.length === 0
    }
}
