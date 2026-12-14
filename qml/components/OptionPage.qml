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
            Label {
                x: page.serviceIcons ? optIcon.x + optIcon.width + Theme.paddingMedium : Theme.horizontalPageMargin
                width: parent.width - x - Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                text: page.labels[modelData] || modelData
                truncationMode: TruncationMode.Fade
                color: row.selected || row.highlighted ? Theme.highlightColor : Theme.primaryColor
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
