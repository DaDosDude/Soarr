import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// One cover tile: crossfades to a new poster once it has loaded (no blank flash).
Item {
    id: tile
    property string source
    property bool showA: true
    clip: true

    onSourceChanged: {
        if (showA) b.source = source; else a.source = source
    }

    PosterImage { id: a; anchors.fill: parent; opacity: tile.showA ? 1 : 0; Behavior on opacity { FadeAnimation { duration: 800 } } }
    PosterImage { id: b; anchors.fill: parent; opacity: tile.showA ? 0 : 1; Behavior on opacity { FadeAnimation { duration: 800 } } }

    // Switch when the hidden image is ready (or failed: keep the old one).
    Connections {
        target: tile.showA ? b.image : a.image
        onStatusChanged: {
            var img = tile.showA ? b.image : a.image
            if (img.status === Image.Ready) tile.showA = !tile.showA
        }
    }
}
