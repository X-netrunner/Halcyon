import QtQuick

// The one main action leans towards the pointer, 3 px at most. Use as `transform:` on the button's content, so the target stays put.
Translate {
    id: m
    property var pal
    property MouseArea area
    property bool on: true
    readonly property bool live: on && !!area && area.enabled && area.containsMouse && !(pal && pal.motion <= 0.05)
    x: live ? Math.max(-3, Math.min(3, (area.mouseX / area.width - 0.5) * 6)) : 0
    y: live ? Math.max(-2, Math.min(2, (area.mouseY / area.height - 0.5) * 4)) : 0
    Behavior on x { NumberAnimation { duration: 90 } }
    Behavior on y { NumberAnimation { duration: 90 } }
}
