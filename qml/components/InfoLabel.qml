import QtQuick 2.0
import Sailfish.Silica 1.0

// Compact "label / value" pair for narrow columns (next to a poster).
// Hidden when the value is empty.
Column {
    property string label
    property string value
    property color valueColor: Theme.highlightColor

    width: parent ? parent.width : 0
    visible: value.length > 0

    Label {
        width: parent.width
        text: parent.label
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryColor
        truncationMode: TruncationMode.Fade
    }
    Label {
        width: parent.width
        text: parent.value
        font.pixelSize: Theme.fontSizeSmall
        color: parent.valueColor
        wrapMode: Text.Wrap
    }
}
