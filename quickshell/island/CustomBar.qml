import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "BarLayout.js" as BL

// Bar style "Custom" (Settings > Bar style > Style, then Settings > Bar style > Bar builder).
// What is on the bar, where it sits and what it looks like is up to you: opt.barLayout (BarLayout.js has the list of widgets and the rules,
// the Bar builder edits it).
//   shape "notch":  hangs from the edge, flared corners at both ends, rounded corners on the free side
//   shape "island": a floating rounded pill, a little away from the edge
//   shape "rail":   the whole length of the edge, like the side bar of the Caelestia shell. With the border around the screen it is one piece
//                   with the border (the two ends flare into it); every widget can sit in its own soft capsule ("caps")
//   side: top | bottom | left | right: the edge of the screen the bar sits on. A left / right bar stacks its widgets from the top down:
//         the clock reads hours over minutes, the workspaces are a column, the stats stack ...
//   edge / gap / clear / pads: the padding the person typed in the builder (null = the automatic spacing)
//   left / right: grow from the ends      middle: always centred on the screen (both sides get the same length so it stays centred)
//   ("left" and "right" are the START and END of the bar: on a left / right bar they are its top and its bottom)
// Same inputs and signals as NotchBar.qml, so shell.qml feeds it the same way.
//
// How it is drawn: the body (the shape, the halo, the stars) is drawn once for a bar on the top edge, in `flat`, and `flat` is turned
// 180 / -90 / 90 degrees for the other edges. The widgets are NOT turned: each one is written for both directions (win.vert).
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
    property bool numLock: false         // Num Lock is on (the Num Lock widget)
    property string focusText: ""        // Focus mode running: the time left ("" = no session)
    property bool focusPaused: false
    property int bgCount: 0
    property var opt: ({})
    property string barPadding: "normal"      // low | normal | high (Settings > Bar > Bar size and padding)
    property bool autoHide: false
    property bool clickMode: false            // Settings > Edge boxes = Click: an auto-hidden bar comes back on a click on its edge, not on a hover
    property bool clock24: false
    property bool showStats: false            // Settings > Bar > "When you hover the bar" = Live stats
    property bool pageOpen: false             // the performance / media page or the launcher is open (bar is not clickable behind it)
    // the pages and the launcher grow out of the TOP edge, so only a notch / island there steps aside for them. A rail (and any bar on
    // another edge) has nothing in their way and stays.
    readonly property bool hideOnPage: pageOpen && side === "top" && !splitRail && !bareRail
    property int gaps: 8                      // Hyprland's gaps (see exclusiveZone)

    signal workspaceClicked(int wsId)
    signal workspaceScrolled(int dir)         // +1 wheel up, -1 wheel down
    signal specialClicked(string name)
    signal statusClicked()
    signal statusHover(string kind, real along, real edge, bool on)   // the pointer rests on / leaves the Wi-Fi / Bluetooth / battery icon (shell.qml StatusPop opens on hover)
    // where the bar is on screen, its corner radius and fill: the pop-up grows out of exactly this shape (StatusPop.qml, "Grow"). r = 0: no pill to grow from
    signal barGeometry(real x, real y, real w, real h, real r, color c)
    // With the screen border on, this window is inset from both sides by the border's width; the pop-up's window covers the whole screen.
    // Add this to every x that is handed to it.
    readonly property real offX: (!vert && screen) ? Math.round((screen.width - width) / 2) : 0
    property real statsAt: 0          // where the last tapped stats pill is (the performance page hangs under it)
    property real clockAt: 0          // the clock's middle on screen (the calendar hangs under it)
    function reportBar() {
        var tl = notch.mapToItem(null, 0, 0)
        var pill = side === "top" && (isl || rail) && !vert
        barGeometry(tl.x + offX, tl.y, notch.width, notch.height, pill ? Math.min(notch.cr, notch.height / 2) : 0, notch.fillCol)
    }
    signal statusPopup(string kind, real along, real edge)   // a click on the Wi-Fi / Bluetooth / battery icon: the pop-up next to it (shell.qml StatusPop)
    signal pageDrop(int dir)                  // drag the bar towards the screen's inside (+1) / back (-1): the utilities box and notifications (Settings > Bar style)
    signal clockToggled(string what)          // right click on the time = 12 / 24 hour, middle click = seconds (shell.qml flips the setting)
    signal bgClicked()
    signal bgPopup(real along, real edge)     // a click on the background-apps icon of a rail: the menu next to it (shell.qml BgPop)
    signal numLockClicked()                   // click on the Num Lock widget (shell.qml flips the key)
    signal logoClicked()                      // click on the OS/Launcher logo (shell.qml toggles launcher)
    signal powerClicked()                     // click on the Power button (shell.qml opens session menu)
    signal pageStep(int dir)                  // wheel / drag along the bar: -1 = media, +1 = performance (shell.qml go()); a rail never sends it
    signal vizGeometry(real x, real y, real w, real h, real barBottom)   // where the visualizer is (screen coordinates) and where the bar ends: the media card grows out of that spot (shell.qml)
    signal musicClicked(real cx)              // a click on the music visualizer: the media page opens / closes (shell.qml). cx = the middle of the visualizer along the screen's top edge (-1 = not on a top bar), so the page grows out of THAT spot
    signal hoverEdited(bool on)               // the pointer is on the bar / left it (shell.qml opens perf / media after a moment)

    // ---- layout: what is on the bar, where, and how it looks
    readonly property var lay: BL.normalize(opt.barLayout)
    readonly property string side: lay.side                        // top | bottom | left | right
    readonly property bool vert: side === "left" || side === "right"
    readonly property int inSign: (side === "bottom" || side === "right") ? -1 : 1        // +1: the screen's inside is towards +x / +y of the bar
    // the shape comes from the layout only (the builder's Style menu, Settings > Shape): the preview and the bar can never disagree.
    // (It used to be forced to a rail whenever Bar style was "Rail", whatever shape the builder showed.)
    readonly property string shape: lay.shape
    readonly property bool rail: shape === "rail"
    readonly property bool isl: shape === "island"
    // the rail's look (BarLayout.js rstyle): capsules = a strip along the whole edge; pill = one floating pill; bare = icons only, no
    // background; split = three floating pills, one per place
    readonly property string rstyle: rail ? lay.rstyle : "capsules"
    readonly property bool floatRail: rail && (rstyle === "pill" || rstyle === "split")
    readonly property bool bareRail: rail && rstyle === "bare"
    readonly property bool splitRail: rail && rstyle === "split"
    readonly property bool caps: rail && lay.caps && rstyle === "capsules"     // a capsule behind every widget
    // Lucid islands: on the split rail every widget gets its own floating pill (turn off with lay.islands = false to get one pill per zone)
    readonly property bool islands: splitRail && lay.islands === true
    // Lucid's joined islands: neighbouring pills touch and only the ends of a run stay round (lay.joined)
    readonly property bool joined: islands && lay.joined === true
    readonly property int railGap: !splitRail ? rm.gap : (!islands ? 5 : (joined ? 0 : 8))      // between two widgets of a rail
    readonly property bool pills: caps || islands                              // a pill behind every widget
    readonly property bool ears: frameT > 0 && !floatRail && !bareRail         // the border around the screen is on: the ends of a rail flare into it
    readonly property bool band: rail && ears                       // ... and the rail draws the border's width on its own edge too
    // what shell.qml tells the border: "do not draw your own edge on this side, the bar is there" (empty while the bar is auto-hidden)
    readonly property string bandSide: (band && shown) ? side : ""
    // special workspaces: "over" = no icons of their own, they show on top of the workspaces capsule while one is open
    readonly property bool specOver: lay.spMode === "over"
    readonly property bool specUp: specOver && activeSpecial !== ""
    readonly property color ac: {
        var m = opt.notchAccent || "theme"
        if (m === "theme") return pal.accent
        if (m === "accent2") return pal.accent2
        var c = pal.accent
        return Qt.hsla(pal.hueOf(c, 0.5), Math.min(1, Math.max(0.6, c.hslSaturation * 1.7)), pal.light ? 0.40 : 0.58, 1)
    }
    // the bar speaks in the two accents and nothing else: `ac` = lit / icons, `ink` = the other accent, for text and emphasis (charging, a
    // low battery, a hot reading). No green, red or amber, no white / grey text.
    readonly property color ink: opt.notchAccent === "accent2" ? pal.accent : pal.accent2
    readonly property color inkDim: Qt.alpha(ink, 0.65)
    readonly property int wsMin: Math.max(1, Math.min(10, Number(opt.notchWsMin || 5)))
    readonly property bool showSeconds: opt.clockSeconds === true
    readonly property string btMode: opt.notchBtMode || "connected"
    readonly property bool btShown: net.bt === "on" && (btMode === "on" || (btMode === "connected" && (net.btdev || "") !== ""))
    readonly property string wifiLook: opt.notchWifiStyle || "bars"
    readonly property bool solidIcons: lay.icons !== "classic"
    readonly property bool spacious: opt.notchSpacing === "spacious"
    readonly property var sp: BL.resolve(lay, barH, spacious)
    // a typed gap is used everywhere; otherwise each zone keeps its own automatic one
    // (a rail keeps a clear gap between its capsules, see BL.railMetrics; the dots of the workspaces sit closer: innerGap)
    readonly property int midGap: lay.gap !== null ? lay.gap : (rail ? railGap : sp.autoMidGap)
    readonly property int groupGap: sp.clear
    readonly property int itemGap: sp.gap
    readonly property int zoneGap: (rail && lay.gap === null) ? railGap : sp.gap
    readonly property int innerGap: rail ? (lay.gap !== null ? lay.gap : rm.dotGap) : sp.inner
    readonly property int rightGap: lay.gap !== null ? lay.gap : (rail ? railGap : Math.round(sp.autoRightGap * 0.7))      // the end of the bar (battery -> power) is tighter than the gap between places
    readonly property bool showBatPct: opt.notchBatPct === true
    readonly property bool breathe: opt.barBreathe !== false          // icons breathe softly while something is going on (Settings > Bar contents)
    // the battery as a symbol: the level in the drawing (steps of 10 %), a bolt while it charges (the same ones the rail's status capsule uses)
    readonly property var batGlyphs: [0xF008E, 0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079]
    readonly property var chgGlyphs: [0xF089F, 0xF089C, 0xF0086, 0xF0087, 0xF0088, 0xF089D, 0xF0089, 0xF089E, 0xF008A, 0xF008B, 0xF0085]
    readonly property int batLvl: Math.max(0, Math.min(10, Math.round(Number(stats.bat || 0) / 10)))
    readonly property color batCol: (stats.charging || (stats.bat || 0) <= 20) ? ink : ac
    // Split rail: the extra air inside each floating pill, so nothing sits against its rounded ends
    readonly property real zonePad: (splitRail && !islands) ? 8 : 0
    // The dashboard (RailPages.qml) of a Split-islands / Bare-icons bar on the TOP edge grows out of the middle island: this is that island's
    // rectangle in screen pixels (width 0 = nothing to grow from: the dashboard slides out of the edge as before), and `seedOpen` (set by
    // shell.qml while the dashboard is open) hides the island's own pill and widgets so the dashboard takes their place.
    property bool seedOpen: false
    readonly property rect seedRect: {
        if (!rail || side !== "top" || !(splitRail || bareRail) || !shown) return Qt.rect(0, 0, 0, 0)
        var pad = 6 + zonePad
        var w = midBox.along > 0 ? midBox.along + pad * 2 : 56
        var cx = notch.x + midBox.x + midBox.width / 2
        return Qt.rect(Math.round(cx - w / 2), notch.y + midBox.y, w, win.bt)
    }
    readonly property bool seedHidden: seedOpen && seedRect.width > 0
    signal clockClicked()                 // a left click on the time while Settings > Calendar > Clock click is on
    readonly property bool calClock: opt.calOn !== false && opt.calClock !== false
    readonly property bool dropOn: false          // the "drag the bar down" mode (utilities and notifications inside the bar) was removed: the corner utilities box, the notification centre and the calendar each keep their own activation

    // ---- size (Bar size and padding): the same numbers as the Notch
    readonly property var sizeSet: ({ low: { h: 26, gap: 3 }, normal: { h: 32, gap: 8 }, high: { h: 40, gap: 12 } })[barPadding] || ({ h: 32, gap: 8 })
    readonly property int barH: sizeSet.h
    // how thick the bar is, across (its height on a top / bottom bar, its width on a left / right one). A rail is thicker: its
    // widgets sit in capsules (barH + 8 wide, like Caelestia's 40 px ones) with a 4 px gutter on each side.
    readonly property var rm: BL.railMetrics(barH)
    // a hanging notch gets 6 px more underneath, so the widgets have the same air below them as above: it looked cramped against the bottom curve
    readonly property int notchAir: (rail || isl) ? 0 : 6
    readonly property int bt: rail ? rm.thick : barH + notchAir
    readonly property real earR: (isl || floatRail) ? 0 : Math.round(barH * 0.42)             // the flare of the notch (the island and the floating rails have none)
    readonly property real cornR: isl ? barH / 2 : (floatRail ? bt / 2 : Math.round(barH * 0.42))
    readonly property int edgeM: (isl || floatRail) ? Math.max(4, sizeSet.gap) : 0             // the island and the floating rails float a little away from the screen edge
    readonly property int padX: sp.edge
    readonly property int textPx: Math.round(barH * 0.44)
    readonly property int curH: Math.round(textPx * 1.3)
    readonly property int curW: Math.round(curH * 0.55)
    readonly property int offH: Math.round(curH * 0.85)
    readonly property int offW: Math.round(curW * 0.8)
    readonly property int icoH: rail ? rm.ico : offH                          // a rail has one calm icon size (BL.railMetrics)
    readonly property int comboSize: Math.round(barH * 0.78)
    // the status stack: one icon size, one cell, one gap (a rail keeps its own numbers, BL.railMetrics)
    readonly property bool stackOn: opt.barStatusRing !== true          // the status element is the stack (false: the old round ring)
    readonly property int stackPx: rail ? rm.ico : Math.round(barH * 0.56)
    // the gap is measured between what is DRAWN (each icon is as wide as its symbol), so a wide cable and a narrow key are the same distance apart
    readonly property int stackGap: rail ? 9 : Math.max(6, Math.round(barH * 0.22))      // icons of ONE group sit close together
    readonly property bool stackBt: lay.statusBt !== "hide"      // Bluetooth is in the stack unless the builder says Hide (crossed out and dim while it is off, lit while a device is connected); the old Bluetooth setting (Never / When connected) only applies to the separate Bluetooth widget

    // what shell.qml needs to know: how wide the bar is while it hangs from the TOP (the pages grow out of it). A bar on another edge,
    // or a rail, leaves the top free, like Bar style = Off: the pages just hang from the top edge.
    readonly property real bodyWidth: (side === "top" && !rail) ? notch.bw : 260
    // the room the bar takes along the screen's edge (0 while it is auto-hidden)
    readonly property int reserve: autoHide ? 0 : bt + edgeM
    readonly property bool shown: !autoHide || peek || hov.hovered
    property bool peek: false
    Timer { id: peekT; interval: 700; onTriggered: win.peek = false }
    Timer { id: graceT; interval: 2500; onTriggered: if (!hov.hovered) win.peek = false }

    property int frameT: 0                   // the border around the screen (ScreenFrame.qml): the bar hangs from its inner edge
    // the window is a strip along the bar's edge, the whole length of the screen
    readonly property int span: frameT + bt + edgeM + 34
    anchors { top: win.side !== "bottom"; bottom: win.side !== "top"; left: win.side !== "right"; right: win.side !== "left" }
    // A rail is drawn from the border's inner edge to the border's inner edge, so its window has to be as long as the screen. A window that
    // reserves room is shrunk by the zones other windows reserve (the border), which left the rail short of the border: so the rail
    // window ignores zones and RailReserve.qml (made in shell.qml) reserves the room instead (zoneWanted).
    // (ExclusionMode.Ignore only means "reserve nothing": the window was still pushed away from the border by the room RailReserve keeps free.
    // Normal with exclusiveZone -1 is the layer-shell value for "extend to the screen's edges, ignore every other window's zone".)
    exclusionMode: (rail || exclusiveZone > 0) ? ExclusionMode.Normal : ExclusionMode.Ignore
    implicitWidth: vert ? span : 0
    implicitHeight: vert ? 0 : span
    readonly property int zoneWanted: frameT + (autoHide ? 0 : Math.max(0, bt + edgeM + sizeSet.gap - gaps * 2))
    exclusiveZone: rail ? -1 : zoneWanted
    color: "transparent"

    WlrLayershell.namespace: "island-notch"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region { regions: [ Region { item: strip }, Region { item: win.hideOnPage ? null : notch }, Region { item: reach.visible ? reach : null } ] }

    // A floating bar leaves a gap to the screen's edge. A click there counts for the widget beside it, so the edge and the corners
    // are targets too (Fitts). Widgets that take such a click have edgeTap().
    Item {
        id: reach
        z: 1
        visible: win.shown && !win.hideOnPage && width > 0 && height > 0
        x: !win.vert ? notch.x : (win.side === "left" ? 0 : notch.x + notch.width)
        y: win.vert ? notch.y : (win.side === "top" ? 0 : notch.y + notch.height)
        width: !win.vert ? notch.width : Math.max(0, win.side === "left" ? notch.x : win.width - notch.x - notch.width)
        height: win.vert ? notch.height : Math.max(0, win.side === "top" ? notch.y : win.height - notch.y - notch.height)
        function hit(px, py) {
            var p = mapToItem(notch, px, py)
            if (win.vert) p.x = notch.width / 2; else p.y = notch.height / 2
            var it = notch, found = null
            while (it) {
                var c = it.childAt(p.x, p.y)
                if (!c) break
                p = it.mapToItem(c, p.x, p.y); it = c
                if (typeof c.edgeTap === "function") found = c
            }
            return found
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: containsMouse && reach.hit(mouseX, mouseY) ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: e => { var w = reach.hit(e.x, e.y); if (w) w.edgeTap() }
        }
    }

    // the strip along the screen's edge that brings an auto-hidden bar back
    Item {
        id: strip
        width: win.vert ? 5 : 420
        height: win.vert ? 420 : 5
        x: win.vert ? (win.side === "left" ? 0 : win.width - width) : Math.round((win.width - width) / 2)
        y: win.vert ? Math.round((win.height - height) / 2) : (win.side === "top" ? 0 : win.height - height)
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

    // a click on any status widget: the drop-down, or the performance page
    // a tap on a pill that opens the performance page: say where the pill is, so the page can grow out of it (shell.qml growFromPill)
    function statusTap(src) {
        if (dropOn) { pageDrop(1); return }
        statsAt = src ? src.mapToItem(null, src.width / 2, 0).x + offX : offX + win.width / 2
        reportBar()
        if (src && side === "top") {
            var tl = src.mapToItem(null, 0, 0)
            vizGeometry(tl.x, tl.y, src.width, src.height, notch.y + notch.crossOff + bt)
        }
        statusClicked()
    }
    // a click on the Wi-Fi ("wifi"), Bluetooth ("bt") or battery ("battery") icon: the pop-up opens next to that icon, on the side of the screen the
    // bar is on. `along` = where the icon is along the bar (x on a top / bottom bar, y on a left / right one), `edge` = how far the bar's inner edge
    // is from the screen edge. (The window is a strip along the whole edge, so its coordinates are the screen's along the bar.)
    function statusEdge() {
        return side === "top" ? notch.y + notch.bandT
             : side === "bottom" ? win.height - notch.y
             : side === "left" ? notch.x + notch.bandT
             : win.width - notch.x
    }
    function popFor(kind, item) {
        if (dropOn) { pageDrop(1); return }
        var c = item.mapToItem(null, item.width / 2, item.height / 2)
        reportBar()
        statusPopup(kind, vert ? c.y : c.x + offX, statusEdge())
    }
    // the pointer on / off one of those icons: the card opens (only that one thing) and closes again when the pointer goes elsewhere
    function hoverFor(kind, item, on) {
        if (dropOn) return
        var c = item.mapToItem(null, item.width / 2, item.height / 2)
        reportBar()
        statusHover(kind, vert ? c.y : c.x + offX, statusEdge(), on)
    }
    // the background-apps icon: on a rail the app list pops out beside the bar, level with the icon (Caelestia style); other bars open the
    // bottom-left box as before
    function popBg(item) {
        if (!rail) { bgClicked(); return }
        var c = item.mapToItem(null, item.width / 2, item.height / 2)
        var e = side === "left" ? notch.x + notch.bandT : win.width - notch.x
        if (side === "top" || side === "bottom") { bgClicked(); return }
        bgPopup(c.y, e)
    }
    readonly property real edgeDist: (band ? 0 : frameT) + edgeM + notch.bandT      // how far the bar's inner edge is from the screen's edge
    // (a rail does not open the Media / Performance tabs any more, neither by resting the pointer near its ends nor by scrolling or
    // dragging along it: the tabs come from the wake spot at the top middle of the screen only, see shell.qml)

    // ------------------------------------------------------------------ the bar
    Item {
        id: notch
        // the status pop-up hangs from this shape: tell it every time the bar moves or changes size
        onXChanged: win.reportBar()
        onYChanged: win.reportBar()
        onWidthChanged: win.reportBar()
        onHeightChanged: win.reportBar()

        // "along" is the bar's direction (its length), "across" its thickness. The sizes below are the bar as drawn on a TOP edge (in `flat`).
        readonly property real bh: win.bt                                  // the bar's thickness
        // A rail with the border around the screen draws the border's own width on its edge as well (win.band): the border there is left to
        // the rail, so border and bar are ONE dark band, nothing is laid over the widgets and the widgets can be centred in the whole band.
        readonly property real bandT: win.bt + (win.band ? win.frameT : 0)
        readonly property real boxT: bandT + (win.rail && win.ears ? win.earR : 0)     // + the flares at the ends of a rail
        readonly property real e: win.rail ? 0 : win.earR                  // the flare at each end of a notch (the widgets start after it)
        readonly property real winLen: win.vert ? win.height : win.width
        // Where the widgets sit ACROSS the bar: centred in the band (rail + border). On a right / bottom rail the band is drawn at the
        // far end of its box (the flares of the rail's ends take the other part), so the widgets move there too.
        readonly property real crossOff: {
            if (!win.band) return 0
            var far = (win.side === "right" || win.side === "bottom")
            // (-1 on a left / top rail: measured on a screenshot, the capsule sat 1 px too far in, gaps of 9 and 7 px)
            return (far ? win.earR : 0) + win.frameT / 2 - (far ? 0 : 1)
        }
        readonly property real sideW: Math.max(leftZone.along, rightZone.along)
        readonly property real centerW: midBox.along
        // the clock stays in the middle of the screen: how far the middle place moves for that
        readonly property real shift: {
            if (!win.lay.centerClock) return 0
            var at = midZone.middleOf("clock")
            return at < 0 ? 0 : midBox.along / 2 - at
        }
        // where the three places start (and, on a split bar, how far each capsule was slid)
        readonly property var at: BL.zonePos(win.vert ? height : width, e + win.padX + win.zonePad, leftZone.along, midBox.along, rightZone.along,
                                             shift, win.splitRail ? win.lay.off : null, 2 * (6 + win.zonePad) + 4)
        // With nothing in the middle there is nothing to centre: the bar is left + one gap + right (it was twice the longer side: a hole between the clock and the status icons).
        readonly property real bodyW: (win.rail || centerW > 0)
            ? sideW * 2 + centerW + Math.abs(shift) * 2 + (sideW > 0 ? (centerW > 0 ? win.groupGap * 2 : win.groupGap) : 0) + win.padX * 2
            : leftZone.along + rightZone.along + ((leftZone.along > 0 && rightZone.along > 0) ? win.groupGap : 0) + win.padX * 2
        // a notch / island is as long as its content; a rail is as long as the edge (inside the border)
        property real alongLen: win.rail ? Math.max(0, winLen - 2 * win.frameT - (win.floatRail ? 2 * win.edgeM : 0)) : bodyW + e * 2
        Behavior on alongLen { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }

        // how far the bar's near side is from the screen edge (slides out of the screen while the bar is hidden)
        property real inset: win.shown ? win.edgeM + (win.band ? 0 : win.frameT) : -(boxT + 30)
        Behavior on inset { NumberAnimation { duration: win.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }

        width: win.vert ? boxT : alongLen
        height: win.vert ? alongLen : boxT
        x: win.vert ? (win.side === "left" ? inset : win.width - inset - boxT) : Math.round((win.width - width) / 2)
        y: win.vert ? Math.round((win.height - height) / 2) : (win.side === "top" ? inset : win.height - inset - boxT)
        opacity: win.hideOnPage ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

        SystemClock { id: clock; precision: win.showSeconds ? SystemClock.Seconds : SystemClock.Minutes }
        readonly property string timeStr: Qt.formatDateTime(clock.date, (win.clock24 ? "HH:mm" : "hh:mm") + (win.showSeconds ? ":ss" : "") + (win.clock24 ? "" : " AP"))
        readonly property string dateStr: Qt.formatDateTime(clock.date, "ddd") + "  " + Qt.formatDateTime(clock.date, "d MMM")
        // the same, for a left / right bar: one short line each
        readonly property string hourStr: Qt.formatDateTime(clock.date, win.clock24 ? "HH" : "hh")
        readonly property string minStr: Qt.formatDateTime(clock.date, "mm")
        readonly property string secStr: Qt.formatDateTime(clock.date, "ss")
        readonly property string apStr: Qt.formatDateTime(clock.date, "AP")
        readonly property string dayStr: Qt.formatDateTime(clock.date, "ddd")
        readonly property string dayNumStr: Qt.formatDateTime(clock.date, "d")
        readonly property string monStr: Qt.formatDateTime(clock.date, "MMM")

        readonly property real r: win.earR
        readonly property real cr: win.cornR
        readonly property real bw: alongLen - 2 * r

        HoverHandler {
            id: hov
            onHoveredChanged: {
                win.hoverEdited(hovered)
                if (hovered) { peekT.stop() } else peekT.restart()
            }
        }

        // ------------------------------------------------------------ the body, drawn for a top edge and turned for the others
        Item {
            id: flat
            width: win.vert ? notch.height : notch.width
            height: win.vert ? notch.width : notch.height
            x: (notch.width - width) / 2
            y: (notch.height - height) / 2
            transformOrigin: Item.Center
            rotation: win.side === "left" ? -90 : (win.side === "right" ? 90 : (win.side === "bottom" ? 180 : 0))

            // soft halo under the bar: hollow, so the glass is not darkened from behind (rules.lua blurs only what is more opaque)
            Item {
                id: haloBody
                x: win.rail ? 0 : notch.r
                width: win.rail ? flat.width : notch.bw
                y: win.isl ? 0 : -60
                height: notch.bh + (win.isl ? 0 : 60)
                visible: win.shown && !win.bareRail && !win.splitRail
                HaloShadow {
                    tint: pal.accent
                    anchors.fill: parent
                    radius: notch.cr
                    spread: 20
                    peak: 0.10
                }
            }

            // ---- the outline: flare, straight side, rounded corner, free side, rounded corner, straight side, flare
            // the island: one rounded pill with a hairline all around
            Rectangle {
                visible: win.isl || (win.rail && win.rstyle === "pill")
                anchors.fill: parent
                radius: notch.cr
                color: notch.fillCol
                border.width: win.pal.calm ? 0 : 1
                border.color: win.pal.line
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: Math.max(0, parent.radius - 1)
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.alpha(win.ac, win.pal.frameOn ? 0 : 0.05) }
                        GradientStop { position: 0.55; color: Qt.alpha(win.ac, 0.0) }
                    }
                }
            }
            Shape {
                id: body
                visible: !win.isl && !win.rail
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
                    PathArc { x: notch.alongLen; y: 0; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                    PathLine { x: 0; y: 0 }
                }
                // faint sheen from the screen edge, like the other glass surfaces
                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: notch.bh
                        GradientStop { position: 0.0; color: Qt.alpha(win.ac, win.pal.frameOn ? 0 : 0.05) }
                        GradientStop { position: 0.55; color: Qt.alpha(win.ac, 0.0) }
                    }
                    startX: 0; startY: 0
                    PathArc { x: notch.r; y: notch.r; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                    PathLine { x: notch.r; y: notch.bh - notch.cr }
                    PathArc { x: notch.r + notch.cr; y: notch.bh; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                    PathLine { x: notch.r + notch.bw - notch.cr; y: notch.bh }
                    PathArc { x: notch.r + notch.bw; y: notch.bh - notch.cr; radiusX: notch.cr; radiusY: notch.cr; direction: PathArc.Counterclockwise }
                    PathLine { x: notch.r + notch.bw; y: notch.r }
                    PathArc { x: notch.alongLen; y: 0; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                    PathLine { x: 0; y: 0 }
                }
                // hairline: the same outline, open at the screen edge (nothing is drawn along it)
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
                    PathArc { x: notch.alongLen; y: 0; radiusX: notch.r; radiusY: notch.r; direction: PathArc.Clockwise }
                }
            }

            // the rail: a strip along the whole edge. With the border around the screen its two ends flare into the border (concave
            // fillets, like the ears of a notch); without it the free side has rounded corners.
            Shape {
                id: railBody
                visible: win.rail && !win.floatRail && !win.bareRail
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                readonly property real fw: flat.width                       // length of the rail
                readonly property real tt: notch.bandT                      // thickness of the rail itself (with the border: rail + border)
                readonly property real rr: win.ears ? win.earR : win.cornR  // radius of a flare / of a corner
                readonly property real yA: win.ears ? tt + rr : tt - rr     // where the end arcs meet the rail's two ends

                ShapePath {
                    fillColor: notch.fillCol
                    strokeColor: "transparent"
                    strokeWidth: 0
                    startX: 0; startY: 0
                    PathLine { x: railBody.fw; y: 0 }
                    PathLine { x: railBody.fw; y: railBody.yA }
                    PathArc { x: railBody.fw - railBody.rr; y: railBody.tt; radiusX: railBody.rr; radiusY: railBody.rr; direction: win.ears ? PathArc.Counterclockwise : PathArc.Clockwise }
                    PathLine { x: railBody.rr; y: railBody.tt }
                    PathArc { x: 0; y: railBody.yA; radiusX: railBody.rr; radiusY: railBody.rr; direction: win.ears ? PathArc.Counterclockwise : PathArc.Clockwise }
                    PathLine { x: 0; y: 0 }
                }
                // hairline along the free side (only without the border: with it the rail and the border are one piece)
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: (win.ears || win.pal.frameOn) ? "transparent" : win.pal.line
                    strokeWidth: 1
                    startX: 0; startY: railBody.yA
                    PathArc { x: railBody.rr; y: railBody.tt; radiusX: railBody.rr; radiusY: railBody.rr; direction: PathArc.Counterclockwise }
                    PathLine { x: railBody.fw - railBody.rr; y: railBody.tt }
                    PathArc { x: railBody.fw; y: railBody.yA; radiusX: railBody.rr; radiusY: railBody.rr; direction: PathArc.Counterclockwise }
                }
            }

            // a few drifting stars behind the widgets (Settings > Look > Moving stars)
            BarStars {
                pal: win.pal
                active: !win.hideOnPage
                visible: win.shown && win.opt.starsBar !== false && !win.bareRail && !win.splitRail
                x: win.rail ? 12 : notch.r + notch.cr
                y: 3
                width: Math.max(0, win.rail ? flat.width - 24 : notch.bw - notch.cr * 2)
                height: notch.bh - 6
            }
        }
        readonly property color fillCol: win.frameT > 0 ? win.pal.frameCol : Qt.alpha(win.pal.bg, Math.min(0.97, win.pal.glassBar + 0.26))

        // scroll on the bar: up / down ANYWHERE on it (over the clock, the icons, the gaps ...) walks through the workspaces; a sideways
        // two-finger swipe changes the page (media / performance; a rail has no pages)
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
                if (win.rail || wheelCool.running) return
                notch.wheelAcc += e.angleDelta.x
                wheelReset.restart()
                if (Math.abs(notch.wheelAcc) < 90) return
                win.pageStep(notch.wheelAcc > 0 ? -1 : 1)
                notch.wheelAcc = 0
                wheelCool.start()
            }
        }
        // hold + drag along the bar: towards its start = performance, towards its end = media (like the island). On a left / right bar the
        // start is the top. Drag it towards the screen's inside and back = the utilities box and notifications (when the drop-down is on).
        property real dragX: 0
        property real dragY: 0
        DragHandler {
            id: dragH
            target: null
            xAxis.enabled: win.vert ? win.dropOn : true
            yAxis.enabled: win.vert ? true : win.dropOn
            onTranslationChanged: if (active) { notch.dragX = translation.x; notch.dragY = translation.y }
            onActiveChanged: {
                if (active) return
                var dx = notch.dragX, dy = notch.dragY
                notch.dragX = 0; notch.dragY = 0
                var al = win.vert ? dy : dx                                    // along the bar
                var cr = (win.vert ? dx : dy) * win.inSign                     // across it, + = towards the screen's inside
                if (win.dropOn && Math.abs(cr) > Math.abs(al) && Math.abs(cr) > 40) win.pageDrop(cr > 0 ? 1 : -1)
                else if (win.rail) return                                      // (a rail only has the drop-down drag above)
                else if (al < -50) win.pageStep(1)
                else if (al > 50) win.pageStep(-1)
            }
        }

        // ------------------------------------------------------------ content
        // Every widget is a component with an implicit size: its length along the bar (implicitWidth on a top / bottom bar,
        // implicitHeight on a left / right one) and the bar's thickness across. 0 length = nothing to show.
        // The workspaces and the specials are a BarFlow: a row on a top / bottom bar, a column on a left / right one.
        Component { id: wsDelegate
            Item {
                id: wsItem
                required property int index
                readonly property int wsId: index + 1
                readonly property var ws: win.findWs(wsId)
                readonly property bool cur: ws !== null && ws.focused
                readonly property bool occ: ws !== null && win.wsWindows(ws) > 0
                // the capsule grows when it is the current one: along the bar, and across it
                // on a rail (Caelestia style): the focused one is a tall pill, one with windows a round dot, an empty one a smaller dot
                readonly property real railALen: cur ? win.rm.dotOnH : (occ ? win.rm.dotOcc : win.rm.dotOff)
                readonly property real railXLen: cur ? win.rm.dotOnW : (occ ? win.rm.dotOcc : win.rm.dotOff)
                property real aLen: win.rail ? railALen : (cur ? win.curW : win.offW)
                property real xLen: win.rail ? railXLen : (cur ? win.curH : win.offH)
                Behavior on aLen { NumberAnimation { duration: Math.round(win.pal.dSlow * 0.8); easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                Behavior on xLen { NumberAnimation { duration: Math.round(win.pal.dSlow * 0.8); easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                width: win.vert ? notch.bh : aLen
                height: win.vert ? aLen : notch.bh
                Rectangle {
                    anchors.centerIn: parent
                    width: win.vert ? wsItem.xLen : wsItem.aLen
                    height: win.vert ? wsItem.aLen : wsItem.xLen
                    radius: Math.min(width, height) / 2
                    color: wsItem.cur ? win.ac
                         : wsItem.occ ? (win.rail ? Qt.alpha(win.ac, wsMa.containsMouse ? 0.80 : 0.55) : Qt.alpha(win.ac, wsMa.containsMouse ? 0.55 : 0.36))
                         : (win.rail ? Qt.alpha(win.ac, wsMa.containsMouse ? 0.45 : 0.22) : Qt.alpha(win.ac, wsMa.containsMouse ? 0.40 : 0.20))
                    transform: PressShrink { pal: win.pal; area: wsMa }
                    Behavior on color { ColorAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                }
                MouseArea {
                    id: wsMa
                    anchors.fill: parent
                    anchors.leftMargin: win.vert ? 0 : -3
                    anchors.rightMargin: win.vert ? 0 : -3
                    anchors.topMargin: win.vert ? -3 : 0
                    anchors.bottomMargin: win.vert ? -3 : 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.workspaceClicked(wsItem.wsId)
                }
            }
        }
        Component { id: cWorkspaces
            Item {
                id: wsBox
                // Specials = "over workspaces": while a special workspace is open the workspaces step back and the open specials are
                // stacked on top of them (a column on a left / right bar, a row on a top / bottom one). Nothing shows when none is open.
                readonly property real along: win.specUp ? Math.max(wsFlow.along, ovFlow.along) : wsFlow.along
                implicitWidth: win.vert ? notch.bh : along
                implicitHeight: win.vert ? along : notch.bh
                BarFlow {
                    id: wsFlow
                    anchors.centerIn: parent
                    vert: win.vert
                    spacing: win.innerGap
                    model: win.wsCount
                    delegate: wsDelegate
                    opacity: win.specUp ? 0.14 : 1
                    scale: win.specUp ? 0.9 : 1
                    Behavior on opacity { NumberAnimation { duration: Math.round(win.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Behavior on scale { NumberAnimation { duration: Math.round(win.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                }
                // the special workspaces that are open (or shown now), on top
                BarFlow {
                    id: ovFlow
                    anchors.centerIn: parent
                    vert: win.vert
                    spacing: win.innerGap
                    model: win.specOver ? win.specials : []
                    delegate: spDelegate
                    opacity: win.specUp ? 1 : 0
                    visible: opacity > 0.01
                    scale: win.specUp ? 1 : 1.12
                    Behavior on opacity { NumberAnimation { duration: Math.round(win.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Behavior on scale { NumberAnimation { duration: Math.round(win.pal.dSlow * 1.8); easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                }
            }
        }

        Component { id: spDelegate
            Item {
                id: spItem
                required property var modelData
                readonly property bool lit: win.activeSpecial === modelData.name
                readonly property bool show: lit || win.hasSpecial(modelData.name)
                visible: show
                width: win.vert ? notch.bh : (show ? win.icoH + 4 : 0)
                height: win.vert ? (show ? win.icoH + 4 : 0) : notch.bh
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    anchors.centerIn: parent
                    text: String.fromCodePoint(spItem.modelData.glyph)
                    color: spItem.lit ? win.ac : Qt.alpha(win.ac, spMa.containsMouse ? 0.85 : 0.55)
                    transform: PressShrink { pal: win.pal; area: spMa }
                    font.family: win.pal.font
                    font.pixelSize: win.icoH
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
        Component { id: cSpecials
            Item {
                id: spBox
                // "over workspaces": no icons of their own here (they show on the workspaces capsule)
                implicitWidth: win.specOver ? 0 : (win.vert ? notch.bh : spFlow.along)
                implicitHeight: win.specOver ? 0 : (win.vert ? spFlow.along : notch.bh)
                visible: !win.specOver
                BarFlow {
                    id: spFlow
                    anchors.centerIn: parent
                    vert: win.vert
                    spacing: win.innerGap
                    model: win.specOver ? [] : win.specials
                    delegate: spDelegate
                }
            }
        }

        // the visualizer turns on its side on a left / right bar
        Component { id: cMusic
            Item {
                id: musicBox
                property real stretch: 0          // extra length (px, both ends together) the bar builder gave this copy: more, wider-spread bars
                // on a left / right bar the bars are turned on their side: the room they need along the bar is their WIDTH (it was the height,
                // so the capsule was a short stub and the bars stuck out of it, and the middle looked off-centre)
                readonly property real aLen: win.opt.viz === "off" ? 0 : viz.implicitWidth
                Breath { target: musicBox; active: win.breathe && win.playing && win.opt.viz !== "off"; low: 0.62; period: 3600 }
                implicitWidth: win.vert ? notch.bh : aLen
                implicitHeight: win.vert ? aLen : notch.bh
                Visualizer {
                    id: viz
                    anchors.centerIn: parent
                    rotation: win.vert ? 90 : 0
                    pal: win.pal
                    values: win.cava
                    active: win.playing
                    extra: musicBox.stretch
                    tint: win.ac
                    transform: PressShrink { pal: win.pal; area: musTap }
                }
                HoverHandler { id: musHv; cursorShape: Qt.PointingHandCursor }
                // the dashboard: a click on the visualizer opens / closes it (the media page); hovering never does
                TapHandler {
                    id: musTap
                    onTapped: {
                        var c = musicBox.mapToItem(null, musicBox.width / 2, musicBox.height / 2)
                        if (win.side === "top") {
                            var tl = viz.mapToItem(null, 0, 0)
                            win.vizGeometry(tl.x, tl.y, viz.width, viz.height, notch.y + notch.crossOff + win.bt)
                        }
                        win.musicClicked(win.side === "top" ? c.x : -1)
                    }
                }
            }
        }

        // a left / right bar: hours over minutes (over seconds, and am / pm in 12 h)
        // on a rail (like Caelestia's clock): ONE colour for the whole clock, a calendar icon over small, tight hours and minutes,
        // lowercase am / pm; the numbers are small (12 px) so they sit calmly in the 40 px capsule
        readonly property color railTint: win.ink
        Component { id: cClock
            Item {
                id: clkBox
                implicitWidth: win.vert ? notch.bh : clkH.implicitWidth
                implicitHeight: win.vert ? clkV.implicitHeight : notch.bh
                transform: PressShrink { pal: win.pal; area: clkTap }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: clkH
                    visible: !win.vert
                    height: notch.bh
                    verticalAlignment: Text.AlignVCenter
                    font.features: ({ "zero": 1 }); text: notch.timeStr
                    color: notch.railTint
                    font.family: win.pal.uiFont
                    font.pixelSize: win.rail ? win.rm.clockPx + 1 : win.textPx
                    font.weight: Font.Medium
                }
                Column {
                    id: clkV
                    visible: win.vert
                    anchors.centerIn: parent
                    spacing: win.rail ? 3 : 0
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        visible: win.rail
                        width: notch.bh
                        horizontalAlignment: Text.AlignHCenter
                        text: String.fromCodePoint(0xF00ED)
                        color: notch.railTint
                        font.family: win.pal.font
                        font.pixelSize: win.rm.clockPx + 2
                    }
                    Column {
                        spacing: 0
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; font.features: ({ "zero": 1 }); text: notch.hourStr; color: notch.railTint; font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.clockPx : win.textPx; font.weight: Font.Medium; lineHeight: win.rail ? 0.92 : 1.0; lineHeightMode: Text.ProportionalHeight }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; font.features: ({ "zero": 1 }); text: notch.minStr; color: notch.railTint; font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.clockPx : win.textPx; font.weight: Font.Medium; lineHeight: win.rail ? 0.92 : 1.0; lineHeightMode: Text.ProportionalHeight }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: win.showSeconds; width: notch.bh; horizontalAlignment: Text.AlignHCenter; text: notch.secStr; color: Qt.alpha(notch.railTint, 0.7); font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.smallPx : Math.max(9, win.textPx - 3); lineHeight: win.rail ? 0.92 : 1.0; lineHeightMode: Text.ProportionalHeight }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; visible: !win.clock24; width: notch.bh; horizontalAlignment: Text.AlignHCenter; text: win.rail ? notch.apStr.toLowerCase() : notch.apStr; color: Qt.alpha(notch.railTint, 0.75); font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.smallPx : Math.max(9, win.textPx - 4) }
                }
                HoverHandler { id: clkHv; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    id: clkTap
                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        if (!win.calClock) { win.statusTap(clkBox); return }
                        if (win.side === "top") {          // tell the shell where this pill is so the calendar can grow out of it
                            var tl = clkBox.mapToItem(null, 0, 0)
                            win.vizGeometry(tl.x, tl.y, clkBox.width, clkBox.height, notch.y + notch.crossOff + win.bt)
                        }
                        win.clockAt = clkBox.mapToItem(null, clkBox.width / 2, 0).x + win.offX
                        win.reportBar()
                        win.clockClicked()
                    }
                }
                TapHandler { acceptedButtons: Qt.RightButton; onTapped: win.clockToggled("24h") }
                TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: win.clockToggled("seconds") }
            }
        }

        Component { id: cDate
            Item {
                id: dateBox
                implicitWidth: win.vert ? notch.bh : dateH.implicitWidth
                implicitHeight: win.vert ? dateV.implicitHeight : notch.bh
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: dateH
                    visible: !win.vert
                    height: notch.bh
                    verticalAlignment: Text.AlignVCenter
                    text: notch.dateStr
                    color: Qt.alpha(notch.railTint, 0.8)
                    font.family: win.pal.uiFont
                    font.pixelSize: win.rail ? win.rm.smallPx + 1 : Math.max(10, win.textPx - 2)
                }
                Column {
                    id: dateV
                    visible: win.vert
                    anchors.centerIn: parent
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; text: notch.dayStr; color: Qt.alpha(notch.railTint, 0.75); font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.smallPx : Math.max(9, win.textPx - 3) }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; font.features: ({ "zero": 1 }); text: notch.dayNumStr; color: notch.railTint; font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.clockPx : Math.max(10, win.textPx - 1); font.weight: Font.Medium }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; text: notch.monStr; color: Qt.alpha(notch.railTint, 0.75); font.family: win.pal.uiFont; font.pixelSize: win.rail ? win.rm.smallPx : Math.max(9, win.textPx - 3) }
                }
            }
        }

        // a left / right bar: the three readings stacked, the name over its number
        Component { id: cStats
            Item {
                id: stBox
                function edgeTap() { win.statusTap(stBox) }
                readonly property var items: [
                    { k: "CPU", v: Math.round(win.stats.cpu || 0) + "%", frac: (win.stats.cpu || 0) / 100 },
                    { k: "RAM", v: (win.stats.memGb || "0.0") + "G", frac: (win.stats.mem || 0) / 100 },
                    { k: "Temp", v: Math.round(win.stats.temp || 0) + "°", frac: (win.stats.temp || 0) / 100 }
                ]
                implicitWidth: win.vert ? notch.bh : stRow.width
                implicitHeight: win.vert ? stCol.height : notch.bh
                transform: PressShrink { pal: win.pal; area: stTap }
                Row {
                    id: stRow
                    visible: !win.vert
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    Repeater {
                        model: win.vert ? [] : stBox.items
                        delegate: Row {
                            required property var modelData
                            spacing: 4
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: modelData.k; color: win.inkDim; font.family: win.pal.uiFont; font.pixelSize: win.pal.tCap; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: modelData.v; color: modelData.frac > 0.75 ? win.ac : win.ink; font.family: win.pal.uiFont; font.pixelSize: win.pal.tBody; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                Column {
                    id: stCol
                    visible: win.vert
                    anchors.centerIn: parent
                    spacing: 6
                    Repeater {
                        model: win.vert ? stBox.items : []
                        delegate: Column {
                            required property var modelData
                            width: notch.bh
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.k; color: win.inkDim; font.family: win.pal.uiFont; font.pixelSize: Math.max(8, win.pal.tCap - 1); font.weight: Font.Medium }
                            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.v; color: modelData.frac > 0.75 ? win.ac : win.ink; font.family: win.pal.uiFont; font.pixelSize: win.pal.tBody; font.weight: Font.Medium }
                        }
                    }
                }
                HoverHandler { id: stHv; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: stTap; onTapped: win.statusTap(stBox) }
            }
        }

        // The status stack: Num Lock, Caffeine, Wi-Fi, Bluetooth and the battery as ONE calm group on every bar (a row on a top / bottom
        // bar, a column on a left / right one). Every icon has the same size, sits in a cell of the same size and is the same distance from
        // its neighbours, so nothing is tighter than the rest. One hue for all of them: lit = the accent, quiet = the accent at 40 %; the
        // battery's fill and its bolt use the second accent while it charges or runs low (it pulses then) and never red or green.
        // The round combined ring is still there for anyone who wants it: Settings opt `barStatusRing: true`.
        Component { id: cStatus
            Item {
                id: stsBox
                function edgeTap() { win.popFor("wifi", ring) }
                readonly property real aLen: win.stackOn ? (win.vert ? stsCol.implicitHeight : stsCol.implicitWidth) : (ring.any ? (win.vert ? ring.height : ring.width) : 0)
                implicitWidth: win.vert ? notch.bh : aLen
                implicitHeight: win.vert ? aLen : notch.bh
                StatusRing {
                    id: ring
                    visible: !win.stackOn
                    anchors.centerIn: parent
                    pal: win.pal
                    net: win.net
                    stats: win.stats
                    tint: win.ac
                    goodCol: win.ink
                    lowCol: win.ink
                    size: win.comboSize
                    showWifi: true
                    showBat: true
                    btMode: win.btMode
                    showPct: win.showBatPct && !win.vert
                    textColor: win.ink
                    textFont: win.pal.uiFont
                    textPx: Math.max(10, win.textPx - 2)
                    transform: PressShrink { pal: win.pal; area: ringTap }
                }
                Grid {
                    id: stsCol
                    visible: win.stackOn
                    anchors.centerIn: parent
                    flow: win.vert ? Grid.TopToBottom : Grid.LeftToRight
                    rows: win.vert ? 100 : 1
                    columns: win.vert ? 1 : 100
                    spacing: win.stackGap
                    readonly property int px: win.stackPx
                                        readonly property bool wifiUp: win.net.eth || (win.net.wifi === "on" && (win.net.ssid || "") !== "")
                    readonly property real sig: Number(win.net.signal || 0)
                    // Caffeine: only while the screen is kept awake
                    InkIcon {
                        id: stCaf
                        visible: win.caffeine
                        width: win.vert ? notch.bh : inkW
                        height: win.vert ? stsCol.px + 2 : notch.bh
                        glyph: String.fromCodePoint(0xF0176)
                        color: win.ac
                        fontFamily: win.pal.font
                        px: stsCol.px
                        Breath { target: stCaf; active: win.breathe && win.caffeine }
                    }
                    // Num Lock: a keyboard icon, lit while it is on (click = switch it)
                    InkIcon {
                        visible: win.numLock      // only while Num Lock is on: a dim icon for "off" was dead space in the middle of the stack
                        width: win.vert ? notch.bh : inkW
                        height: win.vert ? stsCol.px + 2 : notch.bh
                        glyph: String.fromCodePoint(0xF0313)
                        color: win.numLock ? win.ac : Qt.alpha(win.ac, nlStsMa.containsMouse ? 0.65 : 0.40)
                        transform: PressShrink { pal: win.pal; area: nlStsMa }
                        fontFamily: win.pal.font
                        px: stsCol.px
                        Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        MouseArea { id: nlStsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.numLockClicked() }
                    }
                    // Wi-Fi: the strength shows in the symbol itself; cable for ethernet; crossed out while it is off
                    Item {
                        visible: win.solidIcons && !win.net.eth
                        width: win.vert ? notch.bh : solidWifi.width
                        height: win.vert ? stsCol.px + 2 : notch.bh
                        transform: PressShrink { pal: win.pal; area: swTap }
                        SolidWifi { id: solidWifi; anchors.centerIn: parent; size: stsCol.px; tint: win.ac; on: stsCol.wifiUp; signal: stsCol.sig }
                        TapHandler { id: swTap; onTapped: win.popFor("wifi", parent) }
                        HoverHandler { id: swHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("wifi", parent, hovered) }
                    }
                    InkIcon {
                        visible: !win.solidIcons || win.net.eth === true
                        width: win.vert ? notch.bh : inkW
                        height: win.vert ? stsCol.px + 2 : notch.bh
                        transform: PressShrink { pal: win.pal; area: cwTap }
                        glyph: String.fromCodePoint(win.net.eth ? 0xF0200
                              : !stsCol.wifiUp ? 0xF05AA
                              : (stsCol.sig <= 0 || stsCol.sig > 75) ? 0xF0928 : (stsCol.sig > 50 ? 0xF0925 : (stsCol.sig > 25 ? 0xF0922 : 0xF091F)))
                        color: stsCol.wifiUp ? win.ac : Qt.alpha(win.ac, 0.40)
                        fontFamily: win.pal.font
                        px: stsCol.px
                        TapHandler { id: cwTap; onTapped: win.popFor("wifi", parent) }
                        HoverHandler { id: cwHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("wifi", parent, hovered) }
                    }
                    // Bluetooth (only while it is on; lit while a device is connected)
                    Item {
                        visible: win.stackBt && win.solidIcons
                        width: win.vert ? notch.bh : solidBt.width
                        height: win.vert ? stsCol.px + 2 : notch.bh
                        transform: PressShrink { pal: win.pal; area: sbTap }
                        SolidBt { id: solidBt; anchors.centerIn: parent; size: stsCol.px; tint: win.ac; on: win.net.bt === "on"; linked: (win.net.btdev || "") !== "" }
                        TapHandler { id: sbTap; onTapped: win.popFor("bt", parent) }
                        HoverHandler { id: sbHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("bt", parent, hovered) }
                    }
                    InkIcon {
                        visible: win.stackBt && !win.solidIcons
                        width: win.vert ? notch.bh : inkW
                        height: win.vert ? stsCol.px + 2 : notch.bh
                        transform: PressShrink { pal: win.pal; area: cbTap }
                        glyph: String.fromCodePoint((win.net.btdev || "") !== "" ? 0xF00B1 : (win.net.bt === "on" ? 0xF00AF : 0xF00B2))
                        color: (win.net.btdev || "") !== "" ? win.ac : Qt.alpha(win.ac, win.net.bt === "on" ? 0.50 : 0.30)
                        fontFamily: win.pal.font
                        px: stsCol.px
                        TapHandler { id: cbTap; onTapped: win.popFor("bt", parent) }
                        HoverHandler { id: cbHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("bt", parent, hovered) }
                    }
                    // battery: the level in the drawing, a bolt while charging; the percentage beside it on a top / bottom bar when it is on
                    Item {
                        id: stBat
                        visible: win.stats.hasBat === true
                        readonly property bool pct: win.showBatPct && !win.vert
                        width: win.vert ? notch.bh : (stBatIco.width + (pct ? 5 + stBatPct.implicitWidth : 0))
                        height: win.vert ? stBatIco.height : notch.bh
                        transform: PressShrink { pal: win.pal; area: stBatTap }
                        BatteryIcon {
                            id: stBatIco
                            solid: win.solidIcons
                            x: win.vert ? Math.round((stBat.width - width) / 2) : 0
                            y: Math.round((stBat.height - height) / 2)
                            size: stsCol.px
                            level: Number(win.stats.bat || 0)
                            charging: win.stats.charging === true
                            tint: win.ac
                            fillColor: win.batCol
                            boltColor: win.pal.bg
                        }
                        Odometer {
                            id: stBatPct
                            pal: win.pal
                            visible: stBat.pct
                            x: stBatIco.width + 5
                            anchors.verticalCenter: parent.verticalCenter
                            font.features: ({ "zero": 1 }); text: Math.round(Number(win.stats.bat || 0)) + "%"
                            color: win.ink
                            font.family: win.pal.uiFont
                            font.pixelSize: Math.max(10, win.textPx - 2)
                            font.weight: Font.Medium
                        }
                        TapHandler { id: stBatTap; onTapped: win.popFor("battery", stBat) }
                        HoverHandler { id: stBatHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("battery", stBat, hovered) }
                        Breath { target: stBat; active: win.breathe && win.stats.hasBat === true && (win.stats.charging === true || (win.stats.bat || 0) <= 10); low: win.stats.charging ? 0.5 : 0.35; period: win.stats.charging ? 3000 : 1600 }
                    }
                }
                TapHandler { id: ringTap; enabled: !win.stackOn; onTapped: win.popFor("wifi", ring) }       // (in the stack each icon takes its own tap; Num Lock has its own)
                HoverHandler { id: ringHv; enabled: !win.stackOn; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("wifi", ring, hovered) }
            }
        }

        Component { id: cWifi
            Item {
                id: wfBox
                function edgeTap() { win.popFor("wifi", wfBox) }
                implicitWidth: win.vert ? notch.bh : wf.width
                implicitHeight: win.vert ? wf.height : notch.bh
                WifiIcon {
                    id: wf
                    anchors.centerIn: parent
                    pal: win.pal
                    net: win.net
                    look: win.wifiLook
                    solid: win.solidIcons
                    tint: win.ac
                    offTint: Qt.alpha(win.ac, 0.3)
                    size: win.icoH
                    transform: PressShrink { pal: win.pal; area: wfTap }
                }
                TapHandler { id: wfTap; onTapped: win.popFor("wifi", wfBox) }
                HoverHandler { id: wfHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("wifi", wfBox, hovered) }
            }
        }

        Component { id: cBluetooth
            Item {
                id: btBox
                function edgeTap() { win.popFor("bt", btBox) }
                readonly property real aLen: win.btShown ? (win.vert ? btText.implicitHeight : btText.implicitWidth) : 0
                implicitWidth: win.vert ? notch.bh : aLen
                implicitHeight: win.vert ? aLen : notch.bh
                clip: true
                transform: PressShrink { pal: win.pal; area: btTap }
                SolidBt { visible: win.solidIcons; anchors.centerIn: parent; size: win.icoH; tint: win.ac; on: true; linked: (win.net.btdev || "") !== "" }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                    id: btText
                    opacity: win.solidIcons ? 0 : 1
                    anchors.centerIn: parent
                    text: String.fromCodePoint(0xF00AF)
                    color: (win.net.btdev || "") !== "" ? win.ac : Qt.alpha(win.ac, 0.45)
                    font.family: win.pal.font
                    font.pixelSize: win.icoH
                }
                TapHandler { id: btTap; onTapped: win.popFor("bt", btBox) }
                HoverHandler { id: btHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("bt", btBox, hovered) }
            }
        }

        // the battery: a symbol with the level drawn in it (a bolt while it charges), the accent normally, green charging, red when low.
        // It breathes while it charges (and while it is nearly empty). The percentage goes beside it, or under it on a left / right bar.
        Component { id: cBattery
            Item {
                id: bat
                function edgeTap() { win.popFor("battery", bat) }
                readonly property bool has: win.stats.hasBat === true
                implicitWidth: win.vert ? notch.bh : (has ? batIco.width + (win.showBatPct ? pctText.implicitWidth + 5 : 0) : 0)
                implicitHeight: win.vert ? (has ? batIco.height + (win.showBatPct ? pctText.implicitHeight + 2 : 0) : 0) : notch.bh
                transform: PressShrink { pal: win.pal; area: bTap }
                BatteryIcon {
                    id: batIco
                    solid: win.solidIcons
                    x: win.vert ? Math.round((notch.bh - width) / 2) : 0
                    y: win.vert ? 0 : Math.round((notch.bh - height) / 2)
                    size: win.icoH
                    level: Number(win.stats.bat || 0)
                    charging: win.stats.charging === true
                    tint: win.ac
                    fillColor: win.batCol
                    boltColor: win.pal.bg
                    Breath { target: batIco; active: win.breathe && bat.has && (win.stats.charging === true || (win.stats.bat || 0) <= 10); low: win.stats.charging ? 0.5 : 0.35; period: win.stats.charging ? 3000 : 1600 }
                }
                Odometer {
                    id: pctText
                    pal: win.pal
                    font.features: ({ "zero": 1 })
                    font.hintingPreference: Font.PreferNoHinting
                    visible: win.showBatPct
                    x: win.vert ? Math.round((notch.bh - implicitWidth) / 2) : batIco.width + 5
                    y: win.vert ? batIco.height + 2 : Math.round((notch.bh - implicitHeight) / 2)
                    text: (win.stats.bat || 0) + "%"
                    color: win.ink
                    font.family: win.pal.uiFont
                    font.pixelSize: Math.max(10, win.textPx - 2)
                    font.weight: Font.Medium
                }
                TapHandler { id: bTap; onTapped: win.popFor("battery", bat) }
                HoverHandler { id: bHv; cursorShape: Qt.PointingHandCursor; onHoveredChanged: win.hoverFor("battery", bat, hovered) }
            }
        }

        Component { id: cCaffeine
            Item {
                id: cafBox
                readonly property real aLen: win.caffeine ? (win.vert ? cafText.implicitHeight : cafText.implicitWidth) : 0
                implicitWidth: win.vert ? notch.bh : aLen
                implicitHeight: win.vert ? aLen : notch.bh
                clip: true
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; id: cafText; anchors.centerIn: parent; text: String.fromCodePoint(0xF0176); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH
                    Breath { target: cafText; active: win.breathe && win.caffeine } }
            }
        }

        // a small key: lit with the accent while Num Lock is on, outline only while it is off. Always shown (it is a switch).
        Component { id: cNumLock
            Item {
                id: nlBox
                function edgeTap() { win.numLockClicked() }
                implicitWidth: win.vert ? notch.bh : (win.rail ? win.rm.icoCell + 6 : nlKey.width)
                implicitHeight: win.vert ? (win.rail ? win.rm.icoCell + 6 : nlKey.height) : notch.bh
                // a rail (Caelestia style): just an icon, lit while Num Lock is on
                Rectangle {
                    visible: win.rail
                    anchors.centerIn: parent
                    width: win.rm.icoCell + 6; height: win.rm.icoCell + 6; radius: width / 2
                    color: win.numLock ? Qt.alpha(win.ac, 0.20) : (nlRailMa.containsMouse ? Qt.alpha(win.ac, 0.12) : "transparent")
                    transform: PressShrink { pal: win.pal; area: nlRailMa }
                    Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        text: String.fromCodePoint(0xF0313)
                        color: win.numLock ? win.ac : Qt.alpha(win.ac, nlRailMa.containsMouse ? 0.65 : 0.40)
                        font.family: win.pal.font
                        font.pixelSize: win.icoH
                        Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    }
                    MouseArea {
                        id: nlRailMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.numLockClicked()
                    }
                }
                Rectangle {
                    id: nlKey
                    visible: !win.rail
                    anchors.centerIn: parent
                    width: nlText.implicitWidth + 12
                    height: Math.round(win.textPx * 1.35)
                    radius: height / 2
                    color: win.numLock ? win.ac : (nlMa.containsMouse ? Qt.alpha(win.ac, 0.12) : "transparent")
                    transform: PressShrink { pal: win.pal; area: nlMa }
                    border.width: win.numLock ? 0 : 1
                    border.color: Qt.alpha(win.ac, nlMa.containsMouse ? 0.55 : 0.35)
                    Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: nlText
                        anchors.centerIn: parent
                        text: "123"
                        color: win.numLock ? win.pal.bg : Qt.alpha(win.ac, nlMa.containsMouse ? 0.9 : 0.6)
                        font.family: win.pal.uiFont
                        font.pixelSize: Math.max(9, win.textPx - 4)
                        font.weight: Font.Medium
                        Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    }
                    MouseArea {
                        id: nlMa
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.numLockClicked()
                    }
                }
            }
        }

        // the icon, and the time left beside it (a left / right bar: under it)
        Component { id: cFocus
            Item {
                id: focBox
                readonly property bool on: win.focusText !== ""
                implicitWidth: win.vert ? notch.bh : (on ? focusRow.implicitWidth : 0)
                implicitHeight: win.vert ? (on ? focusCol.implicitHeight : 0) : notch.bh
                clip: true
                opacity: win.focusPaused ? 0.55 : 1
                Row {
                    id: focusRow
                    visible: !win.vert
                    anchors.centerIn: parent
                    spacing: 4
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: String.fromCodePoint(0xF051B); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH; anchors.verticalCenter: parent.verticalCenter }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: win.focusText; color: win.ink; font.family: win.pal.uiFont; font.pixelSize: Math.max(10, win.textPx - 2); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                }
                Breath { target: focusRow; active: win.breathe && focBox.on && !win.focusPaused && !win.vert; low: 0.55; period: 3200 }
                Breath { target: focusCol; active: win.breathe && focBox.on && !win.focusPaused && win.vert; low: 0.55; period: 3200 }
                Column {
                    id: focusCol
                    visible: win.vert
                    anchors.centerIn: parent
                    spacing: 2
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; text: String.fromCodePoint(0xF051B); color: win.ac; font.family: win.pal.font; font.pixelSize: win.icoH }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; width: notch.bh; horizontalAlignment: Text.AlignHCenter; text: win.focusText; color: win.ink; font.family: win.pal.uiFont; font.pixelSize: Math.max(9, win.textPx - 4); font.weight: Font.Medium }
                }
            }
        }

        Component { id: cBgApps
            Item {
                id: bgBox
                function edgeTap() { win.popBg(bgBox) }
                readonly property real aLen: win.bgCount > 0 ? (win.vert ? bgIco.implicitHeight : bgIco.implicitWidth) : 0
                implicitWidth: win.vert ? notch.bh : aLen
                implicitHeight: win.vert ? aLen : notch.bh
                clip: true
                Item {
                    id: bgRow
                    anchors.centerIn: parent
                    width: bgIco.implicitWidth
                    height: bgIco.implicitHeight
                    transform: PressShrink { pal: win.pal; area: bgMa }
                    Breath { target: bgRow; active: win.breathe && win.bgCount > 0; low: 0.5; period: 2600 }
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
                MouseArea { id: bgMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.popBg(bgBox) }
            }
        }

        // OS / Distro logo (opens launcher on click, Caelestia style)
        Component { id: cLogo
            Item {
                id: logoBox
                function edgeTap() { win.logoClicked() }
                readonly property int lg: win.rail ? win.rm.logo : win.icoH       // the arch logo does not grow with the other rail icons
                // a split rail: the box is as wide as the logo, so the space to the pill's end and to the next widget is the same everywhere
                implicitWidth: win.vert ? notch.bh : lg + (win.splitRail ? 4 : (win.rail ? 14 : 8))
                implicitHeight: win.vert ? lg + (win.splitRail ? 4 : (win.rail ? 14 : 8)) : notch.bh
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(notch.bh - 4, lg + (win.rail ? 14 : 12))
                    height: width
                    radius: width / 2
                    color: logoMa.containsMouse ? Qt.alpha(win.ac, 0.16) : "transparent"
                    transform: PressShrink { pal: win.pal; area: logoMa }
                    Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        anchors.centerIn: parent
                        text: String.fromCodePoint(0xF08C7)
                        color: logoMa.containsMouse ? win.ac : notch.railTint
                        font.family: win.pal.font
                        font.pixelSize: win.rail ? lg + 2 : Math.round(win.icoH * 1.1)
                        Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    }
                }
                MouseArea {
                    id: logoMa
                    anchors.fill: parent
                    anchors.margins: win.splitRail ? -6 : 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.logoClicked()
                }
            }
        }

        // Power button (opens session/power menu on click, Caelestia style)
        Component { id: cPower
            Item {
                id: pwrBox
                function edgeTap() { win.powerClicked() }
                readonly property color tone: win.ac
                // a split rail: the box is only as wide as the symbol (centred by what is drawn), like the battery and the Wi-Fi icon next to
                // it, so the gaps between them are all the same (it used to keep 14 px of slack, which put it too far from the battery)
                implicitWidth: win.vert ? notch.bh : (win.splitRail ? pwrIco.inkW : (win.rail ? win.icoH + 14 : pwrIco.inkW))
                implicitHeight: win.vert ? (win.splitRail ? pwrIco.height + 4 : win.icoH + (win.rail ? 14 : 8)) : notch.bh
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(notch.bh - 4, win.icoH + (win.rail ? 14 : 12))
                    height: width
                    radius: width / 2
                    // no ring or disc around the symbol: it is just the symbol, and a soft tint only while the pointer is on it
                    color: pwrMa.containsMouse ? Qt.alpha(pwrBox.tone, 0.16) : "transparent"
                    transform: PressShrink { pal: win.pal; area: pwrMa }
                    border.width: 0
                    border.color: "transparent"
                    Behavior on color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    Behavior on border.color { ColorAnimation { duration: win.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    InkIcon {
                        id: pwrIco
                        anchors.centerIn: parent
                        width: inkW
                        glyph: String.fromCodePoint(0xF0425)
                        color: pwrBox.tone
                        fontFamily: win.pal.font
                        px: win.rail ? win.rm.powerPx : Math.round(win.icoH * 1.05)
                    }
                }
                MouseArea {
                    id: pwrMa
                    anchors.fill: parent
                    anchors.margins: (win.splitRail || !win.rail) ? -7 : 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.powerClicked()
                }
            }
        }

        // widget id -> component
        function comp(id) {
            switch (id) {
            case "logo": return cLogo
            case "power": return cPower
            case "workspaces": return cWorkspaces
            case "specials": return cSpecials
            case "music": return cMusic
            case "clock": return cClock
            case "date": return cDate
            case "stats": return cStats
            case "status": return cStatus
            case "wifi": return cWifi
            case "bluetooth": return cBluetooth
            case "battery": return cBattery
            case "caffeine": return cCaffeine
            case "numlock": return cNumLock
            case "focus": return cFocus
            case "bgapps": return cBgApps
            }
            return null
        }

        // one place for one widget (padding, capsule, hidden while it has nothing to show)
        Component { id: slotDelegate
            BarSlot { bar: win; host: notch }
        }

        // ---- the three places: left = the start of the bar, middle = always centred, right = the end of the bar
        // split rail: one floating pill behind each place (the left / middle / right zones, drawn upright, not turned)
        Repeater {
            model: win.splitRail ? [leftZone, midBox, rightZone] : []
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property real endPad: 6 + win.zonePad          // the air between the pill's rounded end and the first widget
                opacity: (index === 1 && win.seedHidden) ? 0 : 1
                Behavior on opacity { SequentialAnimation { PauseAnimation { duration: win.seedHidden ? 0 : Math.round(win.pal.dClose * 0.65) } NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } }
                visible: !win.islands && modelData.along > 0
                x: win.vert ? modelData.x : modelData.x - endPad
                y: win.vert ? modelData.y - endPad : modelData.y
                width: win.vert ? win.bt : modelData.along + endPad * 2
                height: win.vert ? modelData.along + endPad * 2 : win.bt
                radius: Math.min(width, height) / 2
                color: notch.fillCol
                // Lucid-style motion: pills glide to a new size and place on the emphasized-decel curve
                readonly property int glide: Math.round(320 * win.pal.motion)
                Behavior on x { NumberAnimation { duration: glide; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] } }
                Behavior on y { NumberAnimation { duration: glide; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] } }
                Behavior on width { NumberAnimation { duration: glide; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] } }
                Behavior on height { NumberAnimation { duration: glide; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] } }
                Jelly { target: parent; pal: win.pal; originY: 0.5 }       // squash and stretch while the pill glides (Jelly.qml)
                border.width: win.pal.calm ? 0 : 1
                border.color: win.pal.line
            }
        }
        BarFlow {
            id: leftZone
            vert: win.vert
            spacing: win.zoneGap
            model: win.lay.left
            delegate: slotDelegate
            x: win.vert ? notch.crossOff : notch.at.left
            y: win.vert ? notch.at.left : notch.crossOff
        }
        Item {
            id: midBox
            readonly property real along: midZone.along + (liveStats.visible ? (midZone.along > 0 ? win.midGap : 0) + liveStats.along : 0)
            width: win.vert ? win.bt : along
            height: win.vert ? along : win.bt
            x: win.vert ? notch.crossOff : notch.at.center
            y: win.vert ? notch.at.center : notch.crossOff
            opacity: win.seedHidden ? 0 : 1
            Behavior on opacity { SequentialAnimation { PauseAnimation { duration: win.seedHidden ? 0 : Math.round(win.pal.dClose * 0.65) } NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } }
            BarFlow {
                id: midZone
                vert: win.vert
                spacing: win.midGap
                model: win.lay.center
                delegate: slotDelegate
            }
            // live stats: slide out while the pointer is on the bar (Settings > Bar > When you hover the bar = Live stats).
            // Not shown when the Stats widget is already placed on the bar: that one is always there.
            Item {
                id: liveStats
                readonly property bool want: win.showStats && !BL.hasId(win.lay, "stats")
                property real p: want ? 1 : 0
                Behavior on p { NumberAnimation { duration: win.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: win.pal.curve } }
                readonly property real along: Math.round(p * statsLd.along)
                x: win.vert ? 0 : midZone.along + (midZone.along > 0 ? win.midGap : 0)
                y: win.vert ? midZone.along + (midZone.along > 0 ? win.midGap : 0) : 0
                width: win.vert ? win.bt : along
                height: win.vert ? along : win.bt
                visible: want || p > 0.01
                clip: true
                opacity: p
                Loader {
                    id: statsLd
                    sourceComponent: cStats
                    readonly property real along: item ? (win.vert ? item.implicitHeight : item.implicitWidth) : 0
                }
            }
        }
        BarFlow {
            id: rightZone
            vert: win.vert
            spacing: win.rightGap
            model: win.lay.right
            delegate: slotDelegate
            x: win.vert ? notch.crossOff : notch.at.right
            y: win.vert ? notch.at.right : notch.crossOff
        }
    }

    // ------------------------------------------------------------------ data helpers (same lists as NotchBar.qml)
    readonly property var specials: [
        { name: "special", glyph: 0xF04CE },
        { name: "music", glyph: 0xF075A },
        { name: "sysmon", glyph: 0xF04C5 },
        { name: "communication", glyph: 0xF0361 },
        { name: "todo", glyph: 0xF05E0 }
    ]
    readonly property int specCount: {
        var n = 0
        for (var i = 0; i < specials.length; i++)
            if (activeSpecial === specials[i].name || hasSpecial(specials[i].name)) n++
        return n
    }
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
    function hasSpecial(n) {
        var l = Hyprland.workspaces.values
        for (var i = 0; i < l.length; i++) if (l[i].name === "special:" + n) return wsWindows(l[i]) > 0
        return false
    }
}
