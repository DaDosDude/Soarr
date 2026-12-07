import QtQuick 2.0
// Like Silica: what you put inside goes into an inner content item, so `parent` there is NOT the
// BackgroundItem (parent.highlighted / parent.<own property> are undefined). Use the item's id.
Item {
    width: 540; height: 80
    property bool highlighted: down; property bool down
    signal clicked(); signal pressAndHold()
    readonly property alias contentItem: inner
    default property alias _content: inner.data
    children: [ Item { id: inner; anchors.fill: parent } ]
}
