import QtQuick 2.0
import "../qml/js/Logic.js" as Logic
import "../qml/js/Arr.js" as Arr
import "../qml/js/Format.js" as Format
import "../qml/js/Nzbget.js" as Nzbget
import "../qml/js/Sab.js" as Sab
import "../qml/js/Qbit.js" as Qbit
import "../qml/js/Discover.js" as Discover
import "../qml/js/Music.js" as Music
import "../qml/js/Books.js" as Books
import "../qml/js/ServerInfo.js" as ServerInfo
import "../qml/js/Prowlarr.js" as Prowlarr
import "../qml/js/Bazarr.js" as Bazarr
import "../qml/js/Downloads.js" as Downloads
import "../qml/js/Torrent.js" as Torrent
import "../qml/js/Summary.js" as Summary
import "../qml/js/Seerr.js" as Seerr
import "../qml/js/Tautulli.js" as Tautulli
import "../qml/js/Tracearr.js" as Tracearr
import "../qml/js/Jackett.js" as Jackett
import "../qml/js/Newznab.js" as Newznab
import "../qml/js/Indexers.js" as Indexers
import "../qml/js/Mylar.js" as Mylar
import "../qml/js/Comics.js" as Comics
import "../qml/js/Tankarr.js" as Tankarr
import "../qml/js/Manga.js" as Manga
import "../qml/js/Proxmox.js" as Proxmox
import "../qml/js/Unraid.js" as Unraid
import "../qml/js/Transmission.js" as Transmission
Item {
  property int pending: 0
  function done(n, ok, msg) {
    console.log("RESULT", n, ok, msg); pending--
    if (pending === 0) { if (netDone) Qt.quit(); else networkTest() }
  }
  // Last, alone (it aborts whatever is out): the phone changes networks while a request is out. The request
  // is sent again on the new network and answers; the mock counts two arrivals. SOARR_NET_FAKE: the file
  // that stands for the phone's networks; /__netchange rewrites it.
  property bool netDone: false
  function later(ms, fn) { var t = Qt.createQmlObject('import QtQuick 2.0; Timer { }', this); t.interval = ms; t.triggered.connect(fn); t.start() }
  function networkTest() {
    netDone = true
    var svc = { type: "sonarr", url: "http://127.0.0.1:8765", apiKey: "k1" }
    run("network change", function(f) {
      Api.call(svc, "GET", "/__slow", null, function(ok, st, d, err) {
        f(ok && d && d.hits === 2, ok + " " + JSON.stringify(d) + " " + err)
      })
      later(300, function() {
        Api.call(svc, "GET", "/__netchange", null, function() {
          later(1200, function() { Api.call(svc, "GET", "/api/v3/system/status", null, function() {}) })
        })
      })
    })
  }
  // Runs fn(finish) where finish(ok, msg) records the result.
  function run(n, fn) { pending++; fn(function(ok, msg) { done(n, ok, msg === undefined ? "" : msg) }) }
  Component.onCompleted: {
    var base="http://127.0.0.1:8765"
    var tests = [
      ["sonarr ok", {type:"sonarr",url:base,apiKey:"k1"}, "test"],
      ["sonarr badkey", {type:"sonarr",url:base,apiKey:"bad"}, "test"],
      ["sonarr summary", {type:"sonarr",url:base,apiKey:"k1"}, "summary"],
      ["sab ok", {type:"sabnzbd",url:base,apiKey:"sab"}, "summary"],
      ["sab bad", {type:"sabnzbd",url:base,apiKey:"x"}, "test"],
      ["nzbget", {type:"nzbget",url:base,username:"u",password:"p"}, "test"],
      ["qbit relogin", {type:"qbittorrent",url:base,username:"admin",password:"p+ss w&rd"}, "summary"],
      ["qbit52 relogin", {type:"qbittorrent",url:base,username:"v52",password:"p+ss w&rd"}, "summary"],
      ["qbit52 badpw", {type:"qbittorrent",url:base,username:"v52",password:"nope"}, "summary"],
      ["qbit nouser", {type:"qbittorrent",url:base,username:"",password:""}, "test"],
      ["unreachable", {type:"radarr",url:"http://127.0.0.1:1",apiKey:"k"}, "test"],
      ["mdns summary", {type:"sonarr",url:"http://mock.local:8765",apiKey:"k1"}, "summary"],
      ["mdns qbit", {type:"qbittorrent",url:"http://MOCK.local:8765",username:"admin",password:"p+ss w&rd"}, "summary"],
      ["mdns missing", {type:"sonarr",url:"http://nope.local:8765",apiKey:"k1"}, "test"],
      // remembered address, used because a local network (lo) contains it; no mDNS answer needed
      ["mdns remembered", {type:"sonarr",url:"http://remembered.local:8765",apiKey:"k1"}, "summary"],
      // remembered address refuses (another network with the same range): forgotten, lookup, outside address
      ["mdns moved", {type:"sonarr",url:"http://moved.local:8765",outside:"127.0.0.1",apiKey:"k1"}, "summary"],
      // remembered address on no current network: not used; nothing answers, no outside address
      ["mdns elsewhere", {type:"sonarr",url:"http://elsewhere.local:8765",apiKey:"k1"}, "test"],
      // outside address as a host (same port), as a full URL (other port), and for qBittorrent's login
      ["mdns outside-host", {type:"sonarr",url:"http://gone1.local:8765",outside:"127.0.0.1",apiKey:"k1"}, "summary"],
      ["mdns outside-url", {type:"sonarr",url:"http://gone2.local:9999",outside:"http://127.0.0.1:8765/",apiKey:"k1"}, "summary"],
      // other setups: IP that refuses, IP that never answers (not routed through the VPN), DNS name that
      // doesn't resolve, and a home address that answers (its broken outside address is never used)
      ["away ip-refused", {type:"sonarr",url:"http://127.0.0.1:1",outside:"http://127.0.0.1:8765",apiKey:"k1"}, "summary"],
      ["away ip-silent", {type:"sonarr",url:"http://10.255.255.1:8989",outside:"http://127.0.0.1:8765",apiKey:"k1"}, "summary"],
      ["away dns", {type:"radarr",url:"http://soarr-test.invalid:7878",outside:"http://127.0.0.1:8765",apiKey:"k1"}, "summary"],
      ["home ip", {type:"sonarr",url:base,outside:"http://127.0.0.1:1",apiKey:"k1"}, "summary"],
      ["mdns outside-qbit", {type:"qbittorrent",url:"http://gone3.local:8765",outside:"127.0.0.1",username:"admin",password:"p+ss w&rd"}, "summary"]
    ]
    pending = tests.length
    tests.forEach(function(t){ Logic[t[2]](Api, t[1], function(ok,msg,spd){ done(t[0], ok, msg + (spd!==undefined?" spd="+spd:"")) }) })
    console.log("IMG", Api.imageUrl({url:"http://h/sonarr",apiKey:"k"}, "/sonarr/MediaCover/1/poster.jpg?lastWrite=1"))
    arrTests(base)
  }

  function arrTests(base) {
    var son = {type:"sonarr",url:base,apiKey:"k1"}, rad = {type:"radarr",url:base,apiKey:"k1"}
    run("arr library-sonarr", function(f) { Arr.loadLibrary(Api, son, function(ok, st, d) { f(ok && d.length === 2, d.length) }) })
    run("arr library-radarr", function(f) { Arr.loadLibrary(Api, rad, function(ok, st, d) { f(ok && d.length === 3, d.length) }) })
    run("arr episodes", function(f) { Arr.loadEpisodes(Api, son, 1, function(ok, st, d) { f(ok && d.length === 4, d.length) }) })
    run("arr season-monitor", function(f) {
      Arr.loadItem(Api, son, 1, function(ok, st, s) {
        if (!ok) return f(false, "load")
        Arr.setSeasonMonitored(Api, son, s, 1, false, function(ok2, st2, d) {
          f(ok2 && d.seasons[1].monitored === false && s.seasons[1].monitored === true, "copy, not mutated")
        })
      })
    })
    run("arr episode-monitor", function(f) { Arr.setEpisodesMonitored(Api, son, [101, 102], false, function(ok) { f(ok) }) })
    run("arr command", function(f) { Arr.searchItem(Api, rad, 2, function(ok, st, d) { f(ok && d.name === "MoviesSearch", d && d.name) }) })
    run("arr releases", function(f) {
      Arr.releases(Api, son, {episodeId: 103}, function(ok, st, d) {
        var r = Arr.rejections(d[1])
        f(ok && d.length === 2 && r.join("|") === "Quality not wanted|Too old", r.join("|"))
      })
    })
    run("arr grab", function(f) { Arr.grab(Api, son, {guid: "g1", indexerId: 4}, function(ok, st, d) { f(ok && d.guid === "g1") }) })
    run("arr queue", function(f) {
      Arr.queue(Api, son, function(ok, st, d) { f(ok && Arr.queueTitle(son, d.records[0]) === "The Expanse S01E03", ok && Arr.queueTitle(son, d.records[0])) })
    })
    run("arr queue-radarr", function(f) {
      Arr.queue(Api, rad, function(ok, st, d) { f(ok && Arr.queueTitle(rad, d.records[0]) === "Arrival", ok && Arr.queueTitle(rad, d.records[0])) })
    })
    run("arr wanted-sonarr", function(f) {
      Arr.wanted(Api, son, 1, function(ok, recs, total) { f(ok && recs.length === 1 && !Arr.hasMore(1, total, recs.length), total) })
    })
    run("arr wanted-radarr", function(f) {
      Arr.wanted(Api, rad, 1, function(ok, recs) { f(ok && recs.length === 1 && recs[0].title === "Arrival", recs.length) })
    })
    run("arr history", function(f) {
      Arr.history(Api, son, 1, function(ok, recs) { f(ok && recs.length === 2 && Arr.historyLabel(recs[1].eventType) === "Download failed") })
    })
    run("arr add-sonarr", function(f) {
      Arr.addOptions(Api, son, function(ok, o, err) {
        if (!ok) return f(false, err)
        Arr.lookup(Api, son, "sev erance", function(ok2, st, res) {
          if (!ok2) return f(false, "lookup")
          var p = Arr.addPayload(son, res[1], {qualityProfileId: o.profiles[0].id, rootFolderPath: o.folders[0].path,
                                                monitor: "future", search: true})
          Arr.add(Api, son, p, function(ok3, st3, d) {
            f(ok3 && d.id === 99 && d.addOptions.monitor === "future" && d.addOptions.searchForMissingEpisodes === true
              && d.monitored === true && d.languageProfileId === undefined && o.languageProfiles.length === 1, ok3 && JSON.stringify(d.addOptions))
            run("arr lookup-encoding", function(g) {
              Api.call(son, "GET", "/__log", null, function(ok4, st4, log) {
                g(log.some(function(e) { return e.path === "/api/v3/series/lookup" && e.query === "term=sev%20erance" }))
              })
            })
          })
        })
      })
    })
    run("arr delete-radarr", function(f) {
      Arr.deleteItem(Api, rad, 2, true, true, function(ok) {
        Api.call(son, "GET", "/__log", null, function(ok2, st, log) {
          var hit = log.filter(function(e) { return e.method === "DELETE" && e.path === "/api/v3/movie/2" })
          f(ok && hit.length === 1 && hit[0].query === "deleteFiles=true&addImportExclusion=true", hit.length && hit[0].query)
        })
      })
    })
    // pure helpers
    var movies = [{title:"B",monitored:true,hasFile:false,isAvailable:true},
                  {title:"A",monitored:true,hasFile:true,isAvailable:true,digitalRelease:"2999-01-01T00:00:00Z"},
                  {title:"C",monitored:false,hasFile:false,isAvailable:true}]
    run("arr sort-filter", function(f) {
      var next = Arr.sortList(rad, movies, "next").map(function(m) { return m.title }).join("")
      var missing = movies.filter(function(m) { return Arr.matches(rad, m, "missing", "") }).map(function(m) { return m.title }).join("")
      var search = movies.filter(function(m) { return Arr.matches(rad, m, "all", "a") }).length
      f(next === "ABC" && missing === "B" && search === 1, next + " " + missing + " " + search)
    })
    run("arr payload-v3", function(f) {
      var p = Arr.addPayload(son, {id: 0, title: "X"}, {qualityProfileId: 1, rootFolderPath: "/tv", monitor: "none", languageProfileId: 3})
      var m = Arr.addPayload(rad, {title: "Y"}, {qualityProfileId: 1, rootFolderPath: "/m", monitor: false, search: false})
      f(p.languageProfileId === 3 && p.monitored === false && p.id === undefined && m.monitored === false
        && m.minimumAvailability === "released" && m.addOptions.searchForMovie === false)
    })
    run("arr poster", function(f) {
      var item = {images: [{coverType: "poster", url: "/radarr/MediaCover/1/poster.jpg?h=abc", remoteUrl: "https://x/y.jpg"}]}
      var sub = {type: "radarr", url: "http://h/radarr", apiKey: "k"}
      var small = Arr.poster(Api, sub, item, true), big = Arr.poster(Api, sub, item, false)
      var remote = Arr.poster(Api, sub, {remotePoster: "https://x/z.jpg", images: []}, true)
      f(small === "http://h/radarr/api/v3/mediacover/1/poster-250.jpg?h=abc&apikey=k"
        && big === "http://h/radarr/api/v3/mediacover/1/poster.jpg?h=abc&apikey=k" && remote === "https://x/z.jpg", small)
    })
    run("arr badge", function(f) {
      var bytes = function(n) { return n + "B" }
      var son = {type: "sonarr"}, rad = {type: "radarr"}
      var a = Arr.badge(son, {monitored: true, statistics: {episodeFileCount: 9, episodeCount: 9, sizeOnDisk: 21}}, bytes)
      var b = Arr.badge(rad, {monitored: true, hasFile: false, isAvailable: true}, bytes)
      var c = Arr.badge(rad, {monitored: true, hasFile: true, sizeOnDisk: 5}, bytes)
      var r = Arr.rating({ratings: {imdb: {value: 6.83}, tmdb: {value: 6.5}}}) + "|" + Arr.rating({ratings: {votes: 1, value: 8}})
      f(a.text === "↓ 9/9 · 21B" && a.ok && b.text === "Missing" && !b.ok && c.text === "↓ 5B" && r === "6.8|8.0",
        a.text + "|" + b.text + "|" + c.text + "|" + r)
    })
    run("arr release-filter", function(f) {
      var l = [{guid: "a", approved: true, size: 3e9, ageHours: 10, protocol: "usenet", indexer: "X", quality: {quality: {name: "WEBDL-1080p"}}},
               {guid: "b", approved: false, size: 1e9, ageHours: 2, protocol: "torrent", indexer: "Y", seeders: 50, quality: {quality: {name: "HDTV-720p"}}},
               {guid: "c", approved: true, size: 9e9, ageHours: 5, protocol: "torrent", indexer: "Y", seeders: 5, quality: {quality: {name: "WEBDL-1080p"}}}]
      function g(x) { return x.map(function(r) { return r.guid }).join("") }
      var o = Arr.releaseOptions(l)
      var res = [g(Arr.filterReleases(l, {approved: "approved"})), g(Arr.filterReleases(l, {maxGb: 4})),
                 g(Arr.filterReleases(l, {quality: "WEBDL-1080p", protocol: "torrent"})), g(Arr.filterReleases(l, {indexer: "X"})),
                 g(Arr.sortReleases(l, "preferred")), g(Arr.sortReleases(l, "size")), g(Arr.sortReleases(l, "sizeDesc")),
                 g(Arr.sortReleases(l, "age")), g(Arr.sortReleases(l, "seeders")),
                 o.qualities.join(","), o.indexers.join(","), o.protocols.join(",")].join("|")
      f(res === "ac|ab|c|a|acb|bac|cab|bca|bca|HDTV-720p,WEBDL-1080p|X,Y|torrent,usenet", res)
    })
    run("arr size-slider", function(f) {
      var l = [{guid: "a", size: 3 * Arr.GB, quality: {quality: {id: 3}}}, {guid: "b", size: Arr.GB / 2, quality: {quality: {id: 3}}}]
      function lim(r) { return 2 * Arr.GB }
      function g(x) { return x.map(function(r) { return r.guid }).join("") }
      var n = Arr.RELEASE_SIZES.length
      var res = [Arr.sizeStep(0), Arr.sizeStep(0.5), Arr.sizeStep(4), Arr.sizeStep(7), Arr.sizeStep(500),
                 Arr.stepSize(0), Arr.stepSize(n), Arr.stepSize(Arr.sizeStep(15)),
                 g(Arr.filterReleases(l, {maxGb: 0.5})), g(Arr.filterReleases(l, {useLimits: true, limitOf: lim})),
                 g(Arr.filterReleases(l, {useLimits: false, limitOf: lim}))].join("|")
      // 7 GB is nearer to 8 than to 6 on a log scale; 500 GB → the largest step, not "any"
      var want = [n, 0, Arr.RELEASE_SIZES.indexOf(4), Arr.RELEASE_SIZES.indexOf(8), n - 1, 0.5, 0, 15, "b", "b", "ab"].join("|")
      f(res === want, res + " != " + want)
    })
    run("arr release-limit", function(f) {
      Arr.qualityLimits(Api, son, function(ok, lim) {
        var ep = {quality: {quality: {id: 3}}, episodeNumbers: [3], fullSeason: false}
        var two = {quality: {quality: {id: 3}}, episodeNumbers: [3, 4]}
        var pack = {quality: {quality: {id: 4}}, fullSeason: true}
        var uhd = {quality: {quality: {id: 19}}}
        // Indexer Maximum Size 5000 MiB caps the quality limit; it alone applies without a quality max or runtime
        var big = 5000 * 1048576
        var r = [Arr.releaseLimit(ep, lim, 45, 0), Arr.releaseLimit(two, lim, 45, 0), Arr.releaseLimit(pack, lim, 45, 10),
                 Arr.releaseLimit(uhd, lim, 45, 0), Arr.releaseLimit(ep, lim, 0, 0),
                 Arr.releaseLimit(ep, {qualities: lim.qualities, maxSize: 0}, 0, 0)].join(",")
        f(ok && lim.maxSize === big && r === [20 * 1048576 * 45, 20 * 1048576 * 90, big, big, big, 0].join(","), r)
      })
    })
    run("arr recent-imports", function(f) {
      Arr.recentImports(Api, {type: "sonarr", url: base, apiKey: "k1", id: "s"}, 4, function(list) {
        var t = list.map(function(x) { return x.title }).join(",")
        f(t === "The Expanse,Andor" && list[0].poster.indexOf("/api/v3/mediacover/1/poster-250.jpg") > 0, t + " " + (list[0] || {}).poster)
      })
    })
    // TMDB only when allowed, with a key; one chain because the setting is app-wide
    run("discover tmdb", function(f) {
      var steps = []
      Services.setTmdbKey("")
      Services.onlineDiscover = false
      Api.call({type: "tmdb"}, "GET", "/tv/popular?page=1", null, function(ok0, st0, d0, err0) {
        steps.push("off:" + (!ok0 && err0.indexOf("off") >= 0))
        Services.onlineDiscover = true
        Api.call({type: "tmdb"}, "GET", "/tv/popular?page=1", null, function(ok1, st1, d1, err1) {
          steps.push("nokey:" + (!ok1))
          Services.setTmdbKey(" tk ")
          // Andor is in the library: marked, still listed (it's still trending)
          Discover.tmdbItems(Api, "series", "trending", 1, "en-US", [{id: 2, tmdbId: 83867}], function(ok2, items, more) {
            steps.push("v3:" + (ok2 && items.length === 2 && items[0].inLibrary && items[0].libraryItem.id === 2
                                && !items[1].inLibrary && more
                                && items[1].poster === "https://image.tmdb.org/t/p/w342/p1396.jpg"
                                && items[1].year === 2008 && items[1].rating === "8.5"))
            Services.setTmdbKey("eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiJ0ZXN0LXRva2VuLWZvci1zb2Fyci1tb2NrIn0.c2lnbmF0dXJlLXRlc3Q")
            Discover.tmdbItems(Api, "movies", "trending", 1, "", [{id: 1, tmdbId: 438631}], function(ok3, items3, more3) {
              steps.push("bearer+movies:" + (ok3 && items3.length === 2 && items3[0].inLibrary
                                             && items3[1].title === "Blade Runner" && items3[1].year === 1982 && !more3))
              Services.setTmdbKey("bad")
              Discover.tmdbItems(Api, "series", "popular", 1, "", [], function(ok4, i4, m4, err4) {
                steps.push("badkey:" + (!ok4 && err4.indexOf("TMDB: Invalid API key") === 0))
                Services.setTmdbKey("tk")
                Discover.tmdbItems(Api, "movies", "upcoming", 1, "", [], function(ok5, i5) {
                  Discover.tmdbItems(Api, "series", "upcoming", 1, "", [], function(ok6, i6) {
                    steps.push("upcoming:" + (ok5 && i5.length === 1 && i5[0].date === "2099-05-01"
                                              && ok6 && i6[0].title === "Soon Show"))
                    Services.setTmdbKey("")
                    Services.onlineDiscover = false
                    f(steps.join(" ").indexOf("false") < 0, steps.join(" ") + " " + err4)
                          // after "discover tmdb", which switches discovery on and off: not at the same time
                          run("discover details", function(f) {
                          // TMDB details (credits + videos in one request) and a person's credits; same opt-in as the lists
                          Services.onlineDiscover = true
                          Services.setTmdbKey("tk")
                          Discover.tmdbDetails(Api, "movies", 78, "nl-NL", function(ok1, d, e1) {
                            Discover.tmdbDetails(Api, "series", 1396, "", function(ok2, tv, e2) {
                              Discover.tmdbPerson(Api, 500, "", function(ok3, p, e3) {
                                Api.call(son, "GET", "/__log", null, function(okl, stl, log) {
                                  var detailQuery = log.filter(function(x) { return x.path === "/tmdb3/movie/78" }).map(function(x) { return x.query })[0] || ""
                                  var lib = Discover.markCredits(p.credits, [{ id: 3, tmdbId: 78 }], [{ id: 4, tmdbId: 83867 }])
                                  Services.onlineDiscover = false
                                  Services.setTmdbKey("")
                                  var r = [ok1, d.title, d.year, d.runtime, d.genres.join("/"), d.makers.join(), d.rating, d.backdrop.indexOf("w780/b78.jpg") > 0,
                                           d.cast.map(function(c) { return c.id + ":" + c.character + ":" + (c.photo ? "photo" : "none") }).join(),
                                           d.trailers.map(function(t) { return t.name + "=" + t.url.split("v=")[1] }).join(),
                                           detailQuery.indexOf("include_video_language=nl,en,null") >= 0 && detailQuery.indexOf("language=nl-NL") >= 0,
                                           ok2, tv.title, tv.seasons, tv.runtime, tv.makers.join(),
                                           ok3, p.name, p.born, p.credits.map(function(c) { return c.kind[0] + c.tmdbId + "/" + c.role }).join(),
                                           lib.filter(function(c) { return c.inLibrary }).map(function(c) { return c.key + "=" + c.libraryItem.id }).join()
                                          ].join(" ; ")
                                  f(r === "true ; Blade Runner ; 1982 ; 117 ; Science Fiction/Drama ; Ridley Scott ; 7.9 ; true ; "
                                        + "500:Rick Deckard:photo,501:Roy Batty:none ; Official Trailer=offi,Fan trailer=trail,Teaser=tease ; true ; "
                                        + "true ; Breaking Bad ; 5 ; 0 ; Vince Gilligan ; "
                                        + "true ; Harrison Ford ; 1942-07-13 ; s83867/Guest,m438631/Cameo,m78/Rick Deckard, Producer,m7000/Lead ; "
                                        + "series83867=4,movies78=3", r)
                                })
                              })
                            })
                          })
                        })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("discover lookup", function(f) {
      Discover.lookupForAdd(Api, son, 1396, function(ok, s) {
        Discover.lookupForAdd(Api, son, 83867, function(ok2, s2) {
          Discover.lookupForAdd(Api, rad, 78, function(ok3, m3) {
            Discover.lookupForAdd(Api, rad, 5, function(ok4, m4, err4) {
              f(ok && !s.id && s.title === "Breaking Bad" && ok2 && s2.id === 2 && ok3 && m3.tmdbId === 78 && !m3.id
                && !ok4 && err4 === "Radarr doesn't know this movie", err4)
            })
          })
        })
      })
    })
    run("arr calendar", function(f) {
      var day = 86400000, now = new Date(), start = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
      var end = new Date(start.getTime() + 30 * day)
      Arr.calendar(Api, son, start, end, function(ok, rs, err) {
        Arr.calendar(Api, rad, start, end, function(ok2, rr, err2) {
          var all = Arr.mergeCalendar(rs.concat(rr))
          var t = all.map(function(r) { return r.kind + r.id + ":" + r.state }).join(",")
          // a movie's release date is a calendar date: "2027-01-05T00:00:00Z" is 5 January in every time zone
          var m = Arr.calendarRows(rad, [{id: 9, title: "X", digitalRelease: "2027-01-05T00:00:00Z", monitored: true}],
                                   "2027-01-05", "2027-01-06")
          f(ok && ok2 && t === "episode203:downloaded,movie3:unaired,episode202:unaired,movie3:unaired"
            && m.length === 1 && m[0].day === "2027-01-05", t + " " + (err || err2 || ""))
        })
      })
    })
    run("arr edit-payload", function(f) {
      var folders = [{path: "/data/tv"}, {path: "/data/tv2/"}]
      var son = {type: "sonarr"}, rad = {type: "radarr"}
      var s = {id: 1, title: "X", path: "/data/tv/The Expanse", qualityProfileId: 1, monitored: true, seriesType: "standard", seasonFolder: true}
      var a = Arr.editPayload(son, s, {qualityProfileId: 4, rootFolderPath: "/data/tv", monitored: false, seriesType: "anime", seasonFolder: false}, folders)
      var b = Arr.editPayload(son, s, {qualityProfileId: 1, rootFolderPath: "/data/tv2/", monitored: true, seriesType: "standard", seasonFolder: true}, folders)
      var m = Arr.editPayload(rad, {id: 2, path: "/m/Dune (2021)", rootFolderPath: "/m"}, {qualityProfileId: 2, rootFolderPath: "/m", monitored: true, minimumAvailability: "announced"}, [])
      var r = [a.moved, a.item.qualityProfileId, a.item.monitored, a.item.seriesType, a.item.seasonFolder, a.item.path,
               b.moved, b.item.path, m.moved, m.item.minimumAvailability, s.qualityProfileId].join("|")
      f(r === "false|4|false|anime|false|/data/tv/The Expanse|true|/data/tv2/The Expanse|false|announced|1", r)
    })
    run("arr save-item", function(f) {
      Arr.saveItem(Api, rad, {id: 1, title: "Dune", path: "/m/x"}, true, function(ok) {
        Api.call(rad, "GET", "/__log", null, function(ok2, st, log) {
          var hit = log.filter(function(l) { return l.method === "PUT" && l.query === "moveFiles=true" }).pop() || {}
          f(ok && hit.path === "/api/v3/movie/1" && JSON.parse(hit.body).path === "/m/x", JSON.stringify(hit).slice(0, 120))
        })
      })
    })
    run("dl nzbget-logic", function(f) {
      var g = [{NZBID: 1, Status: "DOWNLOADING", FileSizeMB: 100, RemainingSizeMB: 50},
               {NZBID: 2, Status: "PAUSED", FileSizeMB: 100, RemainingSizeMB: 100},
               {NZBID: 3, Status: "QUEUED", FileSizeMB: 100, RemainingSizeMB: 100}]
      var e = Nzbget.etas(g, Nzbget.MB, false)
      var h = [Nzbget.historyStatus({Status: "SUCCESS/ALL"}).text, Nzbget.historyStatus({Status: "FAILURE/PAR"}).text,
               Nzbget.historyStatus({Status: "DELETED/MANUAL"}).kind].join("|")
      var r = [e[1], e[2], e[3], Object.keys(Nzbget.etas(g, Nzbget.MB, true)).length, Nzbget.progress(g[0]), h].join(",")
      f(r === "50,,150,0,0.5,Completed|Failed (par)|deleted", r)
    })
    run("dl nzbget-rpc", function(f) {
      var n = {type: "nzbget", url: base, username: "u", password: "p"}
      Nzbget.groups(Api, n, function(ok, st, d) {
        if (!ok || d.length !== 3) return f(false, "groups " + (d && d.length))
        Nzbget.edit(Api, n, "NoSuchCommand", [11], function(ok2, st2, d2) {
          Nzbget.rpc(Api, n, "nosuchmethod", [], function(ok3, st3, d3, err3) {
            // editqueue answers false for an unknown command (an error in Soarr); an unknown method is an RPC error
            f(!ok2 && d2 === false && !ok3 && err3 === "Method not found", d2 + " " + err3)
          })
        })
      })
    })
    run("dl qbit-logic", function(f) {
      var t = [{hash: "a", name: "b", state: "downloading", progress: 0.5, size: 2, added_on: 1, dlspeed: 5, upspeed: 0},
               {hash: "b", name: "A", state: "pausedUP", progress: 1, size: 9, added_on: 3, dlspeed: 0, upspeed: 0},
               {hash: "c", name: "c", state: "stalledUP", progress: 1, size: 1, added_on: 2, dlspeed: 0, upspeed: 7}]
      function hs(l) { return l.map(function(x) { return x.hash }).join("") }
      function fl(k) { return hs(t.filter(function(x) { return Qbit.matches(x, k) })) }
      var r = [Qbit.isV5("2.11.4"), Qbit.isV5("2.9.3"), Qbit.isV5("3.0"), Qbit.isV5(""),
               fl("downloading"), fl("seeding"), fl("completed"), fl("stopped"), fl("active"),
               hs(Qbit.sortList(t, "added")), hs(Qbit.sortList(t, "name")), hs(Qbit.sortList(t, "size")),
               Format.speedLimitKey(0), Format.speedLimitKey(1000000), Format.speedLimitChoices().labels["0"]].join(",")
      f(r === "true,false,true,true,a,c,bc,b,ac,bca,bac,bac,0,1048576,Unlimited", r)
    })
    run("dl qbit-upload", function(f) {
      // Torrent files: a path (opened on Sailfish) and the content carried in a magnet link (Android helper)
      var path = String(Qt.resolvedUrl("data/sample.torrent")).replace(/^file:\/\//, "")
      var link = "magnet:?xt=urn:btih:9370&dn=Sample+File&tr=http%3A%2F%2Ft&x.soarr.torrent=ZDg6YW5ub3VuY2UxODpodHRwOi8vdC5leGFtcGxlL2E0OmluZm9kNjpsZW5ndGhpNWU0Om5hbWUxMTpTYW1wbGUgRmlsZTEyOnBpZWNlIGxlbmd0aGkxNjM4NGU2OnBpZWNlczIwOmFhYWFhYWFhYWFhYWFhYWFhYWFhZWU"
      var s = Qbit.sortLinks([" magnet:?xt=urn:btih:plain ", link, path, "magnet:?xt=urn:btih:plain", "https://x/y.torrent", ""])
      var sorted = s.links.join(",") + "|" + s.files.map(function(x) { return x.name + ":" + (x.path ? "path" : x.data.length) }).join(",")
      var q = {type: "qbittorrent", url: base, username: "admin", password: "p+ss w&rd"}
      Qbit.add(Api, q, true, "magnet:?xt=urn:btih:withfiles", s.files, false, function(ok, st, d, err) {
        Qbit.add(Api, q, true, "", [{name: "gone.torrent", path: "/nonexistent/gone.torrent"}], false, function(ok2, st2, d2, err2) {
          Qbit.torrents(Api, q, function(ok3, st3, list) {
            var up = list.filter(function(x) { return x.hash === "f33676dda" }).map(function(x) { return x.name }).sort().join(",")
            var r = [sorted, ok, up, ok2, err2].join(" ; ")
            f(r === "magnet:?xt=urn:btih:plain,https://x/y.torrent|Sample File.torrent:167,sample.torrent:path ; true ; Sample File.torrent,sample.torrent ; false ; Can't read gone.torrent", r)
          })
        })
      })
    })
    run("mdns outside-flow", function(f) {
      // First request waits for the 2 s lookup, the next goes straight outside; posters follow
      var svc = {type: "sonarr", url: "http://gone4.local:8765", outside: "127.0.0.1", apiKey: "k1"}
      var t0 = Date.now()
      Api.call(svc, "GET", "/api/v3/system/status", null, function(ok1) {
        var first = Date.now() - t0, t1 = Date.now()
        Api.call(svc, "GET", "/api/v3/system/status", null, function(ok2) {
          var second = Date.now() - t1
          var img = Api.imageUrl(svc, "/MediaCover/1/poster.jpg")
          f(ok1 && ok2 && first >= 1500 && first < 4000 && second < 1000
            && img === "http://127.0.0.1:8765/MediaCover/1/poster.jpg?apikey=k1", [ok1, ok2, first, second, img].join(" "))
        })
      })
    })
    run("dl nzbget-append", function(f) {
      // NZB files: a path (opened on Sailfish) and compressed in a magnet link (Android helper); a file that
      // isn't an NZB is refused by NZBGet (append returns 0)
      var dir = String(Qt.resolvedUrl("data/")).replace(/^file:\/\//, "")
      var link = "magnet:?dn=Packed.nzb&x.soarr.nzb=AAAAvXicPc1BDoIwEIXhPadoZi8F3RjTFhfEE-ABKI5Y0w6EKRY5vSEx7L7Fn_dUtQQvPjixG0hDmRcgkLrh4ajXcG9uhzNUJlO0WrEET6zhFeN4kTKllBOm1TrKuyHIuqnlsShOklYLRj2dR8GzfWMXNXAbRo9gFGMfkCLvEvYbkTWUIGgOFqeNpr1aJf-F2cVGyW3XqO3EZD8nSD7s"
      var uris = [dir + "sample.nzb", link, "magnet:?xt=urn:btih:x", dir + "sample.torrent"]
      var s = Qbit.sortLinks(uris)
      var sorted = uris.map(function(u) { return Qbit.isNzb(u) ? "n" : "t" }).join("") + " "
                   + s.nzbs.map(function(x) { return x.name + ":" + (x.path ? "path" : "zdata") }).join(",")
                   + " " + s.files.length + s.links.length
      var q = {type: "nzbget", url: base}
      Nzbget.categories(Api, q, function(okc, stc, cats) {
        Nzbget.append(Api, q, s.nzbs[0], "Movies", true, function(ok1, st1, id1) {
          Nzbget.append(Api, q, s.nzbs[1], "", false, function(ok2, st2, id2) {
            Nzbget.append(Api, q, s.files[0], "", false, function(ok3, st3, d3, err3) {
              Nzbget.groups(Api, q, function(okg, stg, groups) {
                var added = groups.filter(function(g) { return g.NZBID === id1 || g.NZBID === id2 })
                                  .map(function(g) { return g.NZBName + "/" + g.Category + "/" + g.Status + "/" + g.DupeKey }).join(",")
                var r = [sorted, cats.join(","), ok1, ok2, added, ok3, err3].join(" ; ")
                f(r === "nntt sample.nzb:path,Packed.nzb:zdata 11 ; Movies,Series ; true ; true ; "
                      + "sample/Movies/PAUSED/md5:3dc89c57,Packed//QUEUED/md5:3dc89c57 ; false ; NZBGet could not add sample.torrent", r)
              })
            })
          })
        })
      })
    })
    run("web url", function(f) {
      // Browser address: .local → its known IP, URL base kept, never the API key
      var r = [Api.webUrl({type: "sonarr", url: "http://remembered.local:8989", apiKey: "k1"}),
               Api.webUrl({type: "radarr", url: "https://nas.example.org/radarr", apiKey: "k1"}),
               Api.webUrl({type: "qbittorrent", url: "http://10.0.0.5:8080/", username: "u", password: "p"})].join(" ")
      f(r === "http://127.0.0.1:8989/ https://nas.example.org/radarr/ http://10.0.0.5:8080/", r)
    })
    run("dl sab", function(f) {
      // SABnzbd: NZB upload (path and packed), paused, category; a non-NZB refused with a readable error;
      // queue/limit/history parsing; time and status helpers
      var dir = String(Qt.resolvedUrl("data/")).replace(/^file:\/\//, "")
      var link = "magnet:?dn=Packed.nzb&x.soarr.nzb=AAAAvXicPc1BDoIwEIXhPadoZi8F3RjTFhfEE-ABKI5Y0w6EKRY5vSEx7L7Fn_dUtQQvPjixG0hDmRcgkLrh4ajXcG9uhzNUJlO0WrEET6zhFeN4kTKllBOm1TrKuyHIuqnlsShOklYLRj2dR8GzfWMXNXAbRo9gFGMfkCLvEvYbkTWUIGgOFqeNpr1aJf-F2cVGyW3XqO3EZD8nSD7s"
      var s = Qbit.sortLinks([dir + "sample.nzb", link, dir + "sample.torrent"])
      var q = {type: "sabnzbd", url: base, apiKey: "sab"}
      Sab.categories(Api, q, function(okc, stc, cats) {
        Sab.append(Api, q, s.nzbs[0], "movies", true, function(ok1) {
          Sab.append(Api, q, s.nzbs[1], "", false, function(ok2) {
            Sab.append(Api, q, s.files[0], "", false, function(ok3, st3, d3, err3) {
              Sab.setLimit(Api, q, 512 * 1024, function(okl) {
                Sab.queue(Api, q, function(okq, stq, qu) {
                  Sab.history(Api, q, function(okh, sth, hist) {
                    Sab.setLimit(Api, q, 0, function() {
                      var added = qu.slots.slice(3).map(function(x) { return x.filename + "/" + x.cat + "/" + x.status }).join(",")
                      var r = [cats.join(","), ok1, ok2, added, ok3, err3, Sab.limit(qu), Sab.statusLine(qu),
                               Sab.line(qu.slots[0], false), hist.length, Sab.historyStatus(hist[1]).kind,
                               Sab.seconds("1:02:03"), Sab.seconds("2:01:00:00")].join(" ; ")
                      f(r === "movies,tv ; true ; true ; sample/movies/Paused,Packed/*/Queued ; false ; "
                            + "SABnzbd could not add sample.torrent ; 524288 ; 5.00 MB/s · 40.5 GB left · 1h 2m · limit 512.0 KB/s ; "
                            + "Downloading · 1.46 GB of 1.95 GB · 10m 0s · tv ; 2 ; failure ; 3723 ; 176400", r)
                    })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("dl qbit-v4-names", function(f) {
      // qBittorrent 4 (WebAPI < 2.11) uses pause/resume; the mock is v5 and answers those with 404
      var q = {type: "qbittorrent", url: base, username: "admin", password: "p+ss w&rd"}
      Qbit.stop(Api, q, false, ["aaa"], function(ok) {
        Qbit.remove(Api, q, ["bbb"], true, function(ok2) {
          Api.call(son, "GET", "/__log", null, function(ok3, st3, log) {
            var paths = log.filter(function(e) { return e.path.indexOf("/api/v2/torrents/") === 0 })
                           .map(function(e) { return e.path + " " + e.body }).join("|")
            f(!ok && ok2 && paths.indexOf("/api/v2/torrents/pause hashes=aaa") >= 0
              && paths.indexOf("/api/v2/torrents/delete") >= 0 && paths.indexOf("deleteFiles=true") >= 0, paths)
          })
        })
      })
    })
    // ListenBrainz only while "Discover music online" is on; GET only; labs: host for similar artists
    run("music discover", function(f) {
      var lid = {id: "LM", type: "lidarr", url: base, apiKey: "k1"}
      var lib = [{id: 1, foreignArtistId: "a74b1b7f", artistName: "Radiohead", added: "2026-12-01"},
                 {id: 2, foreignArtistId: "b10bbbfc", artistName: "The Beatles", added: "2026-12-02"}]
      var out = []
      Services.onlineMusic = false
      Music.items(Api, "trending", 1, lib, function(ok0, i0, m0, err0) {
        out.push("off=" + (!ok0 && err0.indexOf("off") >= 0))
        Services.onlineMusic = true
        Api.call({type: "listenbrainz"}, "POST", "/x", {}, function(okP, stP, dP, errP) {
          out.push("post=" + !okP)
          // A web page (ListenBrainz's browser check) instead of data: an error that says so, not an empty row
          Api.call({type: "listenbrainz"}, "GET", "/__browser_check", null, function(okB, stB, dB, errB) {
          out.push("check=" + (!okB && stB === 200 && errB.indexOf("web page") >= 0))
          Music.items(Api, "trending", 1, lib, function(ok1, i1, m1) {
            out.push("trend=" + i1.map(function(x) { return x.title + (x.inLibrary ? "*" : "") }).join(",") + ":" + m1)
            Music.items(Api, "albums", 1, lib, function(ok2, i2) {
              out.push("albums=" + i2.map(function(x) { return x.subtitle + "/" + x.title + "/" + x.mbid }).join(","))
              Music.items(Api, "similar", 1, lib, function(ok3, i3, m3, err3) {
                out.push("similar=" + (ok3 ? i3.map(function(x) { return x.title }).join(",") : err3))
                Music.items(Api, "genre:jazz", 1, lib, function(ok4, i4) {
                  out.push("jazz=" + i4.map(function(x) { return x.title }).join(","))
                  Music.lookup(Api, lid, i2[0], function(ok5, v5) {
                    out.push("albumArt=" + (ok5 && v5.poster.replace(base, "")) + ":" + (v5 && v5.arrItem && v5.arrItem.title))
                    Music.lookup(Api, lid, i1[1], function(ok6, v6) {
                      out.push("artistArt=" + (ok6 && v6.poster.replace(base, "")))
                      out.push("rows=" + Music.rows(["jazz"], true).join(",") + " label=" + Music.rowLabel("genre:jazz"))
                      Services.onlineMusic = false
                      var got = out.join(" | ")
                      f(got.indexOf("off=true | post=true | check=true") === 0
                        && got.indexOf("trend=Radiohead*,Portishead:false") >= 0
                        && got.indexOf("albums=Portishead/Dummy/8f6bd1e4") >= 0
                        && got.indexOf("similar=Nirvana,Portishead") >= 0
                        && got.indexOf("jazz=Chet Baker,Ella Fitzgerald") >= 0
                        && got.indexOf("albumArt=/remote-image/caa/1-250.jpg:Portishead") >= 0
                        && got.indexOf("artistArt=/remote-image/assets.fanart.tv/preview/8f6bd1e4.jpg") >= 0
                        && got.indexOf("rows=trending,albums,similar,genre:jazz label=Popular in Jazz") >= 0, got)
                    })
                  })
                })
              })
            })
          })
          })
        })
      })
    })
    // editqueue false (NZBGet refused, e.g. an unknown id) must not count as done
    run("rtorrent", function(f) {
      var r = {id: "RT", type: "rtorrent", url: base}
      var out = []
      var names = function(l) { return l.map(function(x) { return x.hash + ":" + x.state + ":" + x.progress }).join(",") }
      seq([
        function(next) { Logic.test(Api, r, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Torrent.torrents(Api, r, function(ok, st, l) {
            out.push("list=" + names(l) + "/" + l[0].category + "/" + l[1].ratio + "/" + l[0].num_leechs); next() }) },
        function(next) { Torrent.transfer(Api, r, function(ok, st, d) { out.push("tr=" + d.dl_info_speed + ":" + d.up_info_speed + ":" + d.dl_rate_limit); next() }) },
        function(next) { Torrent.setLimit(Api, r, 1000000, function(ok) {
            Torrent.transfer(Api, r, function(ok2, st2, d) { out.push("limit=" + ok + ":" + d.dl_rate_limit); next() }) }) },
        function(next) { Torrent.stop(Api, r, true, ["all"], function(ok, st, d, err) {
            Torrent.torrents(Api, r, function(ok2, st2, l) { out.push("stop=" + ok + err + ":" + names(l)); next() }) }) },
        function(next) { Torrent.start(Api, r, true, ["FFF666"], function(ok) {
            Torrent.torrents(Api, r, function(ok2, st2, l) { out.push("start=" + ok + ":" + l[0].state); next() }) }) },
        function(next) { Torrent.start(Api, r, true, ["NOPE"], function(ok, st, d, err) { out.push("fault=" + ok + ":" + err); next() }) },
        function(next) { Torrent.add(Api, r, true, "magnet:?xt=urn:btih:abc", [{name: "a.torrent", data: torrentData()}], true, function(ok, st, d, err) {
            out.push("add=" + ok + ":" + err); next() }) },
        function(next) { Torrent.add(Api, r, true, "", [{name: "b.torrent", data: "bm90YXRvcnJlbnQ"}], false, function(ok, st, d, err) {
            out.push("bad=" + ok + ":" + err); next() }) },
        function(next) { Torrent.details(Api, r, "FFF666", function(ok, d) {
            out.push("details=" + d.files[0].progress + ":" + d.trackers.length + ":" + d.peers[0].client); next() }) },
        function(next) { Logic.summary(Api, r, function(ok, text) { out.push("sum=" + ok + ":" + text); next() }) },
        function(next) { Torrent.remove(Api, r, ["GGG777"], true, function(ok) {
            Torrent.torrents(Api, r, function(ok2, st2, l) { out.push("rm=" + ok + ":" + l.length); next() }) }) },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("test=true:rTorrent 0.16.28") >= 0
            && got.indexOf("list=FFF666:downloading:0.5,GGG777:stoppedUP:1/linux isos/1.5/2") >= 0
            && got.indexOf("tr=500000:20000:0") >= 0 && got.indexOf("limit=true:1000000") >= 0
            && got.indexOf("stop=true:FFF666:stoppedDL:0.5,GGG777:stoppedUP:1") >= 0 && got.indexOf("start=true:downloading") >= 0
            && got.indexOf("fault=false:Could not find info-hash.") >= 0 && got.indexOf("add=true:") >= 0
            && got.indexOf("bad=false:Could not create download: invalid torrent") >= 0
            && got.indexOf("details=0.5:1:rTorrent 0.9.8") >= 0 && got.indexOf("sum=true:") >= 0 && got.indexOf("rm=true:1") >= 0, got)
        }])
    })

    run("proxmox", function(f) {
      var px = {id: "PX", type: "proxmox", url: base + "/px", apiKey: "root@pam!soarr=secret"}
      var out = []
      seq([
        function(next) { Logic.test(Api, px, function(ok, m) { out.push("test=" + ok + ":" + m); next() }) },
        function(next) { Logic.test(Api, {id: "PX2", type: "proxmox", url: base + "/px", apiKey: "root@pam!soarr=wrong"}, function(ok, m) { out.push("bad=" + ok + ":" + m); next() }) },
        function(next) { Proxmox.resources(Api, px, function(ok, r) {
            out.push("res=" + r.nodes.length + ":" + r.guests.map(function(g) { return g.vmid + "/" + Proxmox.guestLine(g) }).join(",") + ":" + Proxmox.nodeLine(r.nodes[0])); next() }) },
        function(next) { Logic.summary(Api, px, function(ok, t) { out.push("sum=" + t); next() }) },
        function(next) { Proxmox.act(Api, px, {node: "pve", type: "lxc", vmid: 101}, "start", function(ok, st, d) {
            Proxmox.act(Api, px, {node: "pve", type: "qemu", vmid: 100}, "shutdown", function(ok2) {
              Proxmox.resources(Api, px, function(ok3, r) { out.push("act=" + ok + ok2 + ":" + d + ":" + r.guests.map(function(g) { return g.status }).join(",")); next() }) }) }) },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("test=true:Proxmox VE 8.3.2") >= 0 && got.indexOf("bad=false:") >= 0
            && got.indexOf("res=1:100/VM · running · CPU 5 % · 2.00 GB of 4.00 GB · up 1 day,101/Container · stopped:online · CPU 8 % of 8 · 12.0 GB of 32.0 GB memory · 40.0 GB of 100.0 GB disk") >= 0
            && got.indexOf("sum=1 of 2 running") >= 0 && got.indexOf("act=truetrue:UPID:pve:00001:start:101:stopped,running") >= 0, got)
        }])
    })

    run("unraid", function(f) {
      var ur = {id: "UR", type: "unraid", url: base + "/ur", apiKey: "k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, ur, function(ok, m) { out.push("test=" + ok + ":" + m); next() }) },
        function(next) { Logic.test(Api, {id: "UR2", type: "unraid", url: base + "/ur", apiKey: "nope"}, function(ok, m) { out.push("bad=" + ok + ":" + m); next() }) },
        function(next) { Unraid.array(Api, ur, function(ok, a) {
            out.push("array=" + Unraid.arrayLine(a) + ":" + a.disks.map(function(d) { return d.name + "/" + d.temp }).join(",")); next() }) },
        function(next) { Logic.summary(Api, ur, function(ok, t) { out.push("sum=" + t); next() }) },
        function(next) { Unraid.containers(Api, ur, function(ok, l) { out.push("docker=" + l.map(function(c) { return c.name + "/" + Unraid.isRunning(c.state) }).join(",")); next() }) },
        function(next) { Unraid.act(Api, ur, "docker", "docker:def", true, function(ok) {
            Unraid.act(Api, ur, "vm", "vm:1", true, function(ok2) {
              Unraid.containers(Api, ur, function(ok3, l) { Unraid.vms(Api, ur, function(ok4, v) {
                out.push("act=" + ok + ok2 + ":" + l[1].state + ":" + v[0].state); next() }) }) }) }) },
        function(next) { Api.call({id: "URB", type: "sonarr", url: base, apiKey: "k1"}, "POST", "/__unraid_vms_broken", {}, function() {
            Unraid.vms(Api, ur, function(ok, v, err) { Unraid.containers(Api, ur, function(ok2, l) { out.push("broken=" + ok + ":" + err + ":" + ok2 + l.length); next() }) }) }) },
        function(next) { out.push("nokey=" + Logic.opensOnly({type: "unraid"}) + Logic.opensOnly(ur)); next() },
        // Without a key: the test only checks that the web page answers (not through the GraphQL handling)
        function(next) { Logic.test(Api, {id: "UR3", type: "unraid", url: base + "/api/v3"}, function(ok, m) {
            Api.call({id: "URL", type: "sonarr", url: base, apiKey: "k1"}, "GET", "/__log", null, function(o2, s2, log) {
              out.push("nokeytest=" + ok + ":" + m + ":" + log.filter(function(e) { return e.path === "/api/v3/" }).length); next() }) }) },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("test=true:Unraid · tower") >= 0 && got.indexOf("bad=false:Invalid API key") >= 0
            && got.indexOf("array=Array started · 1.86 TB free of 7.45 TB:parity/33,disk1/35") >= 0 && got.indexOf("sum=Array started") >= 0
            && got.indexOf("docker=plex/true,sonarr/false") >= 0 && got.indexOf("act=truetrue:RUNNING:RUNNING") >= 0
            && got.indexOf('broken=false:Cannot query field "domains" on type "Vms".:true2') >= 0 && got.indexOf("nokey=truefalse") >= 0 && got.indexOf("nokeytest=true:Reachable:1") >= 0, got)
        }])
    })

    // Jackett: key in the query for searches, its admin password's session cookie for the rest (a login on the
    // first refusal); Logic.test checks both
    run("jackett", function(f) {
      var jk = {id: "JK", name: "Jackett", type: "jackett", url: base + "/jk", apiKey: "k1", password: "jpw"}
      // Another address (localhost): its own cookies, so not the session of the right password
      var bad = {id: "JK2", name: "Jackett", type: "jackett", url: "http://localhost:8765/jk", apiKey: "k1", password: "nope"}
      var out = []
      seq([
        function(next) { Logic.test(Api, jk, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Jackett.indexers(Api, jk, function(ok, st, l) {
            out.push("idx=" + l.map(function(x) { return x.name + "/" + Jackett.indexerLine(x) }).join(",")); next() }) },
        function(next) { Jackett.search(Api, jk, "debian", function(ok, st, r, err, failed) {
            out.push("search=" + r.map(function(x) { return x.title + "/" + x.protocol + "/" + x.seeders + "/" + (x.magnetUrl ? "m" : x.downloadUrl ? "l" : "-") }).join(",")
                     + " failed=" + failed.join(";") + " link=" + Prowlarr.linkFor("http://192.168.1.250:9117", r[0]).replace(/\?.*/, ""))
            next() }) },
        function(next) { Jackett.test(Api, jk, "linuxtracker", function(ok) { Jackett.test(Api, jk, "slow", function(ok2, st2, d2, err2) {
            out.push("tests=" + ok + "/" + ok2); next() }) }) },
        function(next) { Logic.summary(Api, jk, function(ok, text) { out.push("sum=" + text); next() }) },
        function(next) { Jackett.search(Api, {id: "JK4", type: "jackett", url: base + "/jk", apiKey: "wrong"}, "x", function(ok, st, r, err) {
            out.push("searchkey=" + ok + ":" + err); next() }) },
        function(next) { Logic.test(Api, bad, function(ok, msg) { out.push("badpw=" + ok + ":" + msg); next() }) },
        function(next) { Logic.test(Api, {id: "JK3", type: "jackett", url: base + "/jk", apiKey: "wrong", password: "jpw"}, function(ok, msg) {
            out.push("badkey=" + ok + ":" + msg); next() }) },
        function() {
          var got = out.join(" | ")
          f(got === "test=true:Jackett v0.25.257 | idx=LinuxTracker/Public,SlowTracker/Request timed out"
            + " | search=Debian 12 amd64 DVD/torrent/40/l,Ubuntu 24.04 desktop/torrent/1/m failed=SlowTracker: Request timed out"
            + " link=http://192.168.1.250:9117/dl/linuxtracker/ | tests=true/false | sum=2 indexers · 1 with errors"
            + " | searchkey=false:Wrong API key (see the top of Jackett's page) | badpw=false:Jackett login failed (check the admin password) | badkey=false:Wrong API key (see the top of Jackett's page)", got)
        }])
    })

    // One Newznab / Torznab feed: XML read by ApiClient (items, attributes, caps; <error> answers as errors)
    run("newznab", function(f) {
      var nz = {id: "NZ", name: "NZBgeek", type: "newznab", url: base + "/nz", apiKey: "k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, nz, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Newznab.caps(Api, nz, function(ok, st, c) {
            var o = Newznab.categoryOptions(c)
            out.push("cats=" + o.keys.map(function(k) { return k + ":" + o.labels[k] }).join(",")); next() }) },
        function(next) { Newznab.search(Api, nz, "debian", "7000", function(ok, st, r) {
            out.push("search=" + r.map(function(x) { return [x.title, x.indexer, x.protocol, x.size, x.grabs, x.seeders,
                                                             x.magnetUrl ? "m" : "", Math.round(x.ageHours) > 0].join("/") }).join(","))
            out.push("send=" + Prowlarr.sameHost(r[0].downloadUrl, nz.url) + "/" + Prowlarr.sameHost(r[1].downloadUrl, nz.url))
            next() }) },
        function(next) { Newznab.search(Api, nz, "limit", "", function(ok, st, r, err) { out.push("limit=" + ok + ":" + err); next() }) },
        function(next) { Newznab.search(Api, nz, "html", "", function(ok, st, r, err) { out.push("html=" + ok); next() }) },
        function(next) { Logic.test(Api, {id: "NZ2", type: "newznab", url: base + "/nz", apiKey: "bad"}, function(ok, msg) {
            out.push("badkey=" + ok + ":" + msg); next() }) },
        function(next) { Logic.summary(Api, nz, function(ok, text) { out.push("sum=" + text); next() }) },
        function(next) { Api.call(nz, "GET", "/__log", null, function() { next() }) },
        function() {
          var got = out.join(" | ")
          f(got === "test=true:Indexer · Prowlarr | cats=:All categories,2000:Movies,7000:Books"
            + " | search=Debian.Handbook.2024.EPUB/NZBgeek/usenet/4797060/22///true,Matrix Generation (2024) 1080p WEBRip x264 -YTS/YTS/torrent/948174848//9/m/true"
            + " | send=true/false | limit=false:Request limit reached | html=false"
            + " | badkey=false:Incorrect user credentials | sum=Tap to search", got)
        }])
    })

    // Search indexers (overview): Prowlarr, Jackett and a Newznab indexer at once, with a category; merged newest
    // first, the same release once
    run("search indexers", function(f) {
      var pr = {id: "SP", name: "Prowlarr", type: "prowlarr", url: base + "/pr", apiKey: "k1"}
      var jk = {id: "SJ", name: "Jackett", type: "jackett", url: base + "/jk", apiKey: "k1", password: "jpw"}
      var nz = {id: "SN", name: "NZBgeek", type: "newznab", url: base + "/nz", apiKey: "k1"}
      var son = {id: "SS", type: "sonarr", url: base, apiKey: "k1"}
      var all = [son, pr, jk, nz], out = [], found = []
      out.push("all=" + Indexers.all(all).map(function(x) { return x.id }).join(","))
      var left = 3
      Indexers.all(all).forEach(function(svc) {
        Indexers.searchOne(Api, svc, "debian", "2000", function(ok, rs, err, fails) {
          found = found.concat(rs)
          if (--left > 0) return
          var merged = Indexers.byAge(Indexers.dedupe(found.concat(found.slice(0, 1))))
          out.push("merged=" + merged.length + "/" + (found.length + 1) + " first=" + merged[0].sid + " last=" + merged[merged.length - 1].sid)
          out.push("links=" + Indexers.linkFor(nz, base, merged.filter(function(r) { return r.sid === "SN" && r.protocol === "torrent" })[0]).substring(0, 7)
                   + "," + Indexers.linkFor(pr, "http://10.0.0.5:9696", merged.filter(function(r) { return r.sid === "SP" && r.protocol === "usenet" })[0]).replace(/\?.*/, ""))
          Api.call(son, "GET", "/__log", null, function(ok2, st2, log) {
            var q = function(prefix) { return log.filter(function(e) { return e.path.indexOf(prefix) === 0 && /debian|Query=debian|query=debian/i.test(e.query || "") }).map(function(e) { return e.query }).join(" ") }
            out.push("cat=" + (q("/pr/").indexOf("categories=2000") >= 0) + "/" + (q("/jk/").indexOf("Category%5B%5D=2000") >= 0) + "/" + (q("/nz/").indexOf("cat=2000") >= 0))
            var got = out.join(" | ")
            f(got === "all=SP,SJ,SN | merged=6/7 first=SP last=SN | links=magnet:,http://10.0.0.5:9696/1/download | cat=true/true/true", got)
          })
        })
      })
    })

    // The categories the indexers report: standard ones once and in order, an indexer's own with its name
    // (OldTracker is disabled: left out); nothing answered: the main standard ones
    run("indexer categories", function(f) {
      var pr = {id: "CP", name: "Prowlarr", type: "prowlarr", url: base + "/pr", apiKey: "k1"}
      var nz = {id: "CN", name: "NZBgeek", type: "newznab", url: base + "/nz", apiKey: "k1"}
      var jk = {id: "CJ", name: "Jackett", type: "jackett", url: base + "/jk", apiKey: "k1"}
      Indexers.loadCategories(Api, [pr, nz, jk], function(o) {
        Indexers.loadCategories(Api, [{id: "CX", name: "Gone", type: "newznab", url: "http://127.0.0.1:1", apiKey: "k1"}], function(o2) {
          var got = o.keys.map(function(k) { return k + "=" + o.labels[k] }).join(",") + " | none=" + o2.keys.length
                    + " | rows=" + ["2000", "2040", "7020", "100045"].map(function(k) { return o.rowLabels[k] + ":" + (o.levels[k] || 0) }).join(",")
                    + " | owners=" + Object.keys(o.owners).sort().map(function(k) { return k + ":" + o.owners[k] }).join(",")
          f(got === "=All categories,2000=Movies,2040=Movies/HD,100045=Movies/x264/720p · 1337x,5000=TV,7000=Books,7020=Books/EBook,101035=Console/Switch · NZBgeek | none=8 | rows=Movies:0,HD:1,EBook:1,x264/720p · 1337x:1 | owners=100045:CP,101035:CP", got)
        })
      })
    })

    // "Search in": all, each of Prowlarr's enabled indexers on its own (OldTracker is off), Jackett, a Newznab indexer;
    // one indexer: only its categories (no name after them) and only it searched (indexerIds)
    run("search one indexer", function(f) {
      var pr = {id: "TP", name: "Prowlarr", type: "prowlarr", url: base + "/pr", apiKey: "k1"}
      var nz = {id: "TN", name: "NZBgeek direct", type: "newznab", url: base + "/nz", apiKey: "k1"}
      var jk = {id: "TJ", name: "Jackett", type: "jackett", url: base + "/jk", apiKey: "k1"}
      var out = []
      Indexers.targets(Api, [pr, jk, nz], function(list) {
        out.push("targets=" + list.map(function(t) { return t.key + "/" + t.label + (t.detail ? "/" + t.detail : "") }).join(","))
        var geek = list.filter(function(t) { return t.key === "TP:1" })[0]
        Indexers.loadCategories(Api, [pr], function(o) {
          out.push("cats=" + o.keys.map(function(k) { return k + "=" + o.labels[k] }).join(",") + " owners=" + Object.keys(o.owners).length)
          Indexers.loadCategories(Api, [pr, jk, nz], function(o2) {
            out.push("direct=" + o2.keys.join(","))
            Indexers.searchOne(Api, pr, "onlyone", "2040", function(ok, rs) {
              Api.call({type: "sonarr", url: base, apiKey: "k1"}, "GET", "/__log", null, function(ok2, st2, log) {
                var q = log.filter(function(e) { return e.path === "/pr/api/v1/search" && (e.query || "").indexOf("onlyone") >= 0 }).map(function(e) { return e.query })[0] || ""
                out.push("q=" + (q.indexOf("indexerIds=1") >= 0) + "/" + (q.indexOf("categories=2040") >= 0) + " sid=" + (rs[0] && rs[0].sid))
                var got = out.join(" | ")
                f(got === "targets=all/All indexers,TP:2/1337x/via Prowlarr,TP:1/NZBgeek/via Prowlarr,TJ/Jackett/Jackett, all its trackers,TN/NZBgeek direct/Newznab, added directly"
                  + " | cats==All categories,2000=Movies,2040=Movies/HD,101035=Console/Switch owners=0"
                  + " | direct=,2000,2040,7000,7020 | q=true/true sid=TP", got)
              })
            }, 1)
          }, {key: "TN", sid: "TN"})
        }, geek)
      })
    })

    // Mylar3: Headphones' API (/api?apikey&cmd); {success: false, error} and its HTML error page as errors; actions "OK"
    run("mylar3", function(f) {
      var my = {id: "MY", name: "Mylar3", type: "mylar3", url: base + "/my", apiKey: "k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, my, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Logic.test(Api, {id: "MY2", type: "mylar3", url: base + "/my", apiKey: "bad"}, function(ok, msg) { out.push("bad=" + ok + ":" + msg); next() }) },
        function(next) { Logic.summary(Api, my, function(ok, text) { out.push("sum=" + text); next() }) },
        function(next) { Mylar.library(Api, my, function(ok, st, l) { out.push("lib=" + l.map(function(c) { return c.name + "/" + Mylar.comicLine(c) }).join(",")); next() }) },
        function(next) { Mylar.comic(Api, my, "160511", function(ok, st, d) {
            out.push("comic=" + d.comic.name + ":" + d.issues.map(function(i) { return Mylar.issueNo(i.number) + "/" + i.status }).join(",")); next() }) },
        function(next) { Mylar.wanted(Api, my, function(ok, st, w) { Mylar.upcoming(Api, my, function(ok2, st2, u) { Mylar.history(Api, my, function(ok3, st3, h) {
            out.push("lists=" + w.length + "/" + u.length + "/" + h.length + ":" + h[0].Provider); next() }) }) }) },
        function(next) { Mylar.find(Api, my, "saga", function(ok, st, r) { Mylar.find(Api, my, "nokey", function(ok2, st2, r2, err2) {
            out.push("find=" + r.map(function(x) { return x.name }).join(",") + " nokey=" + ok2 + ":" + err2); next() }) }) },
        function(next) { Mylar.add(Api, my, "busy", function(okB, stB, dB, errB) { out.push("busy=" + okB + ":" + errB); next() }) },
        function(next) { Mylar.add(Api, my, "83140", function(ok) { Mylar.want(Api, my, "1190001", function(ok2, st2, d2) {
            Mylar.comic(Api, my, "160511", function(ok3, st3, c3) {
              out.push("actions=" + ok + "/" + ok2 + ":" + d2 + ":" + c3.issues[1].status); next() }) }) }) },
        function(next) { Mylar.pause(Api, my, "160511", function(ok) { Mylar.library(Api, my, function(ok2, st2, l) {
            Mylar.remove(Api, my, "49901", true, function(ok3) { Mylar.library(Api, my, function(ok4, st4, l4) {
              out.push("pause=" + ok + ":" + l[0].status + " del=" + ok3 + ":" + l4.length); next() }) }) }) }) },
        function(next) { Mylar.refresh(Api, my, "160511", function(ok, st, d, err) {
            Api.call(my, "GET", "?cmd=refreshComic&id=1", null, function(ok2, st2, d2, err2) {
              out.push("refresh=" + ok + ":" + d + " raw=" + ok2 + ":" + err2); next() }) }) },
        function(next) { out.push("cover=" + Mylar.cover("http://h:8090/", my, "160511")); next() },
        // From #25 on: #25 wanted, #24 (before it) back to skipped; one search after
        function(next) { Mylar.comic(Api, my, "160511", function(ok0, st0, c0) {
            Mylar.wantMany(Api, my, "160511", c0.issues, 25, function(ok, count, err) {
              out.push("from25=" + ok + ":" + count)
            }, function(ok2) {
              Mylar.comic(Api, my, "160511", function(ok3, st3, c3) {
                out.push("after=" + c3.issues.map(function(i) { return i.number + "/" + i.status }).join(",")
                         + " none=" + Mylar.issueValue("1.MU") + "/" + Mylar.issueValue(""))
                next() }) }) }) },
        function(next) { Api.call({type: "sonarr", url: base, apiKey: "k1"}, "GET", "/__log", null, function(ok, st, log) {
            var del = log.filter(function(e) { return e.path === "/my/api" && (e.query || "").indexOf("cmd=delComic") >= 0 })[0]
            out.push("delq=" + (del && del.query.indexOf("directory=true") >= 0)); next() }) },
        function() {
          var got = out.join(" | ")
          f(got === "test=true:Mylar3 0dcf7c2 | bad=false:Incorrect API key | sum=2 comics · 1 wanted"
            + " | lib=Absolute Wonder Woman/2024 · DC Comics · 27 issues,Saga/2012 · Image · 72 issues"
            + " | comic=Absolute Wonder Woman:#27/Wanted,#26/Downloaded,#25/Skipped,#24/Skipped | lists=1/1/1:NZBgeek"
            + " | find=Saga,Paper Girls nokey=false:Mylar3 couldn't do this (is its ComicVine API key set?)"
            + " | busy=false:Mylar3 is busy, try again in a moment | actions=true/true:OK:Wanted | pause=true:Paused del=true:1"
            + " | refresh=true:OK raw=false:Mylar3 ran into an error (see its log)"
            + " | cover=http://h:8090/api?apikey=k1&cmd=getArt&id=160511 | from25=true:1"
            + " | after=27/Wanted,26/Wanted,25/Wanted,24/Skipped none=1/-1 | delq=true", got)
        }])
    })

    // ComicVine (Discover comics): only while switched on and with the user's key; rows one tile per series, marked
    // against Mylar3's library; details as plain text; its errors (status_code) shown
    run("comicvine", function(f) {
      var out = []
      Services.onlineComics = false
      Services.setComicVineKey("")
      seq([
        function(next) { Comics.items(Api, "week", 1, [], function(ok, i, m, err) { out.push("off=" + ok + ":" + err); next() }) },
        function(next) { Services.onlineComics = true; Comics.items(Api, "week", 1, [], function(ok, i, m, err) { out.push("nokey=" + ok + ":" + err); next() }) },
        function(next) { Services.setComicVineKey("cvkey"); Comics.items(Api, "week", 1, [{id: "160511"}], function(ok, i, m) {
            out.push("week=" + i.map(function(x) { return x.title + " " + x.subtitle + (x.inLibrary ? "*" : "") }).join(",") + ":" + m); next() }) },
        function(next) { Comics.items(Api, "new", 1, [], function(ok, i) { out.push("new=" + i.map(function(x) { return x.title }).join(",")); next() }) },
        function(next) { Comics.items(Api, "pub:DC Comics", 1, [], function(ok, i, m, err) {
            out.push("dc=" + i.map(function(x) { return x.title }).join(",") + ":" + m + " rows=" + Comics.rows(["DC Comics", "Image"]).join(",")
                     + " label=" + Comics.rowLabel("pub:DC Comics") + " bad=" + Comics.parsePublishers("x").length); next() }) },
        function(next) { Comics.search(Api, "saga", [], function(ok, r) { out.push("search=" + r.map(function(x) { return x.title + " (" + x.year + ") " + x.subtitle }).join(",")); next() }) },
        function(next) { Comics.details(Api, "160511", function(ok, d) { Comics.details(Api, "999", function(ok2, d2, err2) {
            out.push("details=" + d.title + "/" + d.publisher + "/" + d.issues + "/" + d.lastIssue + "/" + d.description.replace(/\n/g, "|") + " missing=" + ok2 + ":" + err2); next() }) }) },
        function(next) { Api.call({type: "comicvine"}, "POST", "/issues/", {}, function(ok, st, d, err) { out.push("post=" + ok); next() }) },
        function(next) { Api.call({type: "comicvine"}, "GET", "@evil.example/x", null, function(ok, st, d, err) { out.push("host=" + ok); next() }) },
        function(next) { out.push("week0=" + /^\d{4}-\d\d-\d\d\|\d{4}-\d\d-\d\d$/.test(Comics.week(0)) + ":" + Comics.week(0, new Date(2026, 11, 25).getTime())); next() },
        function() {
          Services.onlineComics = false
          Services.setComicVineKey("")
          var got = out.join(" | ")
          f(got === "off=false:Comic discovery is off (Settings) | nokey=false:Enter your ComicVine API key (Settings)"
            + " | week=Absolute Wonder Woman #27*,100 Bullets: The US of Anger #6:false | new=Jessica Jones: Alias"
            + " | dc=Absolute Wonder Woman,100 Bullets: The US of Anger:false rows=week,new,pub:DC Comics,pub:Image label=New from DC bad=0"
            + " | search=Saga (2012) Image | details=Absolute Wonder Woman/DC Comics/27/#27/Diana in a new world.||Second & last. missing=false:ComicVine: Object Not Found"
            + " | post=false | host=false | week0=true:2026-12-21|2026-12-27", got)
        }])
    })

    // Tankarr: its own API with X-Api-Key; library, volumes, monitoring, wanted (series with nothing missing left out),
    // search with AniList ids, add, queue, delete with files
    run("tankarr", function(f) {
      var tk = {id: "TK", name: "Tankarr", type: "tankarr", url: base + "/tk", apiKey: "k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, tk, function(ok, m) { Logic.summary(Api, tk, function(ok2, t) { out.push("test=" + ok + ":" + m + " sum=" + t); next() }) }) },
        function(next) { Logic.test(Api, {id: "TK2", type: "tankarr", url: base + "/tk", apiKey: "bad"}, function(ok, m) { out.push("bad=" + ok + ":" + m); next() }) },
        function(next) { Tankarr.library(Api, tk, function(ok, st, l) { out.push("lib=" + l.map(function(m) { return m.title + "/" + Tankarr.seriesLine(m) }).join(",")); next() }) },
        function(next) { Tankarr.units(Api, tk, "d05ed5d1-edd9-4db9-a3af-de8c7270c345", function(ok, st, u) {
            out.push("units=" + u.books.length + ":" + u.books.map(Tankarr.bookLine).slice(1, 3).join("|")); next() }) },
        function(next) { Tankarr.setVolume(Api, tk, "d05ed5d1-edd9-4db9-a3af-de8c7270c345", "3", "ignored", function(ok) {
            Tankarr.units(Api, tk, "d05ed5d1-edd9-4db9-a3af-de8c7270c345", function(ok2, st2, u) {
              out.push("ignore=" + ok + ":" + Tankarr.bookLine(u.books[2]) + ":" + u.books[2].volume_monitor_state); next() }) }) },
        function(next) { Tankarr.setMonitoring(Api, tk, "8878cd6e", "future", function(ok) { Tankarr.series(Api, tk, "8878cd6e", function(ok2, st2, s) {
            out.push("mode=" + ok + ":" + Tankarr.monitorLabel(s.monitor_mode)); next() }) }) },
        function(next) { Tankarr.wanted(Api, tk, function(ok, st, w) { out.push("wanted=" + w.map(function(x) { return x.manga.title + ":" + x.chapters.map(Tankarr.unitName).join("+") }).join(",")); next() }) },
        function(next) { Tankarr.find(Api, tk, "dragon ball", function(ok, st, r) {
            out.push("find=" + r.map(function(x) { return x.title + "/" + Tankarr.anilistId(x) + (x.in_library ? "*" : "") }).join(","))
            Tankarr.add(Api, tk, r[1], "existing", "chapters", false, function(ok2) { next() }) }) },
        function(next) { Tankarr.queue(Api, tk, function(ok, st, q) { out.push("queue=" + q.jobs.length + "/" + q.torrents.length); next() }) },
        function(next) { Tankarr.searchMissing(Api, tk, "8878cd6e", function(ok) { Tankarr.searchWanted(Api, tk, function(ok2) {
            Tankarr.remove(Api, tk, "8878cd6e", true, function(ok3, st3, d3) { Tankarr.library(Api, tk, function(ok4, st4, l4) {
              out.push("actions=" + ok + "/" + ok2 + "/" + ok3 + ":" + d3.files + ":" + l4.length); next() }) }) }) }) },
        function(next) { Tankarr.queue(Api, tk, function(ok, st, q) {
            var t = q.torrents
            Tankarr.importTorrent(Api, tk, 4, false, function(ok1) { Tankarr.retryTorrent(Api, tk, 7, function(ok2) {
              Tankarr.importTorrent(Api, tk, 1, false, function(ok3, st3) { Tankarr.importTorrent(Api, tk, 8, false, function(ok5, st5, d5, err5) {
                Tankarr.setVolume(Api, tk, "d05ed5d1-edd9-4db9-a3af-de8c7270c345", "1", "sometimes", function(ok7, st7, d7, err7) {
                Tankarr.importTorrent(Api, tk, 8, true, function(ok6) { Tankarr.queue(Api, tk, function(ok4, st4, q4) {
                out.push("torrents=" + Tankarr.canImport(t[0]) + "/" + Tankarr.canImport(t[1]) + "/" + Tankarr.canRetry(t[2]) + ":"
                         + q4.torrents[1].status + ":" + q4.torrents[2].status + ":" + st3
                         + " lang=" + Tankarr.needsLanguage(t[3]) + "/" + Tankarr.canImport(t[3]) + ":" + ok5 + "/" + ok6 + ":" + q4.torrents[3].status + " errors=" + err5 + "|" + err7); next() }) }) }) }) }) }) }) }) },
        function(next) { Api.call({type: "sonarr", url: base, apiKey: "k1"}, "GET", "/__log", null, function(ok, st, log) {
            var add = log.filter(function(e) { return e.path === "/tk/api/manga" && e.method === "POST" })[0]
            out.push("addbody=" + (add ? add.body : "")); next() }) },
        function() {
          var got = out.join(" | ")
          f(got === "test=true:Tankarr 0.24.3 sum=2 series · 74 missing | bad=false:Unauthorized (check API key / credentials)"
            + " | lib=ATTACK ON TITAN/2009 · Hajime Isayama · 2 of 34 volumes,DRAGON BALL/1984 · Akira Toriyama · 0 of 42 volumes"
            + " | units=4:Ch. 5–8 · Downloaded|Ch. 9–12 · Missing | ignore=true:Ch. 9–12 · Ignored:ignored | mode=true:Future only"
            + " | wanted=ATTACK ON TITAN:Volume 3+Volume 4 | find=DRAGON BALL/30042*,Dragonball Z: Rebirth of F/86000"
            + " | queue=1/4 | actions=true/true/true:true:1 | torrents=false/true/true:imported:queued:409 lang=true/true:false/true:imported"
            + " errors=Import refused: OCR could not confirm the pages are English; confirm the language to import them.|Input should be 'automatic', 'monitored' or 'ignored'"
            + ' | addbody={"language":"en","manga_id":"mb:21481","monitor_mode":"existing","provider":"catalogue","search_now":false,"series_unit":"chapters"}', got)
        }])
    })

    // AniList (Discover manga): only while switched on; rows, a genre, search, details (staff: story/art only), the
    // match to Tankarr by AniList id; a mutation refused; errors shown
    run("anilist", function(f) {
      var tk = {id: "TA", name: "Tankarr", type: "tankarr", url: base + "/tk", apiKey: "k1"}
      var out = []
      Services.onlineManga = false
      seq([
        function(next) { Manga.items(Api, "trending", 1, [], function(ok, i, m, err) { out.push("off=" + ok + ":" + err); Services.onlineManga = true; next() }) },
        function(next) { Manga.items(Api, "trending", 1, [{title: "DRAGON BALL"}], function(ok, i, m) {
            out.push("trend=" + i.map(function(x) { return x.title + "/" + x.subtitle + "/" + x.rating + (x.inLibrary ? "*" : "") }).join(",") + ":" + m); next() }) },
        function(next) { Manga.items(Api, "top", 1, [], function(ok, i) { Manga.items(Api, "genre:Horror", 1, [], function(ok2, i2) {
            out.push("top=" + i.map(function(x) { return x.title }).join(",") + " horror=" + i2.map(function(x) { return x.title }).join(",")
                     + " rows=" + Manga.rows(["Horror"]).join(",") + " label=" + Manga.rowLabel("genre:Sci-Fi")); next() }) }) },
        function(next) { Manga.search(Api, "dragon", [], function(ok, r) { out.push("search=" + r.map(function(x) { return x.anilistId }).join(",")); next() }) },
        function(next) { Manga.details(Api, "30042", function(ok, d) { Manga.details(Api, "999", function(ok2, d2, err2) {
            out.push("details=" + d.title + "/" + d.year + "/" + Manga.statusLabel(d.status) + "/" + d.volumes + "/" + d.rating + "/" + d.authors.join("+")
                     + "/" + d.description.replace(/\n/g, "|") + " missing=" + ok2 + ":" + err2)
            Manga.tankarrMatch(Api, tk, d, "30042", function(ok3, hit) {
              Manga.tankarrMatch(Api, tk, {title: "Nothing"}, "1", function(ok4, hit4) {
                out.push("match=" + (hit && hit.id) + ":" + (hit && hit.in_library) + " none=" + ok4 + ":" + hit4); next() }) }) }) }) },
        function(next) { Api.call({type: "anilist"}, "POST", "", {query: "mutation { SaveMediaListEntry(mediaId: 1) { id } }"}, function(ok, st, d, err) {
            out.push("mutation=" + ok + ":" + err); next() }) },
        function(next) { out.push("norm=" + Manga.norm("JoJo's Bizarre: Part 7–Steel") + "|" + Manga.norm("進撃の巨人")); next() },
        function() {
          Services.onlineManga = false
          var got = out.join(" | ")
          f(got === "off=false:Manga discovery is off (Settings) | trend=Blink Master of the Magic Academy/Manhwa/7.6,Dragon Ball//8.4*:true"
            + " | top=Berserk,One Piece horror=Chainsaw Man rows=trending,popular,top,genre:Horror label=Popular in Science fiction"
            + " | search=30042,86508 | details=Dragon Ball/1984/Finished/42/8.4/Akira Toriyama/Son Goku grows up.||(Source: Viz) missing=false:AniList: Not Found."
            + " | match=mb:997:true none=true:null | mutation=false:Only reading from AniList | norm=jojo s bizarre part 7 steel|進撃の巨人", got)
        }])
    })

    // Tracearr: the key as a bearer token; the Tautulli page's calls (now playing, history by cursor, most watched,
    // stop a stream)
    run("tracearr", function(f) {
      var ta = {id: "TA", name: "Tracearr", type: "tracearr", url: base + "/ta", apiKey: "trr_pub_k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, ta, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Tracearr.activity(Api, ta, function(ok, a) {
            out.push("now=" + Tracearr.summary(a) + ": " + a.sessions.map(function(s) {
                return Tracearr.title(s) + " / " + Tracearr.stateLabel(s) + " · " + Tracearr.streamLine(s) + " / " + Math.round(Tracearr.progress(s) * 100)
                       + " / " + Tracearr.transcoding(s) }).join(" ; "))
            out.push("img=" + Tracearr.image("http://h:3000/", ta, a.sessions[1], 200) + "," + Tracearr.image("http://h:3000", ta, a.sessions[0], 200))
            next() }) },
        function(next) { Tracearr.history(Api, ta, null, function(ok, recs, total, err, nextCursor) {
            Tracearr.history(Api, ta, nextCursor, function(ok2, recs2, total2, err2, next2) {
              out.push("hist=" + recs.length + "+" + recs2.length + ":" + total + ":" + nextCursor + ":" + next2 + ":" + Tracearr.historyParts(recs[0]).join("/"))
              next() }) }) },
        function(next) { Tracearr.homeStats(Api, ta, 30, function(ok, list) {
            out.push("stats=" + list.map(function(x) { return x.stat_title + ":" + x.rows.map(function(r) { return r.title + "×" + r.total_plays }).join("+") }).join(",")); next() }) },
        function(next) { Tracearr.activity(Api, ta, function(ok, a) { Tracearr.terminate(Api, ta, a.sessions[1], "Stopped from Soarr", function(ok2, st2, d2) {
            Tracearr.activity(Api, ta, function(ok3, a3) {
              Tracearr.terminate(Api, ta, {id: "gone"}, "", function(ok4, st4, d4, err4) {
                out.push("stop=" + ok2 + ":" + d2.message + ":" + a3.count + " again=" + ok4 + ":" + err4); next() }) }) }) }) },
        function(next) { Logic.summary(Api, ta, function(ok, text) { out.push("sum=" + text); next() }) },
        function(next) { Logic.test(Api, {id: "TA2", type: "tracearr", url: base + "/ta", apiKey: "bad"}, function(ok, msg) {
            out.push("badkey=" + ok + ":" + msg); next() }) },
        function() {
          var got = out.join(" | ")
          f(got === "test=true:Tracearr v3.4.0"
            + " | now=2 streams · 4.1 Mbps: Soarr Test Movie (2024) / Playing · soarr · Test phone · Direct play · 720p · 0.1 Mbps / 27 / false"
            + " ; The Expanse · S1E3 · Remember the Cant / Paused · family · Plex for Android · Transcoding · 1080p · 4.0 Mbps / 25 / true"
            + " | img=http://h:3000/api/v1/images/proxy?server=1&url=/library/metadata/5/thumb,"
            + " | hist=2+1:-1:page2:null:soarr/Test phone/87 %"
            + " | stats=Most watched movies:Dune (2021)×4+Arrival (2016)×1,Most watched shows:"
            + " | stop=true:Stopped from Soarr:1 again=false:Session not found | sum=1 stream · 0.1 Mbps"
            + " | badkey=false:Invalid API key format", got)
        }])
    })

    run("tautulli", function(f) {
      var tt = {id: "TT", type: "tautulli", url: base + "/tt", apiKey: "k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, tt, function(ok, m) { out.push("test=" + ok + ":" + m); next() }) },
        function(next) { Logic.test(Api, {id: "TT2", type: "tautulli", url: base + "/tt", apiKey: "bad"}, function(ok, m) { out.push("badkey=" + ok + ":" + m); next() }) },
        function(next) { Logic.summary(Api, tt, function(ok, t) { out.push("sum=" + t); next() }) },
        function(next) { Logic.summary(Api, {id: "TT3", type: "tautulli", url: base + "/tt"}, function(ok, t) {
            out.push("nokey=" + t + ":" + Logic.opensOnly({type: "tautulli"}) + Logic.opensOnly(tt)); next() }) },
        function(next) { Tautulli.activity(Api, tt, function(ok, a) {
            out.push("now=" + a.sessions.map(function(s) { return Tautulli.title(s) + " / " + Tautulli.streamLine(s) }).join(" + ")); next() }) },
        function(next) { Tautulli.history(Api, tt, null, function(ok, recs, total) { out.push("hist=" + total + ":" + Tautulli.title(recs[0])); next() }) },
        function(next) { Tautulli.homeStats(Api, tt, 30, function(ok, list) { out.push("stats=" + list.map(function(s) { return s.stat_id + ":" + s.rows.length }).join(",")); next() }) },
        function(next) { Tautulli.terminate(Api, tt, {session_id: "def"}, "bye", function(ok) {
            Tautulli.activity(Api, tt, function(ok2, a) { out.push("stop=" + ok + ":" + a.count); next() }) }) },
        function(next) { out.push("img=" + Tautulli.image("http://h:8181/", tt, "/library/metadata/1/thumb/1", 200)); next() },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("test=true:Tautulli v2.15.2") >= 0 && got.indexOf("badkey=false:Invalid apikey") >= 0
            && got.indexOf("sum=2 streams · 12.2 Mbps") >= 0 && got.indexOf("nokey=Opens in the browser:truefalse") >= 0
            && got.indexOf("now=The Expanse · S1E3 · Remember the Cant / dos · Plex for Android · Direct play · 1080p · 8.2 Mbps + Dune (2021) / family · Chrome · Transcoding · 720p · 4.0 Mbps · outside") >= 0
            && got.indexOf("hist=1:Andor · S1E1 · Kassa") >= 0 && got.indexOf("stats=top_movies:1,top_users:1,top_music:0") >= 0
            && got.indexOf("stop=true:1") >= 0
            && got.indexOf("img=http://h:8181/api/v2?apikey=k1&cmd=pms_image_proxy&img=%2Flibrary%2Fmetadata%2F1%2Fthumb%2F1&width=200&fallback=poster") >= 0, got)
        }])
    })

    run("seerr", function(f) {
      var se = {id: "SE", type: "seerr", url: base + "/se", apiKey: "k1"}
      var out = []
      seq([
        function(next) { Logic.test(Api, se, function(ok, m) { out.push("test=" + ok + ":" + m); next() }) },
        function(next) { Logic.test(Api, {id: "SE2", type: "seerr", url: base + "/se", apiKey: "nope"}, function(ok, m) { out.push("badkey=" + ok + ":" + m); next() }) },
        function(next) { Logic.summary(Api, se, function(ok, t) { out.push("sum=" + t); next() }) },
        function(next) { Seerr.requests(Api, se, "pending", 1, function(ok, recs, tot) {
            out.push("pending=" + tot + ":" + recs.map(function(r) { return r.id + "/" + Seerr.statusLabel(r) + "/" + Seerr.line(r, "") }).join(",")); next() }) },
        function(next) { Seerr.title(Api, se, {type: "tv", media: {tmdbId: 1399, mediaType: "tv"}}, function(t) { out.push("title=" + t.title + " " + t.year); next() }) },
        function(next) { Seerr.approve(Api, se, 3, function(ok1) { Seerr.decline(Api, se, 4, function(ok2) {
            Seerr.requests(Api, se, "all", 1, function(ok, recs) { out.push("acted=" + ok1 + ok2 + ":" + recs.map(function(r) { return r.id + "/" + Seerr.statusLabel(r) }).join(",")); next() }) }) }) },
        function(next) { Seerr.remove(Api, se, 4, function(ok) { Seerr.counts(Api, se, function(ok2, st, c) { out.push("rm=" + ok + ":" + c.total); next() }) }) },
        function(next) { Seerr.requestTitle(Api, se, "series", 1399, function(ok, st, d) { out.push("req=" + ok + ":" + JSON.stringify(d.body)); next() }) },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("test=true:Seerr 3.5.2") >= 0 && got.indexOf("badkey=false:You do not have permission") >= 0
            && got.indexOf("sum=2 requests waiting") >= 0
            && got.indexOf("pending=2:3/Pending approval/Movie · family,4/Pending approval/Series · seasons 1, 2 · family") >= 0
            && got.indexOf("title=Game of Thrones 2011") >= 0
            && got.indexOf("acted=truetrue:3/Approved, processing,4/Declined,1/Available") >= 0
            && got.indexOf("rm=true:2") >= 0 && got.indexOf('req=true:{"mediaId":1399,"mediaType":"tv","seasons":"all"}') >= 0, got)
        }])
    })

    run("several at once", function(f) {
      var son = {id: "SS", type: "sonarr", url: base, apiKey: "k1"}, rad = {id: "SR", type: "radarr", url: base, apiKey: "k1"}
      Arr.monitorMany(Api, son, [{id: 1}, {id: 2}], false, function(ok1) {
        Arr.deleteMany(Api, rad, [{id: 2}], true, function(ok2) {
          Arr.searchMany(Api, rad, [{id: 1}, {id: 2}], function(ok3) {
            Arr.searchMany(Api, son, [{id: 1}, {id: 2}], function(ok4) {
              Api.call(son, "GET", "/__log", null, function(ok5, st5, log) {
                var mine = log.filter(function(e) {
                  return /\/(series|movie)\/editor$/.test(e.path) || (e.path === "/api/v3/command" && /SeriesSearch|MoviesSearch/.test(e.body) && /"(movieIds":\[1,2\]|seriesId":[12])/.test(e.body))
                }).map(function(e) { return e.method + " " + e.path.replace("/api/v3", "") + " " + e.body })
                var got = [ok1, ok2, ok3, ok4].join(",") + " | " + mine.slice(-5).join(" | ")
                f(ok1 && ok2 && ok3 && ok4
                  && got.indexOf('PUT /series/editor {"monitored":false,"seriesIds":[1,2]}') >= 0
                  && got.indexOf('DELETE /movie/editor {"deleteFiles":true,"movieIds":[2]}') >= 0
                  && got.indexOf('"movieIds":[1,2]') >= 0 && got.indexOf('"seriesId":2') >= 0, got)
              })
            })
          })
        })
      })
    })

    run("several at once chaptarr", function(f) {
      // Chaptarr item by item: monitoring sets the ebook/audiobook flags, deleting says "both formats"
      var ch = {id: "SC", type: "chaptarr", url: base + "/ch", apiKey: "k1"}
      Arr.loadLibrary(Api, ch, function(ok0, st0, authors) {
        Arr.monitorMany(Api, ch, authors.slice(0, 1), false, function(ok1) {
          Arr.deleteMany(Api, ch, authors.slice(0, 1), false, function(ok2) {
            Api.call({id: "SCL", type: "sonarr", url: base, apiKey: "k1"}, "GET", "/__log", null, function(ok3, st3, log) {
              var mine = log.filter(function(e) { return e.path.indexOf("/ch/api/v1/author/" + authors[0].id) === 0 })
                            .map(function(e) { return e.method + " " + e.query + " " + (e.method === "PUT" ? JSON.parse(e.body).monitored : "") })
              var got = ok0 + "," + ok1 + "," + ok2 + " | " + mine.slice(-2).join(" | ")
              f(ok1 && ok2 && got.indexOf("PUT  false") >= 0 && got.indexOf("applyToBothFormats=true") >= 0, got)
            })
          })
        })
      })
    })

    run("no key in errors", function(f) {
      // A server error: Qt's text names the address, and SABnzbd's has the API key in it; it must not show
      var sb = {id: "NK", type: "sabnzbd", url: base, apiKey: "sab-secret-key-123"}
      Api.call(sb, "GET", "mode=boom", null, function(ok, st, d, err) {
        f(!ok && st === 500 && err.indexOf("secret") < 0 && err.indexOf("apikey") < 0 && err.length > 0, st + " " + err)
      })
    })

    run("unreachable errors", function(f) {
      var yes = ["Connection refused", "Host nas.lan not found", "Request timed out", "Not reachable at home or outside: is your VPN on?",
                 "nas.local not found on the local network (mDNS)", "Network unreachable"]
      var no = ["Unauthorized (check API key / credentials)", "qBittorrent login failed (check username / password)",
                "Deluge login failed (check the password)", "HTTP 500", "Unexpected answer (is this address the service's own?)"]
      var bad = yes.filter(function(e) { return !Logic.unreachable(e) }).concat(no.filter(function(e) { return Logic.unreachable(e) }))
      f(bad.length === 0, bad.join(" | "))
    })

    run("download details", function(f) {
      var qb = {id: "DQ", type: "qbittorrent", url: base, username: "admin", password: "p+ss w&rd"}
      var tr = {id: "DT", type: "transmission", url: base, username: "u", password: "p"}
      var dl = {id: "DD", type: "deluge", url: base, password: "deluge"}
      var nz = {id: "DN", type: "nzbget", url: base, username: "u", password: "p"}
      var sb = {id: "DS", type: "sabnzbd", url: base, apiKey: "sab"}
      var out = []
      var line = function(d) { return d.files.map(function(x) { return x.name + "@" + x.progress }).join("+") + "/"
                                      + (d.trackers || []).map(function(x) { return x.status + (x.message ? ":" + x.message : "") }).join("+") + "/"
                                      + (d.peers || []).map(function(x) { return x.client + "@" + x.down }).join("+") }
      Torrent.details(Api, qb, "aaa", function(ok1, d1) {
        out.push("qb=" + ok1 + ":" + line(d1))
        Torrent.details(Api, tr, "aaa111", function(ok2, d2) {
          out.push("tr=" + ok2 + ":" + line(d2))
          Torrent.details(Api, dl, "ddd444", function(ok3, d3) {
            out.push("dl=" + ok3 + ":" + line(d3))
            Nzbget.details(Api, nz, "101", function(ok4, d4) {
              out.push("nz=" + ok4 + ":" + d4.files.map(function(x) { return x.name + "@" + x.progress }).join("+") + "/" + d4.log.map(function(x) { return x.kind }).join("+"))
              Sab.details(Api, sb, "n1", null, function(ok5, d5) {
                Sab.details(Api, sb, "h1", {stage_log: [{name: "Repair", actions: ["Repair failed, not enough repair blocks"]}], fail_message: "Unpacking failed"}, function(ok6, d6) {
                  out.push("sab=" + ok5 + ":" + d5.files.map(function(x) { return x.name + "@" + x.progress }).join("+") + "/" + d6.log.map(function(x) { return x.kind + ":" + x.text }).join("+"))
                  var got = out.join(" | ")
                  f(got === "qb=true:ubuntu/ubuntu.iso@0.42+ubuntu/readme.txt@1/Working+Not working:Connection timed out/Transmission 4.0@500000"
                        + " | tr=true:ubuntu.iso@0.5/Working/qBittorrent 5.0@300000"
                        + " | dl=true:fedora/fedora.iso@0.25/Announce OK/Deluge 2.1@1000000"
                        + " | nz=true:show.part01.rar@0.75/INFO+ERROR"
                        + " | sab=true:show.part01.rar@0.5/ERROR:Repair: Repair failed, not enough repair blocks+ERROR:Unpacking failed", got)
                })
              })
            })
          })
        })
      })
    })

    run("blocklist", function(f) {
      var son = {id: "BLS", type: "sonarr", url: base, apiKey: "k1"}
      Arr.blocklist(Api, son, 1, function(ok, recs, total) {
        var reasons = recs.map(function(r) { return Arr.blocklistReason(r) }).join(" | ")
        Arr.removeBlocklist(Api, son, 502, function(ok2) {
          Arr.blocklist(Api, son, 1, function(ok3, recs3, total3) {
            var got = ok + ":" + total + ":" + reasons + " / " + ok2 + ":" + total3
            f(got === "true:2:PAR: FAILURE · Delete: HEALTH | Manually marked as failed / true:1", got)
          })
        })
      })
    })

    run("manual import", function(f) {
      var son = {id: "MS", type: "sonarr", url: base, apiKey: "k1"}, rad = {id: "MR", type: "radarr", url: base, apiKey: "k1"}
      var out = []
      Arr.manualImportList(Api, son, "dl-tv", function(ok, st, items) {
        out.push("tv=" + items.length + ":" + items.map(function(it) { return Arr.importMatched(son, it) }).join(",")
                 + ":" + Arr.matchText(son, items[0]) + ":" + Arr.rejectionText(items[1]))
        // The second file: the user picks The Expanse, episode 2
        var picked = JSON.parse(JSON.stringify(items[1]))
        picked.series = items[0].series; picked.episodes = [{id: 102, seasonNumber: 1, episodeNumber: 2}]
        Arr.manualImport(Api, son, [items[0], picked], function(ok2) {
          Arr.manualImportList(Api, rad, "dl-movie", function(ok3, st3, movies) {
            out.push("movie=" + Arr.matchText(rad, movies[0]))
            Arr.manualImport(Api, rad, movies, function(ok4) {
              Api.call(son, "GET", "/__log", null, function(ok5, st5, log) {
                var cmds = log.filter(function(e) { return e.path === "/api/v3/command" && e.body.indexOf("ManualImport") >= 0 })
                  .map(function(e) { return JSON.parse(e.body) })
                var tv = cmds[0] || {files: []}, mv = cmds[1] || {files: []}
                out.push("cmd=" + cmds.length + ":" + tv.importMode + ":" + tv.files.map(function(x) { return x.seriesId + "/" + x.episodeIds.join("+") + "/" + x.releaseType }).join(",")
                         + ":" + mv.files.map(function(x) { return x.movieId + "/" + (x.episodeIds === undefined) }).join(","))
                var got = out.join(" | ")
                f(ok2 && ok4 && got === "tv=2:true,false:The Expanse · S01E03:Unknown Series | movie=Arrival (2016) | cmd=2:auto:1/103/singleEpisode,1/102/undefined:2/true", got)
              })
            })
          })
        })
      })
    })

    // Lidarr (artist, album, release, tracks) and Chaptarr (author, book, edition), as their 3.1 and 0.9 answer
    run("manual import music books", function(f) {
      var lid = {id: "MIL", type: "lidarr", url: base, apiKey: "k1"}, ch = {id: "MIC", type: "chaptarr", url: base + "/ch", apiKey: "k1"}
      var out = []
      Arr.manualImportList(Api, lid, "dl-music", function(ok, st, items) {
        out.push("music=" + Arr.canManualImport(lid) + ":" + items.map(function(it) { return Arr.importMatched(lid, it) }).join(",")
                 + ":" + Arr.matchText(lid, items[0]))
        // The second file: the user picks Abbey Road (its monitored release 211, not 210), track 2
        var album = {id: 21, title: "Abbey Road", releases: [{id: 210, monitored: false}, {id: 211, monitored: true}]}
        var rel = Arr.importRelease(album, items[1])
        Arr.loadReleaseTracks(Api, lid, rel, function(ok2, st2, tracks) {
          var picked = JSON.parse(JSON.stringify(items[1]))
          picked.artist = items[0].artist; picked.album = album; picked.albumReleaseId = rel
          picked.tracks = [tracks[1]]; picked.disableReleaseSwitching = true
          out.push("rel=" + rel + ":" + tracks.map(function(t) { return t.trackNumber }).join(","))
          Arr.manualImport(Api, lid, [items[0], picked], function(ok3) {
            Arr.manualImportList(Api, ch, "dl-book", function(ok4, st4, books) {
              out.push("books=" + books.map(function(it) { return Arr.importMatched(ch, it) + "/" + Arr.fileKind(it) }).join(",")
                       + ":" + Arr.matchText(ch, books[0]))
              // The audiobook: Mort's audiobook (book 12 here), its monitored audiobook edition
              Arr.loadEditions(Api, ch, 12, function(ok5, st5, eds) {
                var e = Arr.importEdition(eds, Arr.fileKind(books[1]))
                var pb = JSON.parse(JSON.stringify(books[1]))
                pb.author = books[0].author; pb.book = {id: 12, title: "Mort"}; pb.editionId = e.id; pb.edition = e
                Arr.manualImport(Api, ch, [books[0], pb], function(ok6) {
                  Api.call(lid, "GET", "/__log", null, function(ok7, st7, log) {
                    var cmds = log.filter(function(x) { return /\/api\/v1\/command$/.test(x.path) && x.body.indexOf("ManualImport") >= 0 })
                      .map(function(x) { return JSON.parse(x.body) })
                    var mu = cmds.filter(function(c) { return c.files[0].artistId })[0] || {files: []}
                    var bk = cmds.filter(function(c) { return c.files[0].authorId })[0] || {files: []}
                    out.push("cmd=" + mu.files.map(function(x) {
                               return [x.artistId, x.albumId, x.albumReleaseId, x.trackIds.join("+"), x.disableReleaseSwitching].join("/") }).join(",")
                             + " " + bk.files.map(function(x) { return [x.authorId, x.bookId, x.editionId, x.foreignEditionId].join("/") }).join(","))
                    var got = out.join(" | ")
                    f(ok3 && ok6 && got === "music=true:true,false:The Beatles · Abbey Road · 1. Come Together | rel=211:1,2"
                      + " | books=true/ebook,false/audiobook:Terry Pratchett · The Colour of Magic · Ebook"
                      + " | cmd=2/21/211/2111/false,2/21/211/2112/true 1/11/110/gr:1-ebook,1/12/122/gr:3-audio", got)
                  })
                })
              })
            })
          })
        })
      })
    })

    run("since you last looked", function(f) {
      // Imported once per episode/movie (an upgrade doesn't count twice); a failure imported later doesn't count
      var svcs = [{id: "LS", type: "sonarr", url: base, apiKey: "k1"}, {id: "LR", type: "radarr", url: base, apiKey: "k1"},
                  {id: "LQ", type: "qbittorrent", url: base}]
      var now = new Date(2026, 11, 17, 20, 0).getTime()
      Summary.load(Api, svcs, now - 86400000, function(s) {
        var got = [s.imported, s.failed, s.answered, s.asked, Summary.sentence(s, new Date(2026, 11, 16, 9, 30).getTime(), now),
                   Summary.sinceText(new Date(2026, 11, 17, 9, 5).getTime(), now), Summary.short({imported: 0, failed: 0})].join(" | ")
        f(got === "3 | 2 | 2 | 2 | 3 imported · 2 failed since yesterday | since 09:05 | ", got)
      })
    })

    run("away hint", function(f) {
      // Neither home nor outside answers: a plain hint about the VPN. Home refuses, outside answers: away.
      var gone = {id: "AH1", type: "sonarr", url: "http://127.0.0.1:1", outside: "http://127.0.0.1:2", apiKey: "k1"}
      var away = {id: "AH2", type: "sonarr", url: "http://127.0.0.1:3", outside: "http://127.0.0.1:8765", apiKey: "k1"}
      var home = {id: "AH3", type: "sonarr", url: base, apiKey: "k1"}
      Logic.test(Api, gone, function(ok1, msg1) {
        Logic.test(Api, away, function(ok2) {
          Logic.test(Api, home, function(ok3) {
            var got = ok1 + ":" + msg1 + " | " + ok2 + ":" + Api.isAway(away) + " | " + ok3 + ":" + Api.isAway(home)
            f(!ok1 && msg1 === "Not reachable at home or outside: is your VPN on?" && ok2 && Api.isAway(away)
              && ok3 && !Api.isAway(home), got)
          })
        })
      })
    })

    run("web pages", function(f) {
      var out = []
      var add = Logic.serverServices("pi.lan", "", false, [{type: "web", port: 80, name: " Pi-hole "}, {type: "web", port: 81, name: ""},
                                                          {type: "web", port: 82, name: ""}], [])
      out.push("add=" + add.map(function(s) { return s.name + "@" + s.url }).join(","))
      var saved = [{id: "a", type: "web", name: "Pi-hole", url: "http://pi.lan:80"}, {id: "b", type: "web", name: "Grafana", url: "http://pi.lan:3000"},
                   {id: "c", type: "jellyfin", name: "Jellyfin", url: "http://pi.lan:8096"}]
      var st = Logic.serverState(saved, "pi.lan")
      out.push("state=" + st.webPages.map(function(w) { return w.id + ":" + w.name + ":" + w.port }).join(",") + "/" + JSON.stringify(st.picked))
      var plan = Logic.serverPlan("pi.lan", "pi.lan", "", false,
          [{type: "jellyfin", port: 8096}, {type: "web", id: "b", name: "Grafana 2", port: 3001}, {type: "web", id: "", name: "Uptime", port: 3002}],
          saved, st)
      out.push("plan=" + plan.update.map(function(s) { return s.id + ":" + s.name + "@" + s.url }).join(",") + " -" + plan.remove.join(",")
               + " +" + plan.add.map(function(s) { return s.name + "@" + s.url }).join(","))
      out.push("clash=" + Logic.portClash([{type: "web", port: 80, name: "Pi-hole"}, {type: "unraid", port: 80}]))
      var got = out.join(" | ")
      f(got.indexOf("add=Pi-hole@http://pi.lan:80,Other web page@http://pi.lan:81,Other web page (pi.lan)@http://pi.lan:82") >= 0
        && got.indexOf("state=a:Pi-hole:80,b:Grafana:3000/{\"jellyfin\":\"8096\"}") >= 0
        && got.indexOf("plan=b:Grafana 2@http://pi.lan:3001,c:Jellyfin@http://pi.lan:8096 -a +Uptime@http://pi.lan:3002") >= 0
        && got.indexOf("clash=Pi-hole / Unraid: 80") >= 0, got)
    })
    run("logic edit server", function(f) {
      var svcs = [{id: "a", type: "sonarr", name: "Sonarr", url: "http://NAS.local:8989/sonarr", outside: "", insecure: false},
                  {id: "b", type: "radarr", name: "Radarr", url: "http://nas.local:7878", outside: "vpn.host", insecure: false},
                  {id: "c", type: "sonarr", name: "Sonarr 4K", url: "http://nas.local:8990", outside: ""},
                  {id: "d", type: "nzbget", name: "NZBGet", url: "http://other:6789"}]
      var st = Logic.serverState(svcs, "nas.local")
      var r1 = st.address + "|" + st.outside + "|" + JSON.stringify(st.picked)
      var plan = Logic.serverPlan("nas.local", "192.168.1.250", "", false,
                                  [{type: "sonarr", port: 9000}, {type: "lidarr", port: 8686}], svcs, st)
      var r2 = plan.update.map(function(x) { return x.id + "=" + x.url + "~" + x.outside }).join(",") + "|"
             + plan.add.map(function(x) { return x.type + "=" + x.url }).join(",") + "|" + plan.remove.join(",")
      var p = Logic.parseServer("https://h:8443/base?x")
      var r3 = p.scheme + p.host + ":" + p.port + p.path + " " + Logic.onHost(svcs, "OTHER").length
      // Reverse proxy, mixed schemes, own outside addresses: only what the user changed changes
      var px = [{id: "p", type: "sonarr", url: "https://dom.example/sonarr", outside: "https://out.example/sonarr", insecure: false},
                {id: "q", type: "radarr", url: "https://dom.example/radarr", outside: "https://out.example/radarr", insecure: true},
                {id: "r", type: "sonarr", url: "https://dom.example/sonarr4k", outside: ""},
                {id: "t", type: "qbittorrent", url: "http://dom.example:8080", outside: ""}]
      var ps = Logic.serverState(px, "dom.example")
      var same = Logic.serverPlan("dom.example", "https://dom2.example", ps.outside, ps.insecure,
                                  [{type: "sonarr", port: 0}, {type: "radarr", port: 0}, {type: "qbittorrent", port: 8080}], px, ps)
      var r4 = JSON.stringify(ps.picked) + "|" + same.update.map(function(x) { return x.id + "=" + x.url + "~" + x.outside + "~" + x.insecure }).join(",")
      var removing = Logic.serverPlan("dom.example", "https://dom.example", ps.outside, ps.insecure, [{type: "sonarr", port: 0}], px, ps)
      var r5 = removing.remove.join(",") + "|" + removing.keep.map(function(x) { return x.id }).join(",")
      f(r1 === 'http://NAS.local|vpn.host|{"sonarr":"8989","radarr":"7878"}'
        && r2 === "a=http://192.168.1.250:9000/sonarr~,c=http://192.168.1.250:8990~|lidarr=http://192.168.1.250:8686|b"
        && r3 === "https://h:8443/base?x 1"
        && r4 === '{"sonarr":"","radarr":"","qbittorrent":"8080"}|p=https://dom2.example/sonarr~https://out.example/sonarr~false,'
                 + 'q=https://dom2.example/radarr~https://out.example/radarr~true,r=https://dom2.example/sonarr4k~~false,'
                 + 't=http://dom2.example:8080~~false'
        && r5 === "q,t|q,t", r1 + " ## " + r2 + " ## " + r3 + " ## " + r4 + " ## " + r5)
    })
    run("logic default port", function(f) {
      var r = ["nas.local/", "http://10.0.0.5", "nas.local:9000", "https://sonarr.example", "http://nas/sonarr", " NAS.local "]
              .map(function(u) { return Logic.withDefaultPort(u, "sonarr") }).join(" ")
      var clash = Logic.portClash([{type: "sonarr", port: 0}, {type: "radarr", port: 0}])
      f(clash === "" && r === "http://nas.local:8989 http://10.0.0.5:8989 nas.local:9000 https://sonarr.example http://nas/sonarr http://NAS.local:8989", r)
    })
    run("odd answers", function(f) {
      // A proxy's login page (HTTP 200, HTML) or a JSON of another shape: an error each time, never a throw
      var html = { call: function(s, m, p, b, cb) { cb(true, 200, "<html>login</html>", "") } }
      var shape = { call: function(s, m, p, b, cb) { cb(true, 200, { hello: 1 }, "") } }
      var got = []
      ;["sabnzbd", "nzbget", "prowlarr", "qbittorrent", "sonarr"].forEach(function(t) {
        Logic.summary(html, { type: t }, function(ok, text) { got.push(t + "=" + ok) })
      })
      Logic.summary(shape, { type: "sabnzbd" }, function(ok, text) { got.push("sabshape=" + ok) })
      Logic.summary(shape, { type: "prowlarr" }, function(ok, text) { got.push("prowshape=" + ok) })
      ;["sabnzbd", "nzbget", "qbittorrent"].forEach(function(t) {
        Downloads.load(shape, { type: t }, function(ok, d, err) { got.push("dl-" + t + "=" + ok) })
      })
      var r = got.join(",")
      f(r === "sabnzbd=false,nzbget=false,prowlarr=false,qbittorrent=false,sonarr=false,sabshape=false,prowshape=false,"
             + "dl-sabnzbd=false,dl-nzbget=false,dl-qbittorrent=false", r)
    })
    // The cover's pause/resume all (Downloads.overview + setAll). A simulated NZBGet: the shared mock server's state
    // is used by tests running at the same time. An unreachable downloader is left out, not counted as running.
    run("pause all", function(f) {
      var paused = false, calls = []
      var fake = { call: function(s, m, p, b, cb) {
        if (s.id === "OFF") return cb(false, 0, null, "Connection refused")
        calls.push(b.method)
        if (b.method === "status") return cb(true, 200, { DownloadPaused: paused, DownloadRate: 1000, RemainingSizeMB: 10 }, "")
        if (b.method === "listgroups") return cb(true, 200, [{ NZBID: 1, NZBName: "x", FileSizeMB: 20, RemainingSizeMB: 10,
                                                               Status: paused ? "PAUSED" : "DOWNLOADING" }], "")
        if (b.method === "pausedownload") { paused = true; return cb(true, 200, true, "") }
        if (b.method === "resumedownload") { paused = false; return cb(true, 200, true, "") }
        cb(false, 404, null, "?")
      } }
      var ng = { id: "NG", name: "NZBGet", type: "nzbget" }, off = { id: "OFF", name: "Gone", type: "sabnzbd" }
      var out = []
      Downloads.overview(fake, [ng, off], function(i1, p1) {
        out.push("running=" + p1 + ":" + i1.NG.ok + ":" + i1.OFF.ok)
        Downloads.setAll(fake, [ng, off], i1, true, function(failed1) {
          Downloads.overview(fake, [ng, off], function(i2, p2) {
            out.push("paused=" + p2 + ":" + failed1.length)
            Downloads.setAll(fake, [ng, off], i2, false, function() {
              Downloads.overview(fake, [ng, off], function(i3, p3) {
                Downloads.overview(fake, [off], function(i4, p4) {
                  Downloads.overview(fake, [], function(i5, p5) {
                    out.push("resumed=" + p3 + " none=" + p4 + ":" + p5)
                    var got = out.join(" | ") + " | " + calls.filter(function(c) { return /download$/.test(c) }).join(",")
                    f(got === "running=false:true:false | paused=true:0 | resumed=false none=false:false | pausedownload,resumedownload", got)
                  })
                })
              })
            })
          })
        })
      })
    })
    run("redirects", function(f) {
      var svc = { type: "sonarr", url: "http://127.0.0.1:8765", apiKey: "k1" }
      Api.call(svc, "GET", "/__redir/same", null, function(ok1, st1, d1) {
        Api.call(svc, "GET", "/__redir/away", null, function(ok2, st2, d2, err2) {
          var got = ok1 + ":" + (d1 && d1.appName) + "|" + ok2 + ":" + err2
          f(ok1 && d1.appName === "Sonarr" && !ok2 && err2.indexOf("elsewhere.invalid") >= 0, got)
        })
      })
    })
    run("nzbget refused", function(f) {
      var nz = {type: "nzbget", url: base, username: "u", password: "p"}
      Nzbget.remove(Api, nz, 999999, function(ok, st, d, err) {
        f(!ok && err === "NZBGet refused this", ok + ":" + err)
      })
    })
    // Post-processing: NZBGet answers GroupDelete with true and leaves it running, so PostDelete straight away;
    // a queued download: GroupDelete; GroupDelete refused: PostDelete after all
    run("nzbget delete in post-processing", function(f) {
      function fake(status, groupDeleteResult, sent) {
        return { call: function(svc, m, path, body, cb) {
          if (body.method === "listgroups") return cb(true, 200, [{NZBID: 5, Status: status}], "")
          sent.push(body.params[0])
          cb(true, 200, body.params[0] === "GroupDelete" ? groupDeleteResult : true, "")
        } }
      }
      var a = [], b = [], c = [], e = []
      var postRefused = { call: function(svc, m, path, body, cb) {
        if (body.method === "listgroups") return cb(true, 200, [{NZBID: 5, Status: "PP_FINISHED"}], "")
        e.push(body.params[0]); cb(true, 200, body.params[0] === "GroupDelete", "")
      } }
      var lookupFails = { call: function(svc, m, path, body, cb) {
        if (body.method === "listgroups") return cb(false, 0, null, "Request timed out")
        cb(true, 200, true, "")
      } }
      Nzbget.remove(fake("EXECUTING_SCRIPT", true, a), {type: "nzbget"}, 5, function(ok1) {
        Nzbget.remove(fake("DOWNLOADING", true, b), {type: "nzbget"}, 5, function(ok2) {
          Nzbget.remove(fake("QUEUED", false, c), {type: "nzbget"}, 5, function(ok3) {
            Nzbget.remove(postRefused, {type: "nzbget"}, 5, function(ok4) {
              Nzbget.remove(lookupFails, {type: "nzbget"}, 5, function(ok5, st5, d5, err5) {
                var got = a.join(",") + "|" + b.join(",") + "|" + c.join(",") + "|" + e.join(",") + "|" + ok5 + ":" + err5
                f(ok1 && ok2 && ok3 && ok4
                  && got === "PostDelete|GroupDelete|GroupDelete,PostDelete|PostDelete,GroupDelete|false:Request timed out", got)
              })
            })
          })
        })
      })
    })
    run("lidarr", function(f) {
      var lid = {id: "L", type: "lidarr", url: base, apiKey: "k1"}
      var out = []
      Logic.test(Api, lid, function(okT, msgT) {
        out.push("test=" + okT + ":" + msgT)
        Arr.loadLibrary(Api, lid, function(ok, st, arts) {
          out.push("lib=" + (ok ? arts.map(function(a) { return a.title + "/" + a.sortTitle }).join(",") : "x"))
          var sorted = Arr.sortList(lid, arts, "title").map(function(a) { return a.title }).join(",")
          var missing = arts.filter(function(a) { return Arr.matches(lid, a, "missing", "") }).map(function(a) { return a.title }).join(",")
          out.push("sort=" + sorted + " missing=" + missing + " sum=" + Arr.itemSummary(lid, arts[0]))
          out.push("poster=" + Arr.poster(Api, lid, arts[0], true).replace(base, ""))
          Arr.loadAlbums(Api, lid, 1, function(ok2, st2, albums) {
            out.push("albums=" + albums.map(function(a) { return a.title }).join(",") + " line=" + Arr.albumLine(albums[2])
                     + " cover=" + Arr.poster(Api, lid, albums[2], 500, "cover").replace(base, ""))
            Arr.loadTracks(Api, lid, 11, function(ok3, st3, tracks) {
              out.push("tracks=" + tracks.length + " first=" + tracks[0].title + " t=" + Arr.trackTime(tracks[0].duration))
              Arr.wanted(Api, lid, 1, function(ok4, recs) {
                out.push("wanted=" + recs.map(function(r) { return r.artist.artistName + ":" + r.title }).join(","))
                Arr.queue(Api, lid, function(ok5, st5, q) {
                  out.push("queue=" + Arr.queueTitle(lid, q.records[0]))
                  var start = new Date(); start.setHours(0, 0, 0, 0)
                  Arr.calendar(Api, lid, start, new Date(start.getTime() + 28 * 86400000), function(ok6, rows) {
                    out.push("cal=" + rows.map(function(r) { return r.kind + ":" + r.title + ":" + r.subtitle + ":" + r.state }).join(","))
                    Arr.lookup(Api, lid, "port", function(ok7, st7, found) {
                      var p = Arr.addPayload(lid, found[1], { qualityProfileId: 1, rootFolderPath: "/music", monitor: "latest",
                                                              metadataProfileId: 1, search: true })
                      out.push("add=" + found[1].title + ":" + p.metadataProfileId + ":" + p.addOptions.monitor + ":"
                               + p.addOptions.searchForMissingAlbums + ":" + (p.title === undefined))
                      Arr.addOptions(Api, lid, function(ok8, o) {
                        out.push("meta=" + o.metadataProfiles.map(function(m) { return m.name }).join(","))
                        var got = out.join(" | ")
                        f(got.indexOf("test=true:Lidarr 3.1.6.5079") >= 0
                          && got.indexOf("lib=Radiohead/radiohead,The Beatles/beatles") >= 0
                          && got.indexOf("sort=The Beatles,Radiohead missing=Radiohead sum=10/33 tracks") >= 0
                          && got.indexOf("poster=/api/v1/mediacover/artist/1/poster-250.jpg") >= 0
                          && got.indexOf("albums=New One,A Moon Shaped Pool,Kid A line=Album · 2000 cover=/api/v1/mediacover/album/11/cover-500.jpg") >= 0
                          && got.indexOf("tracks=10 first=Track 1 t=3:21") >= 0
                          && got.indexOf("wanted=Radiohead:A Moon Shaped Pool") >= 0
                          && got.indexOf("queue=Radiohead – A Moon Shaped Pool") >= 0
                          && got.indexOf("cal=album:Radiohead:New One · EP:unaired") >= 0
                          && got.indexOf("add=Portishead:1:latest:true:true") >= 0
                          && got.indexOf("meta=Standard,None") >= 0, got)
                      })
                    })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("whisparr v2", function(f) {
      var w = {id: "W2", type: "whisparr", url: base + "/w2", apiKey: "k1"}
      var out = []
      Logic.test(Api, w, function(okT, msgT) {
        out.push("test=" + okT + ":" + msgT)
        Logic.test(Api, {type: "whisparr3", url: base + "/w2", apiKey: "k1"}, function(okW, msgW) {
          out.push("wrong=" + okW + ":" + msgW)
          Arr.loadLibrary(Api, w, function(ok, st, sites) {
            out.push("sum=" + Arr.itemSummary(w, sites[0]) + " season=" + Arr.seasonLabel(2005, w) + " add=" + Arr.words(w).add)
            Arr.loadEpisodes(Api, w, 1, function(ok2, st2, eps) {
              var y = Arr.sortEpisodes(eps.filter(function(e) { return e.seasonNumber === 2005 }))
              out.push("scenes=" + y.map(function(e) { return e.title + "@" + Arr.episodeLabel(w, e) + ":" + Arr.episodeState(e) }).join(","))
              Arr.queue(Api, w, function(ok3, st3, q) {
                out.push("queue=" + Arr.queueTitle(w, q.records[0]))
                var start = new Date(); start.setHours(0, 0, 0, 0)
                Arr.calendar(Api, w, start, new Date(start.getTime() + 28 * 86400000), function(ok4, rows) {
                  out.push("cal=" + rows.map(function(r) { return r.kind + ":" + r.title + ":" + r.subtitle + ":" + r.state + ":" + r.time }).join(","))
                  Arr.wanted(Api, w, 1, function(ok5, recs) {
                    out.push("wanted=" + recs.map(function(r) { return r.title }).join(","))
                    var tom = new Date(); tom.setDate(tom.getDate() + 1)
                    out.push("days=" + Arr.episodeState({ releaseDate: Arr.dayKey(tom), monitored: true }) + ","
                             + Arr.episodeState({ releaseDate: Arr.dayKey(new Date()), monitored: true }) + ","
                             + Arr.bookState({ releaseDate: Arr.dayKey(tom) + "T00:00:00Z", monitored: true }) + ","
                             + Arr.bookState({ releaseDate: Arr.dayKey(new Date()) + "T00:00:00Z", monitored: true }))
                    var got = out.join(" | ")
                    f(got.indexOf("test=true:Whisparr 2.3.0.455") >= 0
                      && got.indexOf("wrong=false:This is Whisparr 2.3.0.455: add it as Whisparr v2") >= 0
                      && got.indexOf("sum=1/2 scenes season=2005 add=Add site") >= 0
                      && got.indexOf("scenes=Early Scene@2005-09-04:downloaded,Late Scene@2005-10-20:missing,Unwatched@2005-12-01:unmonitored") >= 0
                      && got.indexOf("queue=Test Site Late Scene") >= 0
                      && got.indexOf("cal=episode:Test Site:Coming Scene:unaired:-1") >= 0
                      && got.indexOf("wanted=Late Scene") >= 0
                      && got.indexOf("days=unaired,missing,unaired,missing") >= 0, got)
                  })
                })
              })
            })
          })
        })
      })
    })
    run("whisparr v3", function(f) {
      var w = {id: "W3", type: "whisparr3", url: base + "/w3", apiKey: "k1"}
      var out = []
      Logic.test(Api, w, function(okT, msgT) {
        out.push("test=" + okT + ":" + msgT)
        Logic.summary(Api, w, function(okS, msgS) {
          out.push("summary=" + okS + ":" + msgS)
          Arr.loadLibrary(Api, w, function(ok, st, items) {
            out.push("kinds=" + items.map(function(m) { return Arr.kindLine(w, m) }).join(","))
            out.push("posters=" + items.map(function(m) { return Arr.poster(Api, w, m, true).replace(base, "").replace(/[?&]apikey=k1/, "") }).join(","))
            Arr.lookup(Api, w, "test", function(ok2, st2, found) {
              out.push("lookup=" + found.map(function(m) { return m.title + "/" + m.itemType + "/" + (m.id > 0 ? "in" : "new") }).join(","))
              var tom = new Date(); tom.setDate(tom.getDate() + 1)
              out.push("next=" + Arr.nextDate(w, { releaseDate: Arr.dayKey(tom) + "T00:00:00Z" }) + "|" + Arr.nextDate(w, { releaseDate: "2001-01-01T00:00:00Z" }))
              out.push("pics=" + Arr.poster(Api, w, found[3], true).replace(base, "").replace(/[?&]apikey=k1/, "") + "|" + found[3].foreignId
                       + "|" + Arr.poster(Api, w, { remotePoster: "https://image.tmdb.org/t/p/x.jpg" }, true)
                       + "|" + Arr.poster(Api, w, { images: [{ coverType: "poster", remoteUrl: "https://cdn.theporndb.net/x.jpg" }] }, true)
                       + "|" + Arr.poster(Api, {type: "radarr"}, { remotePoster: "https://other.example/x.jpg" }, true))
              var p = Arr.addPayload(w, found[3], { qualityProfileId: 1, rootFolderPath: "/media", monitor: true, search: true })
              out.push("add=" + p.title + ":" + p.addOptions.searchForMovie + ":" + Arr.lookupKey(w))
              var start = new Date(); start.setHours(0, 0, 0, 0)
              Arr.calendar(Api, w, start, new Date(start.getTime() + 28 * 86400000), function(ok3, rows) {
                out.push("cal=" + rows.map(function(r) { return r.kind + ":" + r.title + ":" + r.subtitle.split(" · ")[0] }).join(","))
                Arr.lookup(Api, w, "odd", function(okO, stO, dO, errO) {
                out.push("odd=" + okO + ":" + errO)
                var got = out.join(" | ")
                f(got.indexOf("test=true:Whisparr 3.6.5.1886") >= 0
                  && got.indexOf("summary=true:1 in queue") >= 0
                  && got.indexOf("kinds=Movie · Studio A,Scene · Studio B") >= 0
                  && got.indexOf("posters=/w3/MediaCover/movie/1/poster-250.jpg?h=1,/w3/MediaCover/movie/2/screenshot-360.jpg?h=2") >= 0
                  && got.indexOf("lookup=Test Movie/movie/in,New Movie/movie/new,Test Scene/scene/in,New Scene/scene/new") >= 0
                  && got.indexOf("add=New Scene:true:foreignId") >= 0
                  && got.indexOf("pics=/w3/MediaCoverProxy/abc123/s.jpg|abc|https://image.tmdb.org/t/p/x.jpg||https://other.example/x.jpg") >= 0
                  && got.indexOf("cal=movie:Coming Scene:Scene") >= 0
                  && got.indexOf("odd=false:Unexpected answer") >= 0
                  && got.indexOf("next=" + Arr.dayKey(new Date(Date.now() + 86400000)) + "|") >= 0, got)
                })
              })
            })
          })
        })
      })
    })
    run("chaptarr", function(f) {
      var c = {id: "CH", type: "chaptarr", url: base + "/ch", apiKey: "k1"}
      var out = []
      Logic.test(Api, c, function(okT, msgT) {
        out.push("test=" + okT + ":" + msgT)
        Arr.loadLibrary(Api, c, function(ok, st, authors) {
          out.push("lib=" + authors.map(function(a) { return a.title + "/" + a.sortTitle }).join(",")
                   + " sum=" + Arr.itemSummary(c, authors[0]) + " sort=" + Arr.sortList(c, authors, "title").map(function(a) { return a.title }).join(","))
          out.push("poster=" + Arr.poster(Api, c, authors[0], true).replace(base, "").replace(/[?&]apikey=k1/, "")
                   + "|" + Arr.poster(Api, c, authors[0], false).replace(base, "").replace(/[?&]apikey=k1/, ""))
          Arr.loadBooks(Api, c, 1, function(ok2, st2, books) {
            out.push("books=" + books.map(function(b) { return b.title + "@" + Arr.bookLine(b) + ":" + Arr.bookState(b) }).join(","))
            out.push("cover=" + Arr.poster(Api, c, books[1], true, "cover").replace(base, "").replace(/[?&]apikey=k1/, ""))
            Arr.releases(Api, c, { bookId: 13 }, function(ok3, st3, rel) {
              out.push("releases=" + (Array.isArray(rel) ? rel.length + ":" + rel[0].title : "x"))
              Arr.wanted(Api, c, 1, function(ok4, recs) {
                out.push("wanted=" + recs.map(function(r) { return r.author.authorName + ":" + r.title + ":" + r.mediaType }).join(","))
                Arr.queue(Api, c, function(ok5, st5, q) {
                  out.push("queue=" + Arr.queueTitle(c, q.records[0]))
                  var start = new Date(); start.setHours(0, 0, 0, 0)
                  Arr.calendar(Api, c, start, new Date(start.getTime() + 28 * 86400000), function(ok6, rows) {
                    out.push("cal=" + rows.map(function(r) { return r.kind + ":" + r.title + ":" + r.subtitle + ":" + r.state }).join(","))
                    var p = Arr.importPayload({ authorName: "Neil Gaiman", foreignAuthorId: "gr:1221698", title: "Neil Gaiman" },
                        { kind: "both", monitor: "missing", search: true,
                          ebook: { rootFolderPath: "/books", qualityProfileId: 1, metadataProfileId: 2 },
                          audiobook: { rootFolderPath: "/audio", qualityProfileId: 2, metadataProfileId: 1 } })
                    out.push("both=" + p.mediaType + ":" + p.ebookRootFolderPath + ":" + p.audiobookRootFolderPath + ":"
                             + p.audiobookQualityProfileId + ":" + p.ebookMonitorExistingMode + ":" + p.searchForMissingBooks + ":" + (p.rootFolder === undefined))
                    var one = Arr.importPayload({ authorName: "Neil Gaiman", foreignAuthorId: "gr:1221698" },
                        { kind: "audiobook", monitor: "none", audiobook: { rootFolderPath: "/audio", qualityProfileId: 2, metadataProfileId: 1 } })
                    out.push("one=" + one.mediaType + ":" + one.rootFolder + ":" + one.qualityProfileId + ":" + one.monitor + ":"
                             + one.audiobookMonitored + ":" + (one.ebookMonitored === undefined))
                    out.push("kinds=" + [{folderType: 0}, {folderType: 1}, {folderType: 2}].map(function(x) { return Arr.folderKinds(x).join("+") }).join(",")
                             + " q=" + Arr.profilesFor([{id: 1, profileType: "ebook"}, {id: 2, profileType: "audiobook"}], "audiobook").map(function(x) { return x.id }).join("")
                             + " m=" + Arr.profilesFor([{id: 1, profileType: 1}, {id: 2, profileType: 2}, {id: 3, profileType: 0}], "ebook").map(function(x) { return x.id }).join(""))
                    Arr.add(Api, c, one, function(ok7, st7, d7) {
                      out.push("added=" + ok7 + ":" + d7.title + ":" + d7.id)
                      Arr.add(Api, c, Arr.importPayload({ authorName: "Queued Author" }, { kind: "ebook", ebook: {} }), function(ok8, st8, d8) {
                        out.push("queued=" + ok8 + ":" + d8.queued + ":" + d8.message)
                        Arr.deleteItem(Api, c, 1, false, false, function(ok9, st9, d9, err9) {
                          out.push("delete=" + ok9 + (err9 ? ":" + err9 : ""))
                          var ed = Arr.authorEditPayload({ id: 5, title: "X", ebookMonitored: true, audiobookMonitored: null,
                                                           ebookQualityProfileId: 1, ebookMetadataProfileId: 2 },
                                                         { ebook: { qualityProfileId: 1, metadataProfileId: 3, monitored: false } })
                          out.push("edit=" + Arr.authorKinds(ed).join("+") + ":" + ed.ebookMetadataProfileId + ":" + ed.ebookMonitored + ":"
                                   + ed.monitored + ":" + (ed.audiobookMonitored === null))
                          var lib = [{ id: 1, authorName: "Terry Pratchett", foreignAuthorId: "hc:227859",
                                       links: [{ url: "https://www.goodreads.com/author/show/1654.Terry_Pratchett" }] },
                                     { id: 2, authorName: "村上春樹", foreignAuthorId: "hc:5" },
                                     { id: 3, authorName: "John Smith", foreignAuthorId: "hc:6" },
                                     { id: 4, authorName: "John Smith", foreignAuthorId: "hc:7" }]
                          var mk = Arr.markKnownAuthors([{ authorName: "Terry Pratchett", foreignAuthorId: "gr:1654" },
                                                         { authorName: "Terry Pratchett", foreignAuthorId: "gr:999" },
                                                         { authorName: "東野圭吾", foreignAuthorId: "gr:8" },
                                                         { authorName: "村上 春樹", foreignAuthorId: "gr:9" },
                                                         { authorName: "村上春樹", foreignAuthorId: "gr:10" },
                                                         { authorName: "John Smith", foreignAuthorId: "gr:11" },
                                                         { authorName: "Ursula Le Guin", foreignAuthorId: "gr:12" },
                                                         { authorName: "Ursula Le Guin", foreignAuthorId: "gr:13" }],
                                                       lib.concat([{ id: 5, authorName: "Ursula Le Guin", foreignAuthorId: "hc:8" }]))
                          out.push("known=" + mk.map(function(r) { return r.id || 0 }).join(","))
                          Arr.deleteItem(Api, c, 1, false, false, function(ok10) {
                          out.push("deletekind=" + ok10)
                          Arr.loadItem(Api, c, 1, function(ok11, st11, a11) {
                          out.push("left=" + Arr.authorKinds(a11).join("+"))
                          var got = out.join(" | ")
                          f(got.indexOf("test=true:Chaptarr 0.9.1000.0") >= 0
                            && got.indexOf("lib=Terry Pratchett/pratchett, terry,Ursula K. Le Guin/le guin, ursula k. sum=1/3 books sort=Ursula K. Le Guin,Terry Pratchett") >= 0
                            && got.indexOf("poster=/ch/api/v1/mediacover/author/1/poster-250.jpg?v=1|/ch/api/v1/mediacover/author/1/poster-500.jpg?v=1") >= 0
                            && got.indexOf("books=New Book@") >= 0 && got.indexOf("The Colour of Magic@2006 · Audiobook · Discworld #1:missing") >= 0
                            && got.indexOf("The Colour of Magic@1983 · Ebook · Discworld #1:downloaded,Mort@Ebook · Discworld #4:unmonitored") >= 0
                            && got.indexOf("cover=/ch/api/v1/mediacover/book/12/cover-250.jpg?v=1") >= 0
                            && got.indexOf("releases=1:Terry.Pratchett.Mort.epub") >= 0
                            && got.indexOf("wanted=Terry Pratchett:The Colour of Magic:audiobook") >= 0
                            && got.indexOf("queue=Terry Pratchett – The Colour of Magic") >= 0
                            && got.indexOf("cal=book:Terry Pratchett:New Book · Ebook:unaired") >= 0
                            && got.indexOf("both=both:/books:/audio:2:missing:true:true") >= 0
                            && got.indexOf("one=audiobook:/audio:2:none:false:true") >= 0
                            && got.indexOf("kinds=ebook+audiobook,audiobook,ebook q=2 m=23") >= 0
                            && got.indexOf("added=true:Neil Gaiman:97") >= 0
                            && got.indexOf("queued=true:true:Author queued for import") >= 0
                            && got.indexOf("delete=true") >= 0
                            && got.indexOf("edit=ebook:3:false:false:true") >= 0
                            && got.indexOf("known=1,0,0,0,2,0,0,0") >= 0
                            && got.indexOf("deletekind=true") >= 0 && got.indexOf("left=audiobook") >= 0, got)
                          })
                          }, "ebook")
                        })
                      })
                    })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("books", function(f) {
      var c = {id: "CB", type: "chaptarr", url: base + "/ch", apiKey: "k1"}
      var lib = [{ id: 1, authorName: "Terry Pratchett", title: "Terry Pratchett" }]
      var out = []
      Services.onlineBooks = false
      Books.items(Api, "week", 1, lib, function(ok0, i0, m0, err0) {
        out.push("off=" + ok0 + ":" + err0 + ":" + Books.cover(Api, 5))
        Services.onlineBooks = true
        Api.call({type: "openlibrary"}, "POST", "/x", {}, function(okP, stP, dP, errP) {
          out.push("post=" + okP + ":" + errP)
          Books.items(Api, "week", 1, lib, function(ok1, i1, m1) {
            out.push("week=" + i1.map(function(x) { return x.title + "/" + x.author + "/" + x.year + "/" + (x.inLibrary ? "lib" : "-") }).join(",")
                     + " more=" + m1 + " cover=" + i1[0].poster.replace(base, "") + " nocover=" + (i1[2].poster === ""))
            Books.items(Api, "genre:fantasy", 1, lib, function(ok2, i2) {
              out.push("genre=" + i2.map(function(x) { return x.title + "/" + x.author }).join(",") + " rows=" + Books.rows(["fantasy"]).join(",")
                       + " label=" + Books.rowLabel("genre:fantasy"))
              Books.details(Api, "OL27482W", function(ok3, d3) {
                out.push("details=" + ok3 + ":" + d3.description + ":" + d3.subjects.join("+") + ":" + d3.published + ":" + d3.isbns.join("+"))
                Books.chaptarrBook(Api, c, d3.isbns, "The Hobbit", "J.R.R. Tolkien", function(ok4, b4, err4) {
                  out.push("lookup=" + ok4 + ":" + (b4 ? b4.foreignBookId + ":" + Books.kindState(b4, "audiobook") + ":" + Books.kindState(b4, "ebook") : err4))
                  Books.chaptarrBook(Api, c, [], "Atomic Habits", "James Clear", function(ok5, b5) {
                    out.push("bytitle=" + ok5 + ":" + (b5 ? b5.title : ""))
                    Books.chaptarrBook(Api, c, [], "Unknown", "Nobody", function(ok6, b6, err6) {
                      out.push("unknown=" + ok6 + ":" + err6)
                      Books.chaptarrBook(Api, c, ["1111111111111"], "It", "Stephen King", function(ok6b, b6b, err6b) {
                      out.push("strict=" + ok6b + ":" + (b6b ? b6b.title : err6b))
                      var p = Books.bookPayload(b4, "ebook", { rootFolderPath: "/books", qualityProfileId: 1, metadataProfileId: 2, search: true })
                      out.push("payload=" + p.mediaType + ":" + p.ebookMonitored + ":" + p.audiobookMonitored + ":" + p.author.ebookRootFolderPath
                               + ":" + p.author.addOptions.monitor + ":" + p.addOptions.searchForNewBook + ":" + p.editions[0].monitored
                               + ":" + (b4.editions[0].monitored === false))
                      Books.addBook(Api, c, p, function(ok7, st7, d7) {
                        out.push("added=" + ok7 + ":" + d7.id)
                        Books.addBook(Api, c, Books.bookPayload(b5, "audiobook", { rootFolderPath: "/audio", qualityProfileId: 2, metadataProfileId: 1 }),
                                      function(ok8, st8, d8) {
                          out.push("queued=" + ok8 + ":" + d8.queued)
                          var k = Books.kindsOf([{ path: "/audio", folderType: 1 }, { path: "/e", folderType: 2 }])
                          var k0 = Books.kindsOf([{ path: "/a", folderType: 1 }])
                          out.push("kinds=" + k.ebook.path + ":" + k.audiobook.path + ":" + (k0.ebook === null))
                          out.push("isbn=" + Books.isbnOrder(["0-547-92822-0", "978-0547928227", "x", "9780547928227"]).join("+"))
                          Services.onlineBooks = false
                          var got = out.join(" | ")
                          f(got.indexOf("off=false:Book discovery is off (Settings):") >= 0
                            && got.indexOf("post=false:Only reading from Open Library") >= 0
                            && got.indexOf("week=The Hobbit/J.R.R. Tolkien/1937/-,Atomic Habits/James Clear/2016/-,Mort/Terry Pratchett/1987/lib more=false cover=/olc/b/id/14627509-M.jpg nocover=true") >= 0
                            && got.indexOf("genre=Alice's Adventures in Wonderland/Lewis Carroll rows=week,year,genre:fantasy label=Popular in Fantasy") >= 0
                            && got.indexOf("details=true:A hobbit goes on an adventure.:Fantasy+hobbits+dragons:January 1938:0000000000000+9780547928227+0547928220") >= 0
                            && got.indexOf("lookup=true:gr:1540236:wanted:") >= 0
                            && got.indexOf("bytitle=true:Atomic Habits") >= 0
                            && got.indexOf("unknown=false:Chaptarr doesn't know this book") >= 0
                            && got.indexOf("payload=ebook:true:false:/books:specificBook:true:true:true") >= 0
                            && got.indexOf("added=true:301") >= 0 && got.indexOf("queued=true:true") >= 0
                            && got.indexOf("kinds=/e:/audio:true") >= 0
                            && got.indexOf("isbn=9780547928227+0547928220") >= 0
                            && got.indexOf("strict=true:It: A Novel") >= 0, got)
                        })
                      })
                      })
                    })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("other services", function(f) {
      var out = []
      var ha = {type: "homeassistant", url: base}, gone = {type: "plex", url: "http://127.0.0.1:1"}
      Logic.test(Api, ha, function(ok1, m1) {
        out.push("ha=" + ok1 + ":" + m1)
        Logic.test(Api, gone, function(ok2, m2) {
          out.push("gone=" + ok2)
          Logic.summary(Api, {type: "jellyfin", url: "http://127.0.0.1:1", openIn: "app", keepLogins: true}, function(ok3, t3) {
            out.push("sum=" + ok3 + ":" + t3 + "|" + Logic.openLabel({openIn: "app"}) + "|" + Logic.openLabel({}))
            out.push("ports=" + Logic.withDefaultPort("nas", "portainer") + "," + Logic.withDefaultPort("http://nas", "portainer") + ","
                     + Logic.withDefaultPort("nas", "plex") + " path=" + Logic.webPath("plex") + Logic.webPath("ugreen"))
            out.push("server=" + Logic.serverServices("nas.local", "", false, [{type: "portainer", port: 9443}, {type: "ugreen", port: 9999}], [])
                                    .map(function(s) { return s.url }).join(","))
            out.push("cat=" + Logic.isOther("plex") + Logic.isOther("sonarr") + ":" + Logic.categoryLabel("plex") + ":" + Logic.categoryIndex("web"))
            var got = out.join(" | ")
            f(got.indexOf("ha=true:Reachable") >= 0 && got.indexOf("gone=false") >= 0
              && got.indexOf("sum=true:Opens in Soarr, logins kept|Opens in Soarr, private|Opens in the browser") >= 0
              && got.indexOf("ports=https://nas:9443,http://nas:9443,http://nas:32400 path=web/") >= 0
              && got.indexOf("server=https://nas.local:9443,http://nas.local:9999") >= 0
              && got.indexOf("cat=truefalse:Other services:7") >= 0, got)
          })
        })
      })
    })
    run("server info", function(f) {
      var svcs = [{id: "s1", name: "Sonarr", type: "sonarr", url: base, apiKey: "k1"},
                  {id: "s2", name: "Radarr", type: "radarr", url: base, apiKey: "k1"},
                  {id: "n1", name: "NZBGet", type: "nzbget", url: base, username: "u", password: "p"},
                  {id: "a1", name: "SAB", type: "sabnzbd", url: base, apiKey: "sab"},
                  {id: "q1", name: "qBit", type: "qbittorrent", url: base, username: "admin", password: "p+ss w&rd"},
                  {id: "g1", name: "Gone", type: "sonarr", url: "http://127.0.0.1:1", apiKey: "k1"},
                  {id: "p1", name: "Plex", type: "plex", url: base}]
      ServerInfo.load(Api, svcs, function(info) {
        var out = []
        out.push("disks=" + info.disks.map(function(d) { return Math.round(d.free / 1073741824) + "/" + Math.round(d.total / 1073741824)
                                                                   + ":" + d.places.length }).join(","))
        out.push("places=" + info.disks.filter(function(d) { return d.places.length === 4 })[0].places.slice(0).sort().join("+"))
        out.push("issues=" + info.issues.length + ":" + info.issues.map(function(i) { return i.service }).sort().join("+"))
        out.push("hist=" + info.history.clients.map(function(c) { return c.name + ":" + Math.round(c.bytes.reduce(function(a, b) { return a + b }, 0) / 1048576) }).join(",")
                 + " days=" + info.history.days.length + " last=" + (info.history.days[13] === Arr.dayKey(new Date())))
        out.push("failed=" + info.failed.join(","))
        out.push("sum=" + ServerInfo.summary(info))
        var got = out.join(" | ")
        f(got.indexOf("disks=121/1000:1,200/500:4,4096/10240:2,488/977:1,300/0:1") >= 0 && got.indexOf("places=Radarr: /+Radarr: /tv+Sonarr: /+Sonarr: /tv") >= 0
          && got.indexOf("issues=2:Radarr+Sonarr") >= 0
          && got.indexOf("hist=NZBGet:8000,SAB:8192,qBit:650 days=14 last=true") >= 0
          && got.indexOf("failed=Gone") >= 0 && got.indexOf("sum=120.5 GB free · 2 warnings") >= 0, got)
      })
    })
    run("prowlarr", function(f) {
      var p = {id: "P", type: "prowlarr", url: base + "/pr", apiKey: "k1"}
      var out = []
      Prowlarr.indexers(Api, p, function(ok, st, list) {
        out.push("idx=" + list.map(function(x) { return x.name + (x.enable ? "" : "-off") + (x.failing ? "!" : "") }).join(",")
                 + " line=" + Prowlarr.indexerLine(list[1]))
        Prowlarr.setEnabled(Api, p, list[2], true, function(ok2, st2, d2) {
          out.push("enable=" + ok2 + ":" + d2.enable + ":" + (d2.failing === undefined))
          Prowlarr.test(Api, p, list[2], function(ok3, st3, d3, err3) {
            out.push("test=" + ok3 + ":" + err3)
            Prowlarr.testAll(Api, p, function(ok4, st4, d4) {
              out.push("all=" + ok4 + ":" + (Array.isArray(d4) ? d4.filter(function(r) { return !r.isValid }).length : "x"))
              Prowlarr.search(Api, p, "ubuntu", function(ok5, st5, rel) {
                out.push("search=" + rel.length + ":" + rel[1].seeders)
                Prowlarr.grab(Api, p, rel[0], function(ok6) {
                  Prowlarr.grab(Api, p, rel[1], function(ok7, st7, d7, err7) {
                    out.push("grab=" + ok6 + ":" + ok7 + ":" + err7)
                    Prowlarr.stats(Api, p, function(ok8, st8, s8) {
                      out.push("stats=" + s8.map(function(x) { return x.indexerName }).join(","))
                      Prowlarr.history(Api, p, 1, function(ok9, recs, tot) {
                        out.push("hist=" + tot + ":" + recs.map(function(r) { return Prowlarr.historyLabel(r) + "/" + Prowlarr.historyText(r) }).join(","))
                        var dls = [{type: "nzbget", name: "N"}, {type: "sabnzbd", name: "S"}, {type: "qbittorrent", name: "Q"}, {type: "sonarr"}]
                        out.push("for=" + Prowlarr.downloadersFor(dls, rel[0]).map(function(x) { return x.name }).join("") + "/"
                                 + Prowlarr.downloadersFor(dls, rel[1]).map(function(x) { return x.name }).join(""))
                        out.push("link=" + Prowlarr.linkFor("http://192.168.1.250:9696/", rel[0]) + " | " + Prowlarr.linkFor("http://192.168.1.250:9696/", rel[1]).substring(0, 20))
                        var got = out.join(" | ")
                        f(got.indexOf("idx=1337x!,NZBgeek,OldTracker-off line=Usenet · private · priority 25") >= 0
                          && got.indexOf("enable=true:true:true") >= 0
                          && got.indexOf("test=false:Unable to connect to indexer") >= 0
                          && got.indexOf("all=false:1") >= 0 && got.indexOf("search=2:120") >= 0
                          && got.indexOf("grab=true:false:No download client available") >= 0
                          && got.indexOf("stats=1337x,NZBgeek") >= 0
                          && got.indexOf("hist=2:Grabbed/Ubuntu.24.04.Desktop.amd64,Search/ubuntu (0 results)") >= 0
                          && got.indexOf("for=NS/Q") >= 0
                          && got.indexOf("link=http://192.168.1.250:9696/1/download?apikey=x&link=abc&file=Ubuntu | magnet:?xt=urn:btih:") >= 0, got)
                      })
                    })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("add by link", function(f) {
      var nz = {type: "nzbget", url: base, username: "u", password: "p"}, sb = {type: "sabnzbd", url: base, apiKey: "sab"}
      Nzbget.appendUrl(Api, nz, "http://192.168.1.250:9696/1/download?x=1", "Ubuntu.24.04", "", function(ok1, st1, d1) {
        Sab.addUrl(Api, sb, "http://192.168.1.250:9696/1/download?x=1", "Ubuntu.24.04", "", function(ok2) {
          Sab.addUrl(Api, sb, "notaurl", "x", "", function(ok3, st3, d3, err3) {
            f(ok1 && Number(d1) > 0 && ok2 && !ok3 && err3 === "bad url", ok1 + ":" + d1 + " " + ok2 + " " + ok3 + ":" + err3)
          })
        })
      })
    })
    // Steps one after the other: each gets next(); the last one ends the case
    function seq(steps) {
      var i = 0
      function next() { var st = steps[i++]; if (st) st(next) }
      next()
    }
    // A small valid-looking .torrent (bencoded dict) as the link helper sends it: base64url
    function torrentData() { return Qt.btoa("d8:announce3:urle").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "") }

    run("transmission", function(f) {
      var t = {id: "T", type: "transmission", url: base, username: "u", password: "p"}
      var out = []
      var names = function(l) { return l.map(function(x) { return x.hash + ":" + x.state + ":" + x.progress }).join(",") }
      seq([
        function(next) { Logic.test(Api, t, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Torrent.torrents(Api, t, function(ok, st, l) {
            out.push("list=" + names(l) + "/" + l[1].message + "/" + l[0].category + "/" + l[0].amount_left); next() }) },
        function(next) { Torrent.transfer(Api, t, function(ok, st, d) {
            out.push("tr=" + d.dl_info_speed + ":" + d.up_info_speed + ":" + d.dl_rate_limit + ":" + d.alt); next() }) },
        function(next) { Torrent.setLimit(Api, t, 2000000, function(ok) {
            Torrent.transfer(Api, t, function(ok2, st2, d) { out.push("limit=" + ok + ":" + d.dl_rate_limit); next() }) }) },
        function(next) { Torrent.toggleAltSpeed(Api, t, function(ok) {
            Torrent.altSpeed(Api, t, function(ok2, st2, on) { out.push("alt=" + ok + ":" + on); next() }) }) },
        function(next) { Torrent.stop(Api, t, true, ["aaa111"], function(ok) {
            Torrent.torrents(Api, t, function(ok2, st2, l) { out.push("stop=" + ok + ":" + l[0].state); next() }) }) },
        function(next) { Torrent.add(Api, t, true, "magnet:?xt=urn:btih:abc\nhttp://x/y.torrent",
                                     [{name: "a.torrent", data: torrentData()}], true, function(ok, st, d, err) {
            out.push("add=" + ok + ":" + err); next() }) },
        function(next) { Torrent.add(Api, t, true, "", [{name: "b.torrent", data: "bm90YXRvcnJlbnQ"}], false, function(ok, st, d, err) {
            out.push("bad=" + ok + ":" + err); next() }) },
        function(next) { Torrent.freeSpace(Api, t, function(b, total) {
            Torrent.completed(Api, t, function(l) { out.push("free=" + b + "/" + total + ":" + l.map(function(x) { return x.hash }).join(",")); next() }) }) },
        function(next) { Downloads.load(Api, t, function(ok, d) {
            out.push("dl=" + d.items.map(function(x) { return x.id + ":" + x.paused }).join(",")); next() }) },
        function(next) { Logic.summary(Api, t, function(ok, text, speed) { out.push("sum=" + ok + ":" + speed); next() }) },
        function(next) { Torrent.remove(Api, t, ["bbb222"], true, function(ok) {
            Torrent.torrents(Api, t, function(ok2, st2, l) { out.push("rm=" + ok + ":" + l.length); next() }) }) },
        function(next) { Logic.test(Api, {id: "T2", type: "transmission", url: base, username: "u", password: "x"}, function(ok, msg) {
            out.push("badpw=" + ok + ":" + msg); next() }) },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("test=true:Transmission 4.1.5") >= 0
            && got.indexOf("list=aaa111:downloading:0.5,ccc333:error:0.2,bbb222:stalledUP:1/No data found/linux/2000000000") >= 0
            && got.indexOf("tr=2000000:50000:0:false") >= 0 && got.indexOf("limit=true:2000000") >= 0
            && got.indexOf("alt=true:1") >= 0 && got.indexOf("stop=true:stoppedDL") >= 0
            && got.indexOf("add=true:") >= 0 && got.indexOf("bad=false:invalid or corrupt torrent file") >= 0
            && got.indexOf("free=300000000000/1000000000000:bbb222") >= 0 && got.indexOf("dl=aaa111:true,ccc333:false") >= 0
            && got.indexOf("sum=true:0") >= 0 && got.indexOf("rm=true:2") >= 0
            && got.indexOf("badpw=false:Transmission login failed (check username / password)") >= 0, got)
        }])
    })

    run("deluge", function(f) {
      var d = {id: "D", type: "deluge", url: base, password: "deluge"}
      var out = []
      var names = function(l) { return l.map(function(x) { return x.hash + ":" + x.state + ":" + x.progress }).join(",") }
      seq([
        function(next) { Torrent.wording(Api, d, function(v5) { out.push("v5=" + v5); next() }) },
        function(next) { Logic.test(Api, d, function(ok, msg) { out.push("test=" + ok + ":" + msg); next() }) },
        function(next) { Torrent.torrents(Api, d, function(ok, st, l) {
            out.push("list=" + names(l) + "/" + l[0].amount_left + "/" + l[1].completion_on % 1 + "/" + l[0].category); next() }) },
        function(next) { Torrent.transfer(Api, d, function(ok, st, x) {
            out.push("tr=" + x.dl_info_speed + ":" + x.dl_rate_limit); next() }) },
        function(next) { Torrent.setLimit(Api, d, 1048576, function(ok) {
            Torrent.transfer(Api, d, function(ok2, st2, x) { out.push("limit=" + ok + ":" + x.dl_rate_limit); next() }) }) },
        function(next) { Torrent.stop(Api, d, false, ["all"], function(ok) {
            Torrent.torrents(Api, d, function(ok2, st2, l) { out.push("stop=" + ok + ":" + names(l)); next() }) }) },
        function(next) { Torrent.add(Api, d, false, "magnet:?xt=urn:btih:abc\nhttp://x/y.torrent",
                                     [{name: "a.torrent", data: torrentData()}], true, function(ok, st, x, err) {
            out.push("add=" + ok + ":" + err); next() }) },
        function(next) { Torrent.add(Api, d, false, "", [{name: "b.torrent", data: "bm90YXRvcnJlbnQ"}], false, function(ok, st, x, err) {
            out.push("bad=" + ok + ":" + err); next() }) },
        function(next) { Torrent.freeSpace(Api, d, function(b) { out.push("free=" + b); next() }) },
        function(next) { Torrent.remove(Api, d, ["eee555"], false, function(ok) {
            Torrent.torrents(Api, d, function(ok2, st2, l) { out.push("rm=" + ok + ":" + l.length); next() }) }) },
        function(next) { Logic.test(Api, {id: "D2", type: "deluge", url: base.replace("127.0.0.1", "localhost"), password: "nope"},
                                    function(ok, msg) { out.push("badpw=" + ok + ":" + msg); next() }) },
        function() {
          var got = out.join(" | ")
          f(got.indexOf("v5=false") >= 0 && got.indexOf("test=true:Deluge 2.2.0") >= 0
            && got.indexOf("list=ddd444:downloading:0.25,eee555:pausedUP:1/1500000000/0/linux") >= 0
            && got.indexOf("tr=1000000:0") >= 0 && got.indexOf("limit=true:1048576") >= 0
            && got.indexOf("stop=true:ddd444:pausedDL:0.25,eee555:pausedUP:1") >= 0
            && got.indexOf("add=true:") >= 0 && got.indexOf("bad=false:Unable to add torrent file!") >= 0
            && got.indexOf("free=200000000000") >= 0 && got.indexOf("rm=true:1") >= 0
            && got.indexOf("badpw=false:Deluge login failed (check the password)") >= 0, got)
        }])
    })

    run("bazarr", function(f) {
      var b = {id: "B", type: "bazarr", url: base + "/bz", apiKey: "k1"}
      var out = []
      Bazarr.wanted(Api, b, "episodes", 1, function(ok, recs, tot) {
        out.push("wanted=" + tot + ":" + recs.map(function(r) { return r.seriesTitle + " " + r.episode_number + " " + Bazarr.languages(r.missing_subtitles) }).join(","))
        Bazarr.wanted(Api, b, "movies", 1, function(ok2, m) {
          out.push("movies=" + m.map(function(r) { return r.title }).join(","))
          Bazarr.searchItem(Api, b, "episodes", recs[0], function(ok3) {
            Bazarr.searchItem(Api, b, "movies", m[0], function(ok4) {
              Bazarr.searchAllWanted(Api, b, function(ok5) {
                out.push("search=" + ok3 + ok4 + ok5)
                Bazarr.history(Api, b, "episodes", 1, function(ok6, h) {
                  out.push("hist=" + h.map(function(r) { return Bazarr.actionLabel(r.action) + "/" + r.provider + "/" + r.score }).join(","))
                  Bazarr.providers(Api, b, function(ok7, st7, pr) {
                    Bazarr.resetProviders(Api, b, function(ok8) {
                      out.push("prov=" + pr.map(function(x) { return x.name + ":" + x.status }).join(",") + ":" + ok8)
                      Bazarr.health(Api, b, function(ok9, st9, hl) {
                        out.push("health=" + hl.length)
                        ServerInfo.load(Api, [b, {id: "P", name: "Prowlarr", type: "prowlarr", url: base + "/pr", apiKey: "k1"}], function(info) {
                          out.push("server=" + info.issues.map(function(i) { return i.service + ":" + i.type }).join(","))
                          var got = out.join(" | ")
                          f(got.indexOf("wanted=2:The Expanse 1x03 English, Dutch (forced),Andor 1x01 Dutch") >= 0
                            && got.indexOf("movies=Arrival") >= 0 && got.indexOf("search=truetruetrue") >= 0
                            && got.indexOf("hist=Downloaded/opensubtitlescom/93.3%") >= 0
                            && got.indexOf("prov=opensubtitlescom:TooManyRequests:true") >= 0
                            && got.indexOf("health=1") >= 0
                            && got.indexOf("server=") >= 0 && got.indexOf("bazarr") < 0, got)
                        })
                      })
                    })
                  })
                })
              })
            })
          })
        })
      })
    })
    run("recently downloaded", function(f) {
      var out = []
      Discover.recentItems(Api, {id: "r", type: "radarr", url: base, apiKey: "k1"}, function(ok1, m) {
        out.push("movies=" + m.map(function(x) { return x.title + "/" + (x.libraryItem && x.libraryItem.id) + "/" + x.recent + "/" + (x.badge !== "") }).join(","))
        Discover.recentItems(Api, {id: "s", type: "sonarr", url: base, apiKey: "k1"}, function(ok2, s2) {
          out.push("series=" + s2.map(function(x) { return x.title }).join(","))
          Discover.recentItems(Api, {id: "c", type: "chaptarr", url: base + "/ch", apiKey: "k1"}, function(ok3, b) {
            out.push("books=" + b.map(function(x) { return x.title + "/" + x.subtitle + "/" + x.libraryItem.title }).join(","))
            var got = out.join(" | ")
            f(got.indexOf("movies=Dune/1/true/true") >= 0 && got.indexOf("series=The Expanse,Andor") >= 0
              && got.indexOf("books=The Colour of Magic/Terry Pratchett/Terry Pratchett") >= 0, got)
          })
        })
      })
    })
    run("logic server", function(f) {
      var u = ["nas.local", "192.168.1.250:81", "https://nas/x/", "http://[fe80::1]:5/", "  ", "a b"]
                .map(function(a) { return Logic.serverUrl(a, 8989) }).join("|")
      var svcs = Logic.serverServices("nas.local", " nas.internal ", false,
                                      [{type: "sonarr", port: 8989}, {type: "sabnzbd", port: 8081}], [{name: "Sonarr"}])
      var names = svcs.map(function(s) { return s.name + "=" + s.url + "@" + s.outside }).join("|")
      var clash = Logic.portClash([{type: "sabnzbd", port: 8080}, {type: "qbittorrent", port: 8080}, {type: "sonarr", port: 8989}])
      f(u === "http://nas.local:8989|http://192.168.1.250:8989|https://nas:8989|http://[fe80::1]:8989||"
        && names === "Sonarr (nas.local)=http://nas.local:8989@nas.internal|SABnzbd=http://nas.local:8081@nas.internal"
        && clash === "SABnzbd / qBittorrent: 8080" && Logic.portClash([{type: "sonarr", port: 1}]) === ""
        && Logic.hostOf("http://NAS.local:8989/sonarr") === "nas.local" && Logic.defaultPort("radarr") === 7878
        && Logic.looksLikeKey(" 0123456789abcdef0123456789abcdef ") && !Logic.looksLikeKey("magnet:?xt=urn")
        && Logic.keyHint("nzbget") === "" && Logic.keyHint("sonarr").indexOf("Settings") >= 0,
        u + " / " + names + " / " + clash)
    })
    run("format", function(f) {
      var ok = Format.age(30.5) === "31 h" && Format.age(9000) === "375 d" && Format.runtime(155) === "2 h 35 min"
               && Format.relativeDate(new Date().toISOString()) === "Today"
               && Format.relativeDate(Arr.dayKey(new Date())) === "Today"
               && Format.date("2005-09-04") === new Date(2005, 8, 4).toLocaleDateString() && Arr.episodeCode(1, 3) === "S01E03"
      f(ok, Format.age(30.5) + " " + Format.age(9000) + " " + Format.runtime(155))
    })
  }
}
