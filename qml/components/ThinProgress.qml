import QtQuick 2.0
import Sailfish.Silica 1.0

Item {
    property real value: 0
    height: Math.max(2, Math.round(Theme.paddingSmall / 2))

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.2)
    }
    Rectangle {
        width: parent.width * Math.max(0, Math.min(1, parent.value))
        height: parent.height
        radius: height / 2
        color: Theme.highlightColor
    }
}
