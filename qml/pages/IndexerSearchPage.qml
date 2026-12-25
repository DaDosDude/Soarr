import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Indexers.js" as Indexers
import "../js/Prowlarr.js" as Prowlarr
import "../js/Newznab.js" as Newznab
import "../js/Format.js" as Format
import "../js/Nzbget.js" as Nzbget
import "../js/Sab.js" as Sab
import "../js/Torrent.js" as Torrent
import "../components"

// Search indexers: one service (Prowlarr's or Jackett's indexers, or one Newznab / Torznab indexer), or with
// `several` the overview's "Search indexers" (as nzb360): "Search in" all indexers at once, or one (each of
// Prowlarr's indexers on its own, Jackett, a Newznab indexer; Indexers.targets), remembered (indexerSearchIn).
// Results come in as they answer, newest first, the same release once (Indexers.dedupe). A category narrows the
// search: the categories that indexer reports, or all of them combined (Indexers.loadCategories). A result's menu:
// "Grab with Prowlarr" (a Prowlarr result: its own download client), or "Send to <downloader>".
Page {
    id: page
    allowedOrientations: Orientation.All

    property var service: ({})
    property bool several: false
    property var results: []
    property bool searching: false
    property string searchError: ""
    property string lastTerm: ""
    property int generation: 0
    property var failedIndexers: []                     // "Name: error" of what didn't answer
    property string category: ""
    // As the chosen indexers report them (Indexers.loadCategories); the main standard ones until they answered
    property var categories: Indexers.categoryOptions()
    property int catGen: 0
    // "Search in" (several): all indexers, or one of Indexers.targets
    property var targets: [{ key: "all", label: qsTr("All indexers"), detail: "" }]
    property string target: Services.setting("indexerSearchIn", "all")
    readonly property var targetEntry: {
        for (var i = 0; i < targets.length; i++) if (targets[i].key === target) return targets[i]
        return targets[0]
    }
    readonly property var allSources: Indexers.all(Services.services)
    readonly property var sources: !several ? [service]
                                 : targetEntry.key === "all" ? allSources
                                 : allSources.filter(function(s) { return String(s.id) === String(targetEntry.sid) })
    readonly property var targetKeys: targets.map(function(t) { return t.key })
    readonly property var targetLabels: {
        var l = {}
        targets.forEach(function(t) { l[t.key] = t.detail ? t.label + " · " + t.detail : t.label })
        return l
    }
    readonly property var targetRows: {
        var l = {}
        targets.forEach(function(t) { l[t.key] = t.label })
        return l
    }
    readonly property var targetDetails: {
        var l = {}
        targets.forEach(function(t) { if (t.detail) l[t.key] = t.detail })
        return l
    }
    readonly property bool oneNewznab: !several && service.type === "newznab"

    function loadCategories() {
        var gen = ++catGen
        Indexers.loadCategories(Api, sources, function(o) {
            if (typeof page === "undefined" || !page || gen !== page.catGen) return
            page.categories = o
            if (o.keys.indexOf(page.category) < 0) page.category = ""
        }, several ? targetEntry : null)
    }
    Component.onCompleted: {
        if (!several) return loadCategories()
        Indexers.targets(Api, Services.services, function(list) {
            if (typeof page === "undefined" || !page) return
            page.targets = list
            if (page.targetKeys.indexOf(page.target) < 0) page.target = "all"
            page.loadCategories()
        })
    }
    function setTarget(key) {
        target = key
        Services.setSetting("indexerSearchIn", key)
        category = ""
        loadCategories()
        if (lastTerm) search(lastTerm)
    }

    function svcOf(r) { return several ? Services.get(r.sid) : service }

    function search(term) {
        term = String(term || "").trim()
        if (term.length < 2 || !sources.length) return
        lastTerm = term
        // An indexer's own category means something only there: then only the service it came from is asked
        var owner = categories.owners && categories.owners[category]
        var list = owner ? sources.filter(function(s) { return s.id === owner }) : sources
        if (!list.length) return
        var indexerId = several && targetEntry.indexerId ? targetEntry.indexerId : 0
        var gen = ++generation, left = list.length, found = [], failed = [], errors = []
        searching = true
        searchError = ""
        failedIndexers = []
        results = []
        list.forEach(function(svc) {
            Indexers.searchOne(Api, svc, term, category, function(ok, rs, err, fails) {
                if (typeof page === "undefined" || !page || gen !== page.generation) return
                if (ok) found = found.concat(rs)
                else { errors.push(err); failed.push((svc.name || svc.type) + ": " + err) }
                failed = failed.concat(fails)
                left--
                page.results = Indexers.byAge(Indexers.dedupe(found))
                // One service that failed: its error under "Search failed"; with several, the line on top
                page.failedIndexers = list.length > 1 || fails.length ? failed : []
                if (left === 0) {
                    page.searching = false
                    page.searchError = list.length === 1 ? (errors[0] || "") : (!found.length && errors.length === list.length ? qsTr("No indexer answered") : "")
                }
            }, indexerId)
        })
    }

    // The release's link to one of the user's downloaders (NZBGet / SABnzbd fetch the NZB, a torrent client the
    // torrent or magnet link)
    function send(r, dl) {
        var svc = svcOf(r)
        var link = Indexers.linkFor(svc, Api.webUrl(svc), r)
        if (!link) return app.notify(qsTr("This result has no download link"))
        var done = app.reportFor(dl, qsTr("Sent to %1: %2").arg(dl.name).arg(r.title))
        if (dl.type === "nzbget") Nzbget.appendUrl(Api, dl, link, r.title, "", done)
        else if (dl.type === "sabnzbd") Sab.addUrl(Api, dl, link, r.title, "", done)
        else Torrent.add(Api, dl, false, link, null, false, done)
    }

    function grab(r) {
        Prowlarr.grab(Api, svcOf(r), r, function(ok, st, d, err) {
            app.notify(ok ? qsTr("Sent to the download client: %1").arg(r.title) : err)
        })
    }

    function line(r) {
        var p = [r.indexer || "", Format.bytes(r.size || 0)]
        var age = r.ageHours !== undefined ? Format.age(r.ageHours) : ""
        if (age) p.push(age)
        if (r.protocol === "torrent" && r.seeders !== undefined) p.push(r.seeders === 1 ? qsTr("1 seeder") : qsTr("%1 seeders").arg(r.seeders))
        else if (r.protocol !== "torrent" && r.grabs > 0) p.push(r.grabs === 1 ? qsTr("1 grab") : qsTr("%1 grabs").arg(r.grabs))
        return p.filter(function(x) { return x }).join(" · ")
    }

    SilicaListView {
        id: view
        anchors.fill: parent
        model: page.results

        header: Column {
            width: view.width
            PageHeader {
                title: page.several ? qsTr("Search indexers") : page.oneNewznab ? qsTr("Search") : qsTr("Search all indexers")
                description: page.several ? "" : page.service.name
            }
            ChoiceButton {
                width: parent.width
                visible: page.several
                label: qsTr("Search in")
                keys: page.targetKeys
                labels: page.targetLabels
                rowLabels: page.targetRows
                descriptions: page.targetDetails
                value: page.targetEntry.key
                onPicked: page.setTarget(key)
            }
            ChoiceButton {
                width: parent.width
                visible: page.categories.keys.length > 1
                label: qsTr("Category")
                keys: page.categories.keys
                labels: page.categories.labels
                rowLabels: page.categories.rowLabels || ({})
                levels: page.categories.levels || ({})
                value: page.category
                onPicked: { page.category = key; if (page.lastTerm) page.search(page.lastTerm) }
            }
            SearchField {
                id: field
                width: parent.width
                placeholderText: qsTr("Search releases")
                inputMethodHints: Qt.ImhNoAutoUppercase
                focus: true
                text: page.lastTerm
                EnterKey.iconSource: "image://theme/icon-m-search"
                EnterKey.onClicked: { Qt.inputMethod.commit(); page.search(text); focus = false }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: page.failedIndexers.length > 0
                text: qsTr("Didn't answer: %1").arg(page.failedIndexers.join("; "))
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.errorColor
            }
        }

        ViewPlaceholder {
            enabled: !page.searching && page.results.length === 0 && (page.lastTerm.length > 0 || page.sources.length === 0)
            text: page.sources.length === 0 ? qsTr("No indexers to search")
                : page.searchError ? qsTr("Search failed") : qsTr("Nothing found")
            hintText: page.sources.length === 0 ? qsTr("Add Prowlarr, Jackett or a Newznab indexer first") : page.searchError
        }

        delegate: ListItem {
            id: row
            contentHeight: col.height + 2 * Theme.paddingMedium
            readonly property var release: modelData
            menu: Component {
                ContextMenu {
                    MenuItem {
                        text: qsTr("Grab with Prowlarr")
                        visible: page.svcOf(row.release).type === "prowlarr"
                        onClicked: page.grab(row.release)
                    }
                    Repeater {
                        model: Prowlarr.downloadersFor(Services.services, row.release)
                        MenuItem {
                            text: qsTr("Send to %1").arg(modelData.name)
                            onClicked: page.send(row.release, modelData)
                        }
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
                    text: modelData.title || ""
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: page.line(modelData)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                }
            }
            onClicked: openMenu()
        }

        VerticalScrollDecorator { }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.searching && page.results.length === 0
    }
}
