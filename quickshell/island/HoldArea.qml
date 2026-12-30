import QtQuick

// Press and hold 0.9 s for what cannot be undone. With `hold` false it is a plain click (tapped).
// Mouse only: keyboard paths keep their press-twice.
MouseArea {
    id: a
    property bool hold: true
    property color barColor: "white"
    property real progress: 0
    signal tapped()
    signal confirmed()
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    function stop() { if (fill.running) { fill.stop(); drain.restart() } }
    onClicked: if (!hold) tapped()
    onPressed: if (hold) { drain.stop(); fill.restart() }
    onReleased: stop()
    onCanceled: stop()
    onExited: stop()
    onEnabledChanged: if (!enabled) stop()
    onVisibleChanged: if (!visible) { fill.stop(); progress = 0 }
    NumberAnimation { id: fill; target: a; property: "progress"; from: 0; to: 1; duration: 900
        onFinished: { a.progress = 0; a.confirmed() } }
    NumberAnimation { id: drain; target: a; property: "progress"; to: 0; duration: 160 }
    Rectangle {
        visible: a.progress > 0
        x: 6; y: a.height - height - 2
        width: (a.width - 12) * a.progress; height: 3; radius: height / 2
        color: a.barColor
    }
}
