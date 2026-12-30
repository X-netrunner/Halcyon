import QtQuick

// A title that settles out of scrambled letters, left to right, once (when it is created, or when `play` turns on).
// It keeps the size of the real text, so nothing around it moves. Plain text with reduced motion.
Item {
    id: d
    property var pal
    property string text: ""
    property bool play: true
    property alias color: shown.color
    property alias font: shown.font
    property alias elide: shown.elide
    property real t: 1

    implicitWidth: sizer.implicitWidth
    implicitHeight: sizer.implicitHeight
    baselineOffset: shown.baselineOffset

    function scramble(p) {
        if (p >= 1) return text
        var up = "ABCDEFGHIJKLMNOPQRSTUVWXYZ", low = "abcdefghijklmnopqrstuvwxyz"
        var fixed = Math.floor(p * text.length), out = text.slice(0, fixed)
        for (var i = fixed; i < text.length; i++) {
            var c = text[i]
            var set = up.indexOf(c) >= 0 ? up : (low.indexOf(c) >= 0 ? low : "")
            out += set === "" ? c : set[Math.floor(Math.random() * 26)]
        }
        return out
    }
    function go() {
        if (play && text !== "" && pal && pal.motion > 0.05) run.restart()
        else { run.stop(); t = 1 }
    }
    onPlayChanged: go()
    Component.onCompleted: go()

    Text { id: sizer; visible: false; text: d.text; font: shown.font; renderType: shown.renderType }
    Text {
        id: shown
        width: d.width
        text: d.scramble(d.t)
        textFormat: Text.PlainText
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.QtRendering
    }
    NumberAnimation { id: run; target: d; property: "t"; from: 0; to: 1; duration: 360 }
}
