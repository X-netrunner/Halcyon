import QtQuick

Rectangle {
    property var pal
    property var area
    property bool hover: true
    readonly property bool over: hover && (area.containsMouse === true || area.hovered === true)
    anchors.fill: parent
    radius: parent.radius || Math.min(8, height / 2)
    color: pal && area.enabled ? Qt.alpha(pal.accent, area.pressed ? 0.22 : over ? 0.09 : 0) : "transparent"
}
