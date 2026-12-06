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
    }
}
