// Time-of-day grade (Settings > Splash, sky & time of day): a soft colour wash and a little dimming over the picture that follow
// the sun (TimeOfDay.js: blue night, rose dawn, clear noon, amber golden hour, magenta dusk). It is only two rectangles: the picture
// and its colours (palette, terminals, app themes) are untouched. The clock ticks once a minute, and only while the grade is on.
import QtQuick
import Quickshell
import "TimeOfDay.js" as TOD

Item {
    id: root

    property var opt: ({})
    readonly property bool active: !!opt && opt.todOn === true
    readonly property real strength: Math.max(0, Math.min(1, (opt && opt.todStrength !== undefined ? Number(opt.todStrength) : 60) / 100))
    property real hour: TOD.hourOf(new Date())
    readonly property var now: TOD.at(hour, strength)

    onActiveChanged: if (active) hour = TOD.hourOf(new Date())
    SystemClock {
        id: clock
        enabled: root.active
        precision: SystemClock.Minutes
        onDateChanged: root.hour = TOD.hourOf(clock.date)
    }

    opacity: active ? 1 : 0
    visible: opacity > 0.001
    Behavior on opacity { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

    Rectangle { anchors.fill: parent; color: Qt.rgba(root.now.r, root.now.g, root.now.b, root.now.tint) }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, root.now.dim) }
}
