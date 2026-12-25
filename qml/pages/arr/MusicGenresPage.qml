import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Music.js" as Music

// The genres for Discover → Music (one row of popular artists each) or, with the book properties set,
// Discover → Books (one row of popular books each), in the order they were picked.
// Saved straight away; changed(list) tells the page underneath.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var picked: []
    property var genreList: Music.genres()          // [[key, label]]
    property string settingKey: "musicGenres"
    property string title: qsTr("Genres")           // comics: "Publishers"
    property string hint: qsTr("Each genre you pick adds a row of popular artists to Discover → Music.")
    signal changed(var list)

    function toggle(tag) {
        var i = picked.indexOf(tag)
        picked = i >= 0 ? picked.filter(function(t) { return t !== tag }) : picked.concat([tag])
        Services.setSetting(settingKey, JSON.stringify(picked))
        changed(picked)
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.genreList
        header: Column {
            width: list.width
            PageHeader { title: page.title }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: page.hint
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
