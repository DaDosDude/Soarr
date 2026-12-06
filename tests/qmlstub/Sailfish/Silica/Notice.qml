import QtQuick 2.0
QtObject { enum Duration { Short = 3000, Long = 5000 }
  property string text; property int duration; property real verticalOffset; function show() { console.log("NOTICE: " + text) } }
