import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Chaptarr: options for adding an author. Kept as ebooks, audiobooks or both; each kind has its own root
// folder, quality profile and metadata profile (defaults: what the root folder says). The page underneath
// sends the request: payload() on accept.
// Book mode (fixedKind "ebook" | "audiobook", from Discover → Books): one book of one kind; no kind or monitor
// choice, the page underneath takes bookOptions().
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var service
    property var item
    property var options            // {profiles, folders, metadataProfiles}
    readonly property var folders: options && options.folders ? options.folders : []
    readonly property var profiles: options && options.profiles ? options.profiles : []
    readonly property var metas: options && options.metadataProfiles ? options.metadataProfiles : []

    // Kinds some root folder can hold; "both" when both can
    readonly property var kindKeys: {
        var e = false, a = false
        folders.forEach(function(f) { var k = Arr.folderKinds(f); e = e || k.indexOf("ebook") >= 0; a = a || k.indexOf("audiobook") >= 0 })
        return (e ? ["ebook"] : []).concat(a ? ["audiobook"] : []).concat(e && a ? ["both"] : [])
    }
    readonly property var kindLabels: ({ ebook: qsTr("Ebooks"), audiobook: qsTr("Audiobooks"), both: qsTr("Ebooks and audiobooks") })
    readonly property var monitorLabels: ({ all: qsTr("All books"), missing: qsTr("Missing books"),
                                            existing: qsTr("Books with files"), none: qsTr("None") })

    property string fixedKind: ""   // book mode
    property string kind: ""
    property string monitor: "all"
    property bool search: false
    // Per kind: {path, profile, meta} as strings (ChoiceButton keys)
    property var ebook: ({ path: "", profile: "", meta: "" })
    property var audiobook: ({ path: "", profile: "", meta: "" })

    function folderKeys(k) {
        return folders.filter(function(f) { return Arr.folderKinds(f).indexOf(k) >= 0 })
                      .map(function(f) { return String(f.path) })
    }
    function folderLabels() {
        var l = {}
        folders.forEach(function(f) {
            l[String(f.path)] = f.path + (f.freeSpace ? " (" + qsTr("%1 free").arg(Format.bytes(f.freeSpace)) + ")" : "")
        })
        return l
    }
    function idKeys(list) { return list.map(function(p) { return "" + p.id }) }
    function nameLabels(list) {
        var l = {}
        list.forEach(function(p) { l["" + p.id] = p.name })
        return l
    }
    // Metadata profiles for a kind, "None" last
    function metaFor(k) {
        var l = Arr.profilesFor(metas, k)
        return l.filter(function(m) { return m.name !== "None" }).concat(l.filter(function(m) { return m.name === "None" }))
    }

    // Defaults for a kind from its first root folder
    function defaults(k) {
        var keys = folderKeys(k)
        var f = folders.filter(function(x) { return String(x.path) === keys[0] })[0] || {}
        var q = Arr.profilesFor(profiles, k), m = metaFor(k)
        var qid = f[k + "QualityProfileId"], mid = f[k + "MetadataProfileId"]
        return { path: keys.length ? keys[0] : "",
                 profile: qid && q.some(function(p) { return p.id === qid }) ? "" + qid : (q.length ? "" + q[0].id : ""),
                 meta: mid && m.some(function(p) { return p.id === mid }) ? "" + mid : (m.length ? "" + m[0].id : "") }
    }

    function set(k, field, value) {
        var c = Arr.copy(k === "ebook" ? ebook : audiobook)
        c[field] = value
        if (k === "ebook") ebook = c; else audiobook = c
    }

    function uses(k) { return kind === k || kind === "both" }

    function payload() {
        function one(c) { return { rootFolderPath: c.path, qualityProfileId: Number(c.profile), metadataProfileId: Number(c.meta) } }
        return Arr.importPayload(item, { kind: kind, monitor: monitor, search: search, ebook: one(ebook), audiobook: one(audiobook) })
    }

    function ready(k) {
        var c = k === "ebook" ? ebook : audiobook
        return c.path !== "" && c.profile !== "" && c.meta !== ""
    }

    canAccept: kind !== "" && (!uses("ebook") || ready("ebook")) && (!uses("audiobook") || ready("audiobook"))

    Component.onCompleted: {
        ebook = defaults("ebook")
        audiobook = defaults("audiobook")
        kind = fixedKind !== "" ? (kindKeys.indexOf(fixedKind) >= 0 ? fixedKind : "") : (kindKeys.length ? kindKeys[0] : "")
    }

    // Book mode: {rootFolderPath, qualityProfileId, metadataProfileId, search} for the fixed kind
    function bookOptions() {
        var c = fixedKind === "ebook" ? ebook : audiobook
        return { rootFolderPath: c.path, qualityProfileId: Number(c.profile), metadataProfileId: Number(c.meta), search: search }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                acceptText: qsTr("Add")
                title: dialog.item.title
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: dialog.kindKeys.length === 0
                text: qsTr("Chaptarr has no root folder yet. Add one in its web interface first.")
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: dialog.fixedKind !== ""
                text: dialog.fixedKind === "ebook" ? qsTr("As an ebook to %1").arg(dialog.service.name || "")
                                                   : qsTr("As an audiobook to %1").arg(dialog.service.name || "")
                wrapMode: Text.Wrap
                color: Theme.highlightColor
            }

            ChoiceButton {
                width: parent.width
                visible: dialog.kindKeys.length > 0 && dialog.fixedKind === ""
                label: qsTr("Add as")
                keys: dialog.kindKeys
                labels: dialog.kindLabels
                value: dialog.kind
                onPicked: dialog.kind = key
            }

            Repeater {
                model: ["ebook", "audiobook"]
                Column {
                    width: column.width
                    visible: dialog.uses(modelData)
                    readonly property var c: modelData === "ebook" ? dialog.ebook : dialog.audiobook
                    readonly property var quality: Arr.profilesFor(dialog.profiles, modelData)
                    readonly property var meta: dialog.metaFor(modelData)

                    SectionHeader {
                        visible: dialog.kind === "both" && dialog.fixedKind === ""
                        text: modelData === "ebook" ? qsTr("Ebooks") : qsTr("Audiobooks")
                    }
                    ChoiceButton {
                        width: parent.width
                        label: qsTr("Root folder")
                        keys: dialog.folderKeys(modelData)
                        labels: dialog.folderLabels()
                        value: parent.c.path
                        onPicked: dialog.set(modelData, "path", key)
                    }
                    Row {
                        width: parent.width
                        ChoiceButton {
                            width: parent.width / 2
                            label: qsTr("Quality profile")
                            keys: dialog.idKeys(parent.parent.quality)
                            labels: dialog.nameLabels(parent.parent.quality)
                            value: parent.parent.c.profile
                            onPicked: dialog.set(modelData, "profile", key)
                        }
                        ChoiceButton {
                            width: parent.width / 2
                            label: qsTr("Metadata profile")
                            keys: dialog.idKeys(parent.parent.meta)
                            labels: dialog.nameLabels(parent.parent.meta)
                            value: parent.parent.c.meta
                            onPicked: dialog.set(modelData, "meta", key)
                        }
                    }
                }
            }

            ChoiceButton {
                width: parent.width
                visible: dialog.kindKeys.length > 0 && dialog.fixedKind === ""
                label: qsTr("Monitor")
                keys: Arr.chaptarrMonitorOptions
                labels: dialog.monitorLabels
                value: dialog.monitor
                onPicked: dialog.monitor = key
            }
            TextSwitch {
                visible: dialog.kindKeys.length > 0
                text: dialog.fixedKind !== "" ? qsTr("Search for it now") : qsTr("Search for missing books")
                description: qsTr("Start searching right after adding")
                checked: dialog.search
                onCheckedChanged: dialog.search = checked
            }
        }
    }
}
