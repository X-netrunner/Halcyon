import QtQuick

// A small drawing of one login layout (Login builder > Layout): plain shapes in the theme's colours, nothing live.
Rectangle {
    id: t
    property var pal
    property string kind: "classic"
    property bool on: false
    signal clicked()
    implicitWidth: 156; implicitHeight: 100
    radius: 10
    color: Qt.alpha(pal.bg, 0.7)
    border.width: on ? 2 : 1
    border.color: on ? pal.accent : (ma.containsMouse ? pal.lineFocus : pal.line)
    Behavior on border.color { ColorAnimation { duration: pal.dFast } }
    readonly property color ink: Qt.alpha(pal.text, 0.7)
    readonly property color dim: Qt.alpha(pal.muted, 0.55)
    readonly property color acc: pal.accent
    component Bar: Rectangle { radius: height / 2 }

    // classic: clock, round picture, name, pill
    Item {
        anchors.fill: parent; visible: t.kind === "classic"
        Bar { x: 54; y: 12; width: 48; height: 8; color: t.ink }
        Rectangle { x: 70; y: 30; width: 16; height: 16; radius: 8; color: "transparent"; border.width: 1.5; border.color: t.acc }
        Bar { x: 64; y: 52; width: 28; height: 3; color: t.dim }
        Rectangle { x: 44; y: 62; width: 68; height: 12; radius: 6; color: "transparent"; border.width: 1; border.color: t.dim }
        Bar { x: 128; y: 86; width: 18; height: 3; color: t.dim }
    }
    // hearth: huge clock bottom left, one line bottom right
    Item {
        anchors.fill: parent; visible: t.kind === "hearth"
        Bar { x: 10; y: 54; width: 14; height: 2; color: t.dim }
        Bar { x: 10; y: 62; width: 46; height: 18; color: t.ink }
        Bar { x: 108; y: 64; width: 14; height: 2; color: t.acc }
        Rectangle { x: 90; y: 76; width: 56; height: 1.5; color: t.ink }
        Bar { x: 108; y: 84; width: 38; height: 2; color: t.dim }
        Bar { x: 98; y: 10; width: 48; height: 2; color: t.dim }
    }
    // ledger: rows with dashes, an outlined clock
    Item {
        anchors.fill: parent; visible: t.kind === "ledger"
        Repeater {
            model: 4
            delegate: Item {
                required property int index
                Bar { x: 12; y: 14 + index * 15; width: 20; height: 2; color: t.dim }
                Bar { x: 40; y: 14 + index * 15; width: index === 1 ? 26 : 34; height: 2; color: index === 1 ? t.acc : t.ink }
                Rectangle { x: 12; y: 21 + index * 15; width: 90; height: 1; color: Qt.alpha(t.dim, 0.5) }
            }
        }
        Rectangle { x: 96; y: 66; width: 50; height: 22; radius: 3; color: "transparent"; border.width: 1; border.color: t.ink }
        Bar { x: 12; y: 90; width: 70; height: 2; color: t.dim }
    }
    // constellation: stars joined by dots, the box under the picked one
    Item {
        anchors.fill: parent; visible: t.kind === "constellation"
        Bar { x: 10; y: 10; width: 26; height: 6; color: t.ink }
        Rectangle { x: 38; y: 44; width: 52; height: 1; color: Qt.alpha(t.dim, 0.9) }
        Rectangle { x: 90; y: 30; width: 1; height: 1; color: "transparent" }
        Rectangle { x: 28; y: 34; width: 22; height: 22; radius: 11; color: "transparent"; border.width: 1.5; border.color: t.acc }
        Rectangle { x: 74; y: 28; width: 12; height: 12; radius: 6; color: "transparent"; border.width: 1; border.color: t.dim }
        Rectangle { x: 112; y: 40; width: 12; height: 12; radius: 6; color: "transparent"; border.width: 1; border.color: t.dim }
        Rectangle { x: 20; y: 64; width: 38; height: 10; radius: 5; color: "transparent"; border.width: 1; border.color: t.ink }
        Bar { x: 96; y: 88; width: 50; height: 2; color: t.dim }
    }
    // custom: loose pieces with a corner grip, as if somebody was moving them
    Item {
        anchors.fill: parent; visible: t.kind === "custom"
        Rectangle { x: 14; y: 12; width: 44; height: 16; radius: 3; color: "transparent"; border.width: 1; border.color: t.acc }
        Bar { x: 20; y: 17; width: 30; height: 6; color: t.ink }
        Rectangle { x: 55; y: 25; width: 6; height: 6; radius: 3; color: t.acc }
        Rectangle { x: 96; y: 30; width: 20; height: 20; radius: 10; color: "transparent"; border.width: 1.5; border.color: t.dim }
        Rectangle { x: 60; y: 62; width: 62; height: 12; radius: 6; color: "transparent"; border.width: 1; border.color: t.ink }
        Bar { x: 18; y: 74; width: 24; height: 3; color: t.dim }
        Bar { x: 100; y: 86; width: 40; height: 3; color: t.dim }
        Text { x: 128; y: 6; text: "+"; color: t.acc; font.pixelSize: 16 }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: t.clicked() }
}
