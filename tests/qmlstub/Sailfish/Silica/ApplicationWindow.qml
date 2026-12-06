import QtQuick 2.0
Item { id: w; width: 540; height: 960
  property var initialPage; property var cover; property int allowedOrientations; property int defaultAllowedOrientations: 15
  property alias pageStack: ps
  // like Silica: bottomMargin shrinks the page area; _rotatingItem/contentItem for overlays
  property real bottomMargin: 0
  property Item _rotatingItem: w
  property Item contentItem: w
  PageStackStub { id: ps; anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; bottomMargin: w.bottomMargin } }
  function activate() {}
  Component.onCompleted: if (initialPage) ps.push(initialPage) }
