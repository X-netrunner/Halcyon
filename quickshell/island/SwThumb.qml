import QtQuick

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwThumb is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// the scroll thumb of a list; it sits next to the list (not inside it), so it stays on screen while the list scrolls
Rectangle {
    property var pal
    property var view
    visible: view && view.contentHeight > view.height
    anchors.right: parent.right
    width: 3; radius: 1.5
    color: Qt.alpha(pal.text, 0.2)
    height: view ? Math.max(24, view.height * view.height / Math.max(1, view.contentHeight)) : 0
    y: view ? (view.contentHeight <= view.height ? 0 : (view.height - height) * view.contentY / (view.contentHeight - view.height)) : 0
}
