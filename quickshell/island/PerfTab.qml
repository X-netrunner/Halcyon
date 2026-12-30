import QtQuick
import QtQuick.Shapes

// The Performance tab (the rail's dashboard and the island / notch page): ONE look, made to be calm and to have room.
//   left   the processor as one big, thin ring with its load in the middle, the temperature and cores under it, and the last minute as a
//          soft line
//   right  four quiet lines, each a name, a value and one thin bar: memory, graphics, storage, network
//   foot   the battery (the same small horizontal drawing as the bar's) and the power mode / sysmode
// Nothing flashes: every value is eased, a part only turns warm when it is really hot, and opening the tab just fades the lines in one after
// the other. Cost: it samples once a second ONLY while the tab is on screen (`active`). It only reads: the four signals are never emitted.
Item {
    id: perfTab
    property var pal
    property var stats: ({})
    property var net: ({})
    property var gpu: ({ gpu: 0, state: "none" })
    property var specs: ({})
    property var disks: ({ disks: [] })
    property string profile: "balanced"
    property string profileLabel: "Balanced"
    property bool autoPower: false
    property string autoNote: ""
    property string sysmode: ""
    property bool active: false              // the tab is on screen
    signal toggleWifi()
    signal toggleBt()
    signal setProfile(string p)
    signal setAuto()

    implicitWidth: 704
    implicitHeight: 300

    // ------------------------------------------------------------ what it says
    readonly property real cpuLoad: Math.max(0, Math.min(1, Number(stats.cpu || 0) / 100))
    readonly property real memLoad: Math.max(0, Math.min(1, Number(stats.mem || 0) / 100))
    readonly property bool hasGpu: gpu && gpu.state !== "none"
    readonly property bool gpuOn: gpu && gpu.state === "on"
    readonly property real gpuLoad: gpuOn ? Math.max(0, Math.min(1, Number(gpu.gpu || 0) / 100)) : 0
    readonly property real temp: Number(stats.temp || 0)
    readonly property var disk0: (disks && disks.disks && disks.disks.length > 0) ? disks.disks[0] : null
    readonly property real stoLoad: disk0 ? Math.max(0, Math.min(1, disk0.used / Math.max(1, disk0.size))) : 0
    readonly property real netBytes: Number(stats.down || 0) + Number(stats.up || 0)
    // 1 KB/s is a hint of a bar, 1 MB/s about half of it, 10 MB/s the full bar
    readonly property real netLoad: Math.max(0, Math.min(1, Math.log(1 + netBytes / 1024) / Math.LN10 / 4))
    readonly property bool hasBat: !!(stats && (stats.hasBat || stats.bat > 0 || (stats.batEst && stats.batEst !== "")))
    readonly property real batLevel: Math.max(0, Math.min(100, Number(stats.bat || 0)))
    readonly property bool charging: stats.charging === true

    function rate(b) {
        b = b || 0
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MB/s"
        if (b >= 1024) return Math.round(b / 1024) + " KB/s"
        return Math.round(b) + " B/s"
    }
    function bytes(b) {
        var g = b / 1e9
        return g >= 1000 ? (g / 1000).toFixed(1) + "T" : Math.round(g) + "G"
    }
    // a part is its own colour until it is nearly full, then it warms towards red
    function heat(frac) {
        var k = Math.max(0, Math.min(1, (frac - 0.85) / 0.15))
        return k <= 0 ? pal.accent : Qt.tint(pal.accent, Qt.alpha(pal.bad, k))
    }

    // eased copies: what is drawn
    property real sCpu: cpuLoad
    Behavior on sCpu { enabled: perfTab.active; NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

    // the tab fades in once per opening: 0 .. 1
    property real reveal: 1
    NumberAnimation { id: revealAnim; target: perfTab; property: "reveal"; from: 0; to: 1; duration: Math.max(1, Math.round(900 * (perfTab.pal ? perfTab.pal.motion : 1))); easing.type: Easing.OutCubic }
    onActiveChanged: if (active) { reveal = 0; revealAnim.restart() }
    function part(i) { return Math.max(0, Math.min(1, (reveal - i * 0.09) / 0.55)) }

    // ------------------------------------------------------------ the last minute
    readonly property int samples: 60
    property var hist: []
    Timer {
        interval: 1000
        repeat: true
        running: perfTab.active && perfTab.visible
        triggeredOnStart: true
        onTriggered: { var a = perfTab.hist.slice(); a.push(perfTab.cpuLoad); if (a.length > perfTab.samples) a.shift(); perfTab.hist = a }
    }

    // ------------------------------------------------------------ left: the processor
    Item {
        id: left
        x: 0; y: 0
        width: 288; height: perfTab.height
        opacity: perfTab.part(0)

        Item {
            id: ringBox
            x: Math.round((parent.width - width) / 2); y: 6
            width: 168; height: 168

            Shape {
                anchors.fill: parent
                antialiasing: true
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: perfTab.pal.wash2
                    strokeWidth: 7
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 84; centerY: 84; radiusX: 80; radiusY: 80; startAngle: -90; sweepAngle: 359.9 }
                }
                ShapePath {
                    strokeColor: perfTab.heat(perfTab.sCpu)
                    strokeWidth: 7
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 84; centerY: 84; radiusX: 80; radiusY: 80; startAngle: -90; sweepAngle: Math.max(0.5, 359.9 * perfTab.sCpu) }
                }
            }
            Item {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -8
                width: pctNum.width + pctSign.width + 2
                height: pctNum.height
                Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: pctNum
                    text: Math.round(perfTab.sCpu * 100)
                    color: perfTab.pal.text
                    font.family: perfTab.pal.uiFont
                    font.pixelSize: 46
                    font.weight: Font.Medium
                }
                Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: pctSign
                    x: pctNum.width + 2; y: 11
                    text: "%"
                    color: perfTab.pal.muted
                    font.family: perfTab.pal.uiFont
                    font.pixelSize: 18
                }
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 24 }
                text: "Processor"
                color: perfTab.pal.muted
                font.family: perfTab.pal.uiFont
                font.pixelSize: perfTab.pal.tBody
            }
        }
        Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            anchors { horizontalCenter: parent.horizontalCenter; top: ringBox.bottom; topMargin: 8 }
            text: (perfTab.temp > 0 ? Math.round(perfTab.temp) + " °C" : "") + (perfTab.specs.cores ? (perfTab.temp > 0 ? "  ·  " : "") + perfTab.specs.cores + " cores" : "")
            color: perfTab.pal.muted
            font.family: perfTab.pal.uiFont
            font.pixelSize: perfTab.pal.tCap
        }

        // the last minute: a soft line with a faint fill under it
        Item {
            id: trail
            x: 24; y: 218
            width: parent.width - 48; height: 52
            readonly property var pts: {
                var h = perfTab.hist, n = h.length, out = []
                if (n < 2) return [Qt.point(0, height), Qt.point(width, height)]
                var step = width / (perfTab.samples - 1)
                var x0 = width - (n - 1) * step
                for (var i = 0; i < n; i++) {
                    // three points averaged: a calm line, not a jagged one
                    var a = h[Math.max(0, i - 1)], b = h[i], c = h[Math.min(n - 1, i + 1)]
                    out.push(Qt.point(x0 + i * step, height - 4 - ((a + b * 2 + c) / 4) * (height - 8)))
                }
                return out
            }
            readonly property var area: {
                var p = pts.slice()
                p.push(Qt.point(p[p.length - 1].x, height)); p.push(Qt.point(p[0].x, height))
                return p
            }
            Shape {
                anchors.fill: parent
                antialiasing: true
                ShapePath {
                    strokeColor: "transparent"; strokeWidth: 0
                    fillColor: Qt.alpha(perfTab.pal.accent, 0.10)
                    PathPolyline { path: trail.area }
                }
                ShapePath {
                    strokeColor: Qt.alpha(perfTab.pal.accent, 0.75)
                    strokeWidth: 1.6
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    PathPolyline { path: trail.pts }
                }
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                x: 0; y: -18
                text: "Last minute"
                color: perfTab.pal.mutedHi
                font.family: perfTab.pal.uiFont
                font.pixelSize: perfTab.pal.tCap
            }
        }
    }

    // one hairline between the two sides
    Rectangle {
        x: 312; y: 6
        width: 1; height: perfTab.height - 12
        color: perfTab.pal.fill
    }

    // ------------------------------------------------------------ right: four quiet lines
    Column {
        id: lines
        x: 344; y: 4
        width: perfTab.width - x
        spacing: 14

        PerfMeter {
            width: parent.width; pal: perfTab.pal; shown: perfTab.part(1)
            label: "Memory"
            value: (perfTab.stats.memGb || "0.0") + "G" + ((perfTab.specs.ram && perfTab.specs.ram.total) ? " of " + perfTab.specs.ram.total : "")
            frac: perfTab.memLoad
            tint: perfTab.heat(perfTab.memLoad)
        }
        PerfMeter {
            width: parent.width; pal: perfTab.pal; shown: perfTab.part(2)
            label: "Graphics"
            value: !perfTab.hasGpu ? "Not available" : (perfTab.gpuOn ? Math.round(perfTab.gpuLoad * 100) + "%" : "Idle")
            frac: perfTab.gpuLoad
            tint: perfTab.heat(perfTab.gpuLoad)
            dim: !perfTab.hasGpu
        }
        PerfMeter {
            width: parent.width; pal: perfTab.pal; shown: perfTab.part(3)
            label: perfTab.disk0 ? "Storage  ·  " + perfTab.disk0.mount : "Storage"
            value: perfTab.disk0 ? perfTab.bytes(perfTab.disk0.used) + " of " + perfTab.bytes(perfTab.disk0.size) : "—"
            frac: perfTab.stoLoad
            tint: perfTab.heat(perfTab.stoLoad)
            dim: !perfTab.disk0
        }
        PerfMeter {
            width: parent.width; pal: perfTab.pal; shown: perfTab.part(4)
            label: "Network"
            value: "↓ " + perfTab.rate(perfTab.stats.down) + "   ↑ " + perfTab.rate(perfTab.stats.up)
            frac: perfTab.netLoad
            tint: perfTab.pal.accent2
        }
    }

    // ------------------------------------------------------------ foot: the battery and the power mode
    Rectangle {
        x: 344; y: 246
        width: perfTab.width - x; height: 1
        color: perfTab.pal.fill
        opacity: perfTab.part(5)
    }
    Item {
        id: foot
        x: 344; y: 258
        width: perfTab.width - x; height: 28
        opacity: perfTab.part(5)

        Row {
            visible: perfTab.hasBat
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            BatteryIcon {
                anchors.verticalCenter: parent.verticalCenter
                size: 15
                level: perfTab.batLevel
                charging: perfTab.charging
                tint: perfTab.pal.accent
                fillColor: perfTab.charging ? perfTab.pal.good : (perfTab.batLevel <= 20 ? perfTab.pal.bad : perfTab.pal.accent)
                boltColor: perfTab.pal.text
            }
            Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(perfTab.batLevel) + "%" + (perfTab.charging ? "  ·  charging" : (perfTab.stats.batEst ? "  ·  " + perfTab.stats.batEst : ""))
                color: perfTab.pal.text
                font.family: perfTab.pal.uiFont
                font.pixelSize: perfTab.pal.tBody
            }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Rectangle {
                visible: perfTab.sysmode !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: perfTab.pal.modeColor[perfTab.sysmode] || perfTab.pal.muted
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                anchors.verticalCenter: parent.verticalCenter
                text: perfTab.profileLabel + (perfTab.autoPower ? "  ·  auto" : "") + (perfTab.sysmode !== "" ? "  ·  " + perfTab.sysmode : "")
                color: perfTab.pal.muted
                font.family: perfTab.pal.uiFont
                font.pixelSize: perfTab.pal.tBody
            }
        }
    }
}
