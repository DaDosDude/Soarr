# Proxmox VE (/px/api2/json, token "root@pam!soarr=secret") and Unraid 7's GraphQL API (/ur/graphql, key "k1") for
# the tests. Built after their API documentation (no real server here). UNRAID_VMS_BROKEN: the VMs query answers a
# GraphQL error, as a field that differs on some Unraid version would.
import json

def reset():
    global GUESTS, CONTAINERS, VMS, UNRAID_VMS_BROKEN
    UNRAID_VMS_BROKEN = False
    GUESTS = [
        {"id": "qemu/100", "type": "qemu", "vmid": 100, "name": "homeassistant", "node": "pve", "status": "running",
         "cpu": 0.05, "maxcpu": 2, "mem": 2 * 1024 ** 3, "maxmem": 4 * 1024 ** 3, "uptime": 90000, "template": 0},
        {"id": "lxc/101", "type": "lxc", "vmid": 101, "name": "pihole", "node": "pve", "status": "stopped",
         "cpu": 0, "maxcpu": 1, "mem": 0, "maxmem": 512 * 1024 ** 2, "uptime": 0, "template": 0},
        {"id": "qemu/9000", "type": "qemu", "vmid": 9000, "name": "debian-template", "node": "pve", "status": "stopped", "template": 1}]
    CONTAINERS = [{"id": "docker:abc", "names": ["/plex"], "image": "plexinc/pms-docker", "state": "RUNNING", "status": "Up 2 days"},
                  {"id": "docker:def", "names": ["/sonarr"], "image": "linuxserver/sonarr", "state": "EXITED", "status": "Exited (0)"}]
    VMS = [{"id": "vm:1", "name": "Windows 11", "state": "SHUTOFF"}]
reset()

def proxmox(h, method, u, body):
    path = u.path[len("/px/api2/json"):]
    h.server.log.append({"method": method, "path": u.path, "query": u.query, "body": body or ""})
    if h.headers.get("Authorization") != "PVEAPIToken=root@pam!soarr=secret":
        return h.send(401, "authentication failure", "text/plain")
    if method == "GET" and path == "/version": return h.send(200, {"data": {"version": "8.3.2", "release": "8.3"}})
    if method == "GET" and path == "/cluster/resources":
        node = {"id": "node/pve", "type": "node", "node": "pve", "status": "online", "cpu": 0.08, "maxcpu": 8,
                "mem": 12 * 1024 ** 3, "maxmem": 32 * 1024 ** 3, "disk": 40 * 1024 ** 3, "maxdisk": 100 * 1024 ** 3, "uptime": 864000}
        return h.send(200, {"data": [node] + GUESTS})
    parts = path.split("/")      # /nodes/pve/qemu/100/status/start
    if method == "POST" and len(parts) == 7 and parts[5] == "status":
        for g in GUESTS:
            if g["vmid"] == int(parts[4]) and g["type"] == parts[3]:
                g["status"] = "running" if parts[6] in ("start", "reboot") else "stopped"
                return h.send(200, {"data": "UPID:pve:00001:%s:%s" % (parts[6], parts[4])})
        return h.send(500, {"data": None, "errors": {"vmid": "no such VM"}})
    return h.send(501, {"data": None})

def unraid(h, raw):
    h.server.log.append({"method": "POST", "path": "/ur/graphql", "query": "", "body": raw.decode()[:300]})
    if h.headers.get("x-api-key") != "k1":
        return h.send(401, {"errors": [{"message": "Invalid API key"}], "data": None})
    b = json.loads(raw.decode() or "{}")
    q = b.get("query", ""); v = b.get("variables") or {}
    ok = lambda data: h.send(200, {"data": data})
    if q.startswith("mutation"):
        for c in CONTAINERS:
            if c["id"] == v.get("id"): c["state"] = "RUNNING" if "start(" in q else "EXITED"; return ok({"docker": {"x": {"id": c["id"], "state": c["state"]}}})
        for m in VMS:
            if m["id"] == v.get("id"): m["state"] = "RUNNING" if "start(" in q else "SHUTOFF"; return ok({"vm": {"x": True}})
        return h.send(200, {"errors": [{"message": "Container not found"}], "data": None})
    if "info" in q: return ok({"info": {"os": {"hostname": "tower"}}})
    if "array" in q:
        return ok({"array": {"state": "STARTED", "capacity": {"kilobytes": {"free": "2000000000", "used": "6000000000", "total": "8000000000"}},
                             "parities": [{"name": "parity", "size": 8000000000, "temp": 33, "status": "DISK_OK"}],
                             "disks": [{"name": "disk1", "size": 8000000000, "temp": 35, "status": "DISK_OK", "fsSize": 7800000000, "fsFree": 2000000000, "fsUsed": 5800000000}],
                             "caches": []}})
    if "docker" in q: return ok({"docker": {"containers": CONTAINERS}})
    if "vms" in q:
        if UNRAID_VMS_BROKEN: return h.send(200, {"errors": [{"message": "Cannot query field \"domains\" on type \"Vms\"."}], "data": None})
        return ok({"vms": {"domains": VMS}})
    return h.send(400, {"errors": [{"message": "Unknown query"}]})
