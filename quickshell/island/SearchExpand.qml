import QtQuick

// A search field's background: a round button at rest that stretches into the field on click or typing.
// First child of the field box, which keeps its size (nothing around it moves). The input stays focused
// and takes keys while closed; the caller binds its opacity to `t`.
Rectangle {
    id: se
    property var pal
    property Item input
    property bool asked: false
    property bool still: false
    readonly property bool open: asked || (!!input && input.text !== "")
    property real t: open ? 1 : 0
    Behavior on t { enabled: !se.still && (se.pal.motion === undefined || se.pal.motion > 0.05); NumberAnimation { duration: se.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: se.pal.curve } }
    width: parent.height + (parent.width - parent.height) * t
    height: parent.height
    radius: parent.radius
    onVisibleChanged: if (!visible) asked = false
    Connections {
        target: se.input
        function onActiveFocusChanged() { if (!se.input.activeFocus) se.asked = false }
    }
    HoverHandler { id: expandHover; parent: se.parent }
    PressTint { pal: se.pal; area: expandHover }
    transform: PressShrink { pal: se.pal; area: expandTap; still: se.still }
    TapHandler { id: expandTap; parent: se.parent; onTapped: { se.asked = true; se.input.forceActiveFocus() } }
}
