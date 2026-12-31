import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Bar style "Notch" (Settings > Bar style): a bar that hangs from the very top edge of the screen.
// Its top corners flare outwards into the screen edge (inverted corners), its bottom corners are rounded.
//   left: workspaces (the focused one is a long pill, the others small dots)   middle: time   right: Wi-Fi + Bluetooth + battery,
//   either as three separate icons or as one round icon (StatusRing.qml, Settings > Bar style > Combined status icon)
// What is shown is chosen in Settings > Bar style (opt.notch*). The "island" style (the floating pill) is untouched:
// shell.qml only loads this file while opt.barStyle === "notch".
//
// The performance / media pages and the launcher are still drawn by the island in shell.qml; in this style they drop down
// just below this bar (the bar stays where it is).
PanelWindow {
    id: win

    // ---- fed by shell.qml
    property var pal
    property var stats: ({})
    property var net: ({})
    property var cava: []
    property bool playing: false
    property string activeSpecial: ""
    property bool caffeine: false
    property string focusText: ""        // Focus mode running: the time left ("" = no session)
    property bool focusPaused: false
    property int bgCount: 0
    property int versionsBehind: 0          // components behind main, from the Version Center's daily check (a dot; click opens it)
    signal versionsClicked()
    property var opt: ({})
    property string barPadding: "normal"      // low | normal | high (Settings > Bar > Bar size and padding)
    property bool autoHide: false
    property bool clickMode: false            // Settings > Edge boxes = Click: an auto-hidden bar comes back on a click on the top edge, not on a hover
    property bool clock24: false
    property bool showStats: false            // Settings > Bar > "When you hover the bar" = Live stats
    property bool pageOpen: false             // the performance / media page or the launcher is open (bar is not clickable behind it)
    property int gaps: 8                      // Hyprland's gaps (see exclusiveZone)

    signal workspaceClicked(int wsId)
    signal workspaceScrolled(int dir)         // +1 wheel up, -1 wheel down
    signal specialClicked(string name)
    signal statusClicked()
    signal statusHover(string kind, real along, real edge, bool on)   // the pointer rests on / leaves the Wi-Fi / Bluetooth / battery icon (shell.qml StatusPop opens on hover)
    signal statusPopup(string kind, real along, real edge)   // a click on the Wi-Fi / Bluetooth / battery icon: the pop-up under it (shell.qml StatusPop)
    signal pageDrop(int dir)                  // drag the bar down (+1) / up (-1): the utilities box and notifications (Settings > Bar style)
    signal clockToggled(string what)          // right click on the time = 12 / 24 hour, middle click = seconds (shell.qml flips the setting)
    signal bgClicked()
    signal pageStep(int dir)                  // wheel / drag on the bar: -1 = media, +1 = performance (shell.qml go())
    signal hoverEdited(bool on)               // the pointer is on the bar / left it (shell.qml opens perf / media after a moment)

    // ---- what is shown (all remembered in settings.json under "opt")
    readonly property bool showWs: opt.notchWs !== false
    readonly property int wsMin: Math.max(1, Math.min(10, Number(opt.notchWsMin || 5)))     // workspaces always shown (1..N)
    readonly property bool showSpecials: opt.notchSpecials !== false
    readonly property bool showViz: opt.notchViz !== false
    readonly property bool showTime: opt.notchTime !== false
    readonly property bool showDate: opt.notchDate === true
    // accent: "theme" (default) = the island's own wallpaper accent; "vivid" pushes it towards a clearer, saturated colour;
    // "accent2" = the second wallpaper colour
    readonly property color ac: {
        var m = opt.notchAccent || "theme"
        if (m === "theme") return pal.accent
        if (m === "accent2") return pal.accent2
        var c = pal.accent
        return Qt.hsla(pal.hueOf(c, 0.5), Math.min(1, Math.max(0.6, c.hslSaturation * 1.7)), pal.light ? 0.40 : 0.58, 1)
    }
    readonly property bool showSeconds: opt.clockSeconds === true
    readonly property bool showWifi: opt.notchWifi !== false
    readonly property bool combo: opt.notchCombo !== false               // Wi-Fi + Bluetooth + battery as one round icon
    // Bluetooth: off | connected (only while a device is connected) | on (whenever Bluetooth is on)
    readonly property string btMode: opt.notchBtMode || "connected"
    readonly property bool btShown: net.bt === "on" && (btMode === "on" || (btMode === "connected" && (net.btdev || "") !== ""))
    readonly property string wifiLook: opt.notchWifiStyle || "bars"      // bars | symbol | dots
    readonly property bool spacious: opt.notchSpacing === "spacious"    // Spacious: roomier gaps everywhere, clock always dead centre
    readonly property bool centerClock: true         // the clock is always dead centre of the screen (empty space on the shorter side)
    readonly property int midGap: Math.round(barH * (spacious ? 0.7 : 0.3))      // gap between music bar, time, date, stats
    readonly property int groupGap: Math.round(barH * (spacious ? 1.1 : 0.3))              // space between workspaces, clock and status icons
    readonly property bool showBat: opt.notchBat !== false
    readonly property bool showBatPct: opt.notchBatPct === true
    readonly property bool showCaffeine: opt.notchCaffeine !== false
    // Where the special workspace icons (scratch, music, ...) sit. Auto (default): with the clock centred, the side that does not
    // make the bar wider (so an icon uses free room to the right of the clock instead of growing the left side); otherwise left.
    readonly property string specSide: opt.notchSpecialsSide || "auto"      // auto | left | right
    readonly property int itemGap: Math.max(4, Math.round(barH * (spacious ? 0.28 : 0.17)))     // space between capsules / icons on the left
    readonly property int rightGap: Math.round(barH * (spacious ? 0.5 : 0.3))                  // space between icons on the right
    readonly property int specCount: {
        if (!showSpecials) return 0
        var n = 0
        for (var i = 0; i < specials.length; i++)
            if (activeSpecial === specials[i].name || hasSpecial(specials[i].name)) n++
        return n
    }
    readonly property real specW: specCount > 0 ? specCount * (icoH + 4) + (specCount - 1) * itemGap : 0
    // width of the workspace capsules without animation (one current + the others), so the choice below never flips while they grow
    readonly property real wsEst: (showWs && wsCount > 0) ? (wsCount * offW + (curW - offW) + (wsCount - 1) * itemGap) : 0
    readonly property bool specOnRight: {
        if (specCount === 0) return false
        if (specSide === "left") return false
        if (specSide === "right") return true
        if (!centerClock) return false
        var L = wsEst, R = rightMain.width
        var Lw = L + (L > 0 ? itemGap : 0) + specW
        var Rw = R + (R > 0 ? rightGap : 0) + specW
        return Math.max(L, Rw) < Math.max(Lw, R)        // strictly narrower on the right, otherwise stay on the left
    }
    signal clockClicked()                 // a left click on the time while Settings > Calendar > Clock click is on
    readonly property bool calClock: opt.calOn !== false && opt.calClock !== false
    readonly property bool dropOn: false     // the "drag the bar down" mode (everything inside the bar) was removed: the corner utilities box, the notification centre and the calendar each keep their own activation
    readonly property bool showBg: opt.bgWhere !== "corner"

    // ---- size (Bar size and padding)
    readonly property var sizeSet: ({ low: { h: 26, gap: 3 }, normal: { h: 32, gap: 8 }, high: { h: 40, gap: 12 } })[barPadding] || ({ h: 32, gap: 8 })
    readonly property int barH: sizeSet.h
    readonly property real earR: Math.round(barH * 0.42)       // radius of the flare into the screen edge
    readonly property real cornR: Math.round(barH * 0.42)      // radius of the bottom corners
    readonly property int padX: Math.round(barH * (spacious ? 0.95 : 0.62))        // space between the edge of the bar and its content
    readonly property int textPx: Math.round(barH * 0.44)               // the time
    // workspace capsules: the current one is as tall as the time, the others 15 % smaller. Wi-Fi / battery / Bluetooth use that smaller size.
    readonly property int curH: Math.round(textPx * 1.3)
    readonly property int curW: Math.round(curH * 0.55)
    readonly property int offH: Math.round(curH * 0.85)
    readonly property int offW: Math.round(curW * 0.8)
    readonly property int icoH: offH
    readonly property int iconPx: icoH
    readonly property int comboSize: Math.round(barH * 0.78)           // diameter of the combined status icon

    readonly property real bodyWidth: notch.bw        // the straight part of the bar (shell.qml grows the pages out of it)
    readonly property bool shown: !autoHide || peek || hov.hovered
    property bool peek: false
    Timer { id: peekT; interval: 700; onTriggered: win.peek = false }
    // click mode: if the pointer never reaches the bar after the click, let it go again
    Timer { id: graceT; interval: 2500; onTriggered: if (!hov.hovered) win.peek = false }

    property int frameT: 0                   // the border around the screen (ScreenFrame.qml): the bar hangs from its inner edge
    anchors { top: true; left: true; right: true }
    exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore
    implicitHeight: frameT + barH + 34                       // room for the soft shadow under the bar
    // windows start below the bar; Hyprland adds its outer gap on top of this zone, so that is taken off again
    exclusiveZone: frameT + (autoHide ? 0 : Math.max(0, barH + sizeSet.gap - gaps * 2))
    color: "transparent"

    WlrLayershell.namespace: "island-notch"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // while a page / the launcher is open the drop-down belongs to the island: keep this window out of the way of the mouse
    mask: Region { regions: [ Region { item: strip }, Region { item: win.pageOpen ? null : notch } ] }

    // thin hot strip along the top edge that brings back an auto-hidden bar:
    //   Edge boxes = Hover: touching it is enough     Edge boxes = Click: nothing happens until you click it
    Item {
        id: strip
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: 420
        height: 5
        HoverHandler {
            enabled: !win.clickMode
            onHoveredChanged: { if (hovered) { peekT.stop(); win.peek = true } else peekT.restart() }
        }
        TapHandler {
            enabled: win.clickMode
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: { peekT.stop(); win.peek = true; graceT.restart() }
        }
    }

    // a click on the Wi-Fi ("wifi"), Bluetooth ("bt") or battery ("battery") icon: the pop-up drops from the bar, under that icon.
    // (The window is as wide as the screen, so the icon's x is the screen's x.)
    function popFor(kind, item) {
        if (dropOn) { pageDrop(1); return }
        var c = item.mapToItem(null, item.width / 2, item.height / 2)
        statusPopup(kind, c.x, notch.y + notch.height)
    }
    // the pointer on / off one of those icons: the card opens (only that one thing) and closes again when the pointer goes elsewhere
    function hoverFor(kind, item, on) {
        if (dropOn) return
        var c = item.mapToItem(null, item.width / 2, item.height / 2)
        statusHover(kind, c.x, notch.y + notch.height, on)
    }

    // ------------------------------------------------------------------ the bar
    Item {
        id: notch

        // width of the three groups: the left and right one get the same width so the clock sits exactly in the middle
        // The bar is only as wide as what it shows: groups that are empty take no room and no gap, so nothing hangs in the air.
        // (Settings > Bar style > "Keep the clock centred" gives both sides the same width instead.)
        readonly property real sideW: Math.max(leftGroup.width, rightGroup.width)
        readonly property int parts: (leftGroup.width > 0 ? 1 : 0) + ((midGroup.width > 0 || dateRow.width > 0) ? 1 : 0) + (rightGroup.width > 0 ? 1 : 0)
        readonly property real flowW: leftGroup.width + midGroup.width + (dateRow.width > 0 ? dateRow.width + (midGroup.width > 0 ? win.midGap : 0) : 0) + rightGroup.width + Math.max(0, parts - 1) * win.groupGap
        // centred clock: the time itself is dead centre, the music bar floats halfway between the workspaces and the time,
        // the date floats halfway between the time and the right-hand icons
        readonly property real timeHalf: win.showTime ? timeText.width / 2 : 0
        // the ":" (not the middle of "05:57 PM") sits on the screen's centre line: the clock is pushed right by this much
        TextMetrics { id: tmHH; font: timeText.font; text: notch.timeStr.substring(0, 2) }
        TextMetrics { id: tmColon; font: timeText.font; text: ":" }
        // (Settings > Clock: "Centre the" picks colon or whole text; "Nudge the clock" adds pixels, negative = left)
        readonly property real colonShift: win.showTime ? (win.opt.clockAlign === "text" ? 0 : Math.max(0, Math.round(timeText.width / 2 - (tmHH.advanceWidth + tmColon.advanceWidth / 2)))) + Number(win.opt.clockNudge || 0) : 0
        readonly property real vizExt: vizSp.width > 0 ? vizSp.width + win.midGap : 0
        readonly property real dateExt: dateRow.width > 0 ? dateRow.width + win.midGap : 0
        readonly property real midHalf: win.showTime ? Math.max(timeHalf - colonShift + vizExt, timeHalf + colonShift + dateExt)
                                                     : Math.max(dateRow.width / 2 + vizExt, dateRow.width / 2)
        readonly property real bodyW: win.centerClock ? (sideW * 2 + midHalf * 2 + win.groupGap * 2 + win.padX * 2) : (flowW + win.padX * 2)
        width: bodyW + win.earR * 2
        height: win.barH
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.shown ? win.frameT : -(win.barH + 30)
        Behavior on y { NumberAnimation { duration: win.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
        opacity: win.pageOpen ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

        SystemClock { id: clock; precision: win.showSeconds ? SystemClock.Seconds : SystemClock.Minutes }
        readonly property string timeStr: Qt.formatDateTime(clock.date, (win.clock24 ? "HH:mm" : "hh:mm") + (win.showSeconds ? ":ss" : "") + (win.clock24 ? "" : " AP"))
        readonly property string dateStr: Qt.formatDateTime(clock.date, "ddd") + "  " + Qt.formatDateTime(clock.date, "d MMM")

        readonly property real r: win.earR
        readonly property real cr: win.cornR
        readonly property real bw: width - 2 * r          // the straight part between the two flares
        readonly property real bh: height

        HoverHandler {
            id: hov
            onHoveredChanged: {
                win.hoverEdited(hovered)
                if (hovered) { peekT.stop() } else peekT.restart()
            }
        }

        // soft halo under the bar: hollow, so the glass is not darkened from behind (rules.lua blurs only what is more opaque)
        Item {
            id: haloBody
            x: notch.r
            width: notch.bw
            y: -60
            height: notch.bh + 60
            visible: win.shown
            HaloShadow {
                tint: pal.accent
                anchors.fill: parent
                radius: notch.cr
                spread: 20
                peak: 0.10
            }
        }

        // ---- the outline: flare, straight side, rounded corner, bottom, rounded corner, straight side, flare
        // with the border around the screen the bar, the border and the boxes are all the one colour (Pal.frameCol)
        readonly property color fillCol: win.frameT > 0 ? win.pal.frameCol : Qt.alpha(win.pal.bg, Math.min(0.97, win.pal.glassBar + 0.26))
        Shape {
            id: body
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: notch.fillCol
                strokeColor: "transparent"
                strokeWidth: 0
                startX: 0; startY: 0
                PathArc { x: notch.r; y: notch.r; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                PathLine { x: notch.r; y: notch.bh - notch.cr }
                PathArc { x: notch.r + notch.cr; y: notch.bh; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                PathLine { x: notch.r + notch.bw - notch.cr; y: notch.bh }
                PathArc { x: notch.r + notch.bw; y: notch.bh - notch.cr; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                PathLine { x: notch.r + notch.bw; y: notch.r }
                PathArc { x: notch.width; y: 0; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                PathLine { x: 0; y: 0 }
            }
            // faint top sheen, like the other glass surfaces
            ShapePath {
                strokeColor: "transparent"
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: 0; x2: 0; y2: notch.bh
                    GradientStop { position: 0.0; color: (win.pal.frameOn ? win.pal.wash0 : win.pal.wash1) }
                    GradientStop { position: 0.55; color: win.pal.fill }
                }
                startX: 0; startY: 0
                PathArc { x: notch.r; y: notch.r; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                PathLine { x: notch.r; y: notch.bh - notch.cr }
                PathArc { x: notch.r + notch.cr; y: notch.bh; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                PathLine { x: notch.r + notch.bw - notch.cr; y: notch.bh }
                PathArc { x: notch.r + notch.bw; y: notch.bh - notch.cr; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                PathLine { x: notch.r + notch.bw; y: notch.r }
                PathArc { x: notch.width; y: 0; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                PathLine { x: 0; y: 0 }
            }
            // hairline: the same outline, open at the top (nothing is drawn along the screen edge)
            ShapePath {
                fillColor: "transparent"
                strokeColor: win.pal.frameOn ? "transparent" : win.pal.line
                strokeWidth: 1
                startX: 0; startY: 0
                PathArc { x: notch.r; y: notch.r; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                PathLine { x: notch.r; y: notch.bh - notch.cr }
                PathArc { x: notch.r + notch.cr; y: notch.bh; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                PathLine { x: notch.r + notch.bw - notch.cr; y: notch.bh }
                PathArc { x: notch.r + notch.bw; y: notch.bh - notch.cr; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                PathLine { x: notch.r + notch.bw; y: notch.r }
                PathArc { x: notch.width; y: 0; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
            }
        }

        // a few drifting stars behind the widgets (Settings > Look > Moving stars)
        BarStars {
            pal: win.pal
            active: !win.pageOpen
            visible: win.shown && win.opt.starsBar !== false
            x: notch.r + notch.cr
            y: 3
            width: Math.max(0, notch.bw - notch.cr * 2)
            height: notch.bh - 6
        }

        // scroll on the bar: up / down ANYWHERE on it (over the clock, the icons, the gaps ...) walks through the workspaces; a sideways
        // two-finger swipe changes the page (media / performance)
        property real wheelAcc: 0
        property real wsAcc: 0
        Timer { id: wheelCool; interval: 450 }
        Timer { id: wheelReset; interval: 300; onTriggered: { notch.wheelAcc = 0; notch.wsAcc = 0 } }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => {
                var ax = Math.abs(e.angleDelta.x), ay = Math.abs(e.angleDelta.y)
                if (ax === 0 && ay === 0) return
                if (ay >= ax) {
                    // a mouse notch is 120; a touchpad sends many small steps, so they are added up before one workspace step
                    notch.wsAcc += e.angleDelta.y
                    wheelReset.restart()
                    if (Math.abs(notch.wsAcc) < 100) return
                    win.workspaceScrolled(notch.wsAcc > 0 ? 1 : -1)
                    notch.wsAcc = 0
                    return
                }
                if (wheelCool.running) return
                notch.wheelAcc += e.angleDelta.x
                wheelReset.restart()
                if (Math.abs(notch.wheelAcc) < 90) return
                win.pageStep(notch.wheelAcc > 0 ? -1 : 1)
                notch.wheelAcc = 0
                wheelCool.start()
            }
        }
        // hold + drag sideways: left = performance, right = media (like the island)
        property real dragX: 0
        property real dragY: 0
        DragHandler {
            id: dragH
            target: null
            xAxis.enabled: true
            yAxis.enabled: win.dropOn
            onTranslationChanged: if (active) { notch.dragX = translation.x; notch.dragY = translation.y }
            onActiveChanged: {
                if (active) return
                var dx = notch.dragX, dy = notch.dragY
                notch.dragX = 0; notch.dragY = 0
                if (win.dropOn && Math.abs(dy) > Math.abs(dx) && Math.abs(dy) > 40) win.pageDrop(dy > 0 ? 1 : -1)
                else if (dx < -50) win.pageStep(1)
                else if (dx > 50) win.pageStep(-1)
            }
        }

        // ------------------------------------------------------------ content
        // left: workspaces. Vertical capsules (rounded top and bottom, straight sides):
        //   current = the size of the time, vivid wallpaper colour;  with windows = 15 % smaller, faded colour;  empty = 15 % smaller, dim
        Component {
            id: specDelegate
            Item {
                    id: spItem
                    required property var modelData
                    readonly property bool lit: win.activeSpecial === modelData.name
                    visible: lit || win.hasSpecial(modelData.name)
                    width: visible ? win.icoH + 4 : 0
                    height: notch.bh
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        text: String.fromCodePoint(spItem.modelData.glyph)
                        color: spItem.lit ? win.ac : (spMa.containsMouse ? win.pal.textSoft : win.pal.textDim)
                        font.family: win.pal.font
                        font.pixelSize: win.icoH
                        transform: PressShrink { pal: win.pal; area: spMa }
                        Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    }
                    MouseArea {
                        id: spMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.specialClicked(spItem.modelData.name)
                    }
                }
        }

        Row {
            id: leftGroup
            x: notch.r + win.padX
            y: 0
            height: notch.bh
            spacing: win.itemGap

            Row {
                id: wsRow
                height: notch.bh
                spacing: win.itemGap
                visible: win.showWs && win.wsCount > 0

                Repeater {
                    model: win.showWs ? win.wsCount : 0
                    delegate: Item {
                        id: wsItem
                        required property int index
                        readonly property int wsId: index + 1
                        readonly property var ws: win.findWs(wsId)
                        readonly property bool cur: ws !== null && ws.focused
                        readonly property bool occ: ws !== null && win.wsWindows(ws) > 0
                        width: cur ? win.curW : win.offW
                        height: notch.bh
                        Behavior on width { NumberAnimation { duration: Math.round(win.pal.dSlow * 0.8); easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: wsItem.cur ? win.curH : win.offH
                            radius: width / 2
                            transform: PressShrink { pal: win.pal; area: wsMa }
                            color: wsItem.cur ? win.ac
                                 : wsItem.occ ? Qt.alpha(win.ac, wsMa.pressed ? 0.72 : (wsMa.containsMouse ? 0.55 : 0.36))
                                 : (wsMa.pressed ? win.pal.wash4 : (wsMa.containsMouse ? win.pal.wash4 : win.pal.wash3))
                            Behavior on height { NumberAnimation { duration: Math.round(win.pal.dSlow * 0.8); easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                            Behavior on color { ColorAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        }
                        MouseArea {
                            id: wsMa
                            anchors.fill: parent
                            anchors.leftMargin: -3
                            anchors.rightMargin: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.workspaceClicked(wsItem.wsId)
                        }
                    }
                }
            }

            // special workspaces on the left (see specSide)
            Row {
                id: specRowL
                height: notch.bh
                spacing: win.itemGap
                visible: !win.specOnRight && win.specCount > 0
                Repeater { model: win.showSpecials && !win.specOnRight ? win.specials : []; delegate: specDelegate }
            }
        }

        // middle: music bars, time, date, (live stats while hovering). Every child is as tall as the bar.
        Row {
            id: midGroup
            x: win.centerClock ? Math.round(notch.width / 2 - notch.timeHalf + notch.colonShift) : (notch.r + win.padX + (leftGroup.width > 0 ? leftGroup.width + win.groupGap : 0))
            y: 0
            height: notch.bh
            spacing: win.midGap

            Visualizer {
                visible: win.showViz && win.opt.viz !== "off" && win.playing && !win.centerClock
                y: Math.round((notch.bh - height) / 2)
                pal: win.pal
                values: win.cava
                active: win.showViz && win.playing && !win.centerClock
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: timeText
                visible: win.showTime
                height: notch.bh
                verticalAlignment: Text.AlignVCenter
                font.features: ({ "zero": 1 }); text: notch.timeStr
                color: win.pal.text
                font.family: win.pal.uiFont
                font.pixelSize: win.textPx
                font.weight: Font.Medium
                scale: (timeTapL.pressed || timeTapR.pressed || timeTapM.pressed) ? 0.97 : 1
                opacity: (timeTapL.pressed || timeTapR.pressed || timeTapM.pressed) ? 0.78 : (timeHover.hovered ? 0.85 : 1)
                Behavior on scale { NumberAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                HoverHandler { id: timeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: timeTapL; acceptedButtons: Qt.LeftButton; onTapped: { if (win.calClock) win.clockClicked(); else if (win.dropOn) win.pageDrop(1); else win.statusClicked() } }
                TapHandler { id: timeTapR; acceptedButtons: Qt.RightButton; onTapped: win.clockToggled("24h") }
                TapHandler { id: timeTapM; acceptedButtons: Qt.MiddleButton; onTapped: win.clockToggled("seconds") }
            }
        }

        // date / day (+ live stats while hovering). Centred mode: floats halfway between the time and the right-hand icons;
        // otherwise it simply follows the time.
        Row {
            id: dateRow
            height: notch.bh
            spacing: 0
            y: 0
            x: {
                if (!win.centerClock) return Math.round(midGroup.x + midGroup.width + (midGroup.width > 0 ? win.midGap : 0))
                if (!win.showTime) return Math.round(notch.width / 2 - width / 2)
                var from = notch.width / 2 + notch.timeHalf + notch.colonShift, to = rightGroup.x
                return Math.round(Math.max(from + 4, from + (to - from - width) / 2))
            }

            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                visible: win.showDate
                height: notch.bh
                verticalAlignment: Text.AlignVCenter
                text: notch.dateStr
                color: win.showTime ? win.pal.muted : win.pal.text
                font.family: win.pal.uiFont
                font.pixelSize: win.showTime ? Math.max(10, win.textPx - 2) : win.textPx
                font.weight: win.showTime ? Font.Normal : Font.Medium
            }
            // live stats: slide out while the pointer is on the bar (Settings > Bar > When you hover the bar)
            Item {
                height: notch.bh
                implicitWidth: win.showStats ? statsRow.implicitWidth + win.midGap : 0     // the gap before the stats grows with them
                width: implicitWidth
                clip: true
                opacity: win.showStats ? 1 : 0
                Behavior on implicitWidth { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                Behavior on opacity { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Row {
                    id: statsRow
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: win.midGap
                    spacing: 12
                    Repeater {
                        model: [
                            { k: "CPU", v: Math.round(win.stats.cpu || 0) + "%", frac: (win.stats.cpu || 0) / 100 },
                            { k: "RAM", v: (win.stats.memGb || "0.0") + "G", frac: (win.stats.mem || 0) / 100 },
                            { k: "Temp", v: Math.round(win.stats.temp || 0) + "°", frac: (win.stats.temp || 0) / 100 }
                        ]
                        delegate: Row {
                            required property var modelData
                            spacing: 4
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: modelData.k; color: win.pal.muted; font.family: win.pal.uiFont; font.pixelSize: win.pal.tCap; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: modelData.v; color: modelData.frac > 0.9 ? win.pal.bad : (modelData.frac > 0.75 ? win.pal.warn : win.pal.text); font.family: win.pal.uiFont; font.pixelSize: win.pal.tBody; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
            }
        }

        Visualizer {
            id: vizSp
            visible: win.centerClock && win.showViz && win.opt.viz !== "off"      // always: dots while nothing plays, so the bar keeps its width
            y: Math.round((notch.bh - height) / 2)
            x: {
                var from = leftGroup.x + leftGroup.width, to = win.showTime ? notch.width / 2 - notch.timeHalf + notch.colonShift : dateRow.x
                return Math.round(Math.max(from + 4, from + (to - from - width) / 2))
            }
            pal: win.pal
            values: win.cava
            active: win.playing
        }

        // (each status icon has its own click below: Wi-Fi = the networks, Bluetooth = the devices, battery = the power mode)

        // right: background apps, caffeine, Wi-Fi, Bluetooth, battery (click = performance page).
        // All icons are rounded and smooth, as tall as an empty workspace capsule, and take the wallpaper colour.
        Row {
            id: rightGroup
            anchors.right: parent.right
            anchors.rightMargin: notch.r + win.padX
            y: 0
            height: notch.bh
            spacing: win.rightGap

            // special workspaces on the right (see specSide)
            Row {
                id: specRowR
                height: notch.bh
                spacing: win.itemGap
                visible: win.specOnRight && win.specCount > 0
                Repeater { model: win.showSpecials && win.specOnRight ? win.specials : []; delegate: specDelegate }
            }

            Row {
                id: rightMain
                height: notch.bh
                spacing: win.rightGap

            // apps alive in the background (Settings > Bar > Background apps dot: Bar)
            Item {
                visible: win.showBg && win.bgCount > 0
                width: visible ? bgRow.width : 0
                height: notch.bh
                Item {
                    id: bgRow
                    anchors.verticalCenter: parent.verticalCenter
                    width: bgIco.implicitWidth
                    height: bgIco.implicitHeight
                    transform: PressShrink { pal: win.pal; area: bgMa }
                    opacity: bgMa.containsMouse ? 0.8 : 1
                    Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: bgIco; text: String.fromCodePoint(0xF003B); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH }
                    // a dot on the icon's corner: something is running in the background (click to see what)
                    Rectangle {
                        readonly property int d: Math.max(6, Math.round(win.icoH * 0.38))
                        anchors.top: parent.top; anchors.right: parent.right
                        width: d; height: d; radius: d / 2
                        color: win.ac
                        border.width: 1.5; border.color: Qt.alpha(win.pal.bg, 0.9)
                    }
                }
                MouseArea { id: bgMa; anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -(win.frameT + (win.barH - parent.height) / 2); anchors.bottomMargin: -(win.barH - parent.height) / 2; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.bgClicked() }
            }

            // newer versions of Halcyon or its companions exist (the optional daily check in the Version Center; it never installs anything)
            Item {
                visible: win.versionsBehind > 0
                width: visible ? verIco.implicitWidth : 0
                height: notch.bh
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: verIco.implicitWidth
                    height: verIco.implicitHeight
                    transform: PressShrink { pal: win.pal; area: verMa }
                    opacity: verMa.containsMouse ? 0.8 : 1
                    Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: verIco; text: String.fromCodePoint(0xF06B0); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH }
                    Rectangle {
                        readonly property int d: Math.max(6, Math.round(win.icoH * 0.38))
                        anchors.top: parent.top; anchors.right: parent.right
                        width: d; height: d; radius: d / 2
                        color: win.ac
                        border.width: 1.5; border.color: Qt.alpha(win.pal.bg, 0.9)
                    }
                }
                MouseArea { id: verMa; anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -(win.frameT + (win.barH - parent.height) / 2); anchors.bottomMargin: -(win.barH - parent.height) / 2; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.versionsClicked() }
            }

            // Focus mode: the time left (the utilities box has the controls)
            Item {
                visible: win.focusText !== ""
                width: visible ? focusRow.implicitWidth : 0
                height: notch.bh
                opacity: win.focusPaused ? 0.55 : 1
                Row {
                    id: focusRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(0xF051B); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH; anchors.verticalCenter: parent.verticalCenter }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: win.focusText; color: win.pal.text; font.family: win.pal.uiFont; font.pixelSize: Math.max(10, win.textPx - 2); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                }
            }

            // the screen will not sleep or lock
            Item {
                visible: win.showCaffeine && win.caffeine
                width: visible ? cafText.implicitWidth : 0
                height: notch.bh
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: cafText; anchors.centerIn: parent; text: String.fromCodePoint(0xF0176); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH }
            }

            // Combined status icon: Wi-Fi in the middle, battery as a ring around it, Bluetooth devices as dots under it
            // (Settings > Bar style > Combined status icon). Off: the separate Wi-Fi / Bluetooth / battery icons below.
            Item {
                visible: win.combo && comboRing.any
                width: visible ? comboRing.width : 0
                height: notch.bh
                StatusRing {
                    id: comboRing
                    anchors.verticalCenter: parent.verticalCenter
                    pal: win.pal
                    net: win.net
                    stats: win.stats
                    tint: win.ac
                    size: win.comboSize
                    showWifi: win.showWifi
                    showBat: win.showBat
                    btMode: win.btMode
                    showPct: win.showBatPct
                    textColor: win.pal.text
                    textFont: win.pal.uiFont
                    textPx: Math.max(10, win.textPx - 2)
                    transform: PressShrink { pal: win.pal; area: comboMa }
                    opacity: comboMa.containsMouse ? 0.85 : 1
                    Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                }
                MouseArea { id: comboMa; anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -(win.frameT + (win.barH - parent.height) / 2); anchors.bottomMargin: -(win.barH - parent.height) / 2; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; onContainsMouseChanged: win.hoverFor("wifi", parent, containsMouse); onClicked: win.popFor("wifi", parent) }
            }

            // Wi-Fi: bars, the classic symbol or dots (Settings > Bar style > Wi-Fi look)
            Item {
                visible: win.showWifi && !win.combo
                width: visible ? wifiIcon.width : 0
                height: notch.bh
                WifiIcon {
                    id: wifiIcon
                    anchors.centerIn: parent
                    pal: win.pal
                    net: win.net
                    look: win.wifiLook
                    tint: win.ac
                    offTint: Qt.alpha(win.ac, 0.3)
                    size: win.icoH
                    transform: PressShrink { pal: win.pal; area: wifiMa }
                    opacity: wifiMa.containsMouse ? 0.8 : 1
                    Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                }
                MouseArea { id: wifiMa; anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -(win.frameT + (win.barH - parent.height) / 2); anchors.bottomMargin: -(win.barH - parent.height) / 2; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; onContainsMouseChanged: win.hoverFor("wifi", parent, containsMouse); onClicked: win.popFor("wifi", parent) }
            }

            // Bluetooth: see Settings > Bar style > Bluetooth (off / only when connected / whenever it is on)
            Item {
                visible: win.btShown && !win.combo
                width: visible ? btText.implicitWidth : 0
                height: notch.bh
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: btText
                    anchors.centerIn: parent
                    text: String.fromCodePoint(0xF00AF)
                    color: (win.net.btdev || "") !== "" ? win.ac : Qt.alpha(win.ac, 0.45)
                    font.family: win.pal.font
                    font.pixelSize: win.icoH
                    transform: PressShrink { pal: win.pal; area: btMa }
                    opacity: btMa.containsMouse ? 0.8 : 1
                    Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                }
                MouseArea { id: btMa; anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -(win.frameT + (win.barH - parent.height) / 2); anchors.bottomMargin: -(win.barH - parent.height) / 2; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; onContainsMouseChanged: win.hoverFor("bt", parent, containsMouse); onClicked: win.popFor("bt", parent) }
            }

            // battery: a smooth pill with a pill-shaped fill (green while charging, red when low)
            Item {
                id: bat
                visible: win.showBat && win.stats.hasBat === true && !win.combo
                readonly property int bh: Math.round(win.icoH * 0.8)
                readonly property int bw: Math.round(win.icoH * 1.75)
                width: visible ? bw + (win.showBatPct ? pctText.implicitWidth + 5 : 0) : 0
                height: notch.bh
                transform: PressShrink { pal: win.pal; area: batMa }
                opacity: batMa.containsMouse ? 0.85 : 1
                Behavior on opacity { NumberAnimation { duration: win.pal.dFast } }
                Rectangle {
                    id: batBody
                    y: Math.round((notch.bh - bat.bh) / 2)
                    width: bat.bw
                    height: bat.bh
                    radius: height / 2
                    antialiasing: true
                    color: "transparent"
                    border.width: 1.5
                    border.color: Qt.alpha(win.ac, 0.85)
                    Rectangle {
                        x: 2.5; y: 2.5
                        height: parent.height - 5
                        width: Math.max(height, (parent.width - 5) * Math.max(0, Math.min(100, win.stats.bat || 0)) / 100)
                        radius: height / 2
                        antialiasing: true
                        color: win.stats.charging ? win.pal.good : ((win.stats.bat || 0) <= 20 ? win.pal.bad : win.ac)
                        Behavior on width { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    }
                }
                Odometer {
                    id: pctText
                    pal: win.pal
                    visible: win.showBatPct
                    x: bat.bw + 5
                    anchors.verticalCenter: parent.verticalCenter
                    font.features: ({ "zero": 1 }); text: (win.stats.bat || 0) + "%"
                    color: win.pal.text
                    font.family: win.pal.uiFont
                    font.pixelSize: Math.max(10, win.textPx - 2)
                    font.weight: Font.Medium
                }
                MouseArea { id: batMa; anchors.fill: parent; anchors.margins: -4; anchors.topMargin: -(win.frameT + (win.barH - parent.height) / 2); anchors.bottomMargin: -(win.barH - parent.height) / 2; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; onContainsMouseChanged: win.hoverFor("battery", parent, containsMouse); onClicked: win.popFor("battery", parent) }
            }

            }
        }
    }

    // ------------------------------------------------------------------ data helpers (same lists as Home.qml)

    readonly property var specials: [
        { name: "special", glyph: 0xF04CE },          // SUPER+S  scratch
        { name: "music", glyph: 0xF075A },            // SUPER+M  music
        { name: "sysmon", glyph: 0xF04C5 },           // CTRL+SHIFT+ESC  performance
        { name: "communication", glyph: 0xF0361 },    // SUPER+D  discord
        { name: "todo", glyph: 0xF05E0 }              // old Todoist workspace: only shows while a window is still in it
    ]
    // workspaces 1..N are always drawn (N = Settings > Bar style > workspaces always shown, or the highest one in use)
    readonly property int wsCount: {
        var l = Hyprland.workspaces.values, m = wsMin
        for (var i = 0; i < l.length; i++) if (l[i].id > m) m = l[i].id
        return Math.min(10, m)
    }
    function findWs(id) {
        var l = Hyprland.workspaces.values
        for (var i = 0; i < l.length; i++) if (l[i].id === id) return l[i]
        return null
    }
    function wsWindows(w) {
        try { return w.toplevels.values.length } catch (e) { return 0 }
    }
    // a special workspace shows its icon only while it has a window in it (or is open right now: "lit"), so an empty one leaves no blank space
    function hasSpecial(n) {
        var l = Hyprland.workspaces.values
        for (var i = 0; i < l.length; i++) if (l[i].name === "special:" + n) return wsWindows(l[i]) > 0
        return false
    }
}
