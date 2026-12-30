import QtQuick
import QtQuick.Shapes

// The game bar: a slim side bar that flares into the screen edge. It springs out of the edge and stretches a little under the
// pointer, like a rubber band; tucked, only a line is left. Drawn for the left edge, `atRight` mirrors it.
// Holds no window of its own (GamePill.qml does).
Item {
    id: n
    property var pal
    property bool atRight: false
    property bool tucked: false
    property bool recording: false
    property bool micMuted: false
    property bool dnd: false
    property bool lean: false
    property string name: ""
    property string time: ""
    signal picked(string id)

    readonly property bool hovered: hover.hovered
    readonly property Item hitItem: hit
    readonly property bool calm: !!pal && pal.motion !== undefined && pal.motion <= 0.05
    property string tip: ""
    property real tipY: 0
    onTuckedChanged: if (tucked) tip = ""

    // the only part that takes the pointer (the window's mask follows it)
    Item {
        id: hit
        width: n.tucked ? 9 : 74
        height: 420
        x: n.atRight ? n.width - width : 0
        HoverHandler { id: hover }
    }

    // the line left on the edge while tucked (red while recording)
    Rectangle {
        x: n.atRight ? n.width - width - 1 : 1
        y: 210 - height / 2
        width: 3; height: 44; radius: 1.5
        color: n.recording ? "#e5484d" : n.pal.accent
        opacity: n.tucked ? 0.9 : 0
    }

    Item {
        id: bar
        width: 68; height: 420
        x: n.atRight ? n.width - width : 0
        visible: sx > 0.02
        property real sx: n.tucked ? 0 : (n.hovered ? 1.07 : 1)
        property real sy: !n.tucked && n.hovered ? 0.98 : 1
        Behavior on sx { enabled: !n.calm; NumberAnimation { duration: 500; easing.type: Easing.OutBack; easing.overshoot: 2 } }
        Behavior on sy { enabled: !n.calm; NumberAnimation { duration: 500; easing.type: Easing.OutBack } }
        transform: Scale { origin.x: n.atRight ? 68 : 0; origin.y: 210; xScale: bar.sx; yScale: bar.sy }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { origin.x: 34; xScale: n.atRight ? -1 : 1 }
            ShapePath {
                fillColor: Qt.alpha(n.pal.bg, 0.96)
                strokeColor: "transparent"
                startX: 0; startY: 0
                PathCubic { x: 34; y: 36; control1X: 0; control1Y: 28; control2X: 14; control2Y: 34 }
                PathCubic { x: 68; y: 76; control1X: 58; control1Y: 38; control2X: 68; control2Y: 52 }
                PathLine { x: 68; y: 344 }
                PathCubic { x: 34; y: 384; control1X: 68; control1Y: 368; control2X: 58; control2Y: 382 }
                PathCubic { x: 0; y: 420; control1X: 14; control1Y: 386; control2X: 0; control2Y: 392 }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 56
            text: n.time; color: n.recording ? "#f2767c" : n.pal.text; font.family: n.pal.uiFont; font.pixelSize: 12
            HoverHandler { onHoveredChanged: { n.tip = hovered ? n.name + (n.lean ? "  (lean)" : "") : ""; n.tipY = 64 } }
        }

    Repeater {
            model: ["record", "shot", "discord", "mic", "dnd", "move", "stop"]
            delegate: Rectangle {
                id: btn
                required property int index
                required property string modelData
                readonly property bool red: modelData === "stop" || (modelData === "record" && n.recording)
                readonly property bool lit: red || (modelData === "mic" && n.micMuted) || (modelData === "dnd" && n.dnd)
                readonly property int glyph: ({ record: 0xF044A, shot: 0xF0100, discord: 0xF066F, mic: n.micMuted ? 0xF036D : 0xF036C,
                                                dnd: n.dnd ? 0xF009B : 0xF009A, move: 0xF0041, stop: 0xF04DB })[modelData]
                readonly property string label: ({ record: n.recording ? "Stop recording" : "Record", shot: "Screenshot", discord: "Discord",
                                                   mic: n.micMuted ? "Mic off" : "Mic on", dnd: n.dnd ? "Popups off" : "Popups on",
                                                   move: "Move to the other side", stop: "Hold to stop the game" })[modelData]
                width: 40; height: 40; radius: 20
                x: 14
                y: 82 + index * 42
                color: area.containsMouse ? Qt.alpha(red ? "#e5484d" : n.pal.accent, 0.24) : (lit ? Qt.alpha(red ? "#e5484d" : n.pal.accent, 0.14) : "transparent")
                scale: area.pressed ? 0.92 : (area.containsMouse ? 1.1 : 1)
                Behavior on scale { enabled: !n.calm; NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                GlyphFade {
                    anchors.centerIn: parent
                    glyph: String.fromCodePoint(btn.glyph)
                    color: btn.red ? "#f2767c" : n.pal.text
                    font.family: n.pal.font; font.pixelSize: 18
                }
                HoldArea {
                    id: area
                    anchors.fill: parent
                    hold: btn.modelData === "stop"
                    barColor: "#e5484d"
                    onContainsMouseChanged: if (containsMouse) { n.tip = btn.label; n.tipY = btn.y + 20 } else if (n.tip === btn.label) n.tip = ""
                    onTapped: n.picked(btn.modelData)
                    onConfirmed: n.picked(btn.modelData)
                }
            }
        }
    }

    // what the thing under the pointer is
    Rectangle {
        visible: !n.tucked && n.tip !== ""
        width: Math.min(tipText.implicitWidth + 20, 220); height: 28; radius: 14
        x: n.atRight ? n.width - 84 - width : 84
        y: n.tipY - height / 2
        color: Qt.alpha(n.pal.bg, 0.96)
        Text { id: tipText; anchors.centerIn: parent; width: parent.width - 20; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter
               text: n.tip; color: n.pal.text; font.family: n.pal.uiFont; font.pixelSize: 12 }
    }
}
