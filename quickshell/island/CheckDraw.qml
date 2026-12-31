import QtQuick

// A tick that draws itself each time it is shown.
Canvas {
    id: c
    property var pal
    property color color: "white"
    property real t: 1
    implicitWidth: 16
    implicitHeight: 16
    onTChanged: requestPaint()
    onColorChanged: requestPaint()
    onVisibleChanged: {
        if (visible && pal && pal.motion > 0.05) draw.restart()
        else { draw.stop(); t = 1 }
    }
    NumberAnimation { id: draw; target: c; property: "t"; from: 0; to: 1; duration: c.pal ? c.pal.dMed : 0; easing.type: Easing.OutCubic }
    onPaint: {
        var x = getContext("2d"), w = width, h = height
        x.reset()
        x.strokeStyle = c.color; x.lineWidth = Math.max(2, w / 8); x.lineCap = "round"; x.lineJoin = "round"
        var a = Math.min(1, t / 0.4), b = Math.max(0, (t - 0.4) / 0.6)
        x.beginPath()
        x.moveTo(w * 0.18, h * 0.54)
        x.lineTo(w * (0.18 + 0.22 * a), h * (0.54 + 0.20 * a))
        if (b > 0) x.lineTo(w * (0.40 + 0.42 * b), h * (0.74 - 0.46 * b))
        x.stroke()
    }
}
