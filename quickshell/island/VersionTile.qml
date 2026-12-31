import QtQuick
import QtQuick.Layouts

// One fact on the Halcyon card in the Version Center: a small label, the value, and a line under it. It is flat; the whole card around it does the tilting.
Rectangle {
    id: tl
    property var pal
    property string label: ""
    property string value: ""
    property string sub: ""
    property bool mono: false
    property int idx: 0                     // position in the grid: the tiles come in one after another
    property real appear: 0
    Component.onCompleted: appearA.start()
    SequentialAnimation {
        id: appearA
        PauseAnimation { duration: tl.pal.motion > 0.05 ? 90 + tl.idx * 55 : 0 }
        NumberAnimation { target: tl; property: "appear"; from: 0; to: 1; duration: tl.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: tl.pal.curveDecel }
    }
    opacity: appear
    transform: Translate { y: (1 - tl.appear) * 10 }
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1
    implicitHeight: tlCol.implicitHeight + 24
    // a cut-off value opens inside its own tile: click, Enter or Space
    property bool open: false
    readonly property bool canOpen: open || valueT.truncated || subT.truncated
    activeFocusOnTab: canOpen
    Keys.onReturnPressed: if (canOpen) open = !open
    Keys.onSpacePressed: if (canOpen) open = !open
    Behavior on implicitHeight { enabled: tl.appear >= 1 && tl.pal.motion > 0.05; NumberAnimation { duration: tl.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: tl.pal.curve } }
    clip: true
    PressTint { pal: tl.pal; area: pressMa }
    MouseArea { id: pressMa; hoverEnabled: true; anchors.fill: parent; enabled: tl.canOpen; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: tl.open = !tl.open }
    radius: pal.rSm
    color: Qt.alpha(pal.bg, 0.35)
    border.width: 1
    border.color: activeFocus ? pal.lineFocus : pal.lineSoft
    // a changed value (after an update, a pin, a check) flashes the edge once
    onValueChanged: if (appear >= 1) flashA.restart()
    Rectangle {
        id: flashR
        anchors.fill: parent
        radius: tl.radius
        color: "transparent"
        border.width: 1
        border.color: tl.pal.accent
        opacity: 0
    }
    SequentialAnimation {
        id: flashA
        NumberAnimation { target: flashR; property: "opacity"; to: 0.85; duration: tl.pal.dFast }
        NumberAnimation { target: flashR; property: "opacity"; to: 0; duration: tl.pal.dSlow }
    }
    ColumnLayout {
        id: tlCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 4
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            text: tl.label
            color: tl.pal.muted
            font.family: tl.pal.uiFont
            font.pixelSize: tl.pal.tCap
            font.weight: Font.Medium
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            id: valueT
            font.features: ({ "zero": 1 }); text: tl.value
            elide: tl.open ? Text.ElideNone : Text.ElideRight
            wrapMode: tl.open ? Text.WrapAtWordBoundaryOrAnywhere : Text.NoWrap
            color: tl.pal.text
            font.family: tl.mono ? tl.pal.mono : tl.pal.uiFont
            font.pixelSize: tl.pal.tTitle
            font.weight: Font.Medium
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            visible: tl.sub !== ""
            id: subT
            text: tl.sub
            elide: tl.open ? Text.ElideNone : Text.ElideRight
            wrapMode: tl.open ? Text.WrapAtWordBoundaryOrAnywhere : Text.NoWrap
            color: tl.pal.muted
            font.family: tl.pal.uiFont
            font.pixelSize: tl.pal.tCap + 1
        }
    }
}
