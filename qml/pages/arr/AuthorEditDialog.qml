import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../components"

// Chaptarr: edit an author. For each kind the author is kept as (ebooks, audiobooks): quality profile, metadata
// profile, monitored. Only profiles of that kind are offered (Chaptarr refuses others). Root folders are left to
// Chaptarr's web interface. The page underneath saves: item() on accept.
Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var service
    property var author
    property var options            // {profiles, metadataProfiles}
    readonly property var kinds: Arr.authorKinds(author)
    readonly property var profiles: options && options.profiles ? options.profiles : []
    readonly property var metas: options && options.metadataProfiles ? options.metadataProfiles : []

    // Per kind: {profile, meta (strings, ChoiceButton keys), monitored}
    property var ebook: ({ profile: "", meta: "", monitored: false })
    property var audiobook: ({ profile: "", meta: "", monitored: false })

    function idKeys(list) { return list.map(function(p) { return "" + p.id }) }
    function nameLabels(list) {
        var l = {}
        list.forEach(function(p) { l["" + p.id] = p.name })
        return l
    }
    function metaFor(k) {
        var l = Arr.profilesFor(metas, k)
        return l.filter(function(m) { return m.name !== "None" }).concat(l.filter(function(m) { return m.name === "None" }))
    }
    // The author's settings for a kind; a profile it doesn't name (or of another kind): the first of that kind
    function current(k) {
        var ql = Arr.profilesFor(profiles, k), ml = metaFor(k)
        var q = author[k + "QualityProfileId"], m = author[k + "MetadataProfileId"]
        return { profile: ql.some(function(p) { return p.id === q }) ? "" + q : (ql.length ? "" + ql[0].id : ""),
                 meta: ml.some(function(p) { return p.id === m }) ? "" + m : (ml.length ? "" + ml[0].id : ""),
                 monitored: !!author[k + "Monitored"] }
    }
    function set(k, field, value) {
        var c = Arr.copy(k === "ebook" ? ebook : audiobook)
        c[field] = value
        if (k === "ebook") ebook = c; else audiobook = c
    }

    function item() {
        var e = {}
        kinds.forEach(function(k) {
            var c = k === "ebook" ? ebook : audiobook
            e[k] = { qualityProfileId: Number(c.profile), metadataProfileId: Number(c.meta), monitored: c.monitored }
        })
        return Arr.authorEditPayload(author, e)
    }

    canAccept: kinds.length > 0 && kinds.every(function(k) {
        var c = k === "ebook" ? ebook : audiobook
        return c.profile !== "" && c.meta !== ""
    })

    Component.onCompleted: {
        ebook = current("ebook")
        audiobook = current("audiobook")
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                acceptText: qsTr("Save")
                title: dialog.author.title
            }

            Repeater {
                model: dialog.kinds
                Column {
                    width: column.width
                    readonly property var c: modelData === "ebook" ? dialog.ebook : dialog.audiobook
                    readonly property var quality: Arr.profilesFor(dialog.profiles, modelData)
                    readonly property var meta: dialog.metaFor(modelData)

                    SectionHeader { text: modelData === "ebook" ? qsTr("Ebooks") : qsTr("Audiobooks") }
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
                    TextSwitch {
                        text: modelData === "ebook" ? qsTr("Monitor ebooks") : qsTr("Monitor audiobooks")
                        checked: parent.c.monitored
                        onCheckedChanged: if (checked !== parent.c.monitored) dialog.set(modelData, "monitored", checked)
                    }
                }
            }
        }
    }
}
