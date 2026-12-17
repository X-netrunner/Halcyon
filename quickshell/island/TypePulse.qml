import QtQuick

// What leaves a box when you type: a soft pulse that follows the box's own rounded shape.
// The old ring was SCALED, so a wide box grew 40 px sideways but only 6 px up and looked like a rigid rectangle. Here the shape grows by the
// same number of pixels on every side and is blurred, so it reads as a glow.
//   style    soft (a glow that spreads and fades) | beat (a heartbeat: two soft pulses) | glow (a flash that stays put) | ring (a thin ring) | off
//   strength 0.2 .. 1.5    reach 0.3 .. 2.5 (how far it spreads, 1 = 18 px)    speed 0.4 .. 2.5
//   corner   the box's own corner radius, -1 = fully round (a pill)       underline: only a line under the text (the "line" box)
// Put it over the box (anchors.fill) and call fire() on every key press.
Item {
    id: p
    property color tone: "white"
    property string style: "soft"
    property real strength: 1
    property real reach: 1
    property real speed: 1
    property real corner: -1
    property bool underline: false
    property real v: 1                              // 0 = just fired .. 1 = gone
    readonly property real px: 18 * Math.max(0.3, Math.min(2.5, reach))
    readonly property real sp: Math.max(0.4, Math.min(2.5, speed))
        function beatEnv(t) {                           // lub ... dub
        var a = t < 0.34 ? Math.sin(t / 0.34 * Math.PI) : 0
        var b = (t >= 0.42 && t < 0.80) ? 0.65 * Math.sin((t - 0.42) / 0.38 * Math.PI) : 0
        return a + b
    }
    readonly property real grow: style === "beat" ? px * 0.7 * beatEnv(v) : (style === "glow" ? px * 0.3 : px * v)
    readonly property real alphaNow: v >= 1 ? 0 : Math.min(1, strength * (style === "beat" ? 0.6 * beatEnv(v) : (style === "ring" ? 0.55 : 0.5) * (1 - v)))
    function fire() { if (style === "off") return; anim.restart() }
    NumberAnimation {
        id: anim
        target: p; property: "v"; from: 0; to: 1
        duration: Math.round((p.style === "beat" ? 900 : 620) / p.sp)
        easing.type: p.style === "beat" ? Easing.Linear : Easing.OutCubic
    }
    // The glow is built from stacked rings (no blur shader, so it looks the same on every GPU and costs nothing when idle): n rings, each from the box's
    // edge out to its own distance d, the inner ones carrying more of the colour, so the brightness falls off smoothly (quadratically) the further out you go.
    readonly property int n: 10
    Repeater {
        model: p.style === "off" || p.alphaNow <= 0.004 ? 0 : p.n
        delegate: Rectangle {
            required property int index
            readonly property int i: index + 1
            readonly property real d: Math.max(0.5, p.grow * i / p.n)
            // the share of the colour this ring carries (inner rings more), and a ring style that keeps one thin ring
            readonly property real w: p.style === "ring" ? (i === p.n ? p.alphaNow : 0) : p.alphaNow * (2 * (p.n - i) + 1) / (p.n * p.n) * 1.9
            visible: w > 0.002
            opacity: Math.min(1, w)
            x: -d; y: p.underline ? p.height - 1 - d * 0.5 : -d
            width: p.width + 2 * d
            height: p.underline ? 2 + d : p.height + 2 * d
            radius: p.underline ? height / 2 : (p.corner < 0 ? height / 2 : p.corner + d)
            color: p.underline ? p.tone : "transparent"
            border.width: p.underline ? 0 : (p.style === "ring" ? 2 : d)
            border.color: p.tone
            antialiasing: true
        }
    }
}
