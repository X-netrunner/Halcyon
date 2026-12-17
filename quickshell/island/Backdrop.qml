import QtQuick

// Same quiet look as the SUPER+TAB tree: a few faint drifting dots, plus the flagship-mode art
// (shield for lockdown, dragon for stealth) fading in behind the content. Put it first inside a box.
Item {
    id: root
    property var pal
    property string mode: ""
    property int dots: 12
    property real artStrength: 1.0
    property real artFit: 0.9
    property real dotAlpha: 1.0        // brightness multiplier of the drifting dots
    property real dotDrift: 8          // how far (px) each dot wanders
    property real artShift: 0          // push the art sideways (px), e.g. towards a corner
    property real energy: 0            // 0..1 flare of the constellation (the lock screen kicks it on every key press)
    // secure / relaxed (and any non-flagship mode): the user's profile picture as a constellation (`hx stars`, owned by shell.qml)
    property var avatarStars: null
    property bool profileStars: true
    property bool art: true            // the constellation (your picture / shield / dragon); off = only the drifting dots
    property real speed: 1             // how fast the dots drift (1 = as before)
    property bool paused: false        // freeze the animation clocks (e.g. while the page above scrolls); nothing is torn down
    readonly property bool flagship: mode === "lockdown" || mode === "stealth"
    clip: true

    readonly property bool live: visible && opacity > 0.01 && (pal ? pal.motion > 0.3 : true)
    // seconds of drifting so far: accumulated per frame and kept while hidden, so the dots carry on from where they were
    // (restarting a NumberAnimation put every dot back at its starting place each time the box opened)
    property real tt: 0
    FrameAnimation { running: root.live && !root.paused; onTriggered: root.tt += Math.min(frameTime, 0.1) * root.speed }

    ModeArt {
        visible: root.art
        anchors.fill: parent
        anchors.leftMargin: root.artShift
        anchors.rightMargin: -root.artShift
        pal: root.pal
        mode: root.flagship ? root.mode : (root.profileStars && root.avatarStars ? "avatar" : "")
        custom: root.avatarStars
        strength: root.artStrength
        fit: root.artFit
        energy: root.energy
        alive: root.live
        paused: root.paused
    }

    Repeater {
        model: root.live ? root.dots : 0
        delegate: Rectangle {
            required property int index
            readonly property real fx: ((index * 0.6180339) % 1)
            readonly property real fy: ((index * 0.4142135 + 0.17) % 1)
            NumberAnimation on opacity { from: 0; to: 1; duration: 1100 + index * 70; easing.type: Easing.InOutSine }
            width: 2 + index % 3 + (root.pal.solid ? 1 : 0)
            height: width
            radius: width / 2
            // on a solid black box the faint tinted dots would vanish: same accent colour, much brighter
            color: root.pal.solid ? Qt.alpha(Qt.lighter(root.pal.accent, 1.25), 0.45 + (index % 4) * 0.09) : Qt.alpha(root.pal.accent, Math.min(0.85, (0.10 + (index % 4) * 0.03) * root.dotAlpha))
            x: root.width * fx + root.dotDrift * Math.sin(6.2832 * (40 + index * 11 % 50) * root.tt / 1000 + index)
            y: root.height * fy + root.dotDrift * Math.cos(6.2832 * (40 + index * 17 % 50) * root.tt / 1000 + index * 2)
        }
    }
}
