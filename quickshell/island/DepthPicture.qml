// The still wallpaper with depth: near parts move more than far ones, following the pointer, with a slow drift when it rests.
// Needs a depth map (white = near) and the compiled depth.frag: scripts/depth-map.py makes both. Without them nothing is drawn.
import QtQuick

Item {
    id: root

    property Item source                 // the picture on screen
    property url depthUrl
    property url shader
    property real strength: 0            // 0..1, 0 = off
    property bool running: true          // false holds the current frame
    property bool active: true           // false while the wallpaper is changing or blurred
    property real life: 0               // Alive wallpaper glow and twinkle, 0..1
    property bool rain: false
    property bool fire: false
    property vector4d sky: Qt.vector4d(0, 0, 0, 0)
    property bool breath: false
    property bool shoot: false
    property real beat: 0
    property bool sparkle: false
    // slow sway looks the same at 20 fps; only quick things need 30
    readonly property int tick: rain || shoot || sky.x > 0 || lids.length > 0 || drift > 0 || beat > 0 ? 33 : 50
    property real drift: 1              // 0 holds the picture still: no parallax
    property bool behind: false          // weather behind the subject
    property url subjectUrl              // where the people are ("" = guess from depth)
    property url motionUrl               // Alive wallpaper movement mask ("" = depth only)
    property string motionOff: ""        // types switched off, e.g. "hair,water"
    function moves(name) { return motionOff.split(",").indexOf(name) < 0 ? 1 : 0 }

    property url lidsUrl                 // closed eyelids, transparent elsewhere
    property var lids: []                // per person who blinks: [[cx, cy, halfW, halfH, tilt], ..] (x, y fractions of the picture, sizes of its width)
    readonly property bool wanted: strength > 0.001 || lids.length > 0
    property real clock: 0               // never wraps, unlike time
    property var due: []                 // when each person blinks next
    property vector4d blink: Qt.vector4d(0, 0, 0, 0)
    // picture -> item: the same crop as PreserveAspectCrop
    function eyeOf(i) {
        var p = lids[i >> 1], e = p && p[i & 1], iw = lidImage.implicitWidth, ih = lidImage.implicitHeight
        if (!e || iw <= 0 || ih <= 0) return Qt.vector4d(0, 0, 0, 0)
        var s = Math.max(width / iw, height / ih), w = iw * s, h = ih * s
        return Qt.vector4d((width - w) / 2 + e[0] * w, (height - h) / 2 + e[1] * h, e[2] * w, e[3] * w)
    }
    function tiltOf(i) { var p = lids[i >> 1], e = p && p[i & 1]; return e ? e[4] : 0 }
    function ease(x) { return x * x * (3 - 2 * x) }
    function blinkStep() {
        clock += tick / 1000
        var k = [0, 0, 0, 0]
        for (var i = 0; i < Math.min(4, lids.length); i++) {
            if (due[i] === undefined) due[i] = clock + 1 + Math.random() * 4
            var t = clock - due[i]                        // 0.09 s closing, 0.04 s shut, 0.18 s opening
            if (t > 0.31) due[i] = clock + (Math.random() < 0.12 ? 0.12 : 3 + Math.random() * 4)   // now and then twice
            else if (t > 0) k[i] = t < 0.09 ? Math.pow(t / 0.09, 1.6) : t < 0.13 ? 1 : ease(1 - (t - 0.13) / 0.18)
        }
        blink = Qt.vector4d(k[0], k[1], k[2], k[3])
    }
    onLidsUrlChanged: { due = []; blink = Qt.vector4d(0, 0, 0, 0) }

    readonly property bool on: active && wanted && depth.status === Image.Ready && fx.status !== ShaderEffect.Error

    property real time: 0
    property real px: 0                  // where the picture leans, -1..1
    property real py: 0

    Timer {
        interval: root.tick; repeat: true
        running: root.running && root.on
        onTriggered: {
            root.time = (root.time + root.tick / 1000) % 1001       // 1001 = 7 * 11 * 13, so wrapping never jumps
            root.blinkStep()
            var tx = hover.hovered ? hover.point.position.x / Math.max(1, root.width) * 2 - 1 : 0.6 * Math.sin(2 * Math.PI * root.time / 11)
            var ty = hover.hovered ? hover.point.position.y / Math.max(1, root.height) * 2 - 1 : 0.4 * Math.sin(2 * Math.PI * root.time / 7)
            root.px += (tx - root.px) * 0.08
            root.py += (ty - root.py) * 0.08
        }
    }
    HoverHandler { id: hover; enabled: root.on }

    Image {
        id: depth
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop       // cropped exactly like the picture
        source: root.wanted ? root.depthUrl : ""
    }
    Image {
        id: motion
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        source: root.wanted ? root.motionUrl : ""
    }
    readonly property bool moving: on && motion.status === Image.Ready
    ShaderEffectSource { id: mm; sourceItem: root.moving ? motion : null; visible: false }
    Image {
        id: lidImage
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        source: root.lidsUrl
    }
    Image {
        id: subject
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        source: root.behind ? root.subjectUrl : ""
    }
    readonly property bool masked: on && behind && subject.status === Image.Ready
    ShaderEffectSource { id: sm; sourceItem: root.masked ? subject : null; visible: false }
    readonly property bool blinking: on && lids.length > 0 && lidImage.status === Image.Ready
    ShaderEffectSource { id: lm; sourceItem: root.blinking ? lidImage : null; visible: false }
    ShaderEffectSource { id: pic; sourceItem: root.on ? root.source : null; hideSource: root.on; visible: false }
    ShaderEffectSource { id: map; sourceItem: root.on ? depth : null; visible: false }

    ShaderEffect {
        id: fx
        anchors.fill: parent
        visible: root.on
        property var source: pic
        property var depthMap: map
        property var motionMap: root.moving ? mm : map       // amp 0 then, so the stand-in is never read as movement
        property var subjectMap: root.masked ? sm : map
        property real behind: !root.behind ? 0 : root.masked ? 2 : 1
        property var lidMap: root.blinking ? lm : map        // blink 0 then
        property vector4d blink: root.blinking ? root.blink : Qt.vector4d(0, 0, 0, 0)
        property real life: root.life
        property real breath: root.breath ? 1 : 0
        property real fire: root.fire ? 1 : 0
        property vector4d sky: root.sky
        property real rain: root.rain ? 1 : 0
        property real shoot: root.shoot ? 1 : 0
        property real beat: root.beat
        property real sparkle: root.sparkle ? 1 : 0
        property point res: Qt.point(width, height)
        property vector4d e0: root.eyeOf(0)
        property vector4d e1: root.eyeOf(1)
        property vector4d e2: root.eyeOf(2)
        property vector4d e3: root.eyeOf(3)
        property vector4d e4: root.eyeOf(4)
        property vector4d e5: root.eyeOf(5)
        property vector4d e6: root.eyeOf(6)
        property vector4d e7: root.eyeOf(7)
        property vector4d t0: Qt.vector4d(root.tiltOf(0), root.tiltOf(1), root.tiltOf(2), root.tiltOf(3))
        property vector4d t1: Qt.vector4d(root.tiltOf(4), root.tiltOf(5), root.tiltOf(6), root.tiltOf(7))
        property real amp: root.moving ? root.strength : 0
        property real time: root.time
        property vector4d onA: Qt.vector4d(root.moves("hair"), root.moves("clothing"), root.moves("leaves"), root.moves("grass"))
        property vector4d onB: Qt.vector4d(root.moves("water"), root.moves("clouds"), root.moves("smoke"), 0)
        property real margin: 0.02 * root.strength * root.drift
        property point shift: Qt.point(root.px * 0.035 * root.strength * root.drift, root.py * 0.025 * root.strength * root.drift)
        fragmentShader: root.wanted ? root.shader : ""
    }
}
