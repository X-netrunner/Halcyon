import QtQuick

// A quiet placeholder block that breathes while content loads, then fades as the real thing arrives.
Rectangle {
    id: s
    property var pal
    property bool loading: true
    color: pal.fill
    opacity: loading ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: s.pal.dMed } }
    Rectangle {
        anchors.fill: parent
        radius: s.radius
        color: s.pal.fillHover
        SequentialAnimation on opacity {
            running: s.loading && s.visible && s.pal.motion > 0.3
            loops: Animation.Infinite
            NumberAnimation { from: 0; to: 1; duration: 700; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1; to: 0; duration: 700; easing.type: Easing.InOutSine }
        }
    }
}
