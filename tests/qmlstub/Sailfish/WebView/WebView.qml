import QtQuick 2.0
// Stub of Sailfish.WebView's WebView: no engine, only the properties Soarr uses
Item { property url url; property bool privateMode; property bool canGoBack: false; property int loadProgress: 0
       property bool loading: false; property string title; property int reloads: 0
       function goBack() {} function reload() { reloads++ } }
