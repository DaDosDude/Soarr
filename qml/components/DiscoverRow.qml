import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Arr.js" as Arr
import "../js/Discover.js" as Discover

// One Discover list (TMDB) as a row of posters that scrolls sideways and loads the next page near its end.
// Titles in the library are marked; picked(item) on tap.
// Music (ListenBrainz) sets source (the list), mark (library marking), art (a picture per tile, fetched when the
// tile is made) and square tiles.
Column {
    id: row
    property string title
    property string kind                // "movies" | "series"
    property string list                // "trending" | "upcoming" | "top_rated"
    property var library: []            // Radarr/Sonarr items of that kind, for marking
    property real posterWidth: Theme.itemSizeExtraLarge
    property real ratio: 1.5                // poster height / width
    property var source: null           // function(page, library, cb(ok, items, hasMore, error)); null: TMDB
    property var mark: null             // function(items, library) -> items; null: Discover.markOwned
    property var art: null              // function(item, cb(url)) for items without a poster
    property bool needsLibrary: false   // the list is made from the library: (re)load once it has items
    property string emptyText: ""       // shown when the list loaded but has nothing (instead of an empty row)
    signal picked(var item)
    readonly property string today: Arr.dayKey(new Date())     // what is out yet (scores only for those)

    property var items: []
    property int tmdbPage: 0
    property bool more: true
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    // Callbacks can come after the row was destroyed (rows change with the genres); then even calling one of its
    // functions fails ("invalid context"). So they check this plain JS object first.
    property var life: ({ dead: false, gen: 0 })
    Component.onDestruction: life.dead = true

    function reload() {
        generation++
        life.gen = generation
        items = []
        strip.model.clear()
        tmdbPage = 0
        more = true
        loading = false
        loadError = ""
        loadMore()
    }

    function loadMore() {
        if (loading || !more) return
        var gen = generation, next = tmdbPage + 1, life = row.life
        loading = true
        function got(ok, found, hasMore, err) {
            if (life.dead || gen !== life.gen) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) { more = false; return }
            tmdbPage = next
            more = hasMore
            // Pages can overlap when the ranking moves: each title once. Rows are appended (a new model
            // would jump the row back to its start).
            // Marked against the library as it is now: it may have arrived while this page was loading
            found = mark ? mark(found, library) : Discover.markOwned(found, library)
            var seen = {}
            items.forEach(function(x) { seen[x.key] = true })
            var add = found.filter(function(x) { return !seen[x.key] })
            items = items.concat(add)
            for (var i = items.length - add.length; i < items.length; i++)
                strip.model.append({ idx: i })
        }
        if (source) source(next, library, got)
        else Discover.tmdbItems(Api, kind, list, next, Discover.tmdbLanguage(Qt.locale().name), library, got)
    }

    // Coming soon: the release date instead of a rating (nobody rated it yet)
    function soonText(x) {
        if (!x.date || x.date <= Arr.dayKey(new Date())) return ""
        var p = x.date.split("-")
        return Qt.formatDate(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2])), "d MMM yyyy")
    }

    onKindChanged: reload()
    onLibraryChanged: {
        if (needsLibrary && !items.length && !loading && library.length) return reload()
        items = mark ? mark(items, library) : Discover.markOwned(items, library)
    }
    Component.onCompleted: reload()

    width: parent ? parent.width : 0

    SectionHeader { text: row.title }

    SilicaListView {
        id: strip
        width: parent.width
        visible: row.items.length > 0 || row.loading
        height: Math.round(row.posterWidth * row.ratio) + 2 * titleLine + Theme.paddingMedium
        readonly property int titleLine: Math.ceil(Theme.fontSizeExtraSmall * 1.3)
        orientation: ListView.Horizontal
        spacing: Theme.paddingMedium
        clip: true
        model: ListModel { }
        header: Item { width: Theme.horizontalPageMargin - strip.spacing; height: 1 }
        footer: Item {
            width: row.more || row.loading ? row.posterWidth : Theme.horizontalPageMargin
            height: Math.round(row.posterWidth * row.ratio)
            BusyIndicator {
                anchors.centerIn: parent
                running: row.loading
            }
        }

        // Near the end: next page
        onContentXChanged: if (contentWidth - contentX - width < 2 * row.posterWidth) row.loadMore()

        delegate: BackgroundItem {
            id: cell
            readonly property var entry: row.items[idx] || ({})
            property string fetched: ""         // the picture from row.art
            property var life: ({ dead: false })
            Component.onDestruction: life.dead = true
            width: row.posterWidth
            height: strip.height
            onClicked: row.picked(cell.entry)
            function fetch() {
                if (!row.art || cell.entry.poster || !cell.entry.key) return
                var key = cell.entry.key, life = cell.life
                row.art(cell.entry, function(url) {
                    if (!life.dead && cell.entry.key === key) cell.fetched = url || ""
                })
            }
            onEntryChanged: fetch()
            Component.onCompleted: fetch()

            PosterImage {
                id: poster
                width: parent.width
                height: Math.round(width * row.ratio)
                source: cell.entry.poster || cell.fetched

                // Top left: "In library", or the date in "Coming soon". Top right: the score, once it is out.
                Rectangle {
                    readonly property string text: cell.entry.badge ? cell.entry.badge
                        : cell.entry.inLibrary ? qsTr("In library")
                        : row.list === "upcoming" ? row.soonText(cell.entry) : ""
                    visible: text.length > 0
                    x: Theme.paddingSmall
                    y: Theme.paddingSmall
                    width: Math.min(leftText.implicitWidth + 2 * Theme.paddingSmall,
                                    parent.width - (rightBadge.visible ? rightBadge.width + 3 * Theme.paddingSmall
                                                                     : 2 * Theme.paddingSmall))
                    height: leftText.implicitHeight + Theme.paddingSmall
                    radius: height / 2
                    color: cell.entry.inLibrary ? Theme.rgba(Theme.highlightBackgroundColor, 0.9) : Theme.rgba("black", 0.65)
                    Label {
                        id: leftText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 2 * Theme.paddingSmall)
                        text: parent.text
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeTiny
                        color: "white"
                    }
                }
                Rectangle {
                    id: rightBadge
                    readonly property bool out: !!cell.entry.date && cell.entry.date <= row.today
                    visible: !!cell.entry.rating && out && row.list !== "upcoming"
                    anchors { right: parent.right; rightMargin: Theme.paddingSmall; top: parent.top; topMargin: Theme.paddingSmall }
                    width: rightText.implicitWidth + 2 * Theme.paddingSmall
                    height: rightText.implicitHeight + Theme.paddingSmall
                    radius: height / 2
                    color: Theme.rgba("black", 0.65)
                    Label {
                        id: rightText
                        anchors.centerIn: parent
                        text: "★ " + (cell.entry.rating || "")
                        font.pixelSize: Theme.fontSizeTiny
                        color: "white"
                    }
                }
            }
            Label {
                anchors { left: poster.left; right: poster.right; top: poster.bottom; topMargin: Theme.paddingSmall }
                text: (cell.entry.subtitle ? cell.entry.subtitle + " – " : "") + (cell.entry.title || "")
                      + (cell.entry.year ? " (" + cell.entry.year + ")" : "")
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                lineHeight: strip.titleLine
                lineHeightMode: Text.FixedHeight
                font.pixelSize: Theme.fontSizeExtraSmall
                color: cell.highlighted ? Theme.highlightColor : Theme.primaryColor
            }
        }

        HorizontalScrollDecorator { }
    }

    Label {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: row.emptyText.length > 0 && row.items.length === 0 && !row.loading && !row.more
                 && row.loadError.length === 0
        text: row.emptyText
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryHighlightColor
    }
    Label {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: row.loadError.length > 0 && row.items.length === 0
        text: row.loadError
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.errorColor
    }
}
