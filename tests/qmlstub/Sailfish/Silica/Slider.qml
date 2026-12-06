import QtQuick 2.0
Item { property real minimumValue; property real maximumValue; property real stepSize; property real value; property string label; property string valueText; property bool down; signal released(); width: 540; height: 80 }
