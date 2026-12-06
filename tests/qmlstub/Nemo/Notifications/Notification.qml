import QtQuick 2.0
QtObject { property string appName; property string appIcon; property string category; property int replacesId; property string summary; property string body; property string previewSummary; property string previewBody; property bool isTransient; property int expireTimeout; function publish() { console.log("NOTIFY " + body) } }
