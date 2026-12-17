.pragma library
.import "Format.js" as Format

// Unraid 7's API (GraphQL at /graphql, key in x-api-key; ApiClient unwraps {data} and turns {errors} into an error).
// Built from the API's documentation; not checked against a real server (none here): users' reports are the test.
// Each part is asked on its own, so a field that differs on some Unraid version only costs that part, with GraphQL's
// own message (what a report needs).

function gql(api, svc, query, variables, cb) {
    api.call(svc, "POST", "", { query: query, variables: variables || {} }, cb, 30000)
}

// "Unraid · tower" (the connection test: only the most basic fields, so it works on every API version)
function version(api, svc, cb) {
    gql(api, svc, "query { info { os { hostname } } }", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        var info = d && d.info
        if (!info) return cb(false, st, null, qsTr("Unexpected response — wrong URL?"))
        cb(true, st, "Unraid" + (info.os && info.os.hostname ? " · " + info.os.hostname : ""), "")
    })
}

// The array: {state, capacity (bytes: free, used, total), disks: [{name, size, temp, status, fsFree, fsSize}]}
function array(api, svc, cb) {
    gql(api, svc, "query { array { state capacity { kilobytes { free used total } } "
                + "disks { name size temp status fsSize fsFree fsUsed } "
                + "parities { name size temp status } caches { name size temp status fsSize fsFree fsUsed } } }", {},
        function(ok, st, d, err) {
            if (!ok) return cb(false, null, err)
            var a = d && d.array
            if (!a) return cb(false, null, qsTr("Unexpected answer (is this address the service's own?)"))
            var kb = (a.capacity && a.capacity.kilobytes) || {}
            var kib = function(v) { return (Number(v) || 0) * 1024 }
            var disks = [].concat(a.parities || [], a.disks || [], a.caches || []).map(function(x) {
                return { name: x.name, size: kib(x.size), temp: x.temp, status: x.status,
                         free: kib(x.fsFree), total: kib(x.fsSize), used: kib(x.fsUsed) }
            })
            cb(true, { state: a.state || "", free: kib(kb.free), used: kib(kb.used), total: kib(kb.total), disks: disks }, "")
        })
}

// Docker containers: [{id, name, image, state (RUNNING|EXITED…), status}]
function containers(api, svc, cb) {
    gql(api, svc, "query { docker { containers { id names image state status autoStart } } }", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        var list = (d && d.docker && d.docker.containers) || []
        cb(true, list.map(function(c) {
            var n = Array.isArray(c.names) && c.names.length ? String(c.names[0]) : String(c.names || c.id)
            return { id: c.id, name: n.replace(/^\//, ""), image: c.image || "", state: String(c.state || ""), status: c.status || "" }
        }).sort(function(a, b) { return a.name.localeCompare(b.name) }), "")
    })
}

// VMs: [{id, name, state (RUNNING|SHUTOFF|PAUSED…)}]
function vms(api, svc, cb) {
    gql(api, svc, "query { vms { domains { id name state } } }", {}, function(ok, st, d, err) {
        if (!ok) return cb(false, [], err)
        cb(true, ((d && d.vms && d.vms.domains) || []).map(function(v) { return { id: v.id || v.uuid, name: v.name, state: String(v.state || "") } }), "")
    })
}

// Start or stop a container (kind "docker") or VM (kind "vm")
function act(api, svc, kind, id, start, cb) {
    var m = kind === "vm" ? (start ? "mutation($id: PrefixedID!) { vm { start(id: $id) } }" : "mutation($id: PrefixedID!) { vm { stop(id: $id) } }")
                          : (start ? "mutation($id: PrefixedID!) { docker { start(id: $id) { id state } } }"
                                   : "mutation($id: PrefixedID!) { docker { stop(id: $id) { id state } } }")
    gql(api, svc, m, { id: id }, cb)
}

function isRunning(state) { return /^running$/i.test(String(state)) }

function arrayLine(a) {
    if (!a) return ""
    var parts = [String(a.state).toLowerCase() === "started" ? qsTr("Array started") : qsTr("Array %1").arg(String(a.state).toLowerCase())]
    if (a.total > 0) parts.push(qsTr("%1 free of %2").arg(Format.bytes(a.free)).arg(Format.bytes(a.total)))
    return parts.join(" · ")
}
