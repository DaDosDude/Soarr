import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Format.js" as Format

// Restore settings: the Soarr backup files in Downloads; a tap asks for its password, then this page restores it
// (Services.restoreBackup: opened off the UI thread; overwrites every server and setting) and goes back.
// Used from Settings and from the first start.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var files: Services.backupFiles()
    property bool busy: false
    signal restored()

    function ask(file) {
        var d = pageStack.push(Qt.resolvedUrl("RestoreDialog.qml"), { file: file })
        d.accepted.connect(function() { page.run(file.path, d.password) })
        return d
    }

    function run(path, password) {
        busy = true
        Services.restoreBackup(path, password, function(ok, result) {
            if (typeof page === "undefined" || !page) return
            busy = false
            if (!ok) return app.notify(result)
            app.notify(result.services === 1 ? qsTr("Settings restored, with 1 service")
                                             : qsTr("Settings restored, with %1 services").arg(result.services))
            page.restored()
            if (page.status === PageStatus.Active) pageStack.pop()
        })
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.files
        header: PageHeader { title: qsTr("Restore settings") }

        ViewPlaceholder {
            enabled: page.files.length === 0
            text: qsTr("No backup found")
            hintText: qsTr("Put a Soarr backup file (.soarr) in Downloads")
        }

        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            enabled: !page.busy
            onClicked: page.ask(modelData)
            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.name
                    truncationMode: TruncationMode.Fade
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: Format.dateTime(new Date(modelData.date).toISOString())
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }
        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.busy
    }
}
