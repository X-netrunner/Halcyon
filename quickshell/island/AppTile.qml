import QtQuick

// One app in the launcher's grid or list (AppsRow.qml makes them): the icon and the app's name, nothing else.
// The chosen tile is drawn by AppsView's one sliding highlight, so this only reacts to the pointer.
//   Left click opens, right click or a long press asks for the app's menu, and a pinned tile can be dragged to a new place.
Item {
    id: t
    property var pal
    property var e: null               // the entry (LauncherLogic.entry): name, id, ref
    property string src: ""            // the icon's url (Launcher.iconFor)
    property int iconPx: 48
    property bool rowMode: false       // a row (icon left, name right) instead of a tile
    property bool selected: false
    property int pinNo: 0              // 1..9 for the first nine pinned apps (Ctrl + number opens it), else 0
    property bool dragEnabled: false   // a pinned tile in the default view
    property bool dragging: false
    property Item space: null          // the item the pointer is reported in (it does not scroll, so a resting pointer is not "movement")
    property int flatIndex: -1
    signal activated()
    signal menuRequested()
    signal pointerMoved(real gx, real gy)
    signal dragStarted()
    signal dragMoved(real gx, real gy)
    signal dragEnded()

    opacity: dragging ? 0.35 : 1

    Rectangle {
        anchors.fill: parent
        radius: t.pal.rSm
        color: ma.pressed && !t.dragging ? t.pal.wash2 : "transparent"
        Behavior on color { ColorAnimation { duration: t.pal.dFast } }
    }

    // an icon that has not loaded yet leaves a quiet square, not a hole
    Rectangle {
        visible: ico.status !== Image.Ready
        x: ico.x; y: ico.y; width: ico.width; height: ico.height
        radius: Math.round(ico.width * 0.22)
        color: t.pal.fill
    }
    Image {
        id: ico
        x: t.rowMode ? t.pal.s3 : Math.round((t.width - t.iconPx) / 2)
        y: t.rowMode ? Math.round((t.height - t.iconPx) / 2) : t.pal.s2
        width: t.iconPx
        height: t.iconPx
        sourceSize: Qt.size(t.iconPx * 2, t.iconPx * 2)
        source: t.src
        asynchronous: true
        smooth: true
        fillMode: Image.PreserveAspectFit
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: t.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: t.pal.curveFx } }
    }
    LText {
        pal: t.pal
        x: t.rowMode ? ico.x + ico.width + t.pal.s3 : Math.round((t.width - width) / 2)
        y: t.rowMode ? Math.round((t.height - height) / 2) : ico.y + ico.height + t.pal.s2
        width: t.rowMode ? Math.round(t.width - x - t.pal.s5 - t.pal.s4) : Math.round(t.width - t.pal.s2)
        height: Math.round(t.pal.tBody + 3)
        text: t.e ? t.e.name : ""
        elide: Text.ElideRight
        horizontalAlignment: t.rowMode ? Text.AlignLeft : Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: t.rowMode ? t.pal.tBody + 1 : t.pal.tSmall
        color: t.pal.text
    }
    // Ctrl + 1..9, only on the chosen pinned tile
    LText {
        visible: t.pinNo > 0 && t.selected && !t.rowMode
        pal: t.pal
        x: Math.round(t.width - width - t.pal.s2)
        y: t.pal.s1
        text: "^" + t.pinNo
        font.pixelSize: t.pal.tCap
        color: t.pal.muted
    }
    // a list row's "..." for a touchpad without a right click
    Rectangle {
        visible: t.rowMode && (t.selected || moreMa.containsMouse)
        x: Math.round(t.width - width - t.pal.s2)
        y: Math.round((t.height - height) / 2)
        width: 32; height: 28
        radius: t.pal.rSm - 4
        color: moreMa.containsMouse ? t.pal.fillHover : "transparent"
        transform: PressShrink { pal: t.pal; area: moreMa }
        Behavior on color { ColorAnimation { duration: t.pal.dFast } }
        LText {
            pal: t.pal
            anchors.centerIn: parent
            text: "\u22EF"
            color: moreMa.containsMouse ? t.pal.text : t.pal.muted
            font.pixelSize: 16
        }
        MouseArea { id: moreMa; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: t.menuRequested() }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        pressAndHoldInterval: 450
        preventStealing: t.dragEnabled          // the list must not take a pinned tile's drag away
        property real px: 0
        property real py: 0
        property bool suppress: false          // a drag or a long press just ended: the release is not a click
        function g(m) { return t.space ? ma.mapToItem(t.space, m.x, m.y) : Qt.point(m.x, m.y) }
        onPressed: m => { px = m.x; py = m.y; suppress = false }
        onPositionChanged: m => {
            var p = g(m)
            if (pressed && (m.buttons & Qt.LeftButton) && t.dragEnabled) {
                if (!t.dragging && Math.abs(m.x - px) + Math.abs(m.y - py) > 10) { t.dragging = true; suppress = true; t.dragStarted() }
                if (t.dragging) t.dragMoved(p.x, p.y)
                return
            }
            t.pointerMoved(p.x, p.y)
        }
        onPressAndHold: m => {
            if (t.dragging || !(m.buttons & Qt.LeftButton)) return
            suppress = true
            t.menuRequested()
        }
        onReleased: m => { if (t.dragging) { t.dragging = false; suppress = true; t.dragEnded() } }
        onCanceled: { if (t.dragging) { t.dragging = false; t.dragEnded() } }
        onClicked: m => {
            if (suppress || m.wasHeld) { suppress = false; return }
            if (m.button === Qt.RightButton) t.menuRequested()
            else t.activated()
        }
    }
}
