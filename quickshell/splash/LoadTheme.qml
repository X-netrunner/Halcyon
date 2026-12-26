import QtQuick
import QtQuick.Shapes

// The middle of the loading screen. One of five looks, picked in Settings (opt.loadTheme); they all take the same four inputs.
//   starlight      Halcyon's four-point star fills from the bottom with the load
//   constellation  seven stars light up and are joined one after another
//   tideline       a fine line with a star riding its head
//   orbit          a ring that fills, a star orbiting at its head, the percentage inside
//   card           a glass card with a pill bar (the Lumen look)
Item {
    id: root
    property string theme: "tideline"
    property real progress: 0
    property string step: ""
    property real elapsed: 0
    property color accent: "#9aa9d4"
    property color accent2: "#c4a7e7"
    property color fg: "#dcdde8"
    property color bg: "#14161f"

    readonly property string starPath: "M8,0.8 C8.8,5.6 10.4,7.2 15.2,8 C10.4,8.8 8.8,10.4 8,15.2 C7.2,10.4 5.6,8.8 0.8,8 C5.6,7.2 7.2,5.6 8,0.8 Z"
    readonly property int pct: Math.round(progress * 100)
    width: 460
    height: 300

    component Star: Shape {
        id: star
        property color fill: root.accent
        property color line: "transparent"
        property real lw: 0
        width: 16; height: 16
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: star.fill; strokeColor: star.line; strokeWidth: star.lw; joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.starPath }
        }
    }
    component Word: Text {
        text: "HALCYON"
        color: root.fg
        font.pixelSize: 20
        font.letterSpacing: 9
        font.weight: Font.Medium
    }
    component Status: Column {
        spacing: 4
        property bool showPct: true
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.step; color: Qt.alpha(root.fg, 0.75); font.pixelSize: 13 }
        Text { anchors.horizontalCenter: parent.horizontalCenter; visible: showPct; text: root.pct + "%"; color: Qt.alpha(root.fg, 0.45); font.pixelSize: 12 }
    }

    // ---------------------------------------------------------------- starlight
    Item {
        anchors.fill: parent
        visible: root.theme === "starlight"
        Item {
            id: vessel
            width: 120; height: 120
            anchors.horizontalCenter: parent.horizontalCenter
            y: 26
            Star { x: 0; y: 0; scale: 7.5; transformOrigin: Item.TopLeft; fill: Qt.alpha(root.fg, 0.07); line: Qt.alpha(root.fg, 0.35); lw: 0.12 }
            Item {
                id: filled
                width: parent.width; height: parent.height * root.progress
                anchors.bottom: parent.bottom
                clip: true
                Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Star { x: 0; y: filled.height - vessel.height; scale: 7.5; transformOrigin: Item.TopLeft; fill: root.accent }
            }
        }
        Word { anchors.horizontalCenter: parent.horizontalCenter; y: 172 }
        Status { anchors.horizontalCenter: parent.horizontalCenter; y: 214 }
    }

    // ---------------------------------------------------------------- constellation
    Item {
        id: cons
        anchors.fill: parent
        visible: root.theme === "constellation"
        readonly property var pts: [[40, 190], [100, 130], [165, 160], [230, 95], [295, 140], [355, 85], [420, 120]]
        readonly property real pos: root.progress * (pts.length - 1)
        Repeater {
            model: cons.pts.length - 1
            Rectangle {
                readonly property var a: cons.pts[index]
                readonly property var b: cons.pts[index + 1]
                readonly property real len: Math.hypot(b[0] - a[0], b[1] - a[1])
                x: a[0]; y: a[1]
                width: len * Math.max(0, Math.min(1, cons.pos - index)); height: 1.5
                transformOrigin: Item.Left
                rotation: Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math.PI
                color: Qt.alpha(root.accent, 0.8)
            }
        }
        Repeater {
            model: cons.pts.length
            Item {
                readonly property bool lit: cons.pos >= index - 0.001
                x: cons.pts[index][0] - 8; y: cons.pts[index][1] - 8
                scale: lit ? 1.15 : 0.45
                Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack } }
                Star { fill: parent.lit ? (index % 2 ? root.accent : root.accent2) : Qt.alpha(root.fg, 0.35) }
            }
        }
        Word { anchors.horizontalCenter: parent.horizontalCenter; y: 214 }
        Status { anchors.horizontalCenter: parent.horizontalCenter; y: 250 }
    }

    // ---------------------------------------------------------------- tideline
    Item {
        anchors.fill: parent
        visible: root.theme === "tideline"
        Word { anchors.horizontalCenter: parent.horizontalCenter; y: 92 }
        Rectangle {
            id: track
            x: 50; y: 152; width: parent.width - 100; height: 2; radius: 1
            color: Qt.alpha(root.fg, 0.15)
            Rectangle {
                width: parent.width * root.progress; height: parent.height; radius: 1
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.alpha(root.accent, 0.1) } GradientStop { position: 1; color: root.accent } }
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }
            Item {
                x: track.width * root.progress - 11; y: -10; width: 22; height: 22
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Rectangle { anchors.centerIn: parent; width: 30; height: 30; radius: 15; color: Qt.alpha(root.accent, 0.18) }
                Star { anchors.centerIn: parent; scale: 1.3; fill: root.fg; rotation: root.progress * 540 }
            }
        }
        Status { anchors.horizontalCenter: parent.horizontalCenter; y: 184 }
    }

    // ---------------------------------------------------------------- orbit
    Item {
        anchors.fill: parent
        visible: root.theme === "orbit"
        Canvas {
            id: ring
            width: 170; height: 170
            anchors.horizontalCenter: parent.horizontalCenter; y: 20
            property real p: root.progress
            onPChanged: requestPaint()
            onPaint: {
                var c = getContext("2d"); c.reset()
                c.lineWidth = 5; c.lineCap = "round"
                c.strokeStyle = Qt.alpha(root.fg, 0.12); c.beginPath(); c.arc(85, 85, 74, 0, Math.PI * 2); c.stroke()
                var g = c.createLinearGradient(0, 0, 170, 170); g.addColorStop(0, root.accent2); g.addColorStop(1, root.accent)
                c.strokeStyle = g; c.beginPath(); c.arc(85, 85, 74, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0.002, p)); c.stroke()
            }
        }
        Item {
            readonly property real a: -Math.PI / 2 + Math.PI * 2 * root.progress
            x: ring.x + 85 + 74 * Math.cos(a) - 8; y: ring.y + 85 + 74 * Math.sin(a) - 8
            Star { fill: root.fg; scale: 1.2; rotation: root.progress * 720 }
        }
        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 84; text: root.pct; color: root.fg; font.pixelSize: 44; font.weight: Font.Light }
        Word { anchors.horizontalCenter: parent.horizontalCenter; y: 208; font.pixelSize: 15; font.letterSpacing: 7 }
        Status { anchors.horizontalCenter: parent.horizontalCenter; y: 240; showPct: false }
    }

    // ---------------------------------------------------------------- card
    Item {
        anchors.fill: parent
        visible: root.theme === "card"
        Rectangle {
            anchors.centerIn: parent
            width: 400; height: 128; radius: 30
            color: Qt.alpha(root.bg, 0.72)
            border.width: 1; border.color: Qt.alpha(root.fg, 0.1)
            Star { x: 26; y: 24; scale: 1.5; fill: root.accent }
            Text { x: 68; y: 22; text: "Halcyon"; color: root.fg; font.pixelSize: 19; font.weight: Font.Medium }
            Text { x: 68; y: 46; text: root.step; color: Qt.alpha(root.fg, 0.65); font.pixelSize: 13 }
            Text { anchors.right: parent.right; anchors.rightMargin: 26; y: 26; text: root.pct + "%"; color: Qt.alpha(root.fg, 0.55); font.pixelSize: 14 }
            Rectangle {
                x: 26; y: 88; width: parent.width - 52; height: 12; radius: 6
                color: Qt.alpha(root.fg, 0.1)
                Rectangle {
                    width: Math.max(12, parent.width * root.progress); height: parent.height; radius: 6
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: root.accent2 } GradientStop { position: 1; color: root.accent } }
                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
                }
            }
        }
    }
}
