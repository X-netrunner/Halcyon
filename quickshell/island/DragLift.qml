import QtQuick

// The accent-tinted shadow of something being held. Put it inside the thing and set `up` while it is held.
// Hollow rings, so see-through surfaces are not darkened. Draws nothing at rest.
// Self-contained on purpose: the login screen copies it (scripts/halcyon-greeter.sh).
Item {
    id: l
    property var pal
    property bool up: false
    property real radius: 12
    property real unit: 1          // one screen pixel in the parent's units (for scaled previews)

    anchors.fill: parent
    z: -1
    opacity: up ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { enabled: !!l.pal && l.pal.motion > 0.05; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Repeater {
        model: 8
        delegate: Rectangle {
            required property int index
            readonly property real step: 2.5 * l.unit
            readonly property real grow: step * (index + 1)
            x: -grow
            y: -grow + 0.7 * index * l.unit      // inner ring hugs the box, outer ones sink: no gap under it
            width: l.width + grow * 2
            height: l.height + grow * 2
            radius: l.radius + grow
            color: "transparent"
            border.width: step + 0.6 * l.unit
            border.color: Qt.alpha(l.pal ? Qt.tint("black", Qt.alpha(l.pal.accent, 0.65)) : "black",
                                   0.22 * Math.pow(1 - (index + 0.5) / 8, 2))
        }
    }
}
