// Read-only walk through every Sonarr/Radarr page, for real servers:
//   SOARR_TEST_SONARR="http://nas.local:8989|<key>" SOARR_TEST_RADARR="…|<key>" \
//   STEP_MS=2500 STEPS=tests/page_steps_readonly.js tests/run_page_tests.sh
// Opens pages and reads data only: no monitor toggles, deletes, searches or grabs.
T.son = Services.services.filter(function(s) { return s.type === "sonarr" })[0]
T.rad = Services.services.filter(function(s) { return s.type === "radarr" })[0]
T.home = pageStack.push("$P/arr/ArrHomePage.qml", { service: T.son })
---
console.log("LOG sonarr: " + T.home.version + ", health " + T.home.health.length + ", queue " + T.home.queueCount)
expect(T.home.version.indexOf("Sonarr") === 0, "sonarr home")
T.home.open("MediaListPage.qml")
---
T.list = top()
expect(T.list.all.length > 0, "series: " + T.list.all.length)
;["monitored", "unmonitored", "missing", "downloaded", "continuing", "ended", "all"].forEach(function(f) {
    T.list.filter = f
    console.log("LOG filter " + f + ": " + T.list.shown.length)
})
;["added", "year", "size", "next", "title"].forEach(function(s) { T.list.sort = s })
T.list.shown.forEach(function(s) { T.list.subtitle(s) })
// the series with the most episodes
T.big = T.list.all.slice(0).sort(function(a, b) { return b.statistics.totalEpisodeCount - a.statistics.totalEpisodeCount })[0]
T.list.openItem(T.big)
---
T.series = top()
expect(T.series.seasons.length > 0, "series detail " + T.series.item.title + ": " + T.series.seasons.length + " seasons")
T.season = pageStack.push("$P/arr/SeasonPage.qml", { service: T.son, series: T.series.item, seasonNumber: T.series.seasons[0].seasonNumber, detailPage: T.series })
---
expect(T.season.episodes.length > 0, "season episodes: " + T.season.episodes.length)
pageStack.pop(); pageStack.pop(); pageStack.pop()
T.home.open("QueuePage.qml")
---
expect(top().loadError === "", "sonarr queue: " + top().records.length)
top().records.forEach(function(r) { top().statusLine(r); top().messages(r) })
pageStack.pop()
T.home.open("WantedPage.qml")
---
expect(top().loadError === "" && top().records.length <= 50, "sonarr wanted: " + top().records.length + " of " + top().total + ", more " + top().more)
top().records.forEach(function(r) { top().subtitle(r) })
pageStack.pop()
T.home.open("HistoryPage.qml")
---
expect(top().loadError === "" && top().more, "sonarr history page 1: " + top().records.length + " of " + top().total)
top().loadMore()
---
expect(top().records.length === 100, "sonarr history page 2: " + top().records.length)
top().records.forEach(function(r) { top().title(r) })
pageStack.pop(); pageStack.pop()
---
T.rhome = pageStack.push("$P/arr/ArrHomePage.qml", { service: T.rad })
---
console.log("LOG radarr: " + T.rhome.version + ", health " + T.rhome.health.length + ", queue " + T.rhome.queueCount)
expect(T.rhome.version.indexOf("Radarr") === 0, "radarr home")
T.rhome.open("MediaListPage.qml")
---
T.rlist = top()
expect(T.rlist.all.length > 0, "movies: " + T.rlist.all.length)
;["monitored", "unmonitored", "missing", "downloaded", "all"].forEach(function(f) {
    T.rlist.filter = f
    console.log("LOG filter " + f + ": " + T.rlist.shown.length)
})
;["added", "year", "size", "next", "title"].forEach(function(s) { T.rlist.sort = s })
T.rlist.shown.forEach(function(m) { T.rlist.subtitle(m) })
T.rlist.openItem(T.rlist.all.filter(function(m) { return m.hasFile })[0])
---
expect(top().statusText() === "Downloaded", "movie detail: " + top().item.title + ", " + top().rating())
pageStack.pop()
T.rlist.openItem(T.rlist.all.filter(function(m) { return !m.hasFile })[0])
---
console.log("LOG movie without file: " + top().item.title + ", " + top().statusText())
pageStack.pop(); pageStack.pop()
T.rhome.open("QueuePage.qml")
---
expect(top().loadError === "", "radarr queue: " + top().records.length)
top().records.forEach(function(r) { console.log("LOG   " + top().statusLine(r) + " | " + top().messages(r)) })
pageStack.pop()
T.rhome.open("WantedPage.qml")
---
expect(top().loadError === "", "radarr wanted: " + top().records.length + " of " + top().total)
pageStack.pop()
T.rhome.open("HistoryPage.qml")
---
expect(top().loadError === "", "radarr history: " + top().records.length + " of " + top().total)
pageStack.pop()
pageStack.push("$P/arr/CalendarPage.qml")
---
T.cal = top()
expect(T.cal.errors.length === 0 && !T.cal.loading, "calendar: " + T.cal.rows.length + " rows")
T.cal.rows.forEach(function(r) { console.log("LOG   " + T.cal.dayLabel(r.day) + " | " + r.title + " | " + r.subtitle + " | " + T.cal.stateText(r)) })
T.cal.loadMore()
---
expect(T.cal.errors.length === 0, "calendar + 4 weeks: " + T.cal.rows.length + " rows")
pageStack.pop()
