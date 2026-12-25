import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Logic.js" as Logic
import "../js/Format.js" as Format
import "../js/Arr.js" as Arr
import "../js/Summary.js" as Summary
import "../js/Downloads.js" as Downloads
import "../components"

// Like the Gallery cover: posters of the latest imports (Sonarr + Radarr), 2 × 2,
// one tile crossfading to another recent import every few seconds while visible,
// with the total download speed over the bottom while something downloads, and at the top what happened since the
// last look (Summary.js): imported and failed, as icons with counts; the cover action "Seen" clears them.
// With downloaders, a cover action pauses everything, or resumes it when everything is paused (Downloads.js).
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

    // Pause/resume all: pausedOnly = something paused and nothing running (the action then resumes)
    property bool pausedOnly: false
    property bool dlBusy: false         // an overview or action is out
    property int dlGen: 0               // a newer action wins over an older overview

    function dlList() { return Services.services.filter(function(s) { return Downloads.isDownloader(s) }) }

    function refreshPaused() {
        if (dlBusy) return
        var gen = ++dlGen
        dlBusy = true
        Downloads.overview(Api, dlList(), function(info, paused) {
            if (gen !== cover.dlGen) return
            cover.dlBusy = false
            cover.pausedOnly = paused
        })
    }

    // Read the state now (it may have changed on the server), then pause or resume everything
    function togglePause() {
        if (dlBusy) return
        var gen = ++dlGen, list = dlList()
        dlBusy = true
        Downloads.overview(Api, list, function(info, paused) {
            if (gen !== cover.dlGen) return
            var reachable = list.filter(function(s) { return info[s.id].ok })
            if (!reachable.length) {
                cover.dlBusy = false
                return notifier.show(qsTr("No downloader answered"))
            }
            var pausing = !paused
            Downloads.setAll(Api, list, info, pausing, function(failed) {
                if (gen !== cover.dlGen) return
                cover.dlBusy = false
                if (failed.length) notifier.show(failed.join("\n"))
                else notifier.show(pausing ? qsTr("Downloads paused") : qsTr("Downloads resumed"))
                if (!failed.length) cover.pausedOnly = pausing
                cover.refresh()
                cover.refreshPaused()
            })
        })
    }

    Timer {
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: cover.status === Cover.Active && cover.downloaders > 0
        onTriggered: cover.refreshPaused()
    }

    Notifier { id: notifier }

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

    onStatusChanged: if (status === Cover.Active) { refreshPosters(false); refreshLook() }

    // Since the last look (setting lastLooked): {imported, failed}; checked every minute while the cover shows
    property var look: null
    property int lookGen: 0
    readonly property bool hasLook: !!look && (look.imported > 0 || look.failed > 0)
    function refreshLook() {
        var last = Number(Services.setting("lastLooked", 0))
        if (!(last > 0)) { look = null; return }
        var gen = ++lookGen
        Summary.load(Api, Services.services, last, function(s) {
            if (gen === cover.lookGen && s.answered) cover.look = s
        })
    }
    function seen() { lookGen++; look = null; Services.setSetting("lastLooked", Date.now()) }
    Timer {
        interval: 60000
        repeat: true
        running: cover.status === Cover.Active
        onTriggered: cover.refreshLook()
    }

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

    // What happened since the last look: icons with counts over the top of the posters
    Rectangle {
        width: cover.width
        height: lookRow.height + 2 * Theme.paddingLarge
        visible: cover.hasLook
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.rgba("black", 0.85) }
            GradientStop { position: 0.6; color: Theme.rgba("black", 0.6) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Row {
        id: lookRow
        x: (cover.width - width) / 2
        y: Theme.paddingLarge
        spacing: Theme.paddingLarge
        visible: cover.hasLook
        Row {
            spacing: Theme.paddingSmall
            visible: !!cover.look && cover.look.imported > 0
            Icon { source: "image://theme/icon-s-installed"; color: "white"; y: (Theme.fontSizeMedium * 1.25 - height) / 2 }
            Label { text: cover.look ? cover.look.imported : ""; color: "white"; font.pixelSize: Theme.fontSizeMedium }
        }
        Row {
            spacing: Theme.paddingSmall
            visible: !!cover.look && cover.look.failed > 0
            Icon { source: "image://theme/icon-s-warning"; color: Theme.errorColor; y: (Theme.fontSizeMedium * 1.25 - height) / 2 }
            Label { text: cover.look ? cover.look.failed : ""; color: Theme.errorColor; font.pixelSize: Theme.fontSizeMedium }
        }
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

    // Two actions fit. Nothing to report: pause/resume (with downloaders) and refresh. Something to report:
    // "Seen" (clears the counts; opening Soarr does too) next to pause/resume, or refresh without downloaders.
    // The cover refreshes by itself while it is shown.
    CoverActionList {
        enabled: !cover.hasLook && cover.downloaders === 0
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: { cover.refresh(); cover.refreshPosters(true); cover.refreshLook() }
        }
    }
    CoverActionList {
        enabled: !cover.hasLook && cover.downloaders > 0
        CoverAction {
            iconSource: cover.pausedOnly ? "image://theme/icon-cover-play" : "image://theme/icon-cover-pause"
            onTriggered: cover.togglePause()
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: { cover.refresh(); cover.refreshPosters(true); cover.refreshLook() }
        }
    }
    CoverActionList {
        enabled: cover.hasLook && cover.downloaders === 0
        CoverAction {
            iconSource: "image://theme/icon-cover-cancel"
            onTriggered: cover.seen()
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: { cover.refresh(); cover.refreshPosters(true); cover.refreshLook() }
        }
    }
    CoverActionList {
        enabled: cover.hasLook && cover.downloaders > 0
        CoverAction {
            iconSource: "image://theme/icon-cover-cancel"
            onTriggered: cover.seen()
        }
        CoverAction {
            iconSource: cover.pausedOnly ? "image://theme/icon-cover-play" : "image://theme/icon-cover-pause"
            onTriggered: cover.togglePause()
        }
    }
}
