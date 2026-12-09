import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Music.js" as Music

// The genres for Discover → Music: one row of popular artists each, in the order they were picked.
// Saved straight away; changed(list) tells the page underneath.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var picked: []
    signal changed(var list)

    function toggle(tag) {
        var i = picked.indexOf(tag)
        picked = i >= 0 ? picked.filter(function(t) { return t !== tag }) : picked.concat([tag])
        Services.setSetting("musicGenres", JSON.stringify(picked))
        changed(picked)
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: Music.genres()
        header: Column {
            width: list.width
            PageHeader { title: qsTr("Genres") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Each genre you pick adds a row of popular artists to Discover → Music.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
            }
            Item { width: 1; height: Theme.paddingMedium }
        }
        delegate: TextSwitch {
            text: modelData[1]
            automaticCheck: false
            checked: page.picked.indexOf(modelData[0]) >= 0
            onClicked: page.toggle(modelData[0])
        }
        VerticalScrollDecorator { }
    }
}
