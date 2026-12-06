import QtQuick 2.0
Item { property string text; property string description; property bool checked; property bool automaticCheck: true
       signal clicked(); onClicked: if (automaticCheck) checked = !checked; width: 540; height: 80 }
