import QtQuick
import Quickshell
import Quickshell.Wayland

// The dashboard of a RAIL bar: ONE box with three tabs, Media | Calendar | Performance (Dashboard.qml; learned from Caelestia's dashboard): the only dashboard look there is.
// It drops from the TOP edge of the screen, centred, whichever edge the rail is on (with the border around the screen it hangs from the
// border and flares into it, without it it floats a few px below the edge).
//   rest the pointer on the wake spot at the top middle of the screen (ActivationZone in shell.qml) = it opens on Calendar, in the spotlight
//   the rail itself does NOT open it (no resting near its ends, no scrolling or dragging along it): the wake spot is the only way in
//   click a tab, scroll over the tab strip, or press Left / Right to switch (Tabs style only; Settings > Bar > Dashboard style picks Tabs, Bento or Command,
//   see Dashboard.qml). Esc closes it (after a click in the box, so it has the keyboard).
// The same pages as the island's (MediaPage.qml, PerfTab.qml) are still what the island and the notch show: they grow out of the top edge
// at their own size and shell.qml's page switching is untouched. The box folds back after the pointer has left the wake spot and
// the box for Settings > Bar > "Page closes" ms (opt.pageClose; 0 = it stays until Esc / a click elsewhere).
Scope {
    id: root
    property var pal
    property var player: null
    property var cava: []                    // the six cava values (shell.qml): the ring round the cover
    property var stats: ({})
    property var gpu: ({ gpu: 0, state: "none" })
    property var specs: ({})
    property var disks: ({ disks: [] })
    property var net: ({})
    property var cal: null                   // the Calendar scope (Calendar.qml): the Calendar tab's month and events
    property string profile: "balanced"
    property string profileLabel: "Balanced"
    property bool autoPower: false
    property string autoNote: ""
    property string sysmode: ""
    property string side: "left"             // the rail's edge
    property real edge: 0                    // how far the rail's inner edge is from the screen edge (px)
    property real frameT: 0                  // thickness of the border around the screen (0 = none): the box hangs from it
    // Split islands / Bare icons on the top edge: the rectangle (screen pixels) of the middle island (CustomBar.seedRect). When it is set
    // the dashboard does not slide out of the edge: the island itself grows into the box (same glass, same left edge of the curve) and
    // folds back into it. Width 0 = no island to grow from (Capsules, Floating pill, a bar on another edge): the slide below.
    property rect seed: Qt.rect(0, 0, 0, 0)
    readonly property bool morph: seed.width > 1 && seed.height > 1
    property bool railHeld: false            // the pointer is on the rail or on the top wake spot
    property int closeMs: 600
    property string which: ""                // "" (closed) | media | cal | perf   (shell.qml reads it: perfShown)
    property bool dashStrip: false           // opt.dashStrip: the optional stat strip under the Calendar page
    readonly property bool open: which !== ""
    property bool linger: false

    signal toggleWifi()
    signal toggleBt()
    signal setProfile(string p)
    signal setAuto()
    signal openMusic(string tab)
    signal openCalendar()

    readonly property var order: ["media", "cal", "perf"]
    function show(w) { if (order.indexOf(w) < 0) return; which = w; held = true }
    function hide() { which = "" }
    // wheel / drag along the rail, Left / Right: one tab at a time (a closed box opens on Calendar first)
    function step(dir) { if (!open) { show("cal"); return } show(order[Math.max(0, Math.min(2, tabIdx + (dir < 0 ? -1 : 1)))]) }
    // the tab that is shown; while the box folds away it keeps the last one (which is "" then). Calendar is the one it opens on.
    property int tabIdx: 1
    onWhichChanged: { var i = order.indexOf(which); if (i >= 0) tabIdx = i }
    onOpenChanged: { if (open) { linger = true; lingerT.stop() } else lingerT.restart() }
    Timer { id: lingerT; interval: root.pal.dClose + 140; onTriggered: root.linger = false }

    // the box stays while the pointer is on the rail or on the box; it folds back shortly after it has left both
    property bool held: false
    property bool cardHover: false
    Timer {
        interval: root.closeMs
        running: root.open && root.closeMs > 0 && !root.railHeld && !root.cardHover
        onTriggered: root.hide()
    }

    LazyLoader {
        active: root.open || root.linger
        PanelWindow {
            id: win
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "island-railpage"
            WlrLayershell.layer: WlrLayer.Top
            // a click in the box gives it the keyboard (Esc closes it); it never takes the keyboard from the app you are typing in on its own
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            mask: Region { item: root.open ? (area.morph ? surface : clipper) : null }

            Shortcut { sequence: "Escape"; onActivated: root.hide() }
            Shortcut { sequence: "Left"; enabled: root.open; onActivated: root.step(-1) }
            Shortcut { sequence: "Right"; enabled: root.open; onActivated: root.step(1) }

            Item {
                id: area
                anchors.fill: parent

                readonly property bool morph: root.morph
                readonly property bool joined: root.pal.frameOn === true && !morph
                readonly property real gap: joined ? 0 : 8                  // hung from the border: flush; else a little away from the edge
                readonly property real fl: joined ? 16 : 0                  // how far the flares reach along the edge (Glass.qml earR)
                // 0 = folded into the top edge, 1 = out: it opens on the soft spring and folds on the closing ease
                // starts at 0 and is bound one tick later, so the box opens by growing instead of appearing already out
                property real shown: 0
                Component.onCompleted: openKick.start()
                Timer { id: openKick; interval: 16; onTriggered: area.shown = Qt.binding(function() { return root.open ? 1 : 0 }) }
                Behavior on shown {
                    NumberAnimation {
                        duration: root.open ? root.pal.dSlow : root.pal.dClose
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: root.open ? root.pal.curve : root.pal.curveClose
                    }
                }

                readonly property real dw: surface.width
                readonly property real dh: surface.height
                // the box's own size (what the dashboard needs); it glides when the dashboard style changes. The morph reads these.
                property real tw: dash.implicitWidth
                property real th: dash.implicitHeight
                Behavior on tw { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Behavior on th { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                // morph: where the box is at progress `shown` (a little past 1 while it springs open): from the island's rectangle to its
                // own, the top edge stays where the island's top is, so it only grows sideways and downwards
                readonly property real mp: shown
                readonly property real mq: Math.max(0, Math.min(1, shown))
                readonly property real mw: root.seed.width + (tw - root.seed.width) * mp
                readonly property real mh: root.seed.height + (th - root.seed.height) * mp
                readonly property real mcx: root.seed.x + root.seed.width / 2           // the island is centred on the screen, so the box stays centred
                readonly property real mx: mcx - mw / 2
                readonly property real my: root.seed.y
                readonly property real mr: Math.min(mh / 2, root.seed.height / 2 + (root.pal.rXl - root.seed.height / 2) * mq)
                // where the box rests: hung from the top edge (below the rail when the rail is on top), centred on the screen
                readonly property real bx: Math.round((area.width - dw) / 2)
                readonly property real by: (root.side === "top" ? root.edge : root.frameT) + gap

                // the window the box slides out of: the box's own rectangle (plus the flares along the rail), so it comes out of the rail
                Item {
                    id: clipper
                    clip: !area.morph
                    // morph: nothing is cut (the box is the island, growing); the mask above is the box itself
                    x: area.morph ? 0 : area.bx - area.fl
                    y: area.morph ? 0 : area.by
                    width: area.morph ? area.width : area.dw + area.fl * 2
                    height: area.morph ? area.height : area.dh
                    opacity: area.morph ? 1 : Math.min(1, area.shown * 1.8)

                    Glass {
                        id: surface
                        pal: root.pal
                        opacityBody: Math.max(0.86, root.pal.glassBarOpen)
                        radius: area.morph ? area.mr : root.pal.rXl
                        joinV: area.joined ? "t" : ""
                        jellyOn: !area.morph
                        clip: area.morph
                        // morph: the glass is the island's own pill for the first moments, so it appears at once (the bar fades its pill out)
                        opacity: area.morph ? Math.min(1, area.mq * 8) : 1
                        width: area.morph ? area.mw : dash.implicitWidth
                        height: area.morph ? area.mh : dash.implicitHeight
                        // switching the dashboard style (Tabs / Bento / Command) changes the box's size: glide to it instead of jumping
                        Behavior on width { enabled: !area.morph; NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                        Behavior on height { enabled: !area.morph; NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                        // folded: pushed up into the top edge by its own height; the clip hides the part that is above its window.
                        // (x / y are inside the clipper: sideways the flares need `fl` of room, downwards the box slides)
                        readonly property real travel: height + area.gap
                        readonly property real off: (1 - area.shown) * travel
                        x: area.morph ? area.mx : area.fl
                        y: area.morph ? area.my : -off

                        HoverHandler { onHoveredChanged: root.cardHover = hovered }

                        Dashboard {
                            id: dash
                            // morph: the dashboard keeps its own size while the box grows round it (it does not squash), and shows up
                            // once the box is wide enough to hold it
                            x: area.morph ? Math.round((surface.width - width) / 2) : 0
                            y: 0
                            width: area.morph ? area.tw : surface.width
                            height: area.morph ? area.th : surface.height
                            opacity: area.morph ? Math.max(0, Math.min(1, (area.mq - 0.38) / 0.5)) : 1
                            pal: root.pal
                            player: root.player
                            cava: root.cava
                            stats: root.stats
                            gpu: root.gpu
                            specs: root.specs
                            disks: root.disks
                            net: root.net
                            cal: root.cal
                            profile: root.profile
                            profileLabel: root.profileLabel
                            autoPower: root.autoPower
                            autoNote: root.autoNote
                            sysmode: root.sysmode
                            tab: root.tabIdx
                            open: root.open
                            showStats: root.dashStrip
                            onTabPicked: i => root.show(root.order[i])
                            onOpenCalendar: { root.hide(); root.openCalendar() }
                            onOpenMusic: tab => { root.hide(); root.openMusic(tab) }
                            onToggleWifi: root.toggleWifi()
                            onToggleBt: root.toggleBt()
                            onSetProfile: p => root.setProfile(p)
                            onSetAuto: root.setAuto()
                        }
                    }
                }
            }
        }
    }
}
