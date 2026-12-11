import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// One series: facts, overview, seasons. Season rows open the episode list.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var item              // series object; refreshed from the server on open
    property bool needsReload: false
    property bool overviewOpen: false
    property int generation: 0
    readonly property var seasons: sortedSeasons(item)
    readonly property var st: Arr.stats(item)

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function sortedSeasons(s) {
        if (!s || !s.seasons) return []
        var a = s.seasons.slice(0)
        a.sort(function(x, y) {
            if (x.seasonNumber === 0) return 1
            if (y.seasonNumber === 0) return -1
            return y.seasonNumber - x.seasonNumber
        })
        return a
    }

    function load() {
        var gen = ++generation
        Arr.loadItem(Api, service, item.id, function(ok, st, d, err) {
            if (!alive(gen)) return
            if (ok) setItem(d)
            else app.notify(err)
        })
    }

    function setItem(d) {
        item = d
        app.store.putItem(service.id, d)
    }

    // PUT returns the updated series.
    function updated(gen) {
        var svcId = service.id
        return function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svcId, d)
        }
    }

    function toggleMonitored() {
        Arr.setMonitored(Api, service, item, !item.monitored, updated(generation))
    }

    function setSeasonMonitored(n, monitored) {
        Arr.setSeasonMonitored(Api, service, item, n, monitored, updated(generation))
    }

    // Edit profile, folder, monitoring…: options first, then the dialog; the page saves.
    property bool optionsLoading: false
    function askEdit() {
        if (optionsLoading) return
        optionsLoading = true
        Arr.addOptions(Api, service, function(ok, o, err) {
            if (typeof page === "undefined" || !page) return
            page.optionsLoading = false
            if (!ok) return app.notify(err)
            var d = pageStack.push(Qt.resolvedUrl("MediaOptionsDialog.qml"),
                                   { service: page.service, item: page.item, options: o, editing: true })
            d.accepted.connect(function() { page.save(d.edit()) })
        })
    }

    function save(e) {
        var gen = generation, svc = service
        Arr.saveItem(Api, service, e.item, e.moveFiles, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(e.moveFiles ? qsTr("Saved, moving files") : qsTr("Saved"))
            app.store.touched(svc)
            if (alive(gen)) setItem(d)
            else app.store.putItem(svc.id, d)
        })
    }

    function askDelete() {
        var d = pageStack.push(Qt.resolvedUrl("DeleteMediaDialog.qml"), { title: item.title })
        d.accepted.connect(function() { page.remove(d.deleteFiles, d.exclude) })
    }

    function remove(deleteFiles, exclude) {
        var id = item.id, title = item.title, svc = service
        // Only svc in the callback: the page can be gone by then
        Arr.deleteItem(Api, svc, id, deleteFiles, exclude, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.store.touched(svc)
            app.notify(qsTr("Deleted %1").arg(title))
            app.store.removeItem(svc.id, id)
            if (typeof page !== "undefined" && page && pageStack.currentPage === page) pageStack.pop()
        })
    }

    function statusText() {
        switch (item.status) {
        case "continuing": return qsTr("Continuing")
        case "ended": return qsTr("Ended")
        case "upcoming": return qsTr("Upcoming")
        case "deleted": return qsTr("Removed from TheTVDB")
        }
        return item.status || ""
    }

    onStatusChanged: {
        if (status === PageStatus.Active && needsReload) {
            needsReload = false
            load()
        }
    }
    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.seasons

        PullDownMenu {
            MenuItem {
                text: qsTr("Delete…")
                onClicked: page.askDelete()
            }
            MenuItem {
                text: qsTr("Edit…")
                onClicked: page.askEdit()
            }
            MenuItem {
                text: page.item.monitored ? Arr.words(page.service).unmonitorItem : Arr.words(page.service).monitorItem
                onClicked: page.toggleMonitored()
            }
            MenuItem {
                text: qsTr("Refresh and scan")
                onClicked: Arr.refreshItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Refresh started")))
            }
            MenuItem {
                text: Arr.words(page.service).searchMonitored
                onClicked: Arr.searchItem(Api, page.service, page.item.id, app.reportFor(page.service, qsTr("Search started")))
            }
        }

        header: Column {
            width: view.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.item.title
                description: page.item.monitored ? "" : qsTr("Unmonitored")
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                PosterImage {
                    id: poster
                    width: Math.round(parent.width / 3)
                    height: Math.round(width * 1.5)
                    source: Arr.poster(Api, page.service, page.item, false)
                }

                Column {
                    width: parent.width - poster.width - parent.spacing
                    spacing: Theme.paddingSmall

                    InfoLabel { label: qsTr("Year"); value: page.item.year || "" }
                    InfoLabel { label: qsTr("Network"); value: page.item.network || "" }
                    InfoLabel { label: qsTr("Status"); value: page.statusText() }
                    InfoLabel {
                        label: qsTr("Episodes")
                        value: qsTr("%1 of %2 (%3 total)").arg(page.st.have).arg(page.st.want).arg(page.st.total)
                        valueColor: page.item.monitored && page.st.have < page.st.want ? Theme.errorColor : Theme.highlightColor
                    }
                    InfoLabel { label: qsTr("On disk"); value: page.st.size ? Format.bytes(page.st.size) : "" }
                    InfoLabel {
                        label: qsTr("Next airing")
                        value: page.item.nextAiring ? Format.relativeDate(page.item.nextAiring) : ""
                    }
                    InfoLabel { label: qsTr("Runtime"); value: Format.runtime(page.item.runtime) }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: text.length > 0
                text: page.item.overview || ""
                wrapMode: Text.Wrap
                maximumLineCount: page.overviewOpen ? 1000 : 4
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                MouseArea {
                    anchors.fill: parent
                    onClicked: page.overviewOpen = !page.overviewOpen
                }
            }

            SectionHeader { text: qsTr("Seasons") }
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeMedium
            readonly property var s: Arr.stats(modelData)
            opacity: modelData.monitored ? 1 : 0.6

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: modelData.monitored ? qsTr("Unmonitor season") : qsTr("Monitor season")
                        onClicked: page.setSeasonMonitored(modelData.seasonNumber, !modelData.monitored)
                    }
                    MenuItem {
                        text: qsTr("Search season")
                        onClicked: Arr.searchSeason(Api, page.service, page.item.id, modelData.seasonNumber,
                                                    app.reportFor(page.service, qsTr("Search started")))
                    }
                    MenuItem {
                        text: qsTr("Interactive search")
                        onClicked: pageStack.push(Qt.resolvedUrl("ReleasesPage.qml"), {
                            service: page.service,
                            query: { seriesId: page.item.id, seasonNumber: modelData.seasonNumber },
                            media: page.item,
                            title: page.item.title + " · " + Arr.seasonLabel(modelData.seasonNumber, page.service)
                        })
                    }
                }
            }

            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: Arr.seasonLabel(modelData.seasonNumber, page.service)
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Arr.words(page.service).parts.arg(row.s.have).arg(row.s.want)
                          + (row.s.size ? " · " + Format.bytes(row.s.size) : "")
                          + (modelData.monitored ? "" : " · " + qsTr("Unmonitored"))
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: modelData.monitored && row.s.have < row.s.want ? Theme.errorColor
                           : (row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                }
            }

            onClicked: pageStack.push(Qt.resolvedUrl("SeasonPage.qml"), {
                service: page.service, series: page.item,
                seasonNumber: modelData.seasonNumber, detailPage: page
            })
        }

        VerticalScrollDecorator { }
    }
}
