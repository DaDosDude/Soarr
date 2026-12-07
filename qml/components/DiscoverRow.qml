import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Arr.js" as Arr
import "../js/Discover.js" as Discover

// One Discover list (TMDB) as a row of posters that scrolls sideways and loads the next page near its end.
// Titles in the library are marked; picked(item) on tap.
Column {
    id: row
    property string title
    property string kind                // "movies" | "series"
    property string list                // "trending" | "upcoming" | "top_rated"
    property var library: []            // Radarr/Sonarr items of that kind, for marking
    property real posterWidth: Theme.itemSizeExtraLarge
    signal picked(var item)
    readonly property string today: Arr.dayKey(new Date())     // what is out yet (scores only for those)

    property var items: []
    property int tmdbPage: 0
    property bool more: true
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof row !== "undefined" && row && gen === row.generation }

    function reload() {
        generation++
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
        var gen = generation, next = tmdbPage + 1
        loading = true
        Discover.tmdbItems(Api, kind, list, next, Discover.tmdbLanguage(Qt.locale().name), library,
                           function(ok, found, hasMore, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) { more = false; return }
            tmdbPage = next
            more = hasMore
            // Pages can overlap when the ranking moves: each title once. Rows are appended (a new model
            // would jump the row back to its start).
            var seen = {}
            items.forEach(function(x) { seen[x.key] = true })
            var add = found.filter(function(x) { return !seen[x.key] })
            items = items.concat(add)
            for (var i = items.length - add.length; i < items.length; i++)
                strip.model.append({ idx: i })
        })
    }

    // Coming soon: the release date instead of a rating (nobody rated it yet)
    function soonText(x) {
        if (!x.date || x.date <= Arr.dayKey(new Date())) return ""
        var p = x.date.split("-")
        return Qt.formatDate(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2])), "d MMM yyyy")
    }

    onKindChanged: reload()
    onLibraryChanged: items = Discover.markOwned(items, library)
    Component.onCompleted: reload()

    width: parent ? parent.width : 0

    SectionHeader { text: row.title }

    SilicaListView {
        id: strip
        width: parent.width
        visible: row.items.length > 0 || row.loading
        height: Math.round(row.posterWidth * 1.5) + 2 * titleLine + Theme.paddingMedium
        readonly property int titleLine: Math.ceil(Theme.fontSizeExtraSmall * 1.3)
        orientation: ListView.Horizontal
        spacing: Theme.paddingMedium
        clip: true
        model: ListModel { }
        header: Item { width: Theme.horizontalPageMargin - strip.spacing; height: 1 }
        footer: Item {
            width: row.more || row.loading ? row.posterWidth : Theme.horizontalPageMargin
            height: Math.round(row.posterWidth * 1.5)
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
            width: row.posterWidth
            height: strip.height
            onClicked: row.picked(cell.entry)

            PosterImage {
                id: poster
                width: parent.width
                height: Math.round(width * 1.5)
                source: cell.entry.poster || ""

                // Top left: "In library", or the date in "Coming soon". Top right: the score, once it is out.
                Rectangle {
                    readonly property string text: cell.entry.inLibrary ? qsTr("In library")
                        : row.list === "upcoming" ? row.soonText(cell.entry) : ""
                    visible: text.length > 0
                    x: Theme.paddingSmall
                    y: Theme.paddingSmall
                    width: Math.min(leftText.implicitWidth + 2 * Theme.paddingSmall,
                                    parent.width - (rightBadge.visible ? rightBadge.width + 3 : 2) * Theme.paddingSmall)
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
                text: (cell.entry.title || "") + (cell.entry.year ? " (" + cell.entry.year + ")" : "")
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
        visible: row.loadError.length > 0 && row.items.length === 0
        text: row.loadError
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.errorColor
    }
}
