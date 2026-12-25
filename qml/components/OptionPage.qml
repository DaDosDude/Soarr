import QtQuick 2.0
import Sailfish.Silica 1.0

// Pick one value from a short list on its own page (used by ChoiceButton).
// Same look for every list length, and the PageHeader keeps items clear of the camera cutout.
Page {
    id: page
    allowedOrientations: Orientation.All

    property string title
    property var keys: []
    property var labels: ({})
    property string current
    property bool serviceIcons: false        // keys are service types: their icon in front
    // Optional, for a list with levels (categories and their subcategories): the row's own text (key -> text; else
    // labels) and its level (key -> 1: indented, smaller, under the one above)
    property var rowLabels: ({})
    property var levels: ({})
    property var descriptions: ({})          // optional: a smaller second line per row (key -> text)
    signal picked(string key)

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.keys
        header: PageHeader { title: page.title }

        delegate: BackgroundItem {
            id: row
            readonly property bool selected: modelData === page.current
            ServiceIcon {
                id: optIcon
                type: page.serviceIcons ? modelData : ""
                size: Theme.iconSizeSmallPlus
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
            }
            readonly property bool sub: page.levels[modelData] === 1
            readonly property string description: page.descriptions[modelData] || ""
            height: sub ? Theme.itemSizeExtraSmall : description ? Theme.itemSizeMedium : Theme.itemSizeSmall
            Label {
                id: optLabel
                x: (page.serviceIcons ? optIcon.x + optIcon.width + Theme.paddingMedium : Theme.horizontalPageMargin)
                   + (row.sub ? Theme.paddingLarge * 2 : 0)
                width: parent.width - x - Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: row.description ? -optDesc.height / 2 : 0
                text: page.rowLabels[modelData] || page.labels[modelData] || modelData
                truncationMode: TruncationMode.Fade
                font.pixelSize: row.sub ? Theme.fontSizeSmall : Theme.fontSizeMedium
                color: row.selected || row.highlighted ? Theme.highlightColor
                     : row.sub ? Theme.secondaryColor : Theme.primaryColor
            }
            Label {
                id: optDesc
                visible: row.description.length > 0
                x: optLabel.x
                width: optLabel.width
                anchors.top: optLabel.bottom
                text: row.description
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: row.selected || row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
            }
            onClicked: {
                page.current = modelData
                page.picked(modelData)
                pageStack.pop()
            }
        }

        VerticalScrollDecorator { }
    }
}
