import QtQuick
import Quickshell
import Quickshell.Wayland
import "DeskSpots.js" as DS

// The music box: what the console corner opens when Desktop builder > "Top-left corner" is set to Music.
// The same now-playing card as the island's media page (MediaPage.qml: cover, title, artist, progress, previous / play / next, and the
// Lyrics / Queue chips), in the box that comes out of the corner. It is drawn like the other corner boxes and it never takes the keyboard.
//   hover mode: the pointer on the corner opens it, it closes a moment after the pointer leaves the corner and the box
//   click mode: a click on the corner opens it and keeps it open, a second click (or Esc) closes it
//   the console key (SUPER+backtick), `quickterm` and the IPC calls toggle it like they toggle the console
// Nothing runs while it is closed: the window is a LazyLoader-style `visible` PanelWindow that is only mapped while it slides.
Scope {
    id: root
    property var pal
    property var player: null
    property bool clickMode: false
    property string spot: "tl"
    property var origin: ({ custom: false })
    property bool fsActive: false
    signal openMusic(string tab)          // the Lyrics / Queue chips: shell.qml opens MusicMenu

    readonly property bool oSide: origin.custom === true && origin.side === true
    readonly property bool oVert: origin.custom === true && origin.side !== true
    readonly property bool atRight: origin.custom === true ? origin.atR === true : spot.charAt(1) === "r"
    readonly property bool atBottom: origin.custom === true ? origin.atB === true : spot.charAt(0) === "b"
    readonly property real oMargin: pal.frameOn ? pal.frameT + 12 : 16
    readonly property real offY: oSide ? DS.along(origin.pos, win.height, boxH + 24, oMargin) : 0
    readonly property real offX: oVert ? DS.along(origin.pos, win.width, boxW + 40, oMargin) : 0
    readonly property int boxW: 470
    readonly property int boxH: 152

    property bool open: false
    property bool pinned: false
    property bool zoneHover: false
    readonly property real reveal: open ? 1 : 0

    property bool linger: false
    onOpenChanged: { if (open) { linger = true; lingerT.stop() } else lingerT.restart() }
    Timer { id: lingerT; interval: root.pal.dSlow + 160; onTriggered: root.linger = false }
    Timer { id: closeT; interval: 550; onTriggered: if (!root.zoneHover && !root.pinned) root.close() }

    function close() { closeT.stop(); open = false; pinned = false }
    function toggle() { if (open) close(); else { closeT.stop(); open = true; pinned = true } }
    function cornerTap() { toggle() }
    // the pointer is on the corner (hover mode): open it; it closes once the pointer is off the corner and off the box
    function setHover(on) {
        if (clickMode) return
        if (on) { closeT.stop(); open = true }
        else if (!pinned) closeT.restart()
    }

    PanelWindow {
        id: win
        visible: root.linger
        anchors { top: root.oSide ? true : !root.atBottom; bottom: root.oSide ? true : root.atBottom; left: root.oVert ? true : !root.atRight; right: root.oVert ? true : root.atRight }
        implicitWidth: root.boxW + 60
        implicitHeight: root.boxH + root.pal.boxTop + 60
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "island-music"
        WlrLayershell.layer: (root.pinned && !root.pal.frameOn) ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region { item: zone }

        Item {
            id: zone
            anchors.top: root.atBottom ? undefined : parent.top
            anchors.bottom: root.atBottom ? parent.bottom : undefined
            anchors.left: root.atRight ? undefined : parent.left
            anchors.right: root.atRight ? parent.right : undefined
            anchors.topMargin: root.oSide ? root.offY : 0
            anchors.leftMargin: root.oVert ? root.offX : 0
            width: root.open ? root.boxW + 40 : 0
            height: root.open ? (root.atBottom ? box.height + root.pal.boxEdge + 24 : box.y + box.height + 24) : 0
            HoverHandler {
                onHoveredChanged: {
                    root.zoneHover = hovered
                    if (hovered) closeT.stop()
                    else if (!root.pinned && !root.clickMode) closeT.restart()
                }
            }

            Glass {
                id: box
                pal: root.pal
                // the same placement and slide as the AI chatbox and the console (QuickChat.qml)
                property real slide: root.reveal
                Behavior on slide { NumberAnimation { duration: root.open ? root.pal.dSlow : root.pal.dClose; easing.type: Easing.BezierSpline; easing.bezierCurve: root.open ? root.pal.curve : root.pal.curveClose } }
                joinH: root.pal.frameOn ? (root.oVert ? "" : (root.atRight ? "r" : "l")) : ""
                joinV: root.pal.frameOn ? (root.oSide ? "" : (root.oVert ? (root.atBottom ? "b" : "t") : (root.atBottom ? "b" : (root.pal.cornerOut ? "t" : "")))) : ""
                transform: Translate { y: (root.oVert ? root.pal.frameOn : (root.pal.cornerOut && !root.oSide)) ? (root.atBottom ? 1 : -1) * (1 - box.slide) * (box.height + root.pal.frameT + 40) : 0 }
                x: root.oVert ? 20
                 : root.pal.frameOn ? (root.atRight ? 40 - root.pal.frameT + (1 - slide) * (root.boxW + 40) : root.pal.frameT - (1 - slide) * (root.boxW + 40))
                                    : (root.atRight ? 18 + (1 - root.reveal) * (root.boxW * 0.5) : 22 - (1 - root.reveal) * (root.boxW * 0.5))
                y: root.oSide ? 0
                 : root.oVert ? (root.atBottom ? zone.height - (root.pal.frameOn ? root.pal.frameT : root.pal.boxEdge) - height + (root.pal.frameOn ? 0 : (1 - root.reveal) * (height + root.pal.boxEdge + 14))
                                               : (root.pal.frameOn ? root.pal.frameT : root.pal.boxTop - (1 - root.reveal) * (height + root.pal.boxTop + 14)))
                 : root.pal.frameOn ? (root.atBottom ? zone.height - root.pal.frameT - height : (root.pal.cornerOut ? root.pal.frameT : root.pal.boxTop))
                 : root.atBottom ? (zone.height - root.pal.boxEdge - height + (1 - root.reveal) * (height + root.pal.boxEdge + 14))
                                 : (root.pal.boxTop - (1 - root.reveal) * (height + root.pal.boxTop + 14))
                width: root.boxW
                height: root.boxH
                radius: root.pal.rLg
                opacityBody: 0.94
                opacity: root.pal.frameOn ? 1 : Math.min(1, root.reveal * 1.6)
                visible: root.pal.frameOn ? slide > 0.002 : opacity > 0.01
                border.color: Qt.alpha(root.pal.accent, 0.40)
                Behavior on x { enabled: !root.pal.frameOn; NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Behavior on y { enabled: !root.pal.frameOn; NumberAnimation { duration: root.pal.dSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: root.pal.curve } }
                Behavior on opacity { NumberAnimation { duration: root.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

                MediaPage {
                    anchors.fill: parent
                    pal: root.pal
                    player: root.player
                    visible: root.open
                    onOpenMusic: tab => root.openMusic(tab)
                }
            }
        }
    }
}
