import QtQuick
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
// One tile of the "ready to place" row: the element as it will look on the bar (the real component, sample data), no words.
// Click it, then click a spot on the grid; or drag it there; or double-click to have it put where it usually goes. It can be placed as often as you like. Its name shows while the pointer rests on it.
Rectangle {
    required property var bb
    id: ch
    property string wid: ""               // the catalog id
    readonly property bool armedNow: bb.armed === wid
    readonly property bool carried: bb.dragId === wid && bb.dragFrom === "tray"
    readonly property bool hot: cma.containsMouse && bb.dragId === ""
    readonly property bool useless: wid === "specials" && bb.specOver      // "Over workspaces": they have no room of their own on the bar
    readonly property real k: Math.min(1, 88 / Math.max(1, bm.width))

    width: Math.max(56, Math.round(bm.width * k) + 28)
    height: 48
    radius: 12
    opacity: carried ? 0.3 : (useless ? 0.45 : 1)
    color: armedNow ? Qt.alpha(bb.pal.accent, 0.20) : (hot ? Qt.alpha(bb.pal.surfaceHi, 0.9) : Qt.alpha(bb.pal.surface, 0.8))
    transform: PressShrink { pal: bb.pal; area: cma; on: !carried }
    border.width: 1
    border.color: armedNow ? bb.pal.accent : (hot ? Qt.alpha(bb.pal.accent, 0.6) : bb.pal.zen ? "transparent" : bb.pal.lineSoft)
    Behavior on color { ColorAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on border.color { ColorAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on opacity { NumberAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

    BbMock { id: bm; bb: ch.bb; wid: ch.wid; flat: true; anchors.centerIn: parent; scale: ch.k }

    // a small dot while it is already on the bar
    Rectangle {
        visible: BL.count(ch.bb.cur, ch.wid) > 0
        x: parent.width - 11; y: 5
        width: 5; height: 5; radius: 2.5
        color: Qt.alpha(bb.pal.accent, 0.8)
    }

    MouseArea {
        id: cma
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: bb.dragId !== "" ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        property real sx: 0
        property real sy: 0
        property bool dragged: false
        onPressed: m => { bb.menuOpen = ""; var p = mapToItem(bb, m.x, m.y); sx = p.x; sy = p.y; dragged = false }
        onPositionChanged: m => {
            if (!pressed) return
            var p = mapToItem(bb, m.x, m.y)
            if (bb.dragId === "") {
                if (Math.abs(p.x - sx) + Math.abs(p.y - sy) > 6) { dragged = true; bb.armed = ""; bb.beginDrag(ch.wid, "tray", -1, p.x, p.y) }
            } else if (bb.dragId === ch.wid) bb.moveDrag(p.x, p.y)
        }
        onReleased: m => { if (bb.dragId === ch.wid && bb.dragFrom === "tray") bb.dropDrag() }
        onCanceled: bb.cancelDrag()
        onClicked: m => { if (!dragged) bb.armed = (bb.armed === ch.wid ? "" : ch.wid) }
        onDoubleClicked: bb.addSmart(ch.wid)        // straight to where it usually goes
        onEntered: if (bb.dragId === "") bb.hint = BL.nameOf(ch.wid) + ": " + BL.hintOf(ch.wid) + "  ·  double-click to add"
        onExited: if (bb.dragId === "") bb.hint = ""
    }
}
