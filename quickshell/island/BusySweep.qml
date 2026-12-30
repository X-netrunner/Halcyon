import QtQuick

// Button to progress: a sweep inside the control while its work runs. 3 px in, corners concentric with the control.
// Put it inside a button and bind `active`. With reduced motion it is a steady tint.
Item {
    id: s
    property var pal
    property bool active: false
    property real outerRadius: parent ? parent.radius || height / 2 : 0
    readonly property bool moving: active && visible && !!pal && pal.motion > 0.3
    anchors.fill: parent
    anchors.margins: 3
    visible: active
    clip: true
    Rectangle {
        id: bar
        width: s.moving ? s.width * 0.4 : s.width
        height: s.height
        radius: Math.min(height / 2, Math.max(0, s.outerRadius - s.anchors.margins))
        color: s.pal ? Qt.alpha(s.pal.accent, 0.28) : "transparent"
        NumberAnimation on x { running: s.moving; loops: Animation.Infinite; from: 0; to: s.width * 0.6; duration: 900; easing.type: Easing.InOutSine }
        onWidthChanged: if (!s.moving) x = 0
    }
}
