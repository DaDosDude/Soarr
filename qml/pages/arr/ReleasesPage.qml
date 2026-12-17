import QtQuick 2.0
import Sailfish.Silica 1.0
import "../../js/Arr.js" as Arr
import "../../js/Format.js" as Format
import "../../components"

// Interactive search: releases Sonarr/Radarr found on the indexers.
// Filter (approved, quality, max size slider, server size limits, usenet/torrent, indexer) and sort on the device.
// Tap a release to send it to the download client.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service
    property var query          // {episodeId} | {seriesId, seasonNumber} | {movieId}
    property var media: null    // the series or movie: runtime (and season size) for the size limits
    property string title
    property var all: []        // as received
    property var releases: []   // filtered + sorted (shown)
    property var opts: ({ qualities: [], indexers: [], protocols: [] })
    property string approved: "all"
    property string quality: "all"
    property string protocol: "all"
    property string indexer: "all"
    // Remembered per type: episode and movie sizes differ
    property string prefix: "releases." + service.type + "."
    // maxGb: 0 = any, else GB (fractional allowed). Before the slider, -1 meant "Quality settings":
    // that is now the separate useLimits switch.
    readonly property real savedGb: Number(Services.setting(prefix + "maxGb", 0))
    property real maxGb: savedGb > 0 ? savedGb : 0
    property bool useLimits: String(Services.setting(prefix + "limits", savedGb === -1 ? "1" : "0")) === "1"
    property string sort: Services.setting(prefix + "sort", "preferred")

    // Size limit per release from this server's Settings → Quality and Settings → Indexers → Maximum Size
    readonly property var limits: app.store.qualityLimits[service.id] || ({})
    readonly property int runtime: media && media.runtime ? media.runtime : 0
    readonly property int seasonEpisodes: {
        if (!media || !media.seasons || query.seasonNumber === undefined) return 0
        for (var i = 0; i < media.seasons.length; i++)
            if (media.seasons[i].seasonNumber === query.seasonNumber)
                return (media.seasons[i].statistics || {}).totalEpisodeCount || 0
        return 0
    }
    function limitOf(r) { return Arr.releaseLimit(r, limits, runtime, seasonEpisodes) }
    function overLimit(r) { var l = limitOf(r); return l > 0 && (r.size || 0) > l }

    readonly property var sorts: ["preferred", "size", "sizeDesc", "age", "seeders"]
    readonly property var sortLabels: ({ preferred: qsTr("Preferred"), size: qsTr("Smallest"),
                                         sizeDesc: qsTr("Largest"), age: qsTr("Newest"), seeders: qsTr("Most seeders") })
    function sizeText(gb) { return gb > 0 ? qsTr("%1 GB").arg(gb) : qsTr("Any") }
    property var grabbed: ({})  // guid -> true
    property bool loading: true
    property string loadError: ""
    property int generation: 0

    function alive(gen) { return typeof page !== "undefined" && page && gen === page.generation }

    function load() {
        var gen = ++generation
        loading = true
        loadError = ""
        Arr.releases(Api, service, query, function(ok, st, d, err) {
            if (!alive(gen)) return
            loading = false
            loadError = ok ? "" : err
            if (!ok) return
            all = d
            opts = Arr.releaseOptions(d)
            if (opts.qualities.indexOf(quality) < 0) quality = "all"
            if (opts.indexers.indexOf(indexer) < 0) indexer = "all"
            if (opts.protocols.indexOf(protocol) < 0) protocol = "all"
            apply()
        })
    }

    function apply() {
        releases = Arr.sortReleases(Arr.filterReleases(all, { approved: approved, quality: quality, maxGb: useLimits ? 0 : maxGb,
                                                              useLimits: useLimits, limitOf: limitOf,
                                                              protocol: protocol, indexer: indexer }), sort)
    }

    function setMaxGb(n) { if (n === maxGb) return; maxGb = n; Services.setSetting(prefix + "maxGb", n) }
    function setUseLimits(on) { if (on === useLimits) return; useLimits = on; Services.setSetting(prefix + "limits", on ? "1" : "0") }
    function setSort(k) { sort = k; Services.setSetting(prefix + "sort", k) }

    function choices(keys, allLabel) {
        var l = { all: allLabel }
        keys.forEach(function(k) { l[k] = k })
        return { keys: ["all"].concat(keys), labels: l }
    }

    onApprovedChanged: apply()
    onQualityChanged: apply()
    onProtocolChanged: apply()
    onIndexerChanged: apply()
    onMaxGbChanged: apply()
    onUseLimitsChanged: apply()
    onSortChanged: apply()
    onLimitsChanged: if (useLimits) apply()

    function grab(release) {
        var gen = generation, svc = service
        Arr.grab(Api, svc, release, function(ok, st, d, err) {
            if (!ok) return app.notify(err)
            app.notify(qsTr("Sent to the download client"))
            app.store.touched(svc)
            if (!alive(gen)) return
            var g = {}
            for (var k in grabbed) g[k] = grabbed[k]
            g[release.guid] = true
            grabbed = g
        })
    }

    // The server limit is shown when the switch is on, or when the release is over it.
    function details(r) {
        var lim = limitOf(r)
        var showLim = lim > 0 && (useLimits || (r.size || 0) > lim)
        var parts = [Arr.qualityName(r.quality),
                     Format.bytes(r.size) + (showLim ? " / " + qsTr("server max %1").arg(Format.bytes(lim)) : "")]
        if (r.ageHours !== undefined) parts.push(Format.age(r.ageHours))
        else if (r.age !== undefined) parts.push(Format.age(r.age * 24))
        return parts.filter(function(p) { return p }).join(" · ")
    }

    function source(r) {
        var parts = [r.indexer || ""]
        if (r.protocol === "torrent")
            parts.push(r.seeders === 1 ? qsTr("1 seeder") : qsTr("%1 seeders").arg(r.seeders || 0))
        else if (r.protocol)
            parts.push(qsTr("Usenet"))
        return parts.filter(function(p) { return p }).join(" · ")
    }

    Component.onCompleted: { app.store.loadQualityLimits(service); load() }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.releases

        header: Column {
            width: view.width
            PageHeader {
                title: qsTr("Releases")
                description: page.title + (page.all.length
                             ? " · " + (page.releases.length === page.all.length ? page.all.length
                                        : qsTr("%1 of %2").arg(page.releases.length).arg(page.all.length)) : "")
            }
            Row {
                width: parent.width
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Show")
                    keys: ["all", "approved"]
                    labels: ({ all: qsTr("All"), approved: qsTr("Approved only") })
                    value: page.approved
                    onPicked: page.approved = key
                }
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Sort by")
                    keys: page.sorts
                    labels: page.sortLabels
                    value: page.sort
                    onPicked: page.setSort(key)
                }
            }
            Row {
                width: parent.width
                ChoiceButton {
                    readonly property var c: page.choices(page.opts.qualities, qsTr("All"))
                    width: parent.width / 2
                    label: qsTr("Quality")
                    keys: c.keys
                    labels: c.labels
                    value: page.quality
                    onPicked: page.quality = key
                }
                TextSwitch {
                    width: parent.width / 2
                    text: qsTr("Quality settings")
                    description: qsTr("Server size limit")
                    checked: page.useLimits
                    onCheckedChanged: page.setUseLimits(checked)
                }
            }
            // Filters when the finger lifts: the list (and on Qt 5.6 this header) is rebuilt on every apply.
            // Hidden (and not applied) while the server limit is on; its value is kept for later.
            Slider {
                width: parent.width
                visible: !page.useLimits
                label: qsTr("Max size")
                minimumValue: 0
                maximumValue: Arr.RELEASE_SIZES.length      // last position = any
                stepSize: 1
                value: Arr.sizeStep(page.maxGb)
                valueText: page.sizeText(Arr.stepSize(value))
                onDownChanged: if (!down) page.setMaxGb(Arr.stepSize(value))
            }
            Row {
                width: parent.width
                visible: page.opts.protocols.length > 1 || page.opts.indexers.length > 1
                ChoiceButton {
                    width: parent.width / 2
                    label: qsTr("Type")
                    keys: ["all", "usenet", "torrent"]
                    labels: ({ all: qsTr("All"), usenet: qsTr("Usenet"), torrent: qsTr("Torrent") })
                    value: page.protocol
                    onPicked: page.protocol = key
                }
                ChoiceButton {
                    readonly property var c: page.choices(page.opts.indexers, qsTr("All"))
                    width: parent.width / 2
                    label: qsTr("Indexer")
                    keys: c.keys
                    labels: c.labels
                    value: page.indexer
                    onPicked: page.indexer = key
                }
            }
        }

        PullDownMenu {
            busy: page.loading
            MenuItem {
                text: qsTr("Search again")
                enabled: !page.loading
                onClicked: page.load()
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.releases.length === 0
            text: page.loadError ? qsTr("Search failed")
                                 : (page.all.length ? qsTr("No releases match the filters") : qsTr("No releases found"))
            hintText: page.loadError
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            readonly property var reasons: Arr.rejections(modelData)
            readonly property bool sent: !!page.grabbed[modelData.guid]

            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: modelData.approved ? qsTr("Download") : qsTr("Download anyway")
                        onClicked: page.grab(modelData)
                    }
                }
            }

            Column {
                id: col
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: modelData.title
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                    color: row.highlighted ? Theme.highlightColor
                                           : (modelData.approved ? Theme.primaryColor : Theme.secondaryColor)
                }
                Label {
                    width: parent.width
                    text: page.details(modelData) + (row.sent ? " · " + qsTr("Sent") : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: row.sent ? Theme.highlightColor
                                    : (page.overLimit(modelData) ? Theme.errorColor : Theme.secondaryHighlightColor)
                }
                Label {
                    width: parent.width
                    text: page.source(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
                Label {
                    width: parent.width
                    visible: row.reasons.length > 0
                    text: row.reasons.join("\n")
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.errorColor
                }
            }

            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingLarge
        visible: page.loading

        BusyIndicator {
            anchors.horizontalCenter: parent.horizontalCenter
            size: BusyIndicatorSize.Large
            running: page.loading
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: qsTr("Searching indexers… this can take a minute")
            color: Theme.secondaryHighlightColor
        }
    }
}
