import QtQuick

// A small picture of one edge box (Desktop builder: the preview of the screen). It replaces the old little capsule tag: each box is drawn as
// the card it really is, with a title and the kind of thing inside it, so you can tell the notification centre, the utilities, the background
// apps and the console apart at a glance. The whole card is what you drag (the window puts it where the real box will open from).
//   kind  notif | util | apps | term      mode  (term only) terminal | chat | music | off      title  the name written on the card
//   lit   the box has its own spot (or is being carried): accent edge      dragging  it is in the hand: accent wash
// Everything is drawn from shapes and the Pal colours (no icon glyphs), sized from the card's own width so it scales with the preview.
Rectangle {
    id: m
    property var pal
    property string kind: "notif"
    property string mode: "terminal"
    property string title: ""
    property bool lit: false
    property bool dragging: false

    readonly property real u: Math.max(2.4, width / 40)           // one unit of the drawing
    readonly property color ink: Qt.alpha(pal.text, 0.30)         // the bars standing for text
    readonly property color inkSoft: Qt.alpha(pal.text, 0.16)
    readonly property color chipCol: Qt.alpha(pal.text, 0.10)
    readonly property real bodyY: u * 6.4

    radius: Math.max(6, u * 2.4)
    color: dragging ? Qt.tint(Qt.alpha(pal.surface, 0.97), Qt.alpha(pal.accent, 0.22)) : Qt.alpha(pal.surface, 0.95)
    border.width: lit ? 1.5 : 1
    border.color: lit ? Qt.alpha(pal.accent, dragging ? 0.95 : 0.7) : Qt.alpha(pal.text, 0.16)
    Behavior on color { ColorAnimation { duration: 120 } }

    // ---- the title row: an accent dot and the name
    Rectangle {
        x: m.u * 2.4; y: m.u * 2.6
        width: m.u * 1.7; height: width; radius: width / 2
        color: m.pal.accent
    }
    Text {
        font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering
        x: m.u * 5.2; y: m.u * 2.6 + m.u * 0.85 - height / 2
        width: m.width - x - m.u * 2.4
        elide: Text.ElideRight
        text: m.title
        color: m.pal.text
        font.family: m.pal.uiFont
        font.pixelSize: Math.max(8, Math.round(m.u * 2.5))
        font.weight: Font.Medium
    }

    // ---- notifications: rows of a round picture and two lines
    Column {
        visible: m.kind === "notif"
        x: m.u * 2.4; y: m.bodyY
        width: m.width - m.u * 4.8
        spacing: m.u * 1.7
        Repeater {
            model: 3
            delegate: Rectangle {
                required property int index
                width: parent.width; height: m.u * 6.2
                radius: m.u * 1.6
                color: m.chipCol
                Rectangle { x: m.u * 1.3; anchors.verticalCenter: parent.verticalCenter; width: m.u * 3.4; height: width; radius: width / 2; color: index === 0 ? Qt.alpha(m.pal.accent, 0.75) : m.ink }
                Rectangle { x: m.u * 6; y: parent.height / 2 - m.u * 1.5; width: (parent.width - m.u * 8) * (index === 1 ? 0.5 : 0.62); height: m.u * 1.1; radius: height / 2; color: Qt.alpha(m.pal.text, 0.5) }
                Rectangle { x: m.u * 6; y: parent.height / 2 + m.u * 0.5; width: (parent.width - m.u * 8) * (index === 2 ? 0.7 : 0.88); height: m.u * 1.0; radius: height / 2; color: m.inkSoft }
            }
        }
    }

    // ---- utilities: a grid of tiles, then two sliders
    Item {
        visible: m.kind === "util"
        x: m.u * 2.4; y: m.bodyY
        width: m.width - m.u * 4.8
        height: m.height - m.bodyY - m.u * 2.4
        Grid {
            columns: 3
            spacing: m.u * 1.4
            Repeater {
                model: 6
                delegate: Rectangle {
                    required property int index
                    width: (m.width - m.u * 4.8 - m.u * 2.8) / 3; height: m.u * 5.2
                    radius: m.u * 1.6
                    color: (index === 0 || index === 1) ? Qt.alpha(m.pal.accent, 0.5) : m.chipCol
                    Rectangle { anchors.centerIn: parent; width: m.u * 2.2; height: width; radius: m.u * 0.7; color: (index === 0 || index === 1) ? Qt.alpha(m.pal.bg, 0.8) : m.ink }
                }
            }
        }
        Repeater {
            model: 2
            delegate: Item {
                required property int index
                y: m.u * 13.6 + index * m.u * 4.4
                width: parent.width; height: m.u * 2
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: m.u * 0.9; radius: height / 2; color: m.inkSoft }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * (index === 0 ? 0.42 : 0.66); height: m.u * 0.9; radius: height / 2; color: Qt.alpha(m.pal.accent, 0.8) }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; x: parent.width * (index === 0 ? 0.42 : 0.66) - width / 2; width: m.u * 2; height: width; radius: width / 2; color: m.pal.text }
            }
        }
    }

    // ---- background apps: rows of an app icon, a name and a small pill
    Column {
        visible: m.kind === "apps"
        x: m.u * 2.4; y: m.bodyY
        width: m.width - m.u * 4.8
        spacing: m.u * 1.7
        Repeater {
            model: 3
            delegate: Rectangle {
                required property int index
                width: parent.width; height: m.u * 5.4
                radius: m.u * 1.6
                color: m.chipCol
                Rectangle { x: m.u * 1.2; anchors.verticalCenter: parent.verticalCenter; width: m.u * 3.2; height: width; radius: m.u * 1; color: index === 0 ? Qt.alpha(m.pal.accent, 0.75) : m.ink }
                Rectangle { x: m.u * 5.4; anchors.verticalCenter: parent.verticalCenter; width: (parent.width - m.u * 14) * (index === 1 ? 0.6 : 0.8); height: m.u * 1.1; radius: height / 2; color: Qt.alpha(m.pal.text, 0.5) }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: m.u * 1.2; anchors.verticalCenter: parent.verticalCenter; width: m.u * 4.4; height: m.u * 2.2; radius: height / 2; color: m.inkSoft }
            }
        }
    }

    // ---- the console: a terminal, the AI chat, the music card, or nothing
    Item {
        visible: m.kind === "term"
        x: m.u * 2.4; y: m.bodyY
        width: m.width - m.u * 4.8
        height: m.height - m.bodyY - m.u * 2.4
        // terminal
        Column {
            visible: m.mode === "terminal"
            spacing: m.u * 1.6
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; text: "~ $"; color: m.pal.accent; font.family: m.pal.mono; font.pixelSize: Math.max(7, Math.round(m.u * 2.3)) }
            Repeater {
                model: [0.78, 0.5, 0.64, 0.36]
                delegate: Rectangle { required property real modelData; width: (m.width - m.u * 4.8) * modelData; height: m.u * 1.1; radius: height / 2; color: m.ink }
            }
            Rectangle { width: m.u * 1.6; height: m.u * 2.6; radius: m.u * 0.3; color: Qt.alpha(m.pal.accent, 0.85) }
        }
        // AI chat
        Item {
            visible: m.mode === "chat"
            anchors.fill: parent
            Rectangle { x: 0; y: 0; width: parent.width * 0.62; height: m.u * 5.4; radius: m.u * 1.8; color: m.chipCol }
            Rectangle { anchors.right: parent.right; y: m.u * 7; width: parent.width * 0.7; height: m.u * 5.4; radius: m.u * 1.8; color: Qt.alpha(m.pal.accent, 0.4) }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: m.u * 4.2; radius: height / 2; color: m.inkSoft }
        }
        // music
        Item {
            visible: m.mode === "music"
            anchors.fill: parent
            Rectangle { x: 0; y: 0; width: m.u * 10; height: width; radius: m.u * 2; color: Qt.alpha(m.pal.accent, 0.5) }
            Rectangle { x: m.u * 12; y: m.u * 2; width: (parent.width - m.u * 12) * 0.8; height: m.u * 1.3; radius: height / 2; color: Qt.alpha(m.pal.text, 0.5) }
            Rectangle { x: m.u * 12; y: m.u * 5; width: (parent.width - m.u * 12) * 0.5; height: m.u * 1.0; radius: height / 2; color: m.inkSoft }
            Rectangle { y: m.u * 12; width: parent.width; height: m.u * 0.9; radius: height / 2; color: m.inkSoft }
            Rectangle { y: m.u * 12; width: parent.width * 0.4; height: m.u * 0.9; radius: height / 2; color: Qt.alpha(m.pal.accent, 0.85) }
        }
        // nothing
        Text {
            visible: m.mode === "off"
            anchors.centerIn: parent
            text: "off"
            color: m.pal.muted
            font.family: m.pal.uiFont
            font.pixelSize: Math.max(8, Math.round(m.u * 2.5))
        }
    }
}
