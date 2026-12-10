import QtQuick 2.0
import Sailfish.Silica 1.0

// Poster with a placeholder tile. Decodes at display size, loads async.
Rectangle {
    id: root
    property alias source: img.source
    readonly property alias image: img
    color: Theme.rgba(Theme.highlightBackgroundColor, 0.1)
    clip: true

    Image {
        id: img
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: root.width > 0 ? root.width : 1
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { FadeAnimation { } }
        // A failed poster (cut off by a network change, a slow server) tries again twice, a few seconds apart
        property url tried: ""
        property int retries: 0
        onSourceChanged: if (source != "" && source != tried) { tried = source; retries = 0 }
        onStatusChanged: if (status === Image.Error && retries < 2) retry.restart()
    }
    Timer {
        id: retry
        interval: 4000
        onTriggered: {
            var s = img.source
            img.retries++
            img.source = ""
            img.source = s
        }
    }
}
