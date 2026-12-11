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
    readonly property bool whisparr: Arr.isWhisparr(service)
    readonly property bool whisparr3: Arr.isWhisparr3(service)
    property var results: []
    // Chaptarr: authors already in the library aren't marked in its lookup; found by name in app.store's library
    readonly property var shownResults: Arr.isChaptarr(service)
                                        ? Arr.markKnownAuthors(results, app.store.library(service.id).items) : results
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

    // index: the row in results (shownResults has the same rows)
    function open(item, index) {
        if (item.queued) return app.notify(qsTr("%1 is queued for import").arg(item.title))
        if (item.id > 0) {
            pageStack.push(Qt.resolvedUrl(Arr.detailPage(service)),
                           { service: service, item: item })
            return
        }
        var gen = generation                    // the results the tapped row belongs to
        withOptions(function() {
            if (gen !== page.generation) return     // a new search came in while the options loaded
            var d = pageStack.push(Qt.resolvedUrl(Arr.isChaptarr(page.service) ? "AuthorOptionsDialog.qml" : "MediaOptionsDialog.qml"),
                                   { service: page.service, item: item, options: page.options })
            d.accepted.connect(function() { page.add(item, d.payload(), index, gen) })
        })
    }

    // The added row is replaced by the answer (by its index: the ids in the answer can differ from the lookup's,
    // Chaptarr "gr:" vs "hc:"); a Chaptarr author queued for import is marked so it can't be added twice.
    function add(item, payload, index, gen) {
        var svc = service                       // the page can be gone when the answer comes
        Arr.add(Api, svc, payload, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            var queued = !!(d && d.queued)
            app.notify(queued ? d.message : qsTr("Added %1").arg(d.title || item.title))
            app.store.touched(svc)
            if (!queued) app.store.putItem(svc.id, d)
            if (typeof page === "undefined" || !page || gen !== page.generation) return   // gone, or a new search
            if (!(index >= 0 && index < results.length)) return
            var row = queued ? Arr.copy(item) : d
            if (queued) row.queued = true
            results = results.map(function(r, i) { return i === index ? row : r })
        })
    }

    Component.onCompleted: if (Arr.isChaptarr(service)) app.store.loadLibrary(service, 60000)

    Timer {
        id: debounce
        interval: 700
        onTriggered: page.search(field.text)
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.shownResults

        header: Column {
            width: view.width
            PageHeader { title: Arr.words(page.service).add }
            SearchField {
                id: field
                width: parent.width
                placeholderText: page.whisparr ? qsTr("Site name") : page.whisparr3 ? qsTr("Title, studio or performer")
                                 : page.sonarr ? qsTr("Series title") : page.lidarr ? qsTr("Artist name") : qsTr("Movie title")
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
            enabled: !page.searching && page.shownResults.length === 0 && page.lastTerm.length > 0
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
                    visible: text !== ""
                    text: Arr.kindLine(page.service, modelData)
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                }
                Label {
                    width: parent.width
                    visible: row.inLibrary || !!modelData.queued
                    text: modelData.queued ? qsTr("Queued for import") : qsTr("In library")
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

            onClicked: page.open(modelData, index)
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.searching || page.optionsLoading
    }
}
