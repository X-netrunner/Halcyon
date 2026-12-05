import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Settings > Smart routing > "Networks it may balance" (custom leaf, listed while Smart routing is on).
// One row per connected network (scripts/net-route.py status: a live list, so the switches are there even before anything is balanced):
// its name, what it does right now ("75% of new connections" / "left out"), and a switch. Switch OFF = "never balance this network": it is
// not tested, not balanced and not picked for gaming; the others carry on. The choice is the list opt:netRouteSkip (network names, so it
// follows the network, not the interface name). A phone-tethering link is never balanced, whatever the switch says.
// `root` is the Settings scope (it hands itself in): pal, get and change come from there.
ColumnLayout {
    id: nl
    property var root
    width: parent ? parent.width : 0
    spacing: 10

    property var links: []
    property string quiet: ""
    property bool loaded: false
    readonly property var skip: root.get("opt:netRouteSkip") || []
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/net-route.py"
    readonly property var quietWhy: ({ "battery": "on battery", "call": "during a call", "gaming": "while Gaming mode is on" })

    function keyOf(l) { return l.con !== "" ? l.con : l.iface }
    function isOff(l) { return skip.indexOf(l.con) >= 0 || skip.indexOf(l.iface) >= 0 }
    function flip(l) {
        var cur = []
        for (var i = 0; i < skip.length; i++) if (skip[i] !== l.con && skip[i] !== l.iface) cur.push(skip[i])      // drops both spellings of this network
        if (!isOff(l)) cur.push(keyOf(l))
        root.change("opt:netRouteSkip", cur)
        again.restart()
    }
    function load() { if (!proc.running) proc.running = true }
    Component.onCompleted: load()
    Timer { id: again; interval: 1800; onTriggered: nl.load() }
    Timer { interval: 8000; repeat: true; running: nl.visible; onTriggered: nl.load() }
    Process {
        id: proc
        command: ["python3", nl.script, "status"]
        stdout: StdioCollector { onStreamFinished: { try { var d = JSON.parse(text); nl.links = d.links || []; nl.quiet = d.quiet || ""; nl.loaded = true } catch (e) {} } }
    }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
        text: "Networks it may balance"
        color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
        Layout.fillWidth: true; wrapMode: Text.WordWrap
        visible: !nl.loaded || nl.links.length === 0
        text: nl.loaded ? "No network is connected." : "Looking for your networks"
        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }

    Repeater {
        model: nl.links
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool off: nl.isOff(modelData)
            readonly property bool never: modelData.metered === true          // tethering / metered: never balanced, the switch cannot change that
            Layout.fillWidth: true
            implicitHeight: 52
            radius: 16
            color: root.pal.fill
            RowLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 14 }
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text { Layout.fillWidth: true; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; elide: Text.ElideRight
                        text: row.modelData.label + (row.modelData.con !== "" && row.modelData.con !== row.modelData.label ? "  \u00b7  " + row.modelData.con : "")
                        color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                    Text { Layout.fillWidth: true; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; elide: Text.ElideRight
                        text: row.never ? "Metered: never balanced (it costs data)"
                            : row.off ? "Left out: never balanced"
                            : row.modelData.share > 0 ? row.modelData.share + "% of new connections" : "May be balanced"
                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
                }
                Toggle {
                    pal: root.pal
                    enabled: !row.never
                    opacity: row.never ? 0.4 : 1
                    on: !row.never && !row.off
                    onToggled: nl.flip(row.modelData)
                }
            }
        }
    }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
        Layout.fillWidth: true; wrapMode: Text.WordWrap
        text: "Each network has its own public IP address, so a website you use through both may see you switch between two addresses (some banks and logins then ask you to sign in again). Switch a network off to keep it out of balancing."
        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
        Layout.fillWidth: true; wrapMode: Text.WordWrap
        visible: nl.quiet !== ""
        text: "Speed tests are paused " + (nl.quietWhy[nl.quiet] || "") + ": speeds come from what your networks carry anyway."
        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
}
