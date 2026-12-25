import QtQuick 2.0
import Sailfish.Silica 1.0

// The icon of a service type (overview, type pickers, service pages). Bundled PNGs from homarr-labs/dashboard-icons
// (Apache-2.0, see images/services/LICENSE), 128 px. Whisparr v3 shares Whisparr's icon; "Other web page" uses the
// theme's website icon; a type with an "-onlight" file uses that one in light ambiences (Portainer's white "P").
Image {
    id: icon
    property string type
    property real size: Theme.iconSizeMedium

    readonly property bool lightAmbience: Theme.colorScheme === Theme.DarkOnLight
    readonly property var onLight: ({ portainer: true, jackett: true })
    readonly property string file: type === "whisparr3" ? "whisparr" : type

    width: size
    height: size
    sourceSize.width: 128
    sourceSize.height: 128
    fillMode: Image.PreserveAspectFit
    smooth: true
    asynchronous: true
    visible: type !== ""
    source: !type ? ""
          : type === "web" ? "image://theme/icon-m-website"
          : type === "newznab" ? "image://theme/icon-m-search"
          : Qt.resolvedUrl("../images/services/" + file + (lightAmbience && onLight[file] ? "-onlight" : "") + ".png")
}
