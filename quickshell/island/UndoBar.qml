import QtQuick

Rectangle {
    id: bar
    property var pal
    property var pending
    visible: pending && pending.active
    implicitHeight: 40
    radius: pal.rSm
    color: pal.surfaceHi
    MouseArea { anchors.fill: parent }
    Text {
        x: 12; anchors.verticalCenter: parent.verticalCenter
        width: parent.width - btn.width - 28; elide: Text.ElideRight
        text: bar.visible ? bar.pending.job.label : ""
        color: bar.pal.text; font.family: bar.pal.uiFont; font.pixelSize: bar.pal.tBody
    }
    Rectangle {
        id: btn
        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 64; height: 32; radius: bar.radius - 4
        color: ma.containsMouse ? Qt.alpha(bar.pal.accent, 0.24) : "transparent"
        border.width: activeFocus ? bar.pal.focusRing : 0; border.color: bar.pal.lineFocus
        activeFocusOnTab: true
        Keys.onReturnPressed: bar.pending.undo()
        Keys.onSpacePressed: bar.pending.undo()
        Text { anchors.centerIn: parent; text: "Undo"; color: bar.pal.accent; font.family: bar.pal.uiFont; font.pixelSize: bar.pal.tBody }
        transform: PressShrink { pal: bar.pal; area: ma }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.pending.undo() }
    }
}
