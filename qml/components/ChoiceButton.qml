import QtQuick 2.0
import Sailfish.Silica 1.0

// Compact "label / value" button that opens an OptionPage. Two fit side by side.
BackgroundItem {
    id: root
    property string label
    property var keys: []
    property var labels: ({})
    property string value
    property bool serviceIcons: false        // keys are service types: icons in the list
    property var rowLabels: ({})             // optional: the list's own text per row and levels (OptionPage)
    property var levels: ({})
    property var descriptions: ({})          // optional: a second line per row in the list
    signal picked(string key)

    height: Theme.itemSizeMedium

    function open() {
        var p = pageStack.push(Qt.resolvedUrl("OptionPage.qml"),
                               { title: label, keys: keys, labels: labels, current: value, serviceIcons: serviceIcons,
                                 rowLabels: rowLabels, levels: levels, descriptions: descriptions })
        p.picked.connect(function(key) { root.picked(key) })
        return p
    }

    Column {
        anchors {
            left: parent.left; leftMargin: Theme.horizontalPageMargin
            right: parent.right; rightMargin: Theme.paddingMedium
            verticalCenter: parent.verticalCenter
        }
        Label {
            width: parent.width
            text: root.label
            font.pixelSize: Theme.fontSizeExtraSmall
            color: root.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
            truncationMode: TruncationMode.Fade
        }
        Label {
            width: parent.width
            text: root.labels[root.value] || root.value
            color: root.enabled ? Theme.highlightColor : Theme.secondaryColor
            truncationMode: TruncationMode.Fade
        }
    }

    onClicked: open()
}
