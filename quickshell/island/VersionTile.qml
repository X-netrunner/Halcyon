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
    radius: pal.rSm
    color: Qt.alpha(pal.bg, 0.35)
    border.width: 1
    border.color: pal.lineSoft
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
            text: tl.value
            elide: Text.ElideRight
            color: tl.pal.text
            font.family: tl.mono ? tl.pal.mono : tl.pal.uiFont
            font.pixelSize: tl.pal.tTitle
            font.weight: Font.Medium
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            visible: tl.sub !== ""
            text: tl.sub
            elide: Text.ElideRight
            color: tl.pal.muted
            font.family: tl.pal.uiFont
            font.pixelSize: tl.pal.tCap + 1
        }
    }
}
