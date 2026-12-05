import QtQuick

// Reports the pointer over a row in StartupWindow.qml; the window decides which row opens (pointerMoved / rowHover there).
// Its own file for the same reason as SwSwitch.qml.
HoverHandler {
    property string key: ""
    signal pointerAt(point p)
    signal rowHovered(string key, bool on)
    onPointChanged: pointerAt(point.scenePosition)
    onHoveredChanged: rowHovered(key, hovered)
}
