import QtQuick

// One quiet line of the Performance tab (PerfTab.qml): a name on the left, its value on the right, and under them one thin bar.
//   label  the name      value  what it says (already formatted)      frac  0 .. 1, how full the bar is      tint  the bar's colour
//   dim    true = nothing to show (no GPU): the bar and the text are faded
Item {
    id: root
    property var pal
    property string label: ""
    property string value: ""
    property real frac: 0
    property color tint: pal.accent
    property bool dim: false
    property real shown: 1                       // 0 .. 1: fades in with the tab

    implicitHeight: 46
    opacity: (dim ? 0.45 : 1) * shown
    transform: Translate { y: (1 - root.shown) * 8 }

    // the bar eases to the new value instead of snapping each time the sampler reports
    property real eased: Math.max(0, Math.min(1, frac))
    Behavior on eased { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        id: lbl
        x: 0; y: 0
        text: root.label
        color: root.pal.muted
        font.family: root.pal.uiFont
        font.pixelSize: root.pal.tBody
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors { right: parent.right; baseline: lbl.baseline }
        text: root.value
        color: root.pal.text
        font.family: root.pal.uiFont
        font.pixelSize: root.pal.tBody
        font.weight: Font.Medium
    }
    Rectangle {
        id: track
        x: 0; y: 28
        width: parent.width; height: 4; radius: 2
        color: Qt.alpha(root.pal.text, 0.08)
        Rectangle {
            width: Math.max(root.eased > 0.004 ? 4 : 0, parent.width * root.eased)
            height: parent.height; radius: 2
            color: root.tint
            Behavior on color { ColorAnimation { duration: 400 } }
        }
    }
}
