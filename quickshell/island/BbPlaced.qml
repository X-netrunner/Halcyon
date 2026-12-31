import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
Item {
    required property var bb
    id: sl
    property string wid: ""                 // the instance key: "clock", "clock#2" ...
    property string zone: "left"
    property int idx: 0
    readonly property string eid: BL.baseOf(wid)
    readonly property real pad: BL.padOf(bb.cur, wid)
    readonly property real stretch: BL.stretchOf(bb.cur, wid) * 2     // the visualizer's extra length, both ends together
    readonly property bool carried: bb.dragId === wid && bb.dragFrom !== "tray"
    // hovered anywhere on it, also on its x button and end handles (they sit on top of the mouse area; using the area alone made them vanish
    // the moment the pointer reached them, which flickered)
    readonly property bool hot: hh.hovered && bb.dragId === "" && bb.resId === ""
    readonly property bool picked: bb.sel === wid
    // on a left / right bar the elements are stacked in a column: the padding is then above and below, the element is drawn as always
    // (icon first, its text to the right), and the column's width is its widest element
    readonly property bool vert: bb.vert
    // "Special workspaces > Over workspaces": the element has no icons or room of its own on the real bar (they show on the workspaces),
    // so it is not drawn here either; the workspaces element plays how they come over it
    visible: !(eid === "specials" && bb.specOver)
    height: vert ? mw.height + pad * 2 : bb.barH
    width: vert ? mw.width + 12 : mw.width + pad * 2
    opacity: carried ? 0.25 : 1
    Behavior on opacity { NumberAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

    // the box of the element with its room
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        radius: 6
        color: sma.pressed && !sl.carried ? Qt.alpha(bb.pal.accent, 0.24) : (sl.picked ? Qt.alpha(bb.pal.accent, 0.16) : (sl.hot ? Qt.alpha(bb.pal.accent, 0.10) : "transparent"))
        border.width: 1
        border.color: Qt.alpha(bb.pal.accent, sl.picked ? 0.9 : sl.hot ? 0.5 : 0)
        Behavior on color { ColorAnimation { duration: bb.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    }
    // a rail with capsules: the soft capsule the real rail puts behind the element (BarSlot.qml)
    Rectangle {
        visible: bb.rail && bb.cur.caps && bb.cur.rstyle === "capsules" && eid !== "logo" && eid !== "power" && eid !== "music"
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        radius: height / 2
        color: (bb.pal.light ? bb.pal.wash2 : bb.pal.wash2)
    }
    // the element itself (the same drawing the preview and the ready row use)
    BbMock {
        id: mw
        bb: sl.bb
        wid: sl.wid
        stretch: sl.stretch
        x: sl.vert ? 6 : sl.pad
        y: sl.vert ? sl.pad : 0
    }

    HoverHandler { id: hh }

    MouseArea {
        id: sma
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: bb.dragId !== "" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real sx: 0
        property real sy: 0
        // the wheel gives the element more or less room, one grid step a notch
        onWheel: w => { if (bb.dragId === "" && w.angleDelta.y !== 0) bb.grow(sl.wid, w.angleDelta.y > 0 ? 1 : -1) }
        onPressed: m => { bb.forceActiveFocus(); bb.menuOpen = ""; var p = mapToItem(bb, m.x, m.y); sx = p.x; sy = p.y }
        onPositionChanged: m => {
            if (!pressed || !(pressedButtons & Qt.LeftButton)) return
            var p = mapToItem(bb, m.x, m.y)
            if (bb.dragId === "") {
                if (Math.abs(p.x - sx) + Math.abs(p.y - sy) > 6) bb.beginDrag(sl.wid, sl.zone, sl.idx, p.x, p.y)
            } else if (bb.dragId === sl.wid) bb.moveDrag(p.x, p.y)
        }
        onReleased: m => { if (bb.dragId === sl.wid) bb.dropDrag() }
        onCanceled: bb.cancelDrag()
        onClicked: m => {
            if (m.button === Qt.RightButton) bb.edited(BL.remove(bb.cur, sl.wid))
            else bb.selId = (bb.sel === sl.wid ? "" : sl.wid)
        }
        onEntered: if (bb.dragId === "") bb.hint = BL.nameOf(sl.wid) + ": " + BL.hintOf(sl.wid)
        onExited: if (bb.dragId === "") bb.hint = ""
    }
    // the two ends of the element: hold one and pull to give it more room (or less, back down to its natural size). The room snaps to the grid;
    // the visualizer stretches into it with more bars, every other element keeps its size and gains space around it.
    Repeater {
        model: [-1, 1]
        delegate: Item {
            id: hd
            required property int modelData
            readonly property bool far: modelData > 0
            visible: (hh.hovered || sl.picked || bb.resId === sl.wid) && bb.dragId === ""
            x: sl.vert ? 4 : (far ? sl.width - 5 : -5)
            y: sl.vert ? (far ? sl.height - 5 : -5) : 6
            width: sl.vert ? sl.width - 8 : 10
            height: sl.vert ? 10 : sl.height - 12
            Rectangle {
                anchors.centerIn: parent
                width: sl.vert ? Math.min(parent.width, 22) : 4
                height: sl.vert ? 4 : Math.min(parent.height, 18)
                radius: 2
                color: (hma.containsMouse || hma.pressed) ? bb.pal.accent : Qt.alpha(bb.pal.accent, 0.55)
            }
            MouseArea {
                id: hma
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: sl.vert ? Qt.SizeVerCursor : Qt.SizeHorCursor
                property real s0: 0
                onPressed: m => { var p = mapToItem(bb, m.x, m.y); s0 = sl.vert ? p.y : p.x; bb.beginResize(sl.wid) }
                onPositionChanged: m => {
                    if (!pressed) return
                    var p = mapToItem(bb, m.x, m.y)
                    bb.moveResize((sl.vert ? p.y : p.x) - s0, hd.modelData)
                }
                onReleased: bb.endResize(true)
                onCanceled: bb.endResize(false)
                onEntered: if (bb.dragId === "" && bb.resId === "") bb.hint = "Pull an end of " + BL.nameOf(sl.wid) + (sl.eid === "music" ? " to make it longer" : " to give it more room")
                onExited: if (bb.dragId === "" && bb.resId === "") bb.hint = ""
            }
        }
    }
    // while pulled: how many cells it has grown by
    Rectangle {
        visible: bb.resId === sl.wid
        anchors.centerIn: parent
        width: cellT.implicitWidth + 14
        height: 18
        radius: 9
        color: Qt.alpha(bb.pal.surfaceHi, 0.95)
        border.width: 1
        border.color: bb.pal.accent
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: cellT
            anchors.centerIn: parent
            text: "+" + BL.padCells(bb.cur, sl.wid) + (BL.padCells(bb.cur, sl.wid) === 1 ? " cell" : " cells")
            color: bb.pal.text
            font.family: bb.pal.uiFont
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }
    // x takes it off the bar
    Rectangle {
        visible: (hh.hovered || sl.picked) && bb.dragId === ""
        anchors.right: parent.right
        anchors.top: parent.top
        width: 12; height: 12; radius: 6
        color: xma.containsMouse ? bb.pal.accent : Qt.alpha(bb.pal.surfaceHi, 0.95)
        transform: PressShrink { pal: bb.pal; area: xma }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "×"; color: xma.containsMouse ? bb.pal.bg : bb.pal.text; font.family: bb.pal.uiFont; font.pixelSize: 12 }
        MouseArea { id: xma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bb.edited(BL.remove(bb.cur, sl.wid)) }
    }
}
