import QtQuick
import QtQuick.Effects

// A round profile picture (an initial when there is none) in a ring that flares with every key press, like the classic login screen's.
//   LoginAvatar { host: ...; src: "/path/or/empty"; initial: "N"; size: 92; glow: true }
Item {
    id: a
    property var host
    property string src: ""
    property string initial: "?"
    property real size: 92
    property bool glow: false             // a halo of two more rings (the picked star of the constellation layout)
    property bool keyRings: true          // the rings that leave on every key press (only the star that is typed into needs them)
    property bool turn: false             // turn in from the side when the user changes (host.spin)
    width: size; height: size
    readonly property var pal: host.pal
    opacity: turn ? 1 - 0.75 * host.spin : 1
    transform: [ Rotation { origin.x: a.size / 2; origin.y: a.size / 2; axis { x: 0; y: 1; z: 0 } angle: a.turn ? host.spinDir * 80 * host.spin : 0 },
                 Translate { x: a.turn ? host.spinDir * 46 * host.spin : 0 } ]

    Rectangle { visible: a.glow; anchors.centerIn: parent; width: a.size + 26; height: width; radius: width / 2; color: "transparent"; border.width: 1; border.color: Qt.alpha(a.pal.accent, 0.12 + 0.2 * host.energy) }
    Rectangle { visible: a.glow; anchors.centerIn: parent; width: a.size + 14; height: width; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: Qt.alpha(a.pal.accent, 0.3 + 0.3 * host.energy) }
    // every key press sends a ring out; three take turns so fast typing overlaps instead of restarting
    Repeater {
        model: host.interactive && a.keyRings ? 3 : 0
        delegate: Rectangle {
            id: keyRing
            required property int index
            anchors.fill: parent; radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: host.statusKind === "bad" ? a.pal.bad : a.pal.accent
            opacity: 0
            ParallelAnimation {
                id: kra
                NumberAnimation { target: keyRing; property: "scale"; from: 1.0; to: 1.45 + 0.45 * host.energy; duration: 820; easing.type: Easing.OutCubic }
                NumberAnimation { target: keyRing; property: "opacity"; from: 0.45 + 0.45 * host.energy; to: 0; duration: 820; easing.type: Easing.OutQuad }
            }
            Connections { target: host; function onKickTickChanged() { if (host.kickTick % 3 === keyRing.index) kra.restart() } }
        }
    }
    Rectangle {
        anchors.fill: parent; radius: width / 2
        color: a.pal.ringFill
        border.width: 2
        border.color: Qt.alpha(host.statusKind === "bad" ? a.pal.bad : a.pal.accent, 0.55 + 0.45 * host.energy)
    }
    Item {
        anchors.centerIn: parent
        width: a.size - 12; height: width
        layer.enabled: img.status === Image.Ready
        layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
        Image {
            id: img
            anchors.fill: parent
            source: a.src === "" ? "" : (/^[a-z]+:\/\//.test(a.src) ? a.src : "file://" + encodeURI(a.src).replace(/#/g, "%23").replace(/\?/g, "%3F"))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(Math.round(a.size * 2), Math.round(a.size * 2))
            visible: status === Image.Ready
        }
    }
    Item { id: mask; width: a.size - 12; height: width; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: width / 2; color: "black" } }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
        anchors.centerIn: parent
        visible: img.status !== Image.Ready
        text: a.initial
        color: a.pal.accent
        font.family: a.pal.uiFont
        font.pixelSize: Math.round(a.size * 0.43)
        font.weight: Font.Medium
    }
}
