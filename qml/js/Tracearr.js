.pragma library

// Tracearr (watch statistics for Plex, Jellyfin and Emby): what is playing now, the watch history, the most
// watched. Its public API with the key as a bearer token (ApiClient): /api/v2/public/… to read, /api/v1/public/
// streams/<id>/terminate to stop a stream. The same calls as Tautulli.js, so its page serves both.

// "Tracearr v3.4.0"
function version(api, svc, cb) {
    api.call(svc, "GET", "/api/v1/public/health", null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || d.status !== "ok") return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        cb(true, st, "Tracearr " + (d.version || ""), "")
    })
}

// Now playing: cb(ok, {count, bandwidth (kbit/s), transcodes, sessions: [...]}, error)
function activity(api, svc, cb) {
    api.call(svc, "GET", "/api/v2/public/streams", null, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        if (!d || !Array.isArray(d.data)) return cb(false, null, qsTr("Unexpected answer (is this address the service's own?)"))
        var bw = 0
        d.data.forEach(function(s) { bw += Number(s.bitrate) || 0 })
        cb(true, { count: d.data.length, bandwidth: bw, transcodes: (d.summary && d.summary.transcodes) || 0,
                   sessions: d.data }, "")
    })
}

// Watch history, newest first, a page at a time: cb(ok, records, total (-1: unknown), error, next (null: no more)).
// next: the cursor Tracearr handed out (null for the first page)
var PAGE = 25
function history(api, svc, next, cb) {
    var q = "/api/v2/public/history?pageSize=" + PAGE + (next ? "&cursor=" + encodeURIComponent(next) : "")
    api.call(svc, "GET", q, null, function(ok, st, d, err) {
        if (!ok) return cb(false, [], 0, err, null)
        if (!d || !Array.isArray(d.data)) return cb(false, [], 0, qsTr("Unexpected answer (is this address the service's own?)"), null)
        cb(true, d.data, -1, "", (d.meta && d.meta.nextCursor) || null)
    }, 60000)
}

// The most watched movies and shows over `days` days, as Tautulli's lists: [{stat_id, stat_title, rows: [{title,
// total_plays}]}]
function homeStats(api, svc, days, cb) {
    var out = [], left = 2, failed = ""
    ;[["movie", qsTr("Most watched movies")], ["show", qsTr("Most watched shows")]].forEach(function(k, i) {
        api.call(svc, "GET", "/api/v2/public/top-media?media_type=" + k[0] + "&days=" + (days || 30) + "&pageSize=5", null,
                 function(ok, st, d, err) {
            if (!ok) failed = failed || err
            else out[i] = { stat_id: k[0], stat_title: k[1],
                            rows: ((d && d.data) || []).map(function(x) {
                                return { title: x.title + (x.year && String(x.title).indexOf("(" + x.year + ")") < 0 ? " (" + x.year + ")" : ""),
                                         total_plays: x.plays || 0 }
                            }) }
            if (--left > 0) return
            if (failed && !out.filter(function(x) { return !!x }).length) return cb(false, [], failed)
            cb(true, out.filter(function(x) { return !!x }), "")
        })
    })
}

// Stops a stream, with a message for the viewer
function terminate(api, svc, session, message, cb) {
    api.call(svc, "POST", "/api/v1/public/streams/" + encodeURIComponent(session.id) + "/terminate",
             { reason: message || "" }, cb)
}

function withYear(title, year) {
    title = title || ""
    return year && title.indexOf("(" + year + ")") < 0 ? title + " (" + year + ")" : title
}

// "The Expanse · S1E3 · Remember the Cant" / "Dune (2021)" / "Artist · Track"
function title(s) {
    if (s.media_type === "episode")
        return [s.show_title, s.season_number !== null && s.season_number !== undefined
                ? "S" + s.season_number + "E" + s.episode_number : "", s.media_title].filter(function(x) { return !!x }).join(" · ")
    if (s.media_type === "track") return [s.artist_name, s.media_title].filter(function(x) { return !!x }).join(" · ")
    return withYear(s.media_title, s.year)
}

function mbps(kbit) { return (Number(kbit) / 1000).toFixed(1) + " Mbps" }

// "dos · Plex for Android · Direct play · 1080p · 8.2 Mbps"
function streamLine(s) {
    var decision = s.video_decision === "transcode" || (s.is_transcode && s.video_decision !== "copy") ? qsTr("Transcoding")
                 : s.video_decision === "copy" ? qsTr("Direct stream") : qsTr("Direct play")
    var parts = [s.username || "", s.player || s.product || "", decision, s.resolution || ""]
    if (Number(s.bitrate) > 0) parts.push(mbps(s.bitrate))
    return parts.filter(function(x) { return !!x }).join(" · ")
}

function stateLabel(s) { return s.state === "paused" ? qsTr("Paused") : qsTr("Playing") }

// 0..1
function progress(s) { return s.duration_ms > 0 ? Math.min(1, (Number(s.progress_ms) || 0) / s.duration_ms) : 0 }

function transcoding(s) { return s.video_decision === "transcode" || !!s.is_transcode }

// A history row: "dos · Test phone · <when> · 87 %"
function historyParts(s) {
    return [(s.user && s.user.username) || "", s.player || s.platform || "",
            s.percent_complete !== undefined && s.percent_complete !== null ? Math.round(s.percent_complete) + " %" : ""]
}
function historyDate(s) { return s.started_at || "" }

// The poster Tracearr proxies (from the user's media server), on Tracearr's address as Soarr reaches it
function image(base, svc, s, width) {
    var u = s && s.poster_url
    if (!u) return ""
    if (/^https?:\/\//i.test(u)) return u
    return String(base || "").replace(/\/+$/, "") + (u.charAt(0) === "/" ? "" : "/") + u
}

// "2 streams · 12.4 Mbps" / "Nothing playing"
function summary(a) {
    if (!a || !a.count) return qsTr("Nothing playing")
    var n = a.count === 1 ? qsTr("1 stream") : qsTr("%1 streams").arg(a.count)
    return a.bandwidth > 0 ? n + " · " + mbps(a.bandwidth) : n
}
