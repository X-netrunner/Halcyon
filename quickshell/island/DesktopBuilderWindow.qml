import QtQuick
import Quickshell
import QtQuick.Effects
import QtQuick.Layouts
import "DeskSpots.js" as DS
import "WidgetData.js" as WD

// The desktop builder window (Settings > Appearance > Desktop builder > "Open ..."). A dimmed overlay with one card on it.
//   Left:   a picture of the screen (it takes most of the card): the wallpaper (or the plain background), its blur, the moving
//           stars and the four corners with the box that opens from each: click a box, then the corner you want it in.
//           (The widgets are not in the picture: "Place them on the desktop" puts them right on the real screen.)
//   Right:  wallpaper on / off + blur + background, the moving stars, the corner of each box, the notification trigger.
// The switch in the header picks WHICH screen you build: the desktop, or the lock screen (its background, blur and tint, its constellations
// and splash, the built-in and your own widgets, and the same "Open the widget builder" / "Place them" buttons, aimed at the lock screen).
// Every change is saved and applied to the real desktop at once (it emits changed(key, value); Settings writes "opt:<key>").
Item {
    id: root
    property var pal
    property bool open: false
    property var opt: ({})
    property string wallpaperPath: ""
    property bool globalClick: false     // Settings > Edge boxes: what a box with no own choice does (see DS.trig)
    property string target: "desktop"    // "desktop" or "lock" (Settings dbTarget); the header switch also offers "login", which Settings answers by opening the Login screen builder
    readonly property bool lockT: target === "lock"
    signal changed(string key, var value)
    signal closed()
    signal tabPicked(string k)        // the tab strip: Settings.qml (switchBuilder) opens that builder
    signal targetPicked(string t)
    signal openWidgets(string which)     // the Widget builder (how each widget looks); which = "desktop" or "lock"
    signal editDesktop(string which)     // place the widgets right on that screen

    readonly property bool wallOn: !opt || opt.deskWall !== false
    // the live wallpaper replaces the picture on the desktop, so the preview shows it too (the sky itself, or a video's still)
    readonly property bool liveOn: !!opt && opt.deskLive === "on"
    readonly property string livePick: (opt && opt.deskLivePick) || "sky"
    readonly property string liveStill: liveOn && livePick !== "sky" ? Quickshell.env("HOME") + "/.cache/island/live-thumbs/" + Qt.md5(livePick) + ".jpg" : ""
    readonly property real blurAmt: Math.max(0, Math.min(1, (opt && opt.deskBlur !== undefined ? Number(opt.deskBlur) : 0) / 100))
    readonly property string bgKind: (opt && opt.deskBg) || "theme"
    // Dim the wallpaper so the widgets read (the same setting as Settings > Widget builder: opt.widgetDim / widgetDimAmt)
    readonly property string dimMode: (opt && opt.widgetDim) || "wall"
    readonly property real dimAmt: Math.max(0.1, Math.min(0.8, opt && opt.widgetDimAmt !== undefined ? Number(opt.widgetDimAmt) : 0.35))
    readonly property bool starsOn: !!opt && opt.deskStars === true
    readonly property var spots: DS.normalize(opt ? opt.boxSpots : null)
    readonly property var wlayout: WD.normalize(opt ? opt.deskWidgets : null)
    readonly property string barStyle: (opt && opt.barStyle) || "island"
    readonly property string widgetMode: (opt && opt.deskNotes) || "off"       // off | notes | both
    property string pick: ""                       // (kept for Esc)
    property string sec: ""                        // the section whose side panel is open
    onTargetChanged: sec = ""
    // ---- the lock screen (Lock.qml; the defaults are shell.qml's)
    readonly property bool lockWall: !!opt && opt.lockBg === "wallpaper"
    readonly property real lockBlurAmt: Math.max(0, Math.min(1, num("lockBlur", 40) / 64))
    readonly property real lockTint: Math.max(0, Math.min(0.95, num("lockTint", 0.55)))
    readonly property var lockLayout: WD.normalizeFor(opt ? opt.lockDeskWidgets : null, "lock")
    readonly property bool lockOwnOn: WD.isOn(opt, "lock")
    readonly property bool starsMaster: !opt || opt.stars !== false
    readonly property bool splashMaster: !opt || opt.splash !== false
    function flag(k, d) { return opt && opt[k] !== undefined ? opt[k] === true : d }
    readonly property var lockResetValues: ({ lockBg: "solid", lockBlur: 40, lockTint: 0.55, lockWidgets: false, lockSwitch: false,
                                              lockDeskWidgetsOn: true, starsLock: true, splashLock: true, splashUnlock: true })

    function num(k, d) { return opt && opt[k] !== undefined ? Number(opt[k]) : d }
    function put(k, v) { root.changed(k, v) }
    // Sliders send a value for every pixel of a drag, and every value rewrites the shared options (and re-blurs the real
    // wallpaper). putLive passes the first one at once, then at most one every 70 ms, always ending on the last value.
    property var pending: ({})
    function putLive(k, v) {
        if (liveT.running) { var p = pending; p[k] = v; pending = p; return }
        root.changed(k, v)
        liveT.start()
    }
    Timer {
        id: liveT
        interval: 70
        onTriggered: {
            var p = root.pending
            root.pending = ({})
            var any = false
            for (var k in p) { root.changed(k, p[k]); any = true }
            if (any) liveT.start()
        }
    }
    function flushLive() {
        var p = root.pending
        root.pending = ({})
        for (var k in p) root.changed(k, p[k])
    }
    function moveBox(id, corner) { root.put("boxSpots", DS.move(opt ? opt.boxSpots : null, id, corner)); root.pick = "" }
    function resetAll() {
        liveT.stop(); root.pending = ({})
        for (var k in DS.resetValues) put(k, DS.resetValues[k])
        put("boxSpots", DS.clone(DS.defaults))
        put("boxTrig", ({}))
        put("boxZone", ({}))
        root.pick = ""
    }
    function resetLock() {
        liveT.stop(); root.pending = ({})
        for (var k in lockResetValues) put(k, lockResetValues[k])
    }

    opacity: open ? 1 : 0
    visible: opacity > 0.01
    focus: open
    Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    onOpenChanged: { if (open) { pick = ""; sec = ""; Qt.callLater(function () { root.forceActiveFocus() }) } else flushLive() }
    Component.onCompleted: if (open) Qt.callLater(function () { root.forceActiveFocus() })
    Keys.onPressed: function (e) { if (e.key === Qt.Key_Escape) { if (root.sec !== "") root.sec = ""; else root.closed(); e.accepted = true } }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.pal.bg, root.pal.bwScrim)
        MouseArea { anchors.fill: parent; onClicked: root.closed() }
    }


    // ---- the settings panel is its own panel beside the card: the card keeps its size (the preview is never made smaller); when the
    // two do not fit side by side the card slides left to make room, and only then does the panel overlap the card's right edge
    readonly property real sideGap: 12
    readonly property real sideEdge: 12
    readonly property real cardX0: Math.max(0, (width - card.width) / 2)
    // with the panel open the card and the panel are centred on the screen as one pair (the same room left of the card and right of the
    // panel); only when the pair is wider than the screen does the card sit at the edge gap
    readonly property real pairX0: Math.max(sideEdge, (width - (card.width + sideGap + panel.panelW)) / 2)
    readonly property real cardShift: Math.max(0, cardX0 - pairX0)

    Glass {
        id: card
        pal: root.pal
        x: Math.round(root.cardX0 - root.cardShift * panel.prog)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(parent.width - root.pal.bwSideGap * 2, root.pal.bwMaxW)
        height: Math.min(parent.height - root.pal.bwVertGap, root.pal.bwMaxH)
        radius: root.pal.rXl
        opacityBody: root.pal.solid ? 1 : root.pal.bwBody
        border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.35)
        scale: root.open ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
        MouseArea { anchors.fill: parent; onPressed: m => { root.forceActiveFocus(); m.accepted = true } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.pal.bwPad
            spacing: root.pal.bwGap

            // ---- header (WinHeader: the same in every window)
            WinHeader {
                pal: root.pal
                glyph: root.lockT ? 0xF033E : 0xF0379
                title: root.lockT ? "Lock screen builder" : "Desktop builder"
                leading: [
                    // the same Desktop | Lock screen switch as in the Widget builder's header (the two cards under the picture do the same)
                    SegSwitch {
                        pal: root.pal
                        options: [{ k: "desktop", t: "Desktop" }, { k: "lock", t: "Lock screen" }, { k: "login", t: "Login screen" }]
                        current: root.target
                        onPicked: k => { if (k !== root.target) { root.pick = ""; root.flushLive(); root.targetPicked(k) } }
                    },
                    CalmIconBtn { pal: root.pal; glyph: 0xF0450; tip: root.lockT ? "Reset the lock screen" : "Reset the desktop"; onClicked: root.lockT ? root.resetLock() : root.resetAll() } ]
                onClosed: root.closed()
            }

            BuilderTabs { pal: root.pal; current: "desktop"; onPicked: k => root.tabPicked(k) }

            // ---- the preview takes the whole window; every section opens in a side panel over its right edge
            Item {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                // the screen is as big as the free space allows; the panel takes its share while it is open
                // the section menu is a column on the right; the screen picture takes the room to its left
                // three equal gaps: stage edge | preview | menu | stage edge (so it is centred and the gap is the same left and right)
                readonly property real railW: 184
                readonly property real availW: width - 3 * 28 - railW
                readonly property real availH: height - 56 - 26
                Rectangle {
                    anchors.fill: parent
                    radius: root.pal.rLg
                    color: Qt.alpha(root.pal.bg, 0.55)
                    border.width: root.pal.calm ? 0 : 1
                    border.color: root.pal.lineTint
                }
                Row {
                    anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 16
                    spacing: 8
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: root.pal.cap("PREVIEW"); color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.calm ? 12 : 10; font.letterSpacing: root.pal.calm ? 0.1 : 0.8 }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: Math.round(root.width) + " \u00d7 " + Math.round(root.height); color: Qt.alpha(root.pal.muted, 0.75); font.family: root.pal.uiFont; font.pixelSize: root.pal.calm ? 12 : 10 }
                }
                    // the screen, at the real aspect ratio (as big as it can be with the dock below it)
                    Item {
                        id: scr
                        readonly property real ratio: Math.max(0.5, root.width) / Math.max(0.5, root.height)
                        width: Math.max(40, Math.min(stage.availW, stage.availH * ratio))
                        height: width / ratio
                        x: Math.round((stage.width - width - stage.railW) / 3)
                        y: Math.round((stage.height - height) / 2)
                        readonly property real k: width / Math.max(1, root.width)      // preview scale

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            clip: true
                            color: "#000000"
                            border.width: root.pal.calm ? 0 : 1
                            border.color: root.pal.lineTint

                            // plain background (wallpaper off)
                            Rectangle {
                                anchors.fill: parent
                                color: root.bgKind === "black" ? "#000000" : root.pal.bg
                                gradient: root.bgKind === "gradient" ? pvGrad : null
                                Gradient {
                                    id: pvGrad
                                    GradientStop { position: 0.0; color: root.pal.bg }
                                    GradientStop { position: 1.0; color: Qt.tint(root.pal.bg, Qt.alpha(root.pal.accent, 0.30)) }
                                }
                            }
                            // the wallpaper, small (decoded at preview size, not the real one), blurred like the real thing
                            Image {
                                id: pvImg
                                anchors.fill: parent
                                anchors.margins: -Math.round(root.blurAmt * 56 * scr.k)
                                visible: root.wallOn && source.toString() !== "" && !(root.liveOn && root.livePick === "sky")
                                source: (root.open && root.wallOn && (root.liveStill || root.wallpaperPath) !== "") ? "file://" + encodeURI(root.liveStill || root.wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                                sourceSize: Qt.size(640, 400)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                layer.enabled: root.blurAmt > 0.001
                                layer.effect: MultiEffect { blurEnabled: true; blurMax: 64; blur: root.blurAmt; autoPaddingEnabled: false }
                            }
                            Loader {
                                anchors.fill: parent
                                active: root.open && !root.lockT && root.liveOn && root.livePick === "sky"
                                sourceComponent: LiveSky { pal: root.pal; showWord: !root.opt || root.opt.deskLiveWord !== false }
                            }
                            // Dim the wallpaper (whole picture), as the desktop draws it (Wallpaper.qml)
                            Rectangle {
                                anchors.fill: parent
                                visible: root.wallOn && !root.lockT && root.dimMode === "wall"
                                color: "black"
                                opacity: root.dimAmt
                            }
                            DesktopStars {
                                anchors.fill: parent
                                pal: root.pal
                                opt: root.opt
                                previewScale: Math.max(0.35, scr.k * 1.6)
                                visible: root.open && !root.lockT
                            }

                            // ---- the lock screen: the theme colour, or the wallpaper blurred under the tint sheet (Lock.qml), and its furniture
                            Item {
                                anchors.fill: parent
                                visible: root.lockT
                                Rectangle { anchors.fill: parent; color: root.pal.bg }
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: -Math.round(root.lockBlurAmt * 56 * scr.k)
                                    visible: root.lockWall && source.toString() !== ""
                                    source: (root.open && root.lockT && root.lockWall && root.wallpaperPath !== "") ? "file://" + encodeURI(root.wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                                    sourceSize: Qt.size(640, 400)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    layer.enabled: root.lockBlurAmt > 0.001
                                    layer.effect: MultiEffect { blurEnabled: true; blurMax: 64; blur: root.lockBlurAmt; autoPaddingEnabled: false }
                                }
                                Rectangle { anchors.fill: parent; visible: root.lockWall; color: root.pal.bg; opacity: root.lockTint }
                                // the same places DesktopEditor.qml outlines (Lock.qml: the clock at 16 % of the height, the password box from 52 %)
                                Rectangle {
                                    x: (parent.width - width) / 2; y: parent.height * 0.16
                                    width: 360 * scr.k; height: 170 * scr.k; radius: 16 * scr.k
                                    color: "transparent"; border.width: 1; border.color: Qt.alpha(root.pal.text, 0.35)
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: Qt.formatTime(new Date(), "hh:mm"); color: Qt.alpha(root.pal.text, 0.75); font.family: root.pal.uiFont; font.pixelSize: Math.max(10, 64 * scr.k); font.weight: Font.Light }
                                }
                                Rectangle {
                                    x: (parent.width - width) / 2; y: parent.height * 0.52
                                    width: 340 * scr.k; height: 210 * scr.k; radius: 16 * scr.k
                                    color: "transparent"; border.width: 1; border.color: Qt.alpha(root.pal.text, 0.35)
                                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "password"; color: Qt.alpha(root.pal.text, 0.5); font.family: root.pal.uiFont; font.pixelSize: Math.max(8, 13 * scr.k) }
                                }
                                // your own lock screen widgets, as boxes about where they sit (linked ones by their own place; the exact
                                // spot and size: "Place them on the lock screen")
                                Repeater {
                                    model: root.lockOwnOn ? root.lockLayout.items.filter(function (it) { return it.off !== true }) : []
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property var t: WD.typeOf(modelData.type)
                                        readonly property real rw: (t ? t.size[0] : 160) * modelData.scale
                                        readonly property real rh: (t ? t.size[1] : 60) * modelData.scale
                                        x: WD.posX(modelData, root.width, rw, 24) * scr.k
                                        y: WD.posY(modelData, root.height, rh, 24, 24) * scr.k
                                        width: Math.max(6, rw * scr.k); height: Math.max(6, rh * scr.k)
                                        radius: 4
                                        color: Qt.alpha(root.pal.accent, 0.18); border.width: 1; border.color: Qt.alpha(root.pal.accent, 0.6)
                                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; width: parent.width - 4; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: WD.nameOf(modelData.type); color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: Math.max(7, 11 * scr.k) }
                                    }
                                }
                            }

                            // a click on the picture opens its section (the tags above it take their own clicks)
                            MouseArea { anchors.fill: parent; z: 1; cursorShape: Qt.PointingHandCursor; onClicked: root.sec = (root.sec === (root.lockT ? "lbg" : "wall") ? "" : (root.lockT ? "lbg" : "wall")) }

                            // ---- the boxes: each one is drawn as the card it really is; drag it to any place on any edge, that is where the box wakes (hover / click)
                            // and opens from. A box on its own corner = the default (double-click puts it back).
                            Repeater {
                                model: root.lockT ? [] : DS.order
                                delegate: DeskBoxMock {
                                    id: tag
                                    required property string modelData
                                    readonly property var zone: DS.zoneOf(root.opt, modelData)
                                    readonly property string corner: (root.spots && root.spots[modelData]) || "tr"
                                    property string dEdge: ""
                                    property real dPos: 0
                                    readonly property string edge: dragging ? dEdge : (zone ? zone.edge : (corner.charAt(0) === "t" ? "top" : "bottom"))
                                    readonly property real pos: dragging ? dPos : (zone ? zone.pos : (corner.charAt(1) === "l" ? 0 : 1))
                                    pal: root.pal
                                    kind: modelData
                                    mode: DS.modeOf(root.opt)
                                    title: DS.nameFor(root.opt, modelData)
                                    lit: zone !== null || dragging
                                    z: dragging ? 9 : 8
                                    // the box as it will come out: flush with its edge, at its place along it (the same rule the real box uses, DS.along)
                                    width: Math.max(72, scr.width * 0.215)
                                    height: Math.max(84, scr.height * 0.40)
                                    x: edge === "left" ? 4 : edge === "right" ? scr.width - width - 4 : DS.along(pos, scr.width, width, 6)
                                    y: edge === "top" ? 4 : edge === "bottom" ? scr.height - height - 4 : DS.along(pos, scr.height, height, 6)
                                    Behavior on x { enabled: !tag.dragging; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                    Behavior on y { enabled: !tag.dragging; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                    property string dCorner: ""      // the corner the pointer is in while carrying ("" = on an edge)
                                    function follow(mx, my) {
                                        var q = tagMa.mapToItem(scr, mx, my)
                                        var nx = Math.max(0, Math.min(1, q.x / scr.width)), ny = Math.max(0, Math.min(1, q.y / scr.height))
                                        // near a corner: snap to that corner itself (it is a corner move, the box swaps with the one there)
                                        var cx = nx < 0.2 ? "l" : (nx > 0.8 ? "r" : ""), cy = ny < 0.2 ? "t" : (ny > 0.8 ? "b" : "")
                                        if (cx !== "" && cy !== "") {
                                            dCorner = cy + cx
                                            dEdge = cy === "t" ? "top" : "bottom"
                                            dPos = cx === "l" ? 0 : 1
                                            return
                                        }
                                        dCorner = ""
                                        var d = { left: q.x, right: scr.width - q.x, top: q.y, bottom: scr.height - q.y }
                                        var best = "top"
                                        for (var e in d) if (d[e] < d[best]) best = e
                                        dEdge = best
                                        var f = (best === "top" || best === "bottom") ? nx : ny
                                        dPos = Math.max(0, Math.min(1, f))
                                    }
                                    MouseArea {
                                        id: tagMa
                                        anchors.fill: parent
                                        cursorShape: Qt.SizeAllCursor
                                        property bool moved: false
                                        preventStealing: true
                                        onPressed: m => { moved = false; tag.dCorner = "" }
                                        onPositionChanged: m => {
                                            if (!pressed) return
                                            moved = true
                                            if (!tag.dragging) tag.dragging = true
                                            tag.follow(m.x, m.y)
                                        }
                                        onClicked: if (!moved) root.sec = "boxes"
                                        onReleased: {
                                            if (!tag.dragging) return
                                            var e = tag.dEdge, f = tag.dPos, c = tag.corner, dc = tag.dCorner
                                            tag.dragging = false
                                            tag.dCorner = ""
                                            // dropped in a corner: clear its wake spot and move the box to that corner for real
                                            if (dc !== "") {
                                                root.put("boxZone", DS.setZone(root.opt, tag.modelData, "", 0))
                                                if (dc !== c) root.moveBox(tag.modelData, dc)
                                                return
                                            }
                                            var cl = c.charAt(1) === "l", ct = c.charAt(0) === "t"
                                            var home = ((e === (ct ? "top" : "bottom")) && (cl ? f < 0.05 : f > 0.95))
                                                    || ((e === (cl ? "left" : "right")) && (ct ? f < 0.05 : f > 0.95))
                                            root.put("boxZone", home ? DS.setZone(root.opt, tag.modelData, "", 0) : DS.setZone(root.opt, tag.modelData, e, f))
                                        }
                                        onCanceled: { tag.dragging = false; tag.dCorner = "" }
                                        onDoubleClicked: root.put("boxZone", DS.setZone(root.opt, tag.modelData, "", 0))
                                    }
                                }
                            }
                        }
                    }
                // the sections
                SecRail {
                    pal: root.pal
                    vertical: true
                    x: Math.round(scr.x * 2 + scr.width)
                    y: Math.round(scr.y + (scr.height - height) / 2)
                    items: root.lockT
                        ? [{ k: "lbg", t: "Background", g: 0xF03D8 }, { k: "lstars", t: "Stars", g: 0xF06B0 }, { k: "lwid", t: "Widgets", g: 0xF072C }, { k: "lusers", t: "Users", g: 0xF033E }]
                        : [{ k: "wall", t: "Wallpaper", g: 0xF0379 }, { k: "stars", t: "Stars", g: 0xF06B0 }, { k: "bar", t: "Top bar", g: 0xF1513 },
                           { k: "widgets", t: "Widgets", g: 0xF072C }, { k: "boxes", t: "Boxes", g: 0xF009A }]
                    current: root.sec
                    onPicked: k => root.sec = (root.sec === k ? "" : k)
                }

            }
        }
    }

    // the settings panel of the picked section (its own panel beside the card)
    BuilderPanel {
        id: panel
        pal: root.pal
        x: Math.min(card.x + card.width + root.sideGap, root.width - root.sideEdge - panelW); y: card.y; height: card.height
        shown: root.sec !== ""
        key: root.sec
        title: ({ wall: "Wallpaper", stars: "Moving stars", bar: "Top bar", widgets: "Widgets", boxes: "Boxes",
                  lbg: "Lock screen background", lstars: "Stars and splash", lwid: "Lock screen widgets", lusers: "Other users" })[root.sec] || ""
        onClosed: root.sec = ""

        // ================ wallpaper
        ColumnLayout {
            visible: root.sec === "wall"
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Show the wallpaper"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.wallOn; onToggled: root.put("deskWall", !root.wallOn) }
            }
            NbSlider {
                Layout.fillWidth: true
                visible: root.wallOn
                pal: root.pal; label: "Blur"; from: 0; to: 100; unit: " %"; zeroText: "Off"
                value: root.num("deskBlur", 0)
                onPicked: v => root.putLive("deskBlur", v)
            }
            ChipRow {
                drop: true
                Layout.fillWidth: true
                visible: root.wallOn
                pal: root.pal; label: "Dim it"; labelWidth: 84
                options: [["off", "No"], ["wall", "Whole picture"], ["auto", "Behind widgets"]]
                current: root.dimMode === "widgets" ? "auto" : root.dimMode
                onPicked: id => root.put("widgetDim", id)
            }
            NbSlider {
                Layout.fillWidth: true
                visible: root.wallOn && root.dimMode !== "off"
                pal: root.pal; label: "How dark"; from: 10; to: 80; unit: " %"
                value: root.dimAmt * 100
                onPicked: v => root.putLive("widgetDimAmt", v / 100)
            }
            ChipRow {
                drop: true
                Layout.fillWidth: true
                visible: !root.wallOn
                pal: root.pal; label: "Background"; labelWidth: 84
                options: [["theme", "Theme colour"], ["black", "Black"], ["gradient", "Gradient"]]
                current: root.bgKind
                onPicked: id => root.put("deskBg", id)
            }
        }

        // ================ moving stars
        ColumnLayout {
            visible: root.sec === "stars"
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Moving stars on the desktop"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.starsOn; onToggled: root.put("deskStars", !root.starsOn) }
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.starsOn
                spacing: 10
                NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Amount"; from: 10; to: 250; unit: ""; value: root.num("deskStarCount", 70); onPicked: v => root.putLive("deskStarCount", v) }
                NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Speed"; from: 10; to: 400; unit: " %"; value: root.num("deskStarSpeed", 1) * 100; onPicked: v => root.putLive("deskStarSpeed", v / 100) }
                NbSlider { Layout.fillWidth: true; pal: root.pal; label: "Size"; from: 50; to: 300; unit: " %"; value: root.num("deskStarSize", 1) * 100; onPicked: v => root.putLive("deskStarSize", v / 100) }
                ChipRow {
                    drop: true
                    Layout.fillWidth: true
                    pal: root.pal; label: "Direction"; labelWidth: 84
                    options: [["right", "Right"], ["left", "Left"], ["up", "Up"], ["down", "Down"], ["diag", "Diagonal"]]
                    current: (root.opt && root.opt.deskStarDir) || "right"
                    onPicked: id => root.put("deskStarDir", id)
                }
                ChipRow {
                    drop: true
                    Layout.fillWidth: true
                    pal: root.pal; label: "Colour"; labelWidth: 84
                    options: [["mix", "Mixed"], ["accent", "Accent"], ["white", "White"]]
                    current: (root.opt && root.opt.deskStarTone) || "mix"
                    onPicked: id => root.put("deskStarTone", id)
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Twinkle"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                    Toggle { pal: root.pal; on: !(root.opt && root.opt.deskStarTwinkle === false); onToggled: root.put("deskStarTwinkle", (root.opt && root.opt.deskStarTwinkle === false)) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Now and then a shooting star"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                    Toggle { pal: root.pal; on: !!root.opt && root.opt.deskStarShoot === true; onToggled: root.put("deskStarShoot", !(root.opt && root.opt.deskStarShoot === true)) }
                }
            }
        }

        // ================ top bar
        ColumnLayout {
            visible: root.sec === "bar"
            Layout.fillWidth: true
            spacing: 10
            ChipRow {
                drop: true
                Layout.fillWidth: true
                pal: root.pal; label: "Bar"; labelWidth: 84
                options: [["island", "Island"], ["notch", "Notch"], ["rail", "Rail"], ["custom", "Custom"], ["off", "Off"]]
                current: root.barStyle
                onPicked: id => root.put("barStyle", id)
            }
        }

        // ================ widgets
        ColumnLayout {
            visible: root.sec === "widgets"
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Widgets on the desktop"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("deskWidgetsOn", true); onToggled: root.put("deskWidgetsOn", !root.flag("deskWidgetsOn", true)) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Pause them under windows"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("deskCoverPause", false); onToggled: root.put("deskCoverPause", !root.flag("deskCoverPause", false)) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ActionChip { Layout.fillWidth: true; Layout.preferredWidth: 1; pal: root.pal; label: "Widget builder"; onClicked: root.openWidgets(root.target) }
                ActionChip { Layout.fillWidth: true; Layout.preferredWidth: 1; pal: root.pal; label: "Place them"; onClicked: root.editDesktop(root.target) }
            }
        }

        // ================ the boxes: where they open from is set in the preview (drag a box); how they open is here
        ColumnLayout {
            visible: root.sec === "boxes"
            Layout.fillWidth: true
            spacing: 10
            ChipRow {
                drop: true
                Layout.fillWidth: true
                pal: root.pal; label: "Come out of"; labelWidth: 96
                options: [["corner", "The corner"], ["side", "The side only"]]
                current: (root.opt && root.opt.boxOut === "side") ? "side" : "corner"
                onPicked: id => root.put("boxOut", id)
            }
            ChipRow {
                drop: true
                Layout.fillWidth: true
                pal: root.pal; label: "Notif trigger"; labelWidth: 96
                options: [["edge", "Screen edge strip"], ["corner", "Corner trigger"]]
                current: (root.opt && root.opt.notifSpot === "corner") ? "corner" : "edge"
                onPicked: id => root.put("notifSpot", id)
            }
            ChipRow {
                drop: true
                Layout.fillWidth: true
                pal: root.pal; label: ((root.spots && root.spots.term && DS.cornerNames[root.spots.term]) || "Top-left") + " box"; labelWidth: 96
                options: [["terminal", "Terminal"], ["chat", "AI chat"], ["music", "Music"], ["off", "Nothing"]]
                current: (root.opt && root.opt.consoleMode === "off") ? "off"
                       : (root.opt && root.opt.consoleMode === "music") ? "music"
                       : (root.opt && (root.opt.consoleMode === "chat" || root.opt.consoleMode === "luna" || root.opt.consoleLuna === true)) ? "chat" : "terminal"
                onPicked: id => { root.put("consoleMode", id); root.put("consoleLuna", false) }
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "Opens on  ·  \"Like the rest\" is " + (root.globalClick ? "click" : "hover"); color: root.pal.muted; font.family: root.pal.uiFont; font.pixelSize: root.pal.tCap }
            Repeater {
                model: DS.order
                delegate: ChipRow {
                    drop: true
                    id: trigRow
                    required property string modelData
                    readonly property var own: root.opt && root.opt.boxTrig ? root.opt.boxTrig[modelData] : undefined
                    Layout.fillWidth: true
                    pal: root.pal
                    label: DS.nameFor(root.opt, modelData)
                    labelWidth: 120
                    options: [["default", "Like the rest"], ["hover", "Hover"], ["click", "Click"]]
                    current: own === "hover" || own === "click" ? own : "default"
                    onPicked: id => root.put("boxTrig", DS.setTrig(root.opt, trigRow.modelData, id))
                }
            }
        }

        // ================ lock screen: background
        ColumnLayout {
            visible: root.sec === "lbg"
            Layout.fillWidth: true
            spacing: 10
            ChipRow {
                drop: true
                Layout.fillWidth: true
                pal: root.pal; label: "Background"; labelWidth: 96
                options: [["solid", "Theme colour"], ["wallpaper", "Blurred wallpaper"]]
                current: root.lockWall ? "wallpaper" : "solid"
                onPicked: id => root.put("lockBg", id)
            }
            NbSlider { Layout.fillWidth: true; visible: root.lockWall; pal: root.pal; label: "Blur"; from: 4; to: 64; unit: ""; value: root.num("lockBlur", 40); onPicked: v => root.putLive("lockBlur", v) }
            NbSlider { Layout.fillWidth: true; visible: root.lockWall; pal: root.pal; label: "Tint"; from: 0; to: 95; unit: " %"; value: root.lockTint * 100; onPicked: v => root.putLive("lockTint", v / 100) }
        }

        // ================ lock screen: stars and splash
        ColumnLayout {
            visible: root.sec === "lstars"
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Constellations"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("starsLock", true); onToggled: root.put("starsLock", !root.flag("starsLock", true)) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Login splash"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("splashLock", true); onToggled: root.put("splashLock", !root.flag("splashLock", true)) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Splash when you unlock"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("splashUnlock", true); onToggled: root.put("splashUnlock", !root.flag("splashUnlock", true)) }
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                visible: !root.starsMaster || !root.splashMaster
                text: (!root.starsMaster ? "The constellations need their master switch (Settings > Appearance > Constellations). " : "")
                      + (!root.splashMaster ? "The splash needs the Splash animation switch (Settings > Lock screen)." : "")
                color: root.pal.warn; font.family: root.pal.uiFont; font.pixelSize: 10; lineHeight: 1.25; wrapMode: Text.WordWrap
            }
        }

        // ================ lock screen: widgets
        ColumnLayout {
            visible: root.sec === "lwid"
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Lock screen widgets"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.lockOwnOn; onToggled: root.put("lockDeskWidgetsOn", !root.lockOwnOn) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Built-in row (battery, Wi-Fi, media)"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody; elide: Text.ElideRight }
                Toggle { pal: root.pal; on: root.flag("lockWidgets", false); onToggled: root.put("lockWidgets", !root.flag("lockWidgets", false)) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ActionChip { Layout.fillWidth: true; Layout.preferredWidth: 1; pal: root.pal; label: "Widget builder"; onClicked: root.openWidgets(root.target) }
                ActionChip { Layout.fillWidth: true; Layout.preferredWidth: 1; pal: root.pal; label: "Place them"; onClicked: root.editDesktop(root.target) }
            }
        }

        // ================ lock screen: other users
        ColumnLayout {
            visible: root.sec === "lusers"
            Layout.fillWidth: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; Layout.fillWidth: true; text: "Switch user button"; color: root.pal.text; font.family: root.pal.uiFont; font.pixelSize: root.pal.tBody }
                Toggle { pal: root.pal; on: root.flag("lockSwitch", false); onToggled: root.put("lockSwitch", !root.flag("lockSwitch", false)) }
            }
        }
    }
}
