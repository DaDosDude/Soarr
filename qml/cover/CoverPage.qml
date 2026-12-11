import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../js/Format.js" as Format
import "../js/Arr.js" as Arr
import "../components"

// Like the Gallery cover: posters of the latest imports (Sonarr + Radarr), 2 × 2,
// one tile crossfading to another recent import every few seconds while visible,
// with the total download speed over the bottom while something downloads.
CoverBackground {
    id: cover

    property var speeds: ({})
    property real total: 0
    property int downloaders: 0
    // id -> true while a request is out (5 s ticks vs 30 s timeout: don't pile up).
    property var pending: ({})

    function setSpeeds(copy) {
        speeds = copy
        var sum = 0
        for (var id in copy) sum += copy[id]
        total = sum
    }

    // Current downloaders; drops removed ones, or their last speed stays in the total.
    function prune() {
        var list = Services.services.filter(function(s) { return Logic.isDownloader(s.type) })
        downloaders = list.length
        var kept = {}
        list.forEach(function(s) { if (cover.speeds[s.id] !== undefined) kept[s.id] = cover.speeds[s.id] })
        setSpeeds(kept)
        return list
    }

    function refresh() {
        prune().forEach(function(svc) {
            if (cover.pending[svc.id])
                return
            cover.pending[svc.id] = true
            Logic.summary(Api, svc, function(ok, text, speed) {
                delete cover.pending[svc.id]
                var current = Services.get(svc.id)
                if (!current.id || current.url !== svc.url)
                    return      // removed or re-pointed meanwhile
                var copy = {}
                for (var k in cover.speeds) copy[k] = cover.speeds[k]
                copy[svc.id] = ok ? speed : 0
                cover.setSpeeds(copy)
            })
        })
    }

    // Latest imports: [{key, title, date, poster}], newest first, max 12.
    property var posters: []
    property var tiles: []           // poster index per tile (4)
    property int nextPoster: 4
    property int lastTile: -1
    property double postersAt: 0     // ms; refreshed at most every 5 min while visible
    property int postersGen: 0

    function refreshPosters(force) {
        if (!force && Date.now() - postersAt < 300000) return
        postersAt = Date.now()
        var gen = ++postersGen
        // Not Whisparr: the cover shows on the home screen, adult posters don't belong there
        var arrs = Services.services.filter(function(s) { return Arr.isArr(s) && !Arr.isWhisparr(s) && !Arr.isWhisparr3(s) })
        var got = [], left = arrs.length
        if (!left) { posters = []; return }
        arrs.forEach(function(svc) {
            Arr.recentImports(Api, svc, 12, function(list) {
                if (gen !== cover.postersGen) return
                got = got.concat(list)
                if (--left > 0) return
                got.sort(function(a, b) { return a.date < b.date ? 1 : (a.date > b.date ? -1 : 0) })
                cover.posters = got.slice(0, 12)
                var t = []
                for (var i = 0; i < Math.min(4, cover.posters.length); i++) t.push(i)
                cover.tiles = t
                cover.nextPoster = t.length
            })
        })
    }

    onStatusChanged: if (status === Cover.Active) refreshPosters(false)

    // Swap one tile (not the same as last time) to the next poster not on screen.
    function rotate() {
        var n = posters.length
        if (n <= tiles.length) return
        var tile = Math.floor(Math.random() * tiles.length)
        if (tile === lastTile) tile = (tile + 1) % tiles.length
        lastTile = tile
        var p = nextPoster % n
        while (tiles.indexOf(p) >= 0) p = (p + 1) % n
        nextPoster = p + 1
        var t = tiles.slice(0)
        t[tile] = p
        tiles = t
    }

    Timer {
        interval: 4000
        repeat: true
        running: cover.status === Cover.Active && cover.posters.length > 4
        onTriggered: cover.rotate()
    }

    Component.onCompleted: prune()

    Connections {
        target: Services
        onServicesChanged: { cover.prune(); cover.postersAt = 0 }   // no requests while hidden
    }

    Grid {
        id: mosaic
        anchors.fill: parent
        columns: 2
        visible: cover.posters.length > 0
        Repeater {
            model: 4
            CoverTile {
                width: mosaic.width / 2
                height: mosaic.height / 2
                visible: index < cover.tiles.length
                source: index < cover.tiles.length ? cover.posters[cover.tiles[index]].poster : ""
            }
        }
    }

    // Nothing imported yet (or no Sonarr/Radarr): name + logo colours
    Label {
        anchors.centerIn: parent
        visible: cover.posters.length === 0
        text: "Soarr"
        color: Theme.highlightColor
        font.pixelSize: Theme.fontSizeLarge
    }

    // Speed strip over the posters
    Rectangle {
        width: cover.width
        height: speedLabel.height + 2 * Theme.paddingLarge + Theme.paddingMedium
        y: cover.height - height
        visible: speedLabel.visible
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.45; color: Theme.rgba("black", 0.75) }
            GradientStop { position: 1.0; color: Theme.rgba("black", 0.85) }
        }
    }
    Label {
        id: speedLabel
        x: Theme.paddingLarge
        y: cover.height - height - Theme.itemSizeSmall     // above the cover action
        width: cover.width - 2 * Theme.paddingLarge
        horizontalAlignment: Text.AlignHCenter
        visible: cover.total > 0 || (cover.downloaders > 0 && cover.posters.length === 0)
        text: "↓ " + Format.speed(cover.total)
        font.pixelSize: Theme.fontSizeLarge
        fontSizeMode: Text.HorizontalFit
        color: "white"
    }

    Timer {
        interval: 5000
        repeat: true
        triggeredOnStart: true
        running: cover.status === Cover.Active
        onTriggered: cover.refresh()
    }

    CoverActionList {
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: { cover.refresh(); cover.refreshPosters(true) }
        }
    }
}
