import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Greys.js" as Greys

// Screenshot menu.   Super + Shift + S (the screen freezes first: `halcyon-shot.py panel`), >screenshot in the launcher, `halcyon screenshot`, or the IPC call `screenshot`.
//
// It opens in a fixed corner (the side the console is on) and the DEFAULT capture is armed at once: with Region as the default you can
// drag a rectangle the moment the keys are pressed, no click on the menu first. To take something else instead, click Window or Full
// screen in the menu (or press R / W / F): the armed capture changes on the spot. What it starts with is set in the menu itself,
// "Start with" (or D for the armed one); it is remembered by scripts/halcyon-shot.py (state/shot.json).
//
// The picking is done HERE, not by slurp: one transparent full-screen layer per screen with the menu on the one the pointer is on, so
// the menu stays clickable while a selection is armed (slurp would sit on top of it and take every click and key).
//   Region: drag a rectangle, release to take it.   Window: the window under the pointer lights up, click to take it (the list comes from
//   `halcyon-shot.py boxes`).   Full screen: click anywhere (or Enter) to take the screen the menu is on.
// The layer and the menu vanish first, then scripts/halcyon-shot.py grab does the capture (grim, with the frozen picture when wayfreeze
// is installed), so neither is in the picture. C / S / B / T pick what happens to it (Copy, Save, Both, Text), Esc or a right click closes.
//
// The recording menu is the other door (Super + Shift + R, CaptureMenu.qml); Print and Super + Shift + Print are untouched. It starts no
// process of its own that stays; the script runs once per capture and exits.
Scope {
    id: root
    property var pal
    property bool stars: true
    property string sysmode: ""
    property var starData: null
    property bool profileStars: true
    property var opt: ({})                  // the island's settings: the stars follow the Desktop builder's direction, speed and colour
    property string spot: "tl"
    property bool open: false

    property string startMode: "region"            // the default: what is armed when the menu opens (remembered by the script)
    property string mode: "region"                 // armed right now: region | window | full
    property string action: "both"                // copy | save | both | text: what the menu opens with (remembered by the script)
    property var has: ({ grim: true, "wl-copy": true, wayfreeze: true, hyprctl: true, tesseract: true })
    property string dir: ""

    readonly property bool panelRight: spot.charAt(1) !== "r"
    readonly property bool panelBottom: spot.charAt(0) === "b"
    readonly property string script: Quickshell.env("HOME") + "/.config/Halcyon/scripts/halcyon-shot.py"

    // the pointer is looked up first (a few ms) only to know WHICH screen the menu goes on; its place on that screen is the corner
    property bool pending: false
    CursorSpot {
        id: cursor
        onFound: { if (root.pending) { root.pending = false; root.open = true } }
        onFailed: { if (root.pending) { root.pending = false; root.open = true } }
    }
    readonly property string menuScreen: (cursor.known && cursor.screen !== "") ? cursor.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")

    property bool grabbing: false                  // a capture is on its way: everything is hidden, nothing may open
    function show() {
        if (grabbing) return
        confProc.running = true
        boxes = []; boxesLoaded = false
        mode = startMode                           // the default is armed from the first frame
        if (mode === "window") loadBoxes()
        pending = true
        cursor.ask()
    }
    function hide() {
        if (grabbing) return
        // closed while the pointer was still being looked up: the menu never opened, so onOpenChanged will not let the frozen screen go
        if (pending) Quickshell.execDetached(["python3", root.script, "unfreeze"])
        pending = false; cursor.cancel(); open = false
    }
    function close() { hide() }
    function toggle() { if (grabbing) return; if (open || pending) hide(); else show() }

    property bool linger: false
    onOpenChanged: if (!open) {
        if (grabbing) { linger = false; return }   // a capture: the layers go at once, the picture is taken in a moment and the script lets the screen go itself
        linger = true; lingerT.restart()
        // closed without a capture (Esc, a right click, the keys again): Super + Shift + S froze the screen before the menu opened, so let it go
        Quickshell.execDetached(["python3", root.script, "unfreeze"])
    }
    Timer { id: lingerT; interval: (root.pal ? root.pal.dMed : 300) + 80; onTriggered: root.linger = false }

    Process {
        id: confProc
        command: ["python3", root.script, "conf"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text)
                    if (d.start === "region" || d.start === "window" || d.start === "full") {
                        // the menu may be open already with another capture armed by hand: only a start that changed moves it
                        if (root.mode === root.startMode) root.mode = d.start
                        root.startMode = d.start
                    }
                    if (d.action === "copy" || d.action === "save" || d.action === "both" || d.action === "text") root.action = d.action
                    if (d.has) root.has = d.has
                    root.dir = d.dir || ""
                } catch (e) { /* keeps what it had */ }
            }
        }
    }

    function setAction(a) {
        if (a === action) return
        action = a
        Quickshell.execDetached(["python3", root.script, "set", "action", a])      // remembered for the next time
    }
    function setMode(m) {
        if (m === mode) return
        mode = m
        if (m === "window") loadBoxes()
    }
    // "Start with": what is armed when the keys are pressed. Armed now as well, so what you see is what you set.
    function setStart(m) {
        if (m !== startMode) {
            startMode = m
            Quickshell.execDetached(["python3", root.script, "set", "start", m])
        }
        setMode(m)
    }

    // the windows for Window mode, topmost first, in the layout's own numbers (one look when the mode is first needed)
    property var boxes: []
    property bool boxesLoaded: false
    function loadBoxes() { if (boxesLoaded || boxProc.running) return; boxProc.running = true }
    Process {
        id: boxProc
        command: ["python3", root.script, "boxes"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { var a = JSON.parse(text); if (Array.isArray(a)) root.boxes = a } catch (e) { /* none: nothing lights up */ }
                root.boxesLoaded = true
            }
        }
    }

    // what every target needs; a missing tool greys it out instead of failing after the click
    readonly property bool canCapture: {
        if (!has.grim) return false
        if (action !== "save" && !has["wl-copy"]) return false
        if (action === "text" && !has.tesseract) return false
        return true
    }
    readonly property string missingText: {
        var m = []
        if (!has.grim) m.push("grim")
        if (action !== "save" && !has["wl-copy"]) m.push("wl-clipboard")
        if (action === "text" && !has.tesseract) m.push("tesseract (and tesseract-data-eng)")
        return m.length ? "Missing: " + m.join(", ") : ""
    }

    // the area is picked: everything of ours disappears first (the content at once, the windows a moment later, so the compositor's
    // fade-out has nothing left to fade), then the picture is taken. args: ["-g", "x,y WxH"] or ["-o", "OUTPUT"]
    property var capArgs: []
    function grab(args) {
        if (grabbing || !canCapture) return
        capArgs = args
        grabbing = true
        hideT.restart()
        shotT.restart()
    }
    function geom(sx, sy, x, y, w, h) {
        return Math.round(sx + x) + "," + Math.round(sy + y) + " " + Math.max(1, Math.round(w)) + "x" + Math.max(1, Math.round(h))
    }
    Timer { id: hideT; interval: 90; onTriggered: root.open = false }
    Timer {
        id: shotT
        interval: 450
        onTriggered: {
            var a = root.capArgs
            root.capArgs = []
            root.grabbing = false
            if (a.length === 2) Quickshell.execDetached(["python3", root.script, "grab", root.action].concat(a))
            else Quickshell.execDetached(["python3", root.script, "unfreeze"])
        }
    }

    readonly property var targets: [
        { k: "region", t: "Region", d: "Drag an area", key: "R" },
        { k: "window", t: "Window", d: "Click a window", key: "W" },
        { k: "full", t: "Full screen", d: "This screen", key: "F" }
    ]
    readonly property var actions: [
        { k: "copy", t: "Copy", key: "C" },
        { k: "save", t: "Save", key: "S" },
        { k: "both", t: "Save and copy", key: "B" },
        { k: "text", t: "Copy text from the picture", key: "T" }
    ]
    readonly property string pickText: mode === "region" ? "Drag an area on the screen."
                                     : (mode === "window" ? "Click the window you want." : "Click anywhere, or press Enter.")
    readonly property string actionText: action === "copy" ? "Goes on the clipboard only. No file is made."
                                       : (action === "text" ? "Reads the words in the picture and copies the text. No picture is kept."
                                       : (action === "save" ? "Saved to " + dir.replace(Quickshell.env("HOME"), "~") + ". The clipboard is not touched."
                                       : "Saved to " + dir.replace(Quickshell.env("HOME"), "~") + " and copied."))

    Variants {
        model: (root.open || root.linger) ? Quickshell.screens : []
        delegate: PanelWindow {
            id: win
            required property var modelData
            readonly property bool mine: modelData.name === root.menuScreen      // the menu is on the screen the pointer was on
            screen: modelData
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            // the rule for this namespace (hyprland/rules.lua) blurs what is behind pixels more opaque than 0.25: the dim below stays
            // under that, so the screen being picked from is never blurred; only the menu's own glass is
            WlrLayershell.namespace: "island-shot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (win.mine && root.open) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Item {
                id: stage
                anchors.fill: parent
                visible: !root.grabbing                  // a capture is on its way: nothing of ours is drawn any more
                property bool ready: false
                readonly property real target: (ready && root.open) ? 1 : 0
                property real reveal: 0
                onTargetChanged: reveal = target
                Behavior on reveal { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Component.onCompleted: { ready = true; if (win.mine) Qt.callLater(function () { keys.forceActiveFocus() }) }

                // ---- the picked area, in this screen's own numbers
                readonly property real sx: win.modelData.x          // where this screen is in the layout: grim and the window list use that
                readonly property real sy: win.modelData.y
                property real ax: 0
                property real ay: 0
                property real bx: 0
                property real by: 0
                property bool dragging: false
                property int hover: -1                              // Window mode: the index in root.boxes under the pointer
                readonly property var sel: {                        // the rectangle that lights up: { x, y, w, h }, w = 0 for none
                    if (root.mode === "full") return { x: 0, y: 0, w: stage.width, h: stage.height }
                    if (root.mode === "region" && dragging)
                        return { x: Math.min(ax, bx), y: Math.min(ay, by), w: Math.abs(bx - ax), h: Math.abs(by - ay) }
                    if (root.mode === "window" && hover >= 0 && hover < root.boxes.length) {
                        var b = root.boxes[hover]
                        var x0 = Math.max(0, b.x - sx), y0 = Math.max(0, b.y - sy)
                        var x1 = Math.min(stage.width, b.x - sx + b.w), y1 = Math.min(stage.height, b.y - sy + b.h)
                        if (x1 > x0 && y1 > y0) return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 }
                    }
                    return { x: 0, y: 0, w: 0, h: 0 }
                }
                readonly property bool hasSel: sel.w > 0 && sel.h > 0
                function boxAt(x, y) {
                    var gx = sx + x, gy = sy + y, b = root.boxes
                    for (var i = 0; i < b.length; i++)
                        if (gx >= b[i].x && gx < b[i].x + b[i].w && gy >= b[i].y && gy < b[i].y + b[i].h) return i
                    return -1
                }
                function clampX(v) { return Math.max(0, Math.min(stage.width, v)) }
                function clampY(v) { return Math.max(0, Math.min(stage.height, v)) }
                Connections {
                    target: root
                    function onModeChanged() { stage.dragging = false; stage.hover = -1 }
                    function onBoxesChanged() { if (win.mine && cursor.known && root.mode === "window") stage.hover = stage.boxAt(cursor.x, cursor.y) }
                }

                // the dim: light over everything while nothing is picked, then only outside the picked area (below 0.25: no blur)
                Rectangle { anchors.fill: parent; color: Greys.black; opacity: stage.hasSel ? 0 : 0.10 * stage.reveal }
                Item {
                    anchors.fill: parent
                    visible: stage.hasSel
                    opacity: stage.reveal
                    Rectangle { x: 0; y: 0; width: parent.width; height: stage.sel.y; color: Greys.black; opacity: 0.22 }
                    Rectangle { x: 0; y: stage.sel.y + stage.sel.h; width: parent.width; height: Math.max(0, parent.height - stage.sel.y - stage.sel.h); color: Greys.black; opacity: 0.22 }
                    Rectangle { x: 0; y: stage.sel.y; width: stage.sel.x; height: stage.sel.h; color: Greys.black; opacity: 0.22 }
                    Rectangle { x: stage.sel.x + stage.sel.w; y: stage.sel.y; width: Math.max(0, parent.width - stage.sel.x - stage.sel.w); height: stage.sel.h; color: Greys.black; opacity: 0.22 }
                }
                Rectangle {
                    visible: stage.hasSel
                    x: stage.sel.x; y: stage.sel.y; width: stage.sel.w; height: stage.sel.h
                    color: root.mode === "region" ? "transparent" : Qt.alpha(root.pal.accent, 0.07)
                    border.width: 2
                    border.color: root.pal.accent
                    opacity: stage.reveal
                }
                // the size of the area while it is dragged
                Rectangle {
                    visible: root.mode === "region" && stage.dragging && stage.sel.w > 24
                    x: Math.min(stage.width - width - 4, Math.max(4, stage.sel.x))
                    y: stage.sel.y > height + 8 ? stage.sel.y - height - 6 : stage.sel.y + 6
                    width: sizeTxt.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: Qt.alpha(root.pal.bg, 0.88)
                    border.width: 1
                    border.color: root.pal.line
                    Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: sizeTxt
                        anchors.centerIn: parent
                        text: Math.round(stage.sel.w * (win.modelData.devicePixelRatio || 1)) + " \u00d7 " + Math.round(stage.sel.h * (win.modelData.devicePixelRatio || 1))
                        color: root.pal.text
                        font.family: root.pal.uiFont
                        font.pixelSize: 12
                    }
                }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;          // Window mode with nothing under the pointer yet
                    visible: root.mode === "window" && root.boxesLoaded && root.boxes.length === 0 && win.mine
                    anchors.centerIn: parent
                    text: "No window to pick here"
                    color: root.pal.text
                    font.family: root.pal.uiFont
                    font.pixelSize: 15
                }

                MouseArea {
                    id: pick
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: root.mode === "window" ? Qt.PointingHandCursor : Qt.CrossCursor
                    onPressed: m => {
                        if (m.button === Qt.RightButton) { root.hide(); return }
                        if (root.mode === "region") {
                            stage.ax = m.x; stage.ay = m.y; stage.bx = m.x; stage.by = m.y
                            stage.dragging = true
                        }
                    }
                    onPositionChanged: m => {
                        if (root.mode === "region" && stage.dragging) { stage.bx = stage.clampX(m.x); stage.by = stage.clampY(m.y) }
                        else if (root.mode === "window") stage.hover = stage.boxAt(m.x, m.y)
                    }
                    onReleased: m => {
                        if (m.button !== Qt.LeftButton || root.mode !== "region" || !stage.dragging) return
                        stage.bx = stage.clampX(m.x); stage.by = stage.clampY(m.y)
                        stage.dragging = false
                        var w = Math.abs(stage.bx - stage.ax), h = Math.abs(stage.by - stage.ay)
                        if (w < 4 || h < 4) return                   // a click, not a drag: stays armed
                        root.grab(["-g", root.geom(stage.sx, stage.sy, Math.min(stage.ax, stage.bx), Math.min(stage.ay, stage.by), w, h)])
                    }
                    onClicked: m => {
                        if (m.button !== Qt.LeftButton) return
                        if (root.mode === "full") root.grab(["-o", win.modelData.name])
                        else if (root.mode === "window") {
                            var i = stage.boxAt(m.x, m.y)
                            if (i < 0) return
                            stage.hover = i                          // a click with no move before it (the pointer was already there)
                            if (stage.hasSel) root.grab(["-g", root.geom(stage.sx, stage.sy, stage.sel.x, stage.sel.y, stage.sel.w, stage.sel.h)])
                        }
                    }
                }

                // the pill: icons only (what each one is, and its key, is in the tooltip). Bottom centre of the screen the pointer is on.
                Glass {
                    id: panel
                    transform: GrowFrom { pal: root.pal; shown: root.open && win.mine; ox: panel.width / 2; oy: panel.height }
                    visible: win.mine
                    pal: root.pal
                    width: pillRow.implicitWidth + 16
                    height: 64
                    radius: 24
                    opacityBody: root.pal.solid ? 1 : 0.90
                    border.color: root.pal.calm ? root.pal.line : Qt.alpha(root.pal.accent, 0.40)
                    opacity: stage.reveal
                    x: Math.round((stage.width - width) / 2)
                    y: stage.height - height - 56 + (1 - stage.reveal) * 16
                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.ArrowCursor; onPressed: m => { m.accepted = true } }

                    // keys only; nothing here takes text
                    Item {
                        id: keys
                        anchors.fill: parent
                        focus: true
                        Keys.onPressed: e => {
                            if (e.key === Qt.Key_Escape) { root.hide(); e.accepted = true }
                            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (root.mode === "full") root.grab(["-o", win.modelData.name]); e.accepted = true }
                            else if (e.key === Qt.Key_R) { root.setMode("region"); e.accepted = true }
                            else if (e.key === Qt.Key_W) { root.setMode("window"); e.accepted = true }
                            else if (e.key === Qt.Key_F) { root.setMode("full"); e.accepted = true }
                            else if (e.key === Qt.Key_D) { root.setStart(root.mode); e.accepted = true }
                            else if (e.key === Qt.Key_C) { root.setAction("copy"); e.accepted = true }
                            else if (e.key === Qt.Key_S) { root.setAction("save"); e.accepted = true }
                            else if (e.key === Qt.Key_B) { root.setAction("both"); e.accepted = true }
                            else if (e.key === Qt.Key_T) { root.setAction("text"); e.accepted = true }
                        }
                    }

                    Row {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: 4
                        Repeater {
                            model: root.targets
                            delegate: ShotBtn {
                                required property var modelData
                                pal: root.pal
                                icon: modelData.k
                                armed: root.mode === modelData.k
                                star: root.startMode === modelData.k
                                ok: root.canCapture
                                tip: modelData.t + "  \u00b7  " + modelData.key + (root.canCapture ? "  \u00b7  hold to start here" : "  \u00b7  " + root.missingText)
                                onClicked: root.setMode(modelData.k)
                                onHeld: root.setStart(modelData.k)
                            }
                        }
                        Rectangle { width: 1; height: 48; color: root.pal.line }
                        Repeater {
                            model: root.actions
                            delegate: ShotBtn {
                                required property var modelData
                                pal: root.pal
                                icon: modelData.k
                                armed: root.action === modelData.k
                                ok: true
                                tip: modelData.t + "  \u00b7  " + modelData.key
                                onClicked: root.setAction(modelData.k)
                            }
                        }
                        Rectangle { width: 1; height: 48; color: root.pal.line }
                        ShotBtn {
                            pal: root.pal
                            icon: "x"
                            iconSize: 18
                            tip: "Close  \u00b7  Esc"
                            onClicked: root.hide()
                        }
                    }
                }
            }
        }
    }
}
