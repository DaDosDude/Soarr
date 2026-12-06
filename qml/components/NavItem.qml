import QtQuick 2.0
import Sailfish.Silica 1.0

BackgroundItem {
    id: root
    property alias text: label.text
    property string icon
    property int counter: -1

    height: Theme.itemSizeMedium

    Image {
        id: image
        x: Theme.horizontalPageMargin
        anchors.verticalCenter: parent.verticalCenter
        source: root.icon ? root.icon + "?" + (root.highlighted ? Theme.highlightColor : Theme.primaryColor) : ""
    }
    Label {
        id: label
        anchors {
            left: image.right; leftMargin: Theme.paddingLarge
            right: count.left; rightMargin: Theme.paddingMedium
            verticalCenter: parent.verticalCenter
        }
        color: root.highlighted ? Theme.highlightColor : Theme.primaryColor
        truncationMode: TruncationMode.Fade
    }
    Label {
        id: count
        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
        text: root.counter >= 0 ? root.counter : ""
        color: Theme.secondaryHighlightColor
    }
}
