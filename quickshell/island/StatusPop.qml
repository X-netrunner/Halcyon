import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Rubber.js" as Rubber

// Resting the pointer on the Wi-Fi, Bluetooth or battery icon of ANY bar (island, notch, custom, rail) opens this small card next to the icon,
// and it shows ONLY that one thing (no tabs, one look: the bar's own fill, roomy rows):
//   Wi-Fi       the networks in range: click one to join it (a password field asks when it needs one), On / Off, rescan
//   Bluetooth   paired and nearby devices: click one to connect / disconnect, On / Off, rescan
//   Battery     the charge, and the power mode: Battery saver / Balanced / Performance / Auto
// Moving the pointer to another of the three icons swaps the card; moving it away (not onto the card) closes it after a short moment. A click
// on an icon pins the card open (click outside or Esc closes it); so does typing a Wi-Fi password.
// Where the card appears follows the bar's edge: under a top bar, over a bottom bar, to the right of a left rail, to the left of a right one,
// always level with the icon. The lists are the ones the utilities box uses (`hx wifi`, `hx bt`, scripts/wifi-connect.sh, scripts/bt-set.sh).
// Nothing runs while the card is closed (LazyLoader: no window, no process, no timer).
Scope {
    id: root
    property var pal
    property var net: ({})
    property var stats: ({})
    property string profile: "balanced"
    property bool autoPower: false
    property bool open: false
    property bool linger: false
    // the bar this grows out of (CustomBar.barGeometry): { x, y, w, h, r, c } on screen. With a round-ended bar on top the pop-up is the bar itself
    // growing downward: only as wide as the card (screenshot style: flush with the bar's end, a curved join on the open side), the content fading in as the sheet opens.
    property var bar: null
    property var cal                        // the Calendar scope (Calendar.qml), for kind "cal"
    // for kind "perf" (PerfTab.qml)
    property var gpu: ({ gpu: 0, state: "none" })
    property var specs: ({})
    property var disks: ({ disks: [] })
    property string profileLabel: "Balanced"
    property string autoNote: ""
    function canHang(w) { return bar !== null && bar.r > 0 && bar.w >= w }
    readonly property bool grow: side === "top" && bar !== null && bar.r > 0 && bar.w >= 320
    // every size of the attached sheet comes from the bar as it is now, so another bar size just works
    readonly property real sizeK: grow ? Math.max(0.85, Math.min(1.5, bar.h / 30)) : 1
    property string kind: "wifi"            // wifi | bt | battery
    property string side: "top"             // the bar's edge: top | bottom | left | right
    property real along: 0                  // where the icon is along that edge (x on a top / bottom bar, y on a left / right one), in screen px
    property real edge: 0                   // the bar's inner edge, in screen px (y of a top bar's bottom, x of a left rail's right side ...)

    signal toggleWifi()
    signal toggleBt()
    signal setProfile(string p)
    signal setAuto()

    property bool onSheet: false            // the pointer is anywhere on the sheet
    property bool pinned: false             // opened by a click (or a password prompt): stays until a click outside / Esc, not only while hovered
    // hover = true: the pointer rests on the icon (opens or swaps the card, never toggles it); hover = false: a click on the icon (pins it)
    function show(k, s, a, e, hover) {
        closeT.stop()
        if (!hover && open && kind === k && pinned) { hide(); return }
        if (!hover) pinned = true
        var fresh = !open || kind !== k
        kind = k; side = s || "top"; along = a || 0; edge = e || 0
        if (fresh) { askFor = ""; wifiLoaded = false; btLoaded = false }
        open = true
        if (fresh) refresh()
    }
    function hide() { open = false; pinned = false }
    function hold() { closeT.stop() }       // the pointer is on the card
    function leave() { if (open && !pinned) closeT.restart() }       // the pointer left the icon or the card
    Timer { id: closeT; interval: 400; onTriggered: { if (root.open && !root.onSheet && !root.pinned && root.askFor === "" && !root.wifiWorking) root.hide() } }
    function refresh() {
        if (kind === "wifi") { wifiProc.running = true; wifiAgain.restart(); routeProc.running = true }
        else if (kind === "bt") { btProc.running = true; Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/bt-set.sh"), "scan"]) }
        else if (kind === "bt" || kind === "battery") batProc.running = true
    }
    onOpenChanged: {
        if (open) { linger = true; lingerT.stop() }
        else { lingerT.restart(); onSheet = false; pinned = false; wifiLog = []; askFor = ""; routeLine = "" }
    }
    Timer { id: lingerT; interval: root.pal.dClose * 1.3 + 80; onTriggered: if (!root.open) root.linger = false }

    // ---- data
    property var wifi: ({ on: false, nets: [] })
    property var bt: ({ on: false, devs: [] })
    property bool wifiLoaded: false         // false from the moment the popup opens until the first answer of `hx wifi` / `hx bt`
    property bool btLoaded: false
    property int btBattery: -1
    property string askFor: ""
    readonly property string hx: Quickshell.env("HOME") + "/.config/Halcyon/bin/hx"
    Process { id: wifiProc; command: [root.hx, "wifi"]; stdout: StdioCollector { onStreamFinished: { try { root.wifi = JSON.parse(text); root.wifiLoaded = true } catch (e) {} } } }
    // Smart routing: what the router decided, as one line ("Ethernet 75% · Wi-Fi 25%"); empty while nothing is balanced (scripts/net-route.py summary, saved state only)
    property string routeLine: ""
    Process { id: routeProc; command: ["python3", Quickshell.env("HOME") + "/.config/Halcyon/scripts/net-route.py", "summary"]; stdout: StdioCollector { onStreamFinished: root.routeLine = String(text).trim() } }
    Process { id: btProc; command: [root.hx, "bt"]; stdout: StdioCollector { onStreamFinished: { try { root.bt = JSON.parse(text); root.btLoaded = true } catch (e) {} } } }
    Process {
        id: batProc
        command: ["bash", Quickshell.shellPath("scripts/bt-battery.sh")]
        stdout: StdioCollector { onStreamFinished: { var n = parseInt(text); root.btBattery = (isNaN(n) || n < 0 || n > 100) ? -1 : n } }
    }
    // if a read never answers (no hx, no adapter) the popup stops saying "Checking" and shows what it has
    Timer { interval: 8000; running: root.open && (!root.wifiLoaded || !root.btLoaded); onTriggered: { root.wifiLoaded = true; root.btLoaded = true } }
    Timer { id: wifiAgain; interval: 3500; onTriggered: if (root.open && root.kind === "wifi") wifiProc.running = true }
    Timer { interval: 6000; repeat: true; running: root.open && root.kind === "wifi"; onTriggered: { wifiProc.running = true; if (!routeProc.running) routeProc.running = true } }
    Timer { interval: 2500; repeat: true; running: root.open && root.kind === "bt"; onTriggered: btProc.running = true }
    Timer { id: soon; property string what: ""; interval: 1200; onTriggered: { if (what === "wifi") wifiProc.running = true; else if (what === "bt") btProc.running = true } }
    function later(what, ms) { soon.what = what; soon.interval = ms; soon.restart() }

    // Wi-Fi connecting: scripts/wifi-connect.sh prints "<level>|<seconds>|<text>" for each step
    property var wifiLog: []
    property string wifiLogSsid: ""
    readonly property bool wifiWorking: wifiConn.running
    function connectWifi(ssid, pw) {
        if (wifiConn.running) return
        wifiLog = []; wifiLogSsid = ssid
        wifiHideT.stop()
        wifiConn.command = ["bash", Quickshell.shellPath("scripts/wifi-connect.sh"), ssid].concat(pw ? [pw] : [])
        wifiConn.running = true
    }
    Process {
        id: wifiConn
        stdout: SplitParser {
            onRead: d => {
                var i = d.indexOf("|"), j = d.indexOf("|", i + 1)
                if (i < 0 || j < 0) return
                var l = root.wifiLog.slice()
                l.push({ lvl: d.substring(0, i), secs: d.substring(i + 1, j), text: d.substring(j + 1) })
                root.wifiLog = l
            }
        }
        onExited: code => { root.later("wifi", 600); if (code === 0) wifiHideT.restart() }
    }
    Timer { id: wifiHideT; interval: 9000; onTriggered: root.wifiLog = [] }

    readonly property var wifiItems: {
        var out = [], n = wifi.nets || []
        for (var i = 0; i < n.length; i++) {
            var s = n[i].signal
            var g = s > 75 ? 0xF0928 : (s > 50 ? 0xF0925 : (s > 25 ? 0xF0922 : 0xF091F))
            out.push({ title: n[i].ssid, glyph: String.fromCodePoint(g), active: n[i].active,
                       sub: n[i].active ? "Connected" : (n[i].saved ? "Saved" : (n[i].secure ? "Secured" : "Open")) + " · " + s + "%" })
        }
        return out
    }
    readonly property var btItems: {
        var out = [], d = bt.devs || []
        var glyphs = { "audio": 0xF02CB, "input-keyboard": 0xF0313, "input-mouse": 0xF037D, "phone": 0xF011C, "input-gaming": 0xF0297 }
        var batShown = false
        for (var i = 0; i < d.length; i++) {
            var it = d[i]
            var ic = String(it.icon || ""), g = 0xF00AF
            for (var key in glyphs) if (ic.indexOf(key) === 0) g = glyphs[key]
            var sub = it.connected ? "Connected" + ((!batShown && root.btBattery >= 0) ? "  \u00b7  " + root.btBattery + "%" : "") : (it.paired ? "Paired" : "Ready to pair")
            if (it.connected) batShown = true
            out.push({ title: it.name, sub: sub, glyph: String.fromCodePoint(g), active: it.connected, devIndex: i })
        }
        return out
    }

    function pickWifi(i) {
        var n = root.wifi.nets[i]
        if (!n || n.active || root.wifiWorking) return
        if (n.secure && !n.saved) { root.askFor = n.ssid; return }
        root.connectWifi(n.ssid, "")
    }
    function pickBt(i) {
        var it = root.btItems[i]
        if (!it || it.section) return
        var d = root.bt.devs[it.devIndex !== undefined ? it.devIndex : i]
        if (!d) return
        Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/bt-set.sh"), d.connected ? "disconnect" : "connect", d.mac, d.name])
        root.later("bt", 2500)
    }

    readonly property var modes: [
        { id: "power-saver", label: "Battery saver", hint: "Quiet and cool, the longest battery life", glyph: 0xF0079 },
        { id: "balanced",    label: "Balanced",      hint: "The everyday mode",                         glyph: 0xF0A8F },
        { id: "performance", label: "Performance",   hint: "Full speed, uses more power",               glyph: 0xF04C5 },
        { id: "auto",        label: "Auto",          hint: "Halcyon picks one for you",                 glyph: 0xF0450 }
    ]
    readonly property string curMode: autoPower ? "auto" : profile

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-statuspop"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (root.open && root.askFor !== "") ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            // hovered only: the window takes the pointer on the card alone, so the screen behind stays usable; pinned (clicked) or asking for a
            // password: the whole screen, so a click outside closes it
            mask: Region { item: (root.pinned || root.askFor !== "") ? catcher : slot }

            Item {
                id: catcher
                anchors.fill: parent
                focus: root.open

                // where the sheet hangs: centred on the icon, kept inside the bar, and snapped to the bar's end when it is nearly there
                readonly property real fillet: root.grow ? root.bar.r : 16       // the same curve as the bar's end
                readonly property real sheetX: {
                    if (!root.grow) return 0
                    var lo = root.bar.x, hi = root.bar.x + root.bar.w - card.width, snap = root.bar.r + fillet
                    var x = Math.max(lo, Math.min(hi, root.along - card.width / 2))
                    if (hi - x < snap) return hi
                    return x - lo < snap ? lo : x
                }
                readonly property bool flushL: root.grow && sheetX <= root.bar.x + 0.5
                readonly property bool flushR: root.grow && sheetX + card.width >= root.bar.x + root.bar.w - 0.5
                Keys.onEscapePressed: root.hide()
                MouseArea { anchors.fill: parent; onClicked: root.hide() }

                // The card is revealed downward from the bar's edge (top bars): a slot as wide as the card whose height grows, clipping the
                // card, which sits a little above it so its top corners are hidden: a flat top joined to the bar and soft corners at the bottom.
                // where the sheet meets an end of the bar, a small wedge squares that rounded corner so the edge runs straight down
                Repeater {
                    model: root.grow ? 2 : 0
                    Shape {
                        required property int index
                        readonly property real r: root.bar ? root.bar.r : 0
                        x: root.bar ? (index === 0 ? root.bar.x : root.bar.x + root.bar.w - r) : 0
                        y: root.bar ? root.bar.y + root.bar.h - r : 0
                        width: r; height: r
                        visible: index === 0 ? catcher.flushL : catcher.flushR
                        opacity: slot.t > 0.02 ? 1 : 0
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: root.bar ? root.bar.c : "transparent"
                            strokeColor: "transparent"
                            // the wedge reaches 5 % into the bar's curve, so the two fills overlap and no hairline shows between them
                            PathSvg { path: {
                                var q = r * 0.95, d = r - q
                                return index === 0
                                    ? "M 0 0 L 0 " + r + " L " + r + " " + r + " L " + r + " " + q + " A " + q + " " + q + " 0 0 1 " + d + " 0 Z"
                                    : "M " + r + " 0 L " + r + " " + r + " L 0 " + r + " L 0 " + q + " A " + q + " " + q + " 0 0 0 " + (r - d) + " 0 Z"
                            } }
                        }
                    }
                }

                // the sheet under the bar: one stretchy outline (Rubber.js), not a box
                Shape {
                    anchors.fill: parent
                    visible: root.grow
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: root.bar ? root.bar.c : "transparent"
                        strokeColor: "transparent"
                        PathSvg { path: root.grow ? Rubber.path(catcher.sheetX, root.bar.y + root.bar.h - 0.5, card.width, slot.height, slot.t,
                                                               root.bar.r, catcher.flushL, catcher.flushR) : "" }
                    }
                }

                Item {
                    id: slot
                    readonly property bool attached: root.side === "top"
                    HoverHandler { onHoveredChanged: { root.onSheet = hovered; if (hovered) root.hold(); else root.leave() } }       // stay open on the sheet; close a moment after leaving it
                    property bool shown: false          // false for the first frame, so the first opening animates too
                    Component.onCompleted: Qt.callLater(function () { slot.shown = true })
                    property real t: root.open && shown ? 1 : 0
                    Behavior on t { NumberAnimation { duration: root.open ? root.pal.dSlow * 1.25 : root.pal.dClose * 1.3; easing.type: root.open ? Easing.OutBack : Easing.InOutCubic; easing.overshoot: 1.2 } }
                    property real fullH: card.height             // eases when the list fills in
                    Behavior on fullH { enabled: slot.shown; NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    width: card.width
                    height: root.grow ? fullH * Math.max(0, t) : (attached ? card.height * t : card.height)
                    clip: attached
                    x: root.grow ? catcher.sheetX : card.slotX
                    y: root.grow ? root.bar.y + root.bar.h - 0.5 : card.slotY
                Glass {
                    id: card
                    readonly property real gap: slot.attached ? 0 : 8
                    pal: root.pal                       // the same pane as the utilities box (Panel.qml): same glass, hairline, corners, shadow
                    readonly property bool compact: root.kind === "battery"      // the battery card is small: one number, one bar, four mode tiles
                    readonly property real pad: root.grow ? Math.max(14, Math.round(root.bar.r * 1.4)) : (compact ? 14 : 22)
                    // as wide as the longest name needs (117 = the row's icon, gaps and tick)
                    FontMetrics { id: fm; font.family: root.pal.uiFont; font.pixelSize: 14; font.weight: Font.Medium }
                    readonly property real textW: {
                        var list = root.kind === "wifi" ? root.wifiItems : root.btItems, w = 0
                        for (var i = 0; i < list.length; i++) w = Math.max(w, fm.advanceWidth(String(list[i].title || "")))
                        return Math.ceil(w)
                    }
                    readonly property real wanted: root.kind === "cal" ? 660 : root.kind === "perf" ? 720 : compact ? 300 * root.sizeK : Math.max(320 * root.sizeK, Math.min(480 * root.sizeK, textW + 117 + 2 * pad))
                    width: root.grow ? Math.min(wanted, root.bar.w) : wanted
                    Behavior on width { enabled: slot.shown; NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    // attached: a small gap under the bar (the bar itself is the top padding)
                    readonly property real topPad: root.grow ? Math.round(pad * 0.4) : pad
                    height: root.kind === "cal" ? 356 : root.kind === "perf" ? 316 : body.implicitHeight + topPad + pad
                    radius: compact ? 22 : 26
                    opacityBody: Math.min(0.97, root.pal.glassBar + 0.26)       // the bar's own fill, so card and bar read as one
                    jellyOn: false                      // the card has its own Jelly below, pinned to the side it opens from
                    // beside the bar, level with the icon, always inside the screen
                    readonly property real slotX: {
                        if (root.side === "left") return root.edge + gap
                        if (root.side === "right") return catcher.width - root.edge - width - gap
                        return Math.max(gap, Math.min(catcher.width - width - gap, root.along - width / 2))
                    }
                    readonly property real slotY: {
                        if (root.side === "top") return root.edge + gap
                        if (root.side === "bottom") return catcher.height - root.edge - height - gap
                        return Math.max(gap, Math.min(catcher.height - height - gap, root.along - height / 2))
                    }
                    // grows out of the bar: the side it opens from sets where it scales from
                    transform: GrowFrom {
                        pal: root.pal; shown: root.open || slot.attached
                        ox: root.side === "left" ? 0 : root.side === "right" ? width : root.along - x
                        oy: root.side === "top" ? 0 : root.side === "bottom" ? height : root.along - y
                    }
                    flat: root.grow                     // Grow draws the surface itself (the sheet above), the card is only the content
                    shadow: !root.grow
                    y: root.grow ? (Math.min(1, slot.t) - 1) * 40 : (slot.attached ? -radius : 0)     // the content rides the weight
                    opacity: root.grow ? Math.max(0, (slot.t - 0.35) / 0.65) : (slot.attached ? Math.min(1, slot.t * 1.8) : (root.open ? 1 : 0))
                    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    MouseArea { anchors.fill: parent }          // clicks inside the card do not reach the catcher
                    // squash and stretch while it grows out of the bar (Jelly.qml), pinned to the side it opens from
                    Jelly { target: card; pal: root.pal; on: !root.grow; originX: root.side === "left" ? 0 : root.side === "right" ? 1 : 0.5; originY: root.side === "top" ? 0 : root.side === "bottom" ? 1 : 0.5 }

                    // ---- the calendar (a click on the clock)
                    Loader {
                        anchors.fill: parent
                        active: root.kind === "cal"
                        sourceComponent: CalPage {
                            pal: root.pal
                            cal: root.cal
                            onOpenFull: { root.hide(); root.cal.show() }
                        }
                    }

                    // ---- the performance page (a click on CPU / RAM / temperature)
                    Loader {
                        anchors.centerIn: parent
                        active: root.kind === "perf"
                        sourceComponent: PerfTab {
                            width: 704; height: 300
                            pal: root.pal; stats: root.stats; net: root.net; gpu: root.gpu; specs: root.specs; disks: root.disks
                            profile: root.profile; profileLabel: root.profileLabel; autoPower: root.autoPower; autoNote: root.autoNote
                            sysmode: root.stats.sysmode || ""
                            active: root.open
                        }
                    }

                    ColumnLayout {
                        id: body
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: card.pad; topMargin: card.topPad }
                        spacing: 18

                        // ---- Wi-Fi and Bluetooth lists (CleanMenu.qml)
                        CleanMenu {
                            plain: true
                            visible: root.kind === "wifi"
                            Layout.fillWidth: true
                            pal: root.pal
                            title: "Wi-Fi"
                            hasPower: true
                            loading: !root.wifiLoaded
                            powered: root.wifiLoaded ? root.wifi.on === true : (root.net && root.net.wifi === "on")
                            scanning: root.wifi.scanning === true
                            items: root.wifiItems
                            maxHeight: 300
                            emptyText: "No networks in range"
                            askFor: root.askFor
                            log: root.wifiLog
                            logBusy: root.wifiWorking
                            logTitle: root.wifiLogSsid
                            onLogDismissed: root.wifiLog = []
                            onPowerToggled: { root.toggleWifi(); root.later("wifi", 1500) }
                            onPicked: i => root.pickWifi(i)
                            onPasswordSubmitted: pw => { if (root.wifiWorking) return; root.connectWifi(root.askFor, pw); root.askFor = "" }
                            onAskCancelled: root.askFor = ""
                        }
                        // what Smart routing decided: one quiet line, only while it is balancing
                        Text {
                            visible: root.kind === "wifi" && root.routeLine !== ""
                            Layout.fillWidth: true; Layout.topMargin: -6; Layout.leftMargin: 4
                            renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                            text: String.fromCodePoint(0xF04E1) + "  " + root.routeLine
                            color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12
                        }
                        CleanMenu {
                            plain: true
                            visible: root.kind === "bt"
                            Layout.fillWidth: true
                            pal: root.pal
                            title: "Bluetooth"
                            hasPower: true
                            loading: !root.btLoaded
                            powered: root.btLoaded ? root.bt.on === true : (root.net && root.net.bt === "on")
                            scanning: root.bt.scanning === true
                            items: root.btItems
                            maxHeight: 300
                            emptyText: root.bt.scanning ? "Searching for devices..." : (root.bt.on ? "No devices found" : "Bluetooth is off")
                            onPowerToggled: { root.toggleBt(); root.later("bt", 1500) }
                            onPicked: i => root.pickBt(i)
                        }

                        // ---- battery: the charge, one thin bar, and the four power modes as a 2 x 2 grid of small tiles (the card stays small)
                        ColumnLayout {
                            id: barBat
                            visible: root.kind === "battery"
                            Layout.fillWidth: true
                            spacing: 10
                            readonly property real pct: Math.max(0, Math.min(100, Number(root.stats.bat || 0)))
                            readonly property bool low: pct <= 20 && !root.stats.charging && !root.stats.ac
                            readonly property string est: String(root.stats.batEst || "")
                            property string hoverMode: ""
                            readonly property var shownMode: {
                                var id = hoverMode !== "" ? hoverMode : root.curMode
                                for (var i = 0; i < root.modes.length; i++) if (root.modes[i].id === id) return root.modes[i]
                                return root.modes[1]
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Text { font.features: ({ "zero": 1 }); renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                    text: Math.round(barBat.pct) + "%"
                                    color: barBat.low ? root.pal.bad : root.pal.text
                                    font.family: root.pal.uiFont; font.pixelSize: 30; font.weight: Font.Medium }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 0
                                    Text { Layout.fillWidth: true; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                        text: root.stats.charging ? "Charging" : (root.stats.ac ? "Plugged in" : "On battery")
                                        color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 13; font.weight: Font.Medium }
                                    Text { Layout.fillWidth: true; visible: barBat.est !== "" && !root.stats.ac; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                        text: barBat.est
                                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 6; radius: 3
                                color: root.pal.fill
                                Rectangle {
                                    height: parent.height; radius: 3
                                    width: Math.max(parent.height, parent.width * barBat.pct / 100)
                                    color: barBat.low ? root.pal.bad : root.pal.accent
                                    Behavior on width { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                spacing: 2
                                Repeater {
                                    model: root.modes
                                    delegate: Rectangle {
                                        id: mrow
                                        required property var modelData
                                        readonly property bool cur: root.curMode === modelData.id
                                        Layout.fillWidth: true
                                        implicitHeight: 50
                                        radius: 16
                                        color: cur ? Qt.alpha(root.pal.accent, 0.14) : (mma.containsMouse ? root.pal.fill : "transparent")
                                        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                                            spacing: 12
                                            Text { renderType: Text.QtRendering; text: String.fromCodePoint(mrow.modelData.glyph)
                                                color: mrow.cur ? root.pal.accent : root.pal.muted; font.family: root.pal.font; font.pixelSize: 18 }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text { Layout.fillWidth: true; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                                    text: mrow.modelData.label; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 13; font.weight: mrow.cur ? Font.DemiBold : Font.Medium }
                                                Text { Layout.fillWidth: true; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                                    text: mrow.modelData.hint; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
                                            }
                                            Rectangle { visible: mrow.cur; width: 8; height: 8; radius: 4; color: root.pal.accent }
                                        }
                                        MouseArea {
                                            PressTint { pal: root.pal; area: parent; hover: false; radius: parent.parent.radius }
                                            id: mma
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { if (mrow.modelData.id === "auto") root.setAuto(); else root.setProfile(mrow.modelData.id) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                }
            }
        }
    }
}
