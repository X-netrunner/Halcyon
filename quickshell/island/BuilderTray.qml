import QtQuick

// The tray under a builder's picture (the Lock & login builder): a row of "+ Name" chips. A click adds the thing in the middle (addAt with
// dropped = false); dragging a chip onto the picture adds it right where you let go (x, y are in the picture's own coordinates). The same
// tray is used for the lock screen's widgets and for the pieces of "Your own", so both are placed the same way.
//   BuilderTray { pal: root.pal; target: scr; overlay: root; model: [{ id: "clock", name: "Clock" }]; onAddAt: (id, x, y, dropped) => ... }
ListView {
    id: tray
    property var pal
    property Item target: null            // the picture: a drop is mapped into it (and ignored outside it)
    property Item overlay: null           // an item above everything, the drag ghost lives there
    signal addAt(string id, real x, real y, bool dropped)

    height: 30
    orientation: ListView.Horizontal
    spacing: 6
    clip: true
    interactive: false
    RubberBand { pal: tray.pal }
    WheelHandler { blocking: false; onWheel: w => tray.contentX = Math.max(0, Math.min(Math.max(0, tray.contentWidth - tray.width), tray.contentX - (w.angleDelta.y || w.angleDelta.x))) }

    delegate: Rectangle {
        id: chip
        required property var modelData
        width: chipT.implicitWidth + 22; height: 30; radius: 15
        color: chipMa.containsMouse ? tray.pal.fillHover : tray.pal.wash2
        transform: PressShrink { pal: tray.pal; area: chipMa }
        Behavior on color { ColorAnimation { duration: tray.pal.dFast } }
        Text { id: chipT; anchors.centerIn: parent; text: "+ " + chip.modelData.name; color: tray.pal.text; font.family: tray.pal.uiFont; font.pixelSize: 12 }
        MouseArea {
            id: chipMa
            anchors.fill: parent; hoverEnabled: true; preventStealing: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real px: 0
            property real py: 0
            property bool moved: false
            onPressed: m => { px = m.x; py = m.y; moved = false }
            onPositionChanged: m => {
                if (!pressed) return
                if (Math.abs(m.x - px) + Math.abs(m.y - py) > 6) moved = true
                if (!moved || !tray.overlay) return
                var p = chipMa.mapToItem(tray.overlay, m.x, m.y)
                ghost.x = p.x - ghost.width / 2; ghost.y = p.y - ghost.height / 2
                ghost.label = chip.modelData.name
            }
            onReleased: m => {
                ghost.label = ""
                if (!moved || !tray.target) { tray.addAt(chip.modelData.id, -1, -1, false); return }
                var p = chipMa.mapToItem(tray.target, m.x, m.y)
                if (p.x < 0 || p.y < 0 || p.x > tray.target.width || p.y > tray.target.height) return      // let go outside the picture: nothing is added
                tray.addAt(chip.modelData.id, p.x, p.y, true)
            }
            onCanceled: ghost.label = ""
        }
    }

    // what follows the pointer while a chip is dragged out of the tray
    Rectangle {
        id: ghost
        property string label: ""
        parent: tray.overlay ? tray.overlay : tray
        visible: label !== ""
        z: 100
        width: ghostT.implicitWidth + 24; height: 32; radius: 10
        color: Qt.alpha(tray.pal.accent, 0.9)
        Text { id: ghostT; anchors.centerIn: parent; text: ghost.label; color: tray.pal.bg; font.family: tray.pal.uiFont; font.pixelSize: 12 }
    }
}
