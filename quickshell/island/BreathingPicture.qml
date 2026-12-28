// Whatever is put inside breathes: it slowly swells, sways and brightens. Only a transform and a shade, no shader.
// Used by Wallpaper.qml for the still picture.
import QtQuick

Item {
    id: root

    property real strength: 0            // 0..1, 0 = still
    property bool running: true          // false holds the current frame
    default property alias content: picture.data

    property real level: strength        // eased, so turning it on or off never snaps
    Behavior on level { NumberAnimation { duration: 800; easing.type: Easing.InOutSine } }

    // seconds. One breath is 9, the sway loops are 31 and 23; 6417 = 9 * 31 * 23, so wrapping never jumps
    property real time: 0
    readonly property real inhale: (1 - Math.cos(2 * Math.PI * time / 9)) / 2
    readonly property real zoom: 1 + 0.06 * level * (0.3 + 0.7 * inhale)

    // the sway stays inside the margin the zoom adds, so no edge ever shows
    function sway(size, period) { return (zoom - 1) * size * 0.3 * Math.sin(2 * Math.PI * time / period) }

    Timer {
        interval: 33; repeat: true       // 30 fps is plenty for motion this slow
        running: root.running && root.level > 0.001
        onTriggered: root.time = (root.time + interval / 1000) % 6417
    }

    Item {
        id: picture
        anchors.fill: parent
        transform: [
            Scale { origin.x: picture.width / 2; origin.y: picture.height / 2; xScale: root.zoom; yScale: root.zoom },
            Translate { x: root.sway(picture.width, 31); y: root.sway(picture.height, 23) }
        ]
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        visible: root.level > 0.001
        opacity: 0.14 * root.level * (1 - root.inhale)
    }
}
