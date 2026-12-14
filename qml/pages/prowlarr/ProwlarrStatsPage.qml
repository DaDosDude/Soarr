import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Prowlarr.js" as Prowlarr

// Per indexer: queries, grabs, failures and average response time (Prowlarr's statistics), most queried first.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var list: []
    property bool loading: true
    property string loadError: ""

    Component.onCompleted: Prowlarr.stats(Api, service, function(ok, st, d, err) {
        if (typeof page === "undefined" || !page) return
        loading = false
        loadError = ok ? "" : err
        if (ok) list = d
    })

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.list
        header: PageHeader { title: qsTr("Statistics"); description: page.service.name }

        ViewPlaceholder {
            enabled: !page.loading && page.list.length === 0
            text: page.loadError ? qsTr("Can't load statistics") : qsTr("No statistics yet")
            hintText: page.loadError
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
                Label {
                    width: parent.width
                    text: modelData.indexerName || ""
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: qsTr("%1 queries · %2 grabs · %3 failed").arg(modelData.numberOfQueries || 0)
                          .arg(modelData.numberOfGrabs || 0).arg(modelData.numberOfFailedQueries || 0)
                          + (modelData.averageResponseTime ? " · " + qsTr("%1 ms").arg(modelData.averageResponseTime) : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: (modelData.numberOfFailedQueries || 0) > 0 ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading
    }
}
