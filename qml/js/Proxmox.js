.pragma library
.import "Format.js" as Format

// Proxmox VE: its nodes (CPU, memory, disk) and the virtual machines and containers on them, started and stopped
// from Soarr. API /api2/json (ApiClient: the token in "Authorization: PVEAPIToken=user@realm!name=secret", the
// answer's {data} unwrapped). Built from Proxmox's API documentation; not checked against a real server (none
// here): users' reports are the test.

function odd() { return qsTr("Unexpected answer (is this address the service's own?)") }

// "Proxmox VE 8.3.2"
function version(api, svc, cb) {
    api.call(svc, "GET", "/version", null, function(ok, st, d, err) {
        if (!ok) return cb(false, st, null, err)
        if (!d || !d.version) return cb(false, st, null, qsTr("Unexpected response — wrong URL?"))
        cb(true, st, "Proxmox VE " + d.version, "")
    })
}

// cb(ok, {nodes: [{node, status, cpu (0..1), maxcpu, mem, maxmem, disk, maxdisk, uptime}],
//         guests: [{id, vmid, type (qemu|lxc), name, node, status, cpu, maxcpu, mem, maxmem, uptime, template}]}, error)
function resources(api, svc, cb) {
    api.call(svc, "GET", "/cluster/resources", null, function(ok, st, d, err) {
        if (!ok) return cb(false, null, err)
        if (!Array.isArray(d)) return cb(false, null, odd())
        var nodes = d.filter(function(r) { return r.type === "node" })
        var guests = d.filter(function(r) { return (r.type === "qemu" || r.type === "lxc") && !r.template })
        guests.sort(function(a, b) { return (a.vmid || 0) - (b.vmid || 0) })
        cb(true, { nodes: nodes, guests: guests }, "")
    })
}

// action: start | shutdown (asks the guest) | stop (cuts it off) | reboot. Proxmox answers a task id.
function act(api, svc, guest, action, cb) {
    api.call(svc, "POST", "/nodes/" + encodeURIComponent(guest.node) + "/" + guest.type + "/" + guest.vmid + "/status/" + action,
             {}, cb, 60000)
}

function running(g) { return g && g.status === "running" }

// "running · 2 of 4 CPUs at 12 % · 1.2 GB of 4.0 GB · up 3 days"
function guestLine(g) {
    var parts = [g.type === "lxc" ? qsTr("Container") : qsTr("VM"), g.status === "running" ? qsTr("running") : qsTr("stopped")]
    if (running(g)) {
        if (g.maxcpu) parts.push(qsTr("CPU %1 %").arg(Math.round((g.cpu || 0) * 100)))
        if (g.maxmem) parts.push(qsTr("%1 of %2").arg(Format.bytes(g.mem || 0)).arg(Format.bytes(g.maxmem)))
        if (g.uptime) parts.push(uptime(g.uptime))
    }
    return parts.join(" · ")
}

// "up 3 h" / "up 12 days" (servers run for months: not Format.duration's "∞")
function uptime(sec) {
    var d = Math.floor((sec || 0) / 86400), h = Math.floor((sec || 0) % 86400 / 3600)
    if (d >= 2) return qsTr("up %1 days").arg(d)
    if (d === 1) return qsTr("up 1 day")
    return qsTr("up %1 h").arg(h)
}

// "online · CPU 8 % of 8 · 12.1 GB of 32.0 GB"
function nodeLine(n) {
    var parts = [n.status === "online" ? qsTr("online") : (n.status || qsTr("offline"))]
    if (n.maxcpu) parts.push(qsTr("CPU %1 % of %2").arg(Math.round((n.cpu || 0) * 100)).arg(n.maxcpu))
    if (n.maxmem) parts.push(qsTr("%1 of %2 memory").arg(Format.bytes(n.mem || 0)).arg(Format.bytes(n.maxmem)))
    if (n.maxdisk) parts.push(qsTr("%1 of %2 disk").arg(Format.bytes(n.disk || 0)).arg(Format.bytes(n.maxdisk)))
    return parts.join(" · ")
}

// Overview line: "3 of 5 running"
function summary(r) {
    var on = r.guests.filter(running).length
    return qsTr("%1 of %2 running").arg(on).arg(r.guests.length)
}
