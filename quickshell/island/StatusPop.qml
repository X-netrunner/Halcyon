import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// A click on the Wi-Fi, Bluetooth or battery icon of ANY bar (island, notch, custom, rail) opens this small card next to the icon:
//   Wi-Fi       the networks in range: click one to join it (a password field asks when it needs one), On / Off, rescan
//   Bluetooth   paired and nearby devices: click one to connect / disconnect, On / Off, rescan
//   Battery     the charge, and the power mode: Battery saver / Balanced / Performance / Auto
// The three chips at the top switch between them, so the combined status icon (one round icon for all three) works too.
// Where the card appears follows the bar's edge: under a top bar, over a bottom bar, to the right of a left rail, to the left of a right one,
// always level with the icon that was clicked. The lists are the ones the utilities box uses (`hx wifi`, `hx bt`, scripts/wifi-connect.sh, scripts/bt-set.sh).
// Nothing runs while the card is closed (LazyLoader: no window, no process, no timer).
Scope {
    id: root
    property var pal
    property var net: ({})
    property var stats: ({})
    property string profile: "balanced"
    property bool autoPower: false
    property string look: "bar"            // bar (the top bar's fill, spacious and clean) | utility (the same glass as the utilities box) | constellation (night sky, stars, a gauge; Settings > Bar style > Wi-Fi / battery menu)
    readonly property bool cons: look === "constellation"
    readonly property bool clean: look === "bar"       // the bar's own look: the notch bar's fill, roomy rows, one sliding tab pill (CleanMenu.qml)
    property bool open: false
    property bool linger: false
    property string kind: "wifi"            // wifi | bt | battery
    property string side: "top"             // the bar's edge: top | bottom | left | right
    property real along: 0                  // where the icon is along that edge (x on a top / bottom bar, y on a left / right one), in screen px
    property real edge: 0                   // the bar's inner edge, in screen px (y of a top bar's bottom, x of a left rail's right side ...)

    signal toggleWifi()
    signal toggleBt()
    signal setProfile(string p)
    signal setAuto()
    signal stylePicked(string style)       // the style chip in the tab row: utility | constellation

    function show(k, s, a, e) {
        var same = open && kind === k
        if (same) { hide(); return }
        kind = k; side = s || "top"; along = a || 0; edge = e || 0
        wifiLoaded = false; btLoaded = false
        open = true
        refresh()
    }
    function hide() { open = false }
    function refresh() {
        if (kind === "wifi") { wifiProc.running = true; wifiAgain.restart() }
        else if (kind === "bt") { btProc.running = true; Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/bt-set.sh"), "scan"]) }
        else batProc.running = true
    }
    function pick(k) { if (kind === k) return; kind = k; askFor = ""; wifiLoaded = false; btLoaded = false; refresh() }
    onOpenChanged: {
        if (open) { linger = true; lingerT.stop() }
        else { linger = false; wifiLog = []; askFor = "" }
    }
    Timer { id: lingerT; interval: 300; onTriggered: root.linger = false }

    // ---- data
    property var wifi: ({ on: false, nets: [] })
    property var bt: ({ on: false, devs: [] })
    property bool wifiLoaded: false         // false from the moment the popup opens until the first answer of `hx wifi` / `hx bt`
    property bool btLoaded: false
    property int btBattery: -1
    property string askFor: ""
    readonly property string hx: Quickshell.env("HOME") + "/.config/Halcyon/bin/hx"
    Process { id: wifiProc; command: [root.hx, "wifi"]; stdout: StdioCollector { onStreamFinished: { try { root.wifi = JSON.parse(text); root.wifiLoaded = true } catch (e) {} } } }
    Process { id: btProc; command: [root.hx, "bt"]; stdout: StdioCollector { onStreamFinished: { try { root.bt = JSON.parse(text); root.btLoaded = true } catch (e) {} } } }
    Process {
        id: batProc
        command: ["bash", Quickshell.shellPath("scripts/bt-battery.sh")]
        stdout: StdioCollector { onStreamFinished: { var n = parseInt(text); root.btBattery = (isNaN(n) || n < 0 || n > 100) ? -1 : n } }
    }
    // if a read never answers (no hx, no adapter) the popup stops saying "Checking" and shows what it has
    Timer { interval: 8000; running: root.open && (!root.wifiLoaded || !root.btLoaded); onTriggered: { root.wifiLoaded = true; root.btLoaded = true } }
    Timer { id: wifiAgain; interval: 3500; onTriggered: if (root.open && root.kind === "wifi") wifiProc.running = true }
    Timer { interval: 6000; repeat: true; running: root.open && root.kind === "wifi"; onTriggered: wifiProc.running = true }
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
        var hasPaired = false, hasFound = false
        for (var k = 0; k < d.length; k++) { if (d[k].paired) hasPaired = true; else hasFound = true }
        var h1 = false, h2 = false, batShown = false
        for (var i = 0; i < d.length; i++) {
            var it = d[i]
            if (hasFound && it.paired && !h1) { out.push({ section: "Paired" }); h1 = true }
            else if (hasPaired && !it.paired && !h2) { out.push({ section: "Available Nearby" }); h2 = true }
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
            mask: Region { item: catcher }

            Item {
                id: catcher
                anchors.fill: parent
                focus: root.open
                Keys.onEscapePressed: root.hide()
                MouseArea { anchors.fill: parent; onClicked: root.hide() }

                Glass {
                    id: card
                    readonly property real gap: 8
                    pal: root.pal                       // the same pane as the utilities box (Panel.qml): same glass, hairline, corners, shadow
                    width: root.clean ? 360 : 320
                    height: body.implicitHeight + (root.clean ? 44 : 24)
                    radius: root.clean ? 26 : root.pal.rXl
                    opacityBody: root.clean ? Math.min(0.97, root.pal.glassBar + 0.26) : root.pal.glassSolid - 0.06       // the bar's own fill, so card and bar read as one
                    jellyOn: false                      // the card has its own Jelly below, pinned to the side it opens from
                    tint: root.cons ? Qt.rgba(0.04, 0.06, 0.17, 0.62) : "transparent"       // Constellation: a deep night-blue laid over the glass
                    // beside the bar, level with the icon, always inside the screen
                    x: {
                        if (root.side === "left") return root.edge + gap
                        if (root.side === "right") return catcher.width - root.edge - width - gap
                        return Math.max(gap, Math.min(catcher.width - width - gap, root.along - width / 2))
                    }
                    y: {
                        if (root.side === "top") return root.edge + gap
                        if (root.side === "bottom") return catcher.height - root.edge - height - gap
                        return Math.max(gap, Math.min(catcher.height - height - gap, root.along - height / 2))
                    }
                    // grows out of the bar: the side it opens from sets where it scales from
                    transformOrigin: root.side === "top" ? Item.Top : root.side === "bottom" ? Item.Bottom : root.side === "left" ? Item.Left : Item.Right
                    opacity: root.open ? 1 : 0
                    scale: root.open ? 1 : 0.94
                    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Behavior on scale { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                    MouseArea { anchors.fill: parent }          // clicks inside the card do not reach the catcher
                    // squash and stretch while it grows out of the bar (Jelly.qml), pinned to the side it opens from
                    Jelly { target: card; pal: root.pal; originX: root.side === "left" ? 0 : root.side === "right" ? 1 : 0.5; originY: root.side === "top" ? 0 : root.side === "bottom" ? 1 : 0.5 }

                    // Constellation: a few faint stars, kept away from the round corners
                    Item {
                        anchors.fill: parent
                        visible: root.cons
                        clip: true
                        Repeater {
                            model: [[0.09, 0.22, 2.2, 0.55], [0.92, 0.13, 1.8, 0.45], [0.95, 0.52, 2.4, 0.5], [0.06, 0.78, 1.8, 0.4], [0.84, 0.92, 2.0, 0.5], [0.45, 0.975, 1.6, 0.35], [0.6, 0.035, 1.6, 0.35], [0.24, 0.9, 1.4, 0.3]]
                            delegate: Rectangle {
                                required property var modelData
                                x: modelData[0] * card.width; y: modelData[1] * card.height
                                width: modelData[2]; height: width; radius: width / 2
                                color: Qt.alpha(root.pal.text, modelData[3])
                            }
                        }
                    }

                    ColumnLayout {
                        id: body
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.clean ? 22 : 12 }
                        spacing: root.clean ? 18 : 10

                        // the bar look: one pill, the chosen tab slides under a soft highlight
                        Rectangle {
                            id: seg
                            visible: root.clean
                            Layout.fillWidth: true
                            implicitHeight: 44
                            radius: 22
                            color: root.pal.fill
                            readonly property var tabs: {
                                var t = [{ k: "wifi", g: 0xF05A9, l: "Wi-Fi" }, { k: "bt", g: 0xF00AF, l: "Bluetooth" }]
                                if (root.stats.hasBat === true) t.push({ k: "battery", g: 0xF0079, l: "Battery" })
                                return t
                            }
                            readonly property int idx: { for (var i = 0; i < tabs.length; i++) if (tabs[i].k === root.kind) return i; return 0 }
                            readonly property real cell: (width - 8) / tabs.length
                            Rectangle {
                                y: 4; height: seg.height - 8; radius: height / 2
                                width: seg.cell; x: 4 + seg.idx * seg.cell
                                color: root.pal.chosenFill
                                Behavior on x { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                            }
                            Repeater {
                                model: seg.tabs
                                delegate: Item {
                                    id: tb
                                    required property var modelData
                                    required property int index
                                    readonly property bool cur: root.kind === modelData.k
                                    x: 4 + index * seg.cell; y: 4; width: seg.cell; height: seg.height - 8
                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 7
                                        Text { anchors.verticalCenter: parent.verticalCenter; renderType: Text.QtRendering; text: String.fromCodePoint(tb.modelData.g); font.family: root.pal.font; font.pixelSize: 15
                                            color: tb.cur ? root.pal.chosenText : root.pal.muted }
                                        Text { anchors.verticalCenter: parent.verticalCenter; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; text: tb.modelData.l; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                                            font.weight: tb.cur ? Font.Medium : Font.Normal
                                            color: tb.cur ? root.pal.chosenText : root.pal.muted }
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.pick(tb.modelData.k) }
                                }
                            }
                        }

                        RowLayout {
                            visible: !root.clean
                            Layout.fillWidth: true
                            spacing: 6
                            Chip { Layout.fillWidth: true; pal: root.pal; implicitHeight: 30; padX: 8; glyph: String.fromCodePoint(0xF05A9); label: "Wi-Fi"; on: root.kind === "wifi"; onClicked: root.pick("wifi") }
                            Chip { Layout.fillWidth: true; pal: root.pal; implicitHeight: 30; padX: 8; glyph: String.fromCodePoint(0xF00AF); label: "Bluetooth"; on: root.kind === "bt"; onClicked: root.pick("bt") }
                            Chip { Layout.fillWidth: true; pal: root.pal; implicitHeight: 30; padX: 8; glyph: String.fromCodePoint(0xF0079); label: "Battery"; visible: root.stats.hasBat === true; on: root.kind === "battery"; onClicked: root.pick("battery") }
                            Chip { pal: root.pal; implicitHeight: 30; padX: 8; glyph: String.fromCodePoint(0xF03D8); label: root.cons ? "Utility" : "Night"; on: false; onClicked: root.stylePicked(root.cons ? "utility" : "constellation") }     // one click switches the look of this menu (the same setting as in Settings)
                        }

                        DeviceMenu {
                            id: wifiMenu
                            visible: root.kind === "wifi" && !root.clean
                            Layout.fillWidth: true
                            pal: root.pal
                            title: "Wi-Fi"
                            hasPower: true
                            loading: !root.wifiLoaded
                            powered: root.wifiLoaded ? root.wifi.on === true : (root.net && root.net.wifi === "on")
                            scanning: root.wifi.scanning === true
                            items: root.wifiItems
                            maxHeight: 260
                            emptyText: "No networks in range"
                            footer: "Network settings"
                            askFor: root.askFor
                            log: root.wifiLog
                            logBusy: root.wifiWorking
                            logTitle: root.wifiLogSsid
                            onLogDismissed: root.wifiLog = []
                            onPowerToggled: { root.toggleWifi(); root.later("wifi", 1500) }
                            onRescanClicked: wifiProc.running = true
                            onFooterClicked: { Quickshell.execDetached(["nm-connection-editor"]); root.hide() }
                            onPicked: i => {
                                var n = root.wifi.nets[i]
                                if (!n || n.active || root.wifiWorking) return
                                if (n.secure && !n.saved) { root.askFor = n.ssid; return }
                                root.connectWifi(n.ssid, "")
                            }
                            onPasswordSubmitted: pw => { if (root.wifiWorking) return; root.connectWifi(root.askFor, pw); root.askFor = "" }
                            onAskCancelled: root.askFor = ""
                        }

                        DeviceMenu {
                            visible: root.kind === "bt" && !root.clean
                            Layout.fillWidth: true
                            pal: root.pal
                            title: "Bluetooth"
                            hasPower: true
                            loading: !root.btLoaded
                            powered: root.btLoaded ? root.bt.on === true : (root.net && root.net.bt === "on")
                            scanning: root.bt.scanning === true
                            items: root.btItems
                            maxHeight: 260
                            emptyText: root.bt.scanning ? "Searching for devices..." : (root.bt.on ? "No devices found" : "Bluetooth is off")
                            footer: "Bluetooth settings"
                            onPowerToggled: { root.toggleBt(); root.later("bt", 1500) }
                            onRescanClicked: { Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/bt-set.sh"), "scan"]); btProc.running = true; root.later("bt", 1500) }
                            onFooterClicked: { Quickshell.execDetached(["blueman-manager"]); root.hide() }
                            onPicked: i => {
                                var it = root.btItems[i]
                                if (!it || it.section) return
                                var d = root.bt.devs[it.devIndex !== undefined ? it.devIndex : i]
                                if (!d) return
                                Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/bt-set.sh"), d.connected ? "disconnect" : "connect", d.mac, d.name])
                                root.later("bt", 2500)
                            }
                        }

                        // ---- the bar look: Wi-Fi and Bluetooth lists (CleanMenu.qml), the same data and actions as the two menus above
                        CleanMenu {
                            visible: root.clean && root.kind === "wifi"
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
                            footer: "Network settings"
                            askFor: root.askFor
                            log: root.wifiLog
                            logBusy: root.wifiWorking
                            logTitle: root.wifiLogSsid
                            onLogDismissed: root.wifiLog = []
                            onPowerToggled: { root.toggleWifi(); root.later("wifi", 1500) }
                            onRescanClicked: wifiProc.running = true
                            onFooterClicked: { Quickshell.execDetached(["nm-connection-editor"]); root.hide() }
                            onPicked: i => root.pickWifi(i)
                            onPasswordSubmitted: pw => { if (root.wifiWorking) return; root.connectWifi(root.askFor, pw); root.askFor = "" }
                            onAskCancelled: root.askFor = ""
                        }
                        CleanMenu {
                            visible: root.clean && root.kind === "bt"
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
                            footer: "Bluetooth settings"
                            onPowerToggled: { root.toggleBt(); root.later("bt", 1500) }
                            onRescanClicked: { Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/bt-set.sh"), "scan"]); btProc.running = true; root.later("bt", 1500) }
                            onFooterClicked: { Quickshell.execDetached(["blueman-manager"]); root.hide() }
                            onPicked: i => root.pickBt(i)
                        }

                        // ---- the bar look, battery: the charge, one thin bar, and the four power modes as roomy rows
                        ColumnLayout {
                            id: barBat
                            visible: root.kind === "battery" && root.clean
                            Layout.fillWidth: true
                            spacing: 16
                            readonly property real pct: Math.max(0, Math.min(100, Number(root.stats.bat || 0)))
                            readonly property bool low: pct <= 20 && !root.stats.charging && !root.stats.ac
                            readonly property string est: String(root.stats.batEst || "")
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                        text: Math.round(barBat.pct) + "%"
                                        color: barBat.low ? root.pal.bad : root.pal.text
                                        font.family: root.pal.uiFont; font.pixelSize: 40; font.weight: Font.Medium }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 1
                                        Text { Layout.fillWidth: true; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                            text: root.stats.charging ? "Charging" : (root.stats.ac ? "Plugged in" : "On battery")
                                            color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium }
                                        Text { Layout.fillWidth: true; visible: barBat.est !== "" && !root.stats.ac; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                            text: barBat.est
                                            color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 8; radius: 4
                                    color: root.pal.fill
                                    Rectangle {
                                        height: parent.height; radius: 4
                                        width: Math.max(parent.height, parent.width * barBat.pct / 100)
                                        color: barBat.low ? root.pal.bad : root.pal.accent
                                        Behavior on width { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
                                    Layout.leftMargin: 6; Layout.bottomMargin: 2
                                    text: "Power mode"; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12; font.letterSpacing: 0.2 }
                                Repeater {
                                    model: root.modes
                                    delegate: Rectangle {
                                        id: mrow
                                        required property var modelData
                                        readonly property bool cur: root.curMode === modelData.id
                                        Layout.fillWidth: true
                                        implicitHeight: 60
                                        radius: 18
                                        color: cur ? Qt.alpha(root.pal.accent, 0.12) : (mma.containsMouse ? root.pal.fill : "transparent")
                                        Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curveFx } }
                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 11; rightMargin: 18 }
                                            spacing: 14
                                            Rectangle {
                                                implicitWidth: 38; implicitHeight: 38; radius: 19
                                                color: mrow.cur ? Qt.alpha(root.pal.accent, 0.22) : root.pal.fill
                                                Text { anchors.centerIn: parent; renderType: Text.QtRendering; text: String.fromCodePoint(mrow.modelData.glyph)
                                                    color: mrow.cur ? root.pal.accent : root.pal.muted; font.family: root.pal.font; font.pixelSize: 17 }
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text { Layout.fillWidth: true; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                                    text: mrow.modelData.label; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: 14; font.weight: mrow.cur ? Font.Medium : Font.Normal }
                                                Text { Layout.fillWidth: true; renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; elide: Text.ElideRight
                                                    text: mrow.modelData.hint; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: 12 }
                                            }
                                            Text { visible: mrow.cur; renderType: Text.QtRendering; text: String.fromCodePoint(0xF012C); color: root.pal.accent; font.family: root.pal.font; font.pixelSize: 16 }
                                        }
                                        MouseArea {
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

                        // ---- battery: the charge and the power mode (Utility look: a charge line and four rows)
                        ColumnLayout {
                            visible: root.kind === "battery" && !root.cons && !root.clean
                            Layout.fillWidth: true
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    text: Math.round(Number(root.stats.bat || 0)) + "%"
                                    color: (root.stats.bat || 0) <= 20 && !root.stats.charging ? root.pal.bad : root.pal.text
                                    font.family: root.pal.uiFont; font.pixelSize: 22; font.weight: Font.Medium
                                }
                                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                                    Layout.fillWidth: true
                                    text: root.stats.charging ? "Charging" : (root.stats.ac ? "Plugged in" : "On battery")
                                    color: root.pal.muted
                                    font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody
                                    elide: Text.ElideRight
                                }
                            }
                            Repeater {
                                model: root.modes
                                delegate: Rectangle {
                                    id: row
                                    required property var modelData
                                    readonly property bool cur: root.curMode === modelData.id
                                    Layout.fillWidth: true
                                    implicitHeight: 48
                                    radius: root.pal.rMd
                                    color: cur ? root.pal.chosenFill : (ma.containsMouse ? root.pal.fillHover : root.pal.fill)
                                    Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                        spacing: 10
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(row.modelData.glyph); color: row.cur ? root.pal.accent : root.pal.muted; font.family: root.pal.font; font.pixelSize: 18 }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: row.modelData.label; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; font.weight: Font.Medium; elide: Text.ElideRight }
                                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: row.modelData.hint; color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap; elide: Text.ElideRight }
                                        }
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: row.cur; text: "●"; color: root.pal.accent; font.pixelSize: 11 }
                                    }
                                    MouseArea {
                                        id: ma
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { if (row.modelData.id === "auto") root.setAuto(); else root.setProfile(row.modelData.id) }
                                    }
                                }
                            }
                        }
                        // ---- battery, Constellation look: a half-ring gauge for the charge, the four power modes as stars joined by one curved line
                        ColumnLayout {
                            id: consBat
                            visible: root.kind === "battery" && root.cons
                            Layout.fillWidth: true
                            spacing: 4
                            readonly property real pct: Math.max(0, Math.min(100, Number(root.stats.bat || 0)))
                            readonly property bool low: pct <= 20 && !root.stats.charging && !root.stats.ac
                            readonly property color gauge: low ? root.pal.bad : root.pal.accent
                            readonly property string est: String(root.stats.batEst || "")
                            readonly property var curDef: { for (var i = 0; i < root.modes.length; i++) if (root.modes[i].id === root.curMode) return root.modes[i]; return root.modes[0] }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 128
                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {          // the track
                                        strokeColor: Qt.alpha(root.pal.text, 0.12); strokeWidth: 9; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                        PathAngleArc { centerX: consBat.width / 2; centerY: 112; radiusX: 94; radiusY: 94; startAngle: 180; sweepAngle: 180 }
                                    }
                                    ShapePath {          // the charge
                                        strokeColor: consBat.gauge; strokeWidth: 9; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                        PathAngleArc { centerX: consBat.width / 2; centerY: 112; radiusX: 94; radiusY: 94; startAngle: 180; sweepAngle: Math.max(0.5, 180 * consBat.pct / 100) }
                                    }
                                }
                                ColumnLayout {
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
                                    spacing: 0
                                    Text { Layout.alignment: Qt.AlignHCenter; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                                        text: Math.round(consBat.pct) + "%"; color: consBat.low ? root.pal.bad : root.pal.text
                                        font.family: root.pal.uiFont; font.pixelSize: 34; font.weight: Font.Medium }
                                    Text { Layout.alignment: Qt.AlignHCenter; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                                        text: (root.stats.charging ? "Charging" : (root.stats.ac ? "Plugged in" : "On battery")) + (consBat.est !== "" && !root.stats.ac ? "  \u00b7  " + consBat.est : "")
                                        color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                                }
                            }

                            // the modes: one star each, joined by a single soft curve; the chosen star is big and lit
                            Item {
                                id: sky
                                Layout.fillWidth: true
                                implicitHeight: 86
                                readonly property var ys: [34, 16, 30, 14]
                                function px(i) { return width * (i + 0.5) / 4 }
                                // one soft curve through the four stars (a quadratic start, then smooth continuations)
                                function curve() {
                                    var mx = (px(0) + px(1)) / 2, my = (ys[0] + ys[1]) / 2 - 16
                                    return "M " + px(0) + " " + ys[0] + " Q " + mx + " " + my + " " + px(1) + " " + ys[1] + " T " + px(2) + " " + ys[2] + " T " + px(3) + " " + ys[3]
                                }
                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeColor: Qt.alpha(root.pal.text, 0.28); strokeWidth: 1.5; fillColor: "transparent"
                                        PathSvg { path: sky.curve() }
                                    }
                                }
                                Repeater {
                                    model: root.modes
                                    delegate: Item {
                                        id: star
                                        required property var modelData
                                        required property int index
                                        readonly property bool cur: root.curMode === modelData.id
                                        width: sky.width / 4; height: sky.height
                                        x: index * width
                                        Rectangle {          // the glow of the chosen one
                                            visible: star.cur
                                            width: 34; height: 34; radius: 17
                                            x: star.width / 2 - 17; y: sky.ys[star.index] - 17
                                            color: Qt.alpha(consBat.gauge, 0.18)
                                        }
                                        Rectangle {
                                            width: star.cur ? 14 : 9; height: width; radius: width / 2
                                            x: star.width / 2 - width / 2; y: sky.ys[star.index] - height / 2
                                            color: star.cur ? consBat.gauge : Qt.alpha(root.pal.text, ma2.containsMouse ? 0.8 : 0.5)
                                            Behavior on width { NumberAnimation { duration: root.pal.dFast } }
                                        }
                                        Text { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 52 }
                                            font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                                            text: ({ "power-saver": "Saver", "balanced": "Balanced", "performance": "Perf", "auto": "Auto" })[star.modelData.id]
                                            color: star.cur ? root.pal.text : root.pal.muted
                                            font.family: root.pal.uiFont; font.pixelSize: 12; font.weight: star.cur ? Font.Medium : Font.Normal }
                                        MouseArea {          // a full-height column: easy to hit
                                            id: ma2
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { if (star.modelData.id === "auto") root.setAuto(); else root.setProfile(star.modelData.id) }
                                        }
                                    }
                                }
                            }
                            Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
                                text: consBat.curDef.hint; color: root.pal.muted; elide: Text.ElideRight
                                font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                        }
                    }
                }
            }
        }
    }
}
