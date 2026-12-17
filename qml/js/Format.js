.pragma library

function bytes(n) {
    if (n === undefined || n === null || isNaN(n)) return ""
    n = Number(n)
    var u = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while (n >= 1024 && i < u.length - 1) { n /= 1024; i++ }
    return (i === 0 ? n.toFixed(0) : n.toFixed(n < 10 ? 2 : 1)) + " " + u[i]
}

function speed(bps) {
    return bytes(bps || 0) + "/s"
}

function duration(sec) {
    sec = Math.max(0, Math.floor(sec || 0))
    if (sec >= 8640000) return "∞"
    var d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600)
    var m = Math.floor(sec % 3600 / 60), s = sec % 60
    if (d) return d + "d " + h + "h"
    if (h) return h + "h " + m + "m"
    if (m) return m + "m " + s + "s"
    return s + "s"
}

// "1.02:03:04" or "02:03:04" -> seconds
function timespan(str) {
    if (!str) return 0
    var days = 0
    var parts = String(str).split(".")
    if (parts.length > 1 && parts[0].indexOf(":") < 0) { days = parseInt(parts[0], 10); str = parts[1] }
    var t = String(str).split(":").map(function(x) { return parseInt(x, 10) || 0 })
    while (t.length < 3) t.unshift(0)
    return days * 86400 + t[0] * 3600 + t[1] * 60 + t[2]
}

function pad2(n) { return n < 10 ? "0" + n : "" + n }

function episodeCode(season, episode) {
    return "S" + pad2(season) + "E" + pad2(episode)
}

// A date-only "2005-09-04" is a calendar day: read as local midnight (new Date() would take UTC midnight,
// the day before west of UTC); anything with a time as it is
function parse(iso) {
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso))
    return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])) : new Date(iso)
}

function date(iso) {
    if (!iso) return ""
    return parse(iso).toLocaleDateString()
}

function dateTime(iso) {
    if (!iso) return ""
    return new Date(iso).toLocaleString()
}

function sameDay(a, b) {
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate()
}

// "Today", "Tomorrow", "Yesterday" or the local date.
function relativeDate(iso, now) {
    if (!iso) return ""
    var d = parse(iso)
    now = now || new Date()
    var day = 86400000
    if (sameDay(d, now)) return qsTr("Today")
    if (sameDay(d, new Date(now.getTime() + day))) return qsTr("Tomorrow")
    if (sameDay(d, new Date(now.getTime() - day))) return qsTr("Yesterday")
    return d.toLocaleDateString()
}

// Release age from hours: "5 h", "3 d", "2 y".
function age(hours) {
    hours = Number(hours) || 0
    if (hours < 1) return qsTr("%1 min").arg(Math.max(0, Math.round(hours * 60)))
    if (hours < 48) return qsTr("%1 h").arg(Math.round(hours))
    var days = Math.round(hours / 24)
    if (days < 730) return qsTr("%1 d").arg(days)
    return qsTr("%1 y").arg(Math.round(days / 365))
}

// Minutes -> "1 h 52 min"
function runtime(min) {
    min = Number(min) || 0
    if (min <= 0) return ""
    var h = Math.floor(min / 60), m = min % 60
    return h ? qsTr("%1 h %2 min").arg(h).arg(m) : qsTr("%1 min").arg(m)
}

// Download speed limits offered by the downloader pages (KB/s, 0 = unlimited).
var SPEED_LIMITS_KB = [0, 256, 512, 1024, 2048, 5120, 10240, 20480, 51200]

// {keys, labels} for an OptionPage; keys are bytes/s as strings.
function speedLimitChoices() {
    var keys = [], labels = {}
    SPEED_LIMITS_KB.forEach(function(kb) {
        var k = "" + kb * 1024
        keys.push(k)
        labels[k] = kb ? speed(kb * 1024) : qsTr("Unlimited")
    })
    return { keys: keys, labels: labels }
}

// The offered limit nearest to bps (bytes/s), as a key of speedLimitChoices().
function speedLimitKey(bps) {
    var best = 0
    SPEED_LIMITS_KB.forEach(function(kb) {
        if (Math.abs(kb * 1024 - (bps || 0)) < Math.abs(best * 1024 - (bps || 0))) best = kb
    })
    return "" + best * 1024
}

// "1 seed, 3 peers" (torrent lines)
function seedsPeers(seeds, peers) {
    return (seeds === 1 ? qsTr("1 seed") : qsTr("%1 seeds").arg(seeds)) + ", "
         + (peers === 1 ? qsTr("1 peer") : qsTr("%1 peers").arg(peers))
}
