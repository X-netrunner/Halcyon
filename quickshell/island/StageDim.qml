import QtQuick

// Dims everything around its parent to stage the focus. Paint only: clicks pass through.
// The hole is the parent, plus `above` / `below` pixels, with the same corner curve.
// Later siblings paint over it, so the caller raises its own z while `shown`.
Rectangle {
    property var pal
    property bool shown: false
    property real corner: parent ? parent.radius || 0 : 0
    property real above: 0
    property real below: 0
    readonly property real spread: 2000
    anchors.fill: parent
    anchors.margins: -spread
    anchors.topMargin: -(spread + above)
    anchors.bottomMargin: -(spread + below)
    radius: spread + corner
    color: "transparent"
    border.width: spread
    border.color: Qt.alpha(pal.bg, shown ? 0.55 : 0)
    visible: border.color.a > 0.005
    Behavior on border.color { ColorAnimation { duration: pal.dMed; easing.type: Easing.InOutSine } }
}
