.pragma library

// Keeps a ListModel of ids (role `rid`) in the order of `ids`, changing rows in place.
// Polled lists use this instead of assigning a new model: a model reset destroys every
// delegate, and with it a running remorse timer or an open context menu (KNOWN-PITFALLS).
// roles(id), optional: more roles for a new row (e.g. a section), set when it is inserted.
function sync(model, ids, roles) {
    var want = {}
    ids.forEach(function(id) { want[id] = true })
    for (var i = model.count - 1; i >= 0; i--)
        if (!want[model.get(i).rid]) model.remove(i)
    for (var n = 0; n < ids.length; n++) {
        var id = ids[n]
        if (n < model.count && model.get(n).rid === id) continue
        var j = -1
        for (var k = n + 1; k < model.count; k++) if (model.get(k).rid === id) { j = k; break }
        if (j >= 0) model.move(j, n, 1)
        else {
            var row = roles ? roles(id) : {}
            row.rid = id
            model.insert(n, row)
        }
    }
}
