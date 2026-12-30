import QtQuick

// What shows behind a row while it is swiped: a bin on the right, a pin on the left. Put it beside the row, under it.
Rectangle {
    id: h
    property var pal
    property var swipe
    readonly property bool deleting: !!swipe && swipe.offset < 0
    visible: !!swipe && swipe.progress > 0.02
    radius: pal.rMd
    color: Qt.alpha(deleting ? pal.bad : pal.accent, 0.16 * (swipe ? swipe.progress : 0))
    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: h.deleting ? parent.width - width - 16 : 16
        text: String.fromCodePoint(h.deleting ? 0xF01B4 : 0xF0403)
        color: h.deleting ? h.pal.bad : h.pal.accent
        opacity: h.swipe ? h.swipe.progress : 0
        font.family: h.pal.font
        font.pixelSize: 16
        renderType: Text.QtRendering
    }
}
