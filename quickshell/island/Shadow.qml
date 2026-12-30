import QtQuick

// Soft shadow made of 16 very faint stacked rounded rectangles that fall off outward.
// The layers are not equal: together they follow a smoothstep curve, so the shadow is strongest right beside the box, leaves it with
// no slope (no hard dark rim) and fades to nothing at the far end without a visible band. `strength` keeps its old meaning (about
// the alpha of each of ten equal layers, so the alpha beside the box is about strength x 10); only the way it falls off changed.
// Peak alpha stays far below 0.3 on purpose: hyprland/rules.lua blurs only pixels above ignore_alpha (0.55),
// so the shadow is never mistaken for glass. Needs `spread + drop` of free room inside its window.
Item {
    id: root
    property real radius: 20
    property color tint: "transparent"   // accent or cover colour; transparent = a plain black shadow
    readonly property color ink: Qt.tint("black", Qt.alpha(tint, tint.a * 0.4))
    property real spread: 22        // how far the shadow reaches
    property real drop: 6           // how far it sits below the surface
    property real strength: 0.026   // alpha of each layer (x10 layers at the edge)
    readonly property int layers: 10
    readonly property real peak: strength * 10

    // alpha of everything from layer 0 (the widest) up to layer j, as a share of the peak: 1 - smoothstep of how far out its edge is
    function cum(j) {
        if (j < 0) return 0
        var u = (root.layers - j - 0.5) / root.layers
        return 1 - u * u * (3 - 2 * u)
    }

    Repeater {
        model: root.layers
        delegate: Rectangle {
            required property int index
            // layer 0 is the widest and faintest; the last one is the closest to the box
            readonly property real grow: root.spread * (root.layers - index) / root.layers
            anchors.fill: parent
            anchors.leftMargin: -grow
            anchors.rightMargin: -grow
            anchors.topMargin: -grow + root.drop
            anchors.bottomMargin: -grow - root.drop
            radius: root.radius + grow
            color: Qt.alpha(root.ink, root.peak * (root.cum(index) - root.cum(index - 1)))
        }
    }
}
