.pragma library
.import "Format.js" as Format

// Tautulli (Plex statistics): what is playing now, watch history, the most watched. API: GET /api/v2?apikey=…&cmd=…
// (ApiClient puts the key in the query, like SABnzbd's; the answer is {response: {result, message, data}}).
// Pictures (posters, user avatars) come through Tautulli's own pms_image_proxy: from the user's server, not Plex's
// or anyone else's.

function cmd(api, svc, command, params, cb, timeoutMs) {
    var q = "cmd=" + encodeURIComponent(command)
    for (var k in (params || {})) q += "&" + encodeURIComponent(k) + "=" + encodeURIComponent(params[k])
    api.call(svc, "GET", q, null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        var r = d && d.response
        if (!r || typeof r !== "object") return cb(false, st, null, qsTr("Unexpected answer (is this address the service's own?)"))
        if (r.result !== "success") return cb(false, st, null, r.message || qsTr("Tautulli said no"))
        cb(true, st, r.data, "")
    }, timeoutMs)
}

// "Tautulli v2.15.2"
function version(api, svc, cb) {
    cmd(api, svc, "get_tautulli_info", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        cb(true, st, "Tautulli " + ((d && d.tautulli_version) || ""), "")
    })
}

// Now playing: cb(ok, {count, bandwidth (kbit/s), lan, wan, sessions: [...]}, error)
function activity(api, svc, cb) {
    cmd(api, svc, "get_activity", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        d = d || {}
        cb(true, { count: Number(d.stream_count) || 0, bandwidth: Number(d.total_bandwidth) || 0,
                   lan: Number(d.lan_bandwidth) || 0, wan: Number(d.wan_bandwidth) || 0,
                   transcodes: Number(d.stream_count_transcode) || 0, sessions: d.sessions || [] }, "")
    })
}

// Watch history, newest first, a page at a time: cb(ok, records, total, error, next (null: no more)).
// next: the page number (null for the first); as Tracearr.history, whose pages go by a cursor
var PAGE = 25
function history(api, svc, next, cb) {
    var page = Number(next) || 1
    cmd(api, svc, "get_history", { start: (page - 1) * PAGE, length: PAGE, order_column: "date", order_dir: "desc" },
        function(ok, st, d, err) {
            if (!ok) return cb(false, [], 0, err, null)
            var recs = (d && d.data) || [], total = (d && (d.recordsFiltered || d.recordsTotal)) || 0
            cb(true, recs, total, "", (page - 1) * PAGE + recs.length < total ? page + 1 : null)
        }, 60000)
}

// The most watched over `days` days: [{stat_id, stat_title, rows}] (top movies, shows, music, users, platforms…)
function homeStats(api, svc, days, cb) {
    cmd(api, svc, "get_home_stats", { time_range: days || 30, stats_count: 5 }, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        cb(true, Array.isArray(d) ? d : [], "")
    }, 60000)
}

// Stops a stream, with a message for the viewer (Plex Pass on the Plex server)
function terminate(api, svc, session, message, cb) {
    var p = { message: message || "" }
    if (session.session_id) p.session_id = session.session_id; else p.session_key = session.session_key
    cmd(api, svc, "terminate_session", p, cb)
}

// "The Expanse · S1E3 · Remember the Cant" / "Dune (2021)" / "Artist · Track"
function title(s) {
    if (s.media_type === "episode")
        return [s.grandparent_title, "S" + s.parent_media_index + "E" + s.media_index, s.title].filter(function(x) { return x && x !== "SE" }).join(" · ")
    if (s.media_type === "track") return [s.grandparent_title, s.title].filter(function(x) { return !!x }).join(" · ")
    return (s.title || s.full_title || "") + (s.year ? " (" + s.year + ")" : "")
}

// A stream's bit rate as Plex shows it: "9.1 Mbps" (Tautulli gives kbit/s)
function mbps(kbit) { return (Number(kbit) / 1000).toFixed(1) + " Mbps" }

// "dos · Plex for Android · Direct play · 1080p · 8.2 Mbps"
function streamLine(s) {
    var decision = s.transcode_decision === "transcode" ? qsTr("Transcoding")
                 : s.transcode_decision === "copy" ? qsTr("Direct stream") : qsTr("Direct play")
    var parts = [s.friendly_name || s.user || "", s.player || s.product || "", decision]
    var res = s.stream_video_full_resolution || s.video_full_resolution || ""
    if (res) parts.push(res)
    if (Number(s.bandwidth) > 0) parts.push(mbps(s.bandwidth))
    if (s.location === "wan") parts.push(qsTr("outside"))
    return parts.filter(function(x) { return !!x }).join(" · ")
}

function stateLabel(s) {
    return s.state === "paused" ? qsTr("Paused") : s.state === "buffering" ? qsTr("Buffering") : qsTr("Playing")
}

// 0..1; transcoding; a history row's parts (user, player, how much) and when (ISO)
function progress(s) { return (Number(s.progress_percent) || 0) / 100 }
function transcoding(s) { return s.transcode_decision === "transcode" }
function historyParts(s) {
    return [s.friendly_name || s.user || "", s.player || s.platform || "",
            s.percent_complete !== undefined ? s.percent_complete + " %" : ""]
}
function historyDate(s) { return s.date ? new Date(s.date * 1000).toISOString() : "" }

// A row's poster (a show's for an episode) through Tautulli's image proxy
function poster(base, svc, s, width) { return image(base, svc, s.grandparent_thumb || s.thumb, width) }

// A picture through Tautulli's image proxy (the user's own server). base: Api.webUrl(service) (outside address
// when away, .local as its IP); key in the query, as for the *arr posters.
function image(base, svc, thumb, width) {
    if (!thumb || !base) return ""
    return String(base).replace(/\/+$/, "") + "/api/v2?apikey=" + encodeURIComponent(svc.apiKey || "")
         + "&cmd=pms_image_proxy&img=" + encodeURIComponent(thumb) + "&width=" + (width || 300) + "&fallback=poster"
}

// "2 streams · 12.4 Mbps" / "Nothing playing"
function summary(a) {
    if (!a || !a.count) return qsTr("Nothing playing")
    var n = a.count === 1 ? qsTr("1 stream") : qsTr("%1 streams").arg(a.count)
    return a.bandwidth > 0 ? n + " · " + mbps(a.bandwidth) : n
}
