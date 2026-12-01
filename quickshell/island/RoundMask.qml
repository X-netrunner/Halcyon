import QtQuick

// A mask shape for MultiEffect: opaque inside, transparent outside, with a round top and / or bottom. It is the "curved edge" of a
// scrolling area: Qt's own `clip: true` always cuts with a straight, square line, so a list that scrolls under a rounded box was
// sliced by a hard line. Use it through RoundClip.qml (wraps an item), or as a sibling of a Flickable that carries the effect:
//
//   Flickable { id: fl; layer.enabled: true
//       layer.effect: MultiEffect { maskEnabled: true; maskSource: m; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 } }
//   RoundMask { id: m; anchors.fill: fl; bottomRadius: 16 }
//
// topRadius / bottomRadius: 0 = a straight, square edge. Two overlapping bars (not per-corner radii) so it works on any Qt 6.
Item {
    id: m
    property real topRadius: 0
    property real bottomRadius: 0
    readonly property real _rt: Math.max(0, Math.min(topRadius, width / 2, height / 2))
    readonly property real _rb: Math.max(0, Math.min(bottomRadius, width / 2, height / 2))
    visible: false
    layer.enabled: true

    // the upper bar: round at the top, its own (hidden) bottom corners lie inside the lower bar
    Rectangle {
        x: 0; y: 0
        width: m.width
        height: m.height / 2 + m._rt
        radius: m._rt
        color: "black"
    }
    // the lower bar: round at the bottom, its top corners lie inside the upper bar
    Rectangle {
        x: 0
        y: m.height / 2 - m._rb
        width: m.width
        height: m.height / 2 + m._rb
        radius: m._rb
        color: "black"
    }
}
