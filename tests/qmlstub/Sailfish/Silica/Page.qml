import QtQuick 2.0
Item { property int allowedOrientations; property color backgroundColor: "transparent"; property bool backNavigation: true; property bool showNavigationIndicator: true; property int status; property bool isPortrait: true; property bool isLandscape: false; property bool canNavigateForward: false; property var _attachedPage: null; width: 540; height: 960
  Rectangle { anchors.fill: parent; color: "black"; z: -1 } }
