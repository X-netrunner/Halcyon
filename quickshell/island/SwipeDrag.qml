import QtQuick

// Drag a row sideways: left past the mark deletes, right pins (when `canPin`). The row moves itself with
//   transform: Translate { x: swipe.offset }
// Put it inside the row. Buttons and keys stay the other way to do the same.
DragHandler {
    id: s
    property var pal
    property bool canPin: false
    property real offset: 0
    readonly property real mark: parent ? Math.min(140, parent.width * 0.35) : 140
    readonly property real progress: Math.min(1, Math.abs(offset) / Math.max(1, mark))
    signal remove()
    signal pin()

    target: null
    yAxis.enabled: false
    grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.ApprovesTakeOverByAnything

    property NumberAnimation settle: NumberAnimation { target: s; property: "offset"; duration: s.pal && s.pal.motion > 0.05 ? 180 : 0; easing.type: Easing.OutCubic }
    function to(x) { settle.stop(); settle.to = x; settle.start() }

    onTranslationChanged: if (active) offset = canPin ? translation.x : Math.min(0, translation.x)
    onActiveChanged: {
        if (active) { settle.stop(); return }
        if (offset <= -mark) { to(-parent.width); remove() }
        else { var pinIt = canPin && offset >= mark; to(0); if (pinIt) pin() }
    }
}
