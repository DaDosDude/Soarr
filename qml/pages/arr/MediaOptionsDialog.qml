import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Options for adding a series/movie, or editing one in the library (editing: true).
// The page underneath sends the request: payload() (add) or edit() (edit) on accept.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var service
    property var item
    property var options            // {profiles, folders, languageProfiles, metadataProfiles}
    property bool editing: false
    readonly property bool sonarr: Arr.isSonarr(service)
    readonly property bool lidarr: Arr.isLidarr(service)     // artist: metadata profile, which albums to monitor
    readonly property var metaProfiles: options && options.metadataProfiles ? options.metadataProfiles : []
    property string metaProfileId: ""
    readonly property var metaKeys: metaProfiles.map(function(p) { return "" + p.id })
    readonly property var metaLabels: {
        var l = {}
        metaProfiles.forEach(function(p) { l["" + p.id] = p.name })
        return l
    }
    readonly property var albumMonitorLabels: ({
        all: qsTr("All albums"), future: qsTr("Future albums"), missing: qsTr("Missing albums"),
        existing: qsTr("Existing albums"), latest: qsTr("Latest album"), first: qsTr("First album"), none: qsTr("None")
    })
    readonly property var profiles: options && options.profiles ? options.profiles : []
    readonly property var folders: options && options.folders ? options.folders : []

    // Current choices (strings for ChoiceButton keys)
    property string profileId: ""
    property string rootPath: ""
    property string monitor: "all"                  // Sonarr add: which episodes
    property bool monitored: true
    property string seriesType: "standard"
    property bool seasonFolder: true
    property string availability: "released"
    property bool search: true
    property bool moveFiles: true
    readonly property string originalRoot: editing ? Arr.itemRootFolder(item, folders) : ""
    readonly property bool rootChanged: editing && rootPath !== "" && rootPath !== originalRoot

    readonly property var profileKeys: profiles.map(function(p) { return "" + p.id })
    readonly property var profileLabels: {
        var l = {}
        profiles.forEach(function(p) { l["" + p.id] = p.name })
        return l
    }
    readonly property var folderKeys: {
        var k = folders.map(function(f) { return String(f.path).replace(/\/+$/, "") })
        if (originalRoot && k.indexOf(originalRoot) < 0) k.unshift(originalRoot)   // not a root folder (any more)
        return k
    }
    readonly property var folderLabels: {
        var l = {}
        folders.forEach(function(f) {
            l[String(f.path).replace(/\/+$/, "")] = f.path + (f.freeSpace ? " (" + qsTr("%1 free").arg(Format.bytes(f.freeSpace)) + ")" : "")
        })
        return l
    }
    readonly property var monitorLabels: ({
        all: qsTr("All episodes"), future: qsTr("Future episodes"), missing: qsTr("Missing episodes"),
        existing: qsTr("Existing episodes"), firstSeason: qsTr("First season only"), none: qsTr("None")
    })
    readonly property var availabilityLabels: ({
        announced: qsTr("Announced"), inCinemas: qsTr("In cinemas"), released: qsTr("Released")
    })
    readonly property var seriesTypes: ["standard", "daily", "anime"]
    readonly property var seriesTypeLabels: ({ standard: qsTr("Standard"), daily: qsTr("Daily"), anime: qsTr("Anime") })

    canAccept: profiles.length > 0 && folderKeys.length > 0 && (!lidarr || metaKeys.length > 0)

    Component.onCompleted: {
        if (editing) {
            profileId = "" + item.qualityProfileId
            rootPath = originalRoot
            monitored = !!item.monitored
            seriesType = item.seriesType || "standard"
            seasonFolder = item.seasonFolder !== false
            availability = item.minimumAvailability || "released"
            metaProfileId = item.metadataProfileId ? "" + item.metadataProfileId : (metaKeys.length ? metaKeys[0] : "")
        } else {
            metaProfileId = metaKeys.length ? metaKeys[0] : ""
            profileId = profileKeys.length ? profileKeys[0] : ""
            rootPath = folderKeys.length ? folderKeys[0] : ""
        }
    }

    function payload() {
        return Arr.addPayload(service, item, {
            qualityProfileId: Number(profileId),
            rootFolderPath: rootPath,
            monitor: sonarr || lidarr ? monitor : monitored,
            metadataProfileId: Number(metaProfileId),
            search: search,
            seasonFolder: seasonFolder,
            seriesType: seriesType,
            minimumAvailability: availability,
            languageProfileId: options.languageProfiles.length ? options.languageProfiles[0].id : 0
        })
    }

    // {item, moveFiles}
    function edit() {
        var r = Arr.editPayload(service, item, {
            qualityProfileId: Number(profileId), rootFolderPath: rootPath, monitored: monitored,
            seriesType: seriesType, seasonFolder: seasonFolder, minimumAvailability: availability,
            metadataProfileId: Number(metaProfileId)
        }, folders)
        return { item: r.item, moveFiles: r.moved && moveFiles }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                acceptText: dialog.editing ? qsTr("Save") : qsTr("Add")
                title: dialog.item.title
            }

            ChoiceButton {
                width: parent.width
                label: qsTr("Quality profile")
                keys: dialog.profileKeys
                labels: dialog.profileLabels
                value: dialog.profileId
                onPicked: dialog.profileId = key
            }
            ChoiceButton {
                width: parent.width
                label: qsTr("Root folder")
                keys: dialog.folderKeys
                labels: dialog.folderLabels
                value: dialog.rootPath
                onPicked: dialog.rootPath = key
            }
            ChoiceButton {
                width: parent.width
                visible: dialog.lidarr
                label: qsTr("Metadata profile")
                keys: dialog.metaKeys
                labels: dialog.metaLabels
                value: dialog.metaProfileId
                onPicked: dialog.metaProfileId = key
            }
            ChoiceButton {
                width: parent.width
                visible: dialog.lidarr && !dialog.editing
                label: qsTr("Monitor")
                keys: Arr.lidarrMonitorOptions
                labels: dialog.albumMonitorLabels
                value: dialog.monitor
                onPicked: dialog.monitor = key
            }
            TextSwitch {
                visible: dialog.rootChanged
                text: qsTr("Move files to the new folder")
                description: qsTr("Otherwise only the path is changed")
                checked: dialog.moveFiles
                onCheckedChanged: dialog.moveFiles = checked
            }

            Row {
                width: parent.width
                visible: dialog.sonarr
                ChoiceButton {
                    width: dialog.editing ? parent.width : parent.width / 2
                    visible: !dialog.editing
                    label: qsTr("Monitor")
                    keys: Arr.sonarrMonitorOptions
                    labels: dialog.monitorLabels
                    value: dialog.monitor
                    onPicked: dialog.monitor = key
                }
                ChoiceButton {
                    width: dialog.editing ? parent.width : parent.width / 2
                    label: qsTr("Series type")
                    keys: dialog.seriesTypes
                    labels: dialog.seriesTypeLabels
                    value: dialog.seriesType
                    onPicked: dialog.seriesType = key
                }
            }
            ChoiceButton {
                width: parent.width
                visible: !dialog.sonarr && !dialog.lidarr
                label: qsTr("Minimum availability")
                keys: Arr.radarrAvailability
                labels: dialog.availabilityLabels
                value: dialog.availability
                onPicked: dialog.availability = key
            }

            TextSwitch {
                visible: dialog.sonarr
                text: qsTr("Season folders")
                checked: dialog.seasonFolder
                onCheckedChanged: dialog.seasonFolder = checked
            }
            TextSwitch {
                visible: (!dialog.sonarr && !dialog.lidarr) || dialog.editing
                text: qsTr("Monitored")
                checked: dialog.monitored
                onCheckedChanged: dialog.monitored = checked
            }
            TextSwitch {
                visible: !dialog.editing
                text: dialog.sonarr ? qsTr("Search for missing episodes") : dialog.lidarr ? qsTr("Search for missing albums")
                                                                                       : qsTr("Search for the movie")
                description: qsTr("Start searching right after adding")
                checked: dialog.search
                onCheckedChanged: dialog.search = checked
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: !dialog.canAccept
                text: qsTr("No quality profile or root folder configured on the server")
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }
        }

        VerticalScrollDecorator { }
    }
}
