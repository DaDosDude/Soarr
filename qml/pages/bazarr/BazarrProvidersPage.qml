import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Bazarr.js" as Bazarr

// Bazarr's subtitle providers that have trouble (throttled, failing) and until when; pull-down: reset them.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var list: []
    property bool loading: false
    property string loadError: ""
    property int generation: 0

    function load() {
        var gen = ++generation
        loading = true
        Bazarr.providers(Api, service, function(ok, st, d, err) {
            if (typeof page === "undefined" || !page || gen !== page.generation) return
            loading = false
            loadError = ok ? "" : err
            if (ok) list = d
        })
    }

    Component.onCompleted: load()

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.list
        header: PageHeader { title: qsTr("Subtitle providers"); description: page.service.name }

        PullDownMenu {
            MenuItem {
                text: qsTr("Reset providers")
                enabled: page.list.length > 0
                onClicked: Bazarr.resetProviders(Api, page.service, function(ok, st, d, err) {
                    app.notify(ok ? qsTr("Providers reset") : err)
                    if (typeof page !== "undefined" && page) page.load()
                })
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: page.load()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.list.length === 0
            text: page.loadError ? qsTr("Can't load providers") : qsTr("All providers are fine")
            hintText: page.loadError || qsTr("Bazarr lists providers here only while they have trouble")
        }

        delegate: ListItem {
            contentHeight: col.height + 2 * Theme.paddingMedium
            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label { width: parent.width; text: modelData.name || ""; truncationMode: TruncationMode.Fade }
                Label {
                    width: parent.width
                    text: (modelData.status || "") + (modelData.retry ? " · " + qsTr("retry %1").arg(modelData.retry) : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                    color: Theme.secondaryHighlightColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && page.list.length === 0
    }
}
