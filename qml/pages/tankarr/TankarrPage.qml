import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../components"
import "../../js/Tankarr.js" as Tankarr

// Tankarr: the manga in the library (cover from its metadata source, year, authors, volumes owned of expected).
// A tap opens a series; the search field filters by title. Pull-down: web interface, queue, wanted, refresh, add a
// series (most used, at the bottom).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var all: []
    property bool loading: false
    property string loadError: ""
    property string filter: ""
    property int generation: 0

    function load() {
        var gen = ++generation
        loading = true
        Tankarr.library(Api, service, function(ok, st, d, err) {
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
            if (!t || String(c.title || "").toLowerCase().indexOf(t) >= 0 || String(c.source_title || "").toLowerCase().indexOf(t) >= 0)
                rows.append({ idx: i })
        })
    }
    onFilterChanged: apply()
    onStatusChanged: if (status === PageStatus.Active && all.length) load()      // back from a series: changes show
    Component.onCompleted: load()

    ListModel { id: rows }
    property alias shown: rows              // for the page test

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
                text: qsTr("Queue")
                onClicked: pageStack.push(Qt.resolvedUrl("TankarrListPage.qml"), { service: page.service, view: "queue" })
            }
            MenuItem {
                text: qsTr("Wanted")
                onClicked: pageStack.push(Qt.resolvedUrl("TankarrListPage.qml"), { service: page.service, view: "wanted" })
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
            MenuItem {
                text: qsTr("Add series")
                onClicked: pageStack.push(Qt.resolvedUrl("TankarrAddPage.qml"), { service: page.service })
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
                           : page.all.length === 1 ? qsTr("1 series") : qsTr("%1 series").arg(page.all.length)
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
            text: page.loadError ? qsTr("Can't load the library") : page.filter ? qsTr("Nothing found") : qsTr("No series yet")
            hintText: page.loadError || (page.filter ? "" : qsTr("Pull down to add one"))
        }

        delegate: ListItem {
            id: row
            readonly property var c: page.all[model.idx] || ({})
            contentHeight: Theme.itemSizeExtraLarge
            onClicked: pageStack.push(Qt.resolvedUrl("TankarrSeriesPage.qml"), { service: page.service, seriesId: row.c.id, info: row.c })

            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: row.c.cover_url || ""
            }
            Column {
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: row.c.title || ""
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Tankarr.seriesLine(row.c)
                    visible: text.length > 0
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: [Tankarr.statusLabel(row.c.status), row.c.monitored === false || row.c.monitor_mode === "none" ? qsTr("Not monitored") : "",
                           row.c.last_check_error || row.c.primary_source_error ? qsTr("Source error") : ""]
                          .filter(function(x) { return !!x }).join(" · ")
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.c.last_check_error || row.c.primary_source_error ? Theme.errorColor : Theme.secondaryColor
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
