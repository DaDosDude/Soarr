import QtQuick 2.0
import Sailfish.Silica 1.0
import Sailfish.WebView 1.0
import Sailfish.WebEngine 1.0
import "../../js/Logic.js" as Logic

// A service's web page inside Soarr: an other service (Plex, Home Assistant, …) set to "Open in: Soarr", or a
// managed one's web interface (Settings → Web interfaces, or its own setting; also its API-key page from Edit service).
// "Remember logins" on: the WebView keeps its cookies and site data (Soarr's own, not the browser's), so a login
// stays. Off: private mode, nothing (history, cookies, logins) is kept once the page closes.
// Sailfish.WebView is allowed only for this (docs/DEVELOPMENT.md, 2026-12-14).
WebViewPage {
    id: page
    allowedOrientations: Orientation.All

    property var service
    // Where it starts after the address: the type's own start (Plex: web/), or e.g. the API-key page
    property string path: Logic.webPath(service.type)
    // The engine's own "Save this password?" prompt crashes Soarr whatever the answer (no password storage is set up
    // for an embedded WebView), so it is switched off; "Remember logins" works through cookies.
    Component.onCompleted: {
        WebEngineSettings.setPreference("signon.rememberSignons", false)
        WebEngineSettings.setPreference("signon.autofillForms", false)
    }
    function passwordSavingOff() { return WebEngineSettings.prefs === undefined || WebEngineSettings.prefs["signon.rememberSignons"] === false }   // tests
    readonly property string startUrl: Api.webUrl(service) + path

    WebViewFlickable {
        id: flick
        anchors.fill: parent

        webView.privateMode: !page.service.keepLogins
        webView.url: page.startUrl

        PullDownMenu {
            MenuItem {
                text: qsTr("Open in browser")
                onClicked: Qt.openUrlExternally(flick.webView.url.toString() || page.startUrl)
            }
            MenuItem {
                text: qsTr("Start page")
                onClicked: flick.webView.url = page.startUrl
            }
            MenuItem {
                text: qsTr("Back")
                visible: flick.webView.canGoBack
                onClicked: flick.webView.goBack()
            }
            MenuItem {
                text: qsTr("Reload")
                onClicked: flick.webView.reload()
            }
        }
    }

    // Loading: a thin bar at the top
    Rectangle {
        anchors.top: parent.top
        height: Math.max(2, Theme.paddingSmall / 2)
        width: parent.width * Math.max(0, Math.min(100, flick.webView.loadProgress)) / 100
        visible: flick.webView.loading
        color: Theme.highlightColor
    }
}
