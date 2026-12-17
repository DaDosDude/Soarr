import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr

// Manual import: which episode(s) of the season a file is (a double episode: two). The page underneath keeps the
// choice; this dialog only collects it.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property string title
    property var episodes: []
    property var chosen: ({})            // episode id -> true
    readonly property int count: Object.keys(chosen).length
    canAccept: count > 0

    function toggle(id) {
        var c = {}
        for (var k in chosen) c[k] = chosen[k]
        if (c[id]) delete c[id]; else c[id] = true
        chosen = c
    }

    SilicaListView {
        anchors.fill: parent
        model: dialog.episodes
        header: DialogHeader { title: dialog.title; acceptText: qsTr("Choose") }
        delegate: TextSwitch {
            width: parent.width
            automaticCheck: false
            checked: !!dialog.chosen[modelData.id]
            text: Arr.episodeCode(modelData.seasonNumber, modelData.episodeNumber) + " · " + (modelData.title || "")
            description: modelData.hasFile ? qsTr("Has a file already") : ""
            onClicked: dialog.toggle(modelData.id)
        }
        VerticalScrollDecorator { }
    }
}
