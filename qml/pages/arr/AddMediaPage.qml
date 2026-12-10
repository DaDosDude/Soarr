import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../components"

// Look up a series/movie and add it. Results already in the library open
// their detail page. Posters of new titles come from TVDB/TMDB (what *arr returns).
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    readonly property bool sonarr: Arr.isSonarr(service)
    readonly property bool lidarr: Arr.isLidarr(service)
    property var results: []
    property bool searching: false
    property string searchError: ""
    property string lastTerm: ""
    property var options: null      // {profiles, folders, languageProfiles}, loaded once
    property bool optionsLoading: false
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function search(term) {
        term = term.trim()
        if (term.length < 2 || term === lastTerm) return
        lastTerm = term
        var gen = ++generation
        searching = true
        searchError = ""
        Arr.lookup(Api, service, term, function(ok, st, d, err) {
            if (!alive(gen)) return
            searching = false
            searchError = ok ? "" : err
            results = ok ? d : []
        })
    }

    function withOptions(cb) {
        if (options) return cb()
        if (optionsLoading) return
        optionsLoading = true
        Arr.addOptions(Api, service, function(ok, o, err) {
            if (typeof page === "undefined" || !page) return
            optionsLoading = false
            if (!ok) return app.notify(err)
            options = o
            cb()
        })
    }

    function open(item) {
        if (item.id > 0) {
            pageStack.push(Qt.resolvedUrl(Arr.detailPage(service)),
                           { service: service, item: item })
            return
        }
        withOptions(function() {
            var d = pageStack.push(Qt.resolvedUrl("MediaOptionsDialog.qml"),
                                   { service: page.service, item: item, options: page.options })
            d.accepted.connect(function() { page.add(item, d.payload()) })
        })
    }

    function add(item, payload) {
        var svc = service                       // the page can be gone when the answer comes
        Arr.add(Api, svc, payload, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Added %1").arg(d.title || item.title))
            app.store.touched(svc)
            app.store.putItem(svc.id, d)
            if (typeof page === "undefined" || !page) return
            // modelData is a copy of the array element: match by external id
            var key = sonarr ? "tvdbId" : lidarr ? "foreignArtistId" : "tmdbId"
            results = results.map(function(r) { return r[key] === item[key] ? d : r })
        })
    }

    Timer {
        id: debounce
        interval: 700
        onTriggered: page.search(field.text)
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.results

        header: Column {
            width: view.width
            PageHeader { title: page.sonarr ? qsTr("Add series") : page.lidarr ? qsTr("Add artist") : qsTr("Add movie") }
            SearchField {
                id: field
                width: parent.width
                placeholderText: page.sonarr ? qsTr("Series title") : page.lidarr ? qsTr("Artist name") : qsTr("Movie title")
                inputMethodHints: Qt.ImhNoAutoUppercase
                focus: true
                onTextChanged: debounce.restart()
                EnterKey.iconSource: "image://theme/icon-m-search"
                EnterKey.onClicked: {
                    Qt.inputMethod.commit()
                    debounce.stop()
                    page.search(text)
                    focus = false
                }
            }
        }

        ViewPlaceholder {
            enabled: !page.searching && page.results.length === 0 && page.lastTerm.length > 0
            text: page.searchError ? qsTr("Search failed") : qsTr("Nothing found")
            hintText: page.searchError
        }

        delegate: ListItem {
            id: row
            contentHeight: Theme.itemSizeExtraLarge
            readonly property bool inLibrary: modelData.id > 0

            PosterImage {
                id: thumb
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                height: row.contentHeight - Theme.paddingMedium
                width: Math.round(height * 2 / 3)
                source: Arr.poster(Api, page.service, modelData, true)
            }

            Column {
                anchors {
                    left: thumb.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.title + (modelData.year ? " (" + modelData.year + ")" : "")
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    visible: row.inLibrary
                    text: qsTr("In library")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                }
                Label {
                    width: parent.width
                    text: modelData.overview || ""
                    wrapMode: Text.Wrap
                    maximumLineCount: row.inLibrary ? 2 : 3
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }

            onClicked: page.open(modelData)
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.searching || page.optionsLoading
    }
}
