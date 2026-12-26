.pragma library

// Translates the bar builder's layout (opt.barLayout) into the layout Lucid's bar reads
// (barLayout in ~/.config/quickshell/lucidprefs/prefs.json). Both are { left, center, right } lists of
// element ids, so only the ids differ. Elements Lucid has no module for are returned in `dropped`.

var moduleOf = {
    logo: "start",
    workspaces: "workspaces",
    specials: "workspaces",
    music: "media",
    clock: "clock",
    date: "clock",
    status: "system",
    wifi: "system",
    bluetooth: "system",
    battery: "system",
    caffeine: "system",
    bgapps: "system",
    power: "power"
}

var zones = ["left", "center", "right"]

// "clock#2" is the second instance of "clock": the module is the same
function baseId(key) {
    return String(key).split("#")[0]
}

function toLucid(layout) {
    var out = { left: [], center: [], right: [] }
    var dropped = []
    var placed = {}
    zones.forEach(function (zone) {
        ;((layout && layout[zone]) || []).forEach(function (key) {
            var id = moduleOf[baseId(key)]
            if (!id) {
                dropped.push(key)
            } else if (!placed[id]) {
                placed[id] = true
                out[zone].push(id)
            }
        })
    })
    return { layout: out, dropped: dropped }
}

// The JSON text Lucid stores in prefs.json under "barLayout"
function lucidLayoutText(layout) {
    return JSON.stringify(toLucid(layout).layout)
}

