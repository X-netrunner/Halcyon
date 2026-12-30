// Text button of the Alive wallpaper card (AliveCard.qml).
import QtQuick

Rectangle {
    id: b
    property var pal
    property string label
    signal clicked()
    implicitWidth: t.implicitWidth + 24
    implicitHeight: 32
    radius: pal.rSm
    color: ma.containsMouse ? Qt.alpha(pal.accent, 0.24) : pal.fill
    scale: ma.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: pal.curve } }
    border.width: activeFocus ? pal.focusRing : 0
    border.color: pal.lineFocus
    activeFocusOnTab: true
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()
    Text { id: t; anchors.centerIn: parent; text: b.label; color: b.pal.text; font.family: b.pal.uiFont; font.pixelSize: b.pal.tBody }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
