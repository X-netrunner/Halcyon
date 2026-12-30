import QtQuick

// Pill button. Resting = quiet raised surface; on = accent wash with a faint accent edge.
Rectangle {
    id: root
    property var pal
    property string glyph: ""
    property string label: ""
    property bool on: false
    property bool primary: false       // the window's main action (Done, Save ...): solid accent in the new style, like `on` before
    property bool danger: false        // the action can end the session (Power): quiet at rest, red only while hovered
    property int maxLabel: 220
    property int padX: 16
    property string tip: ""            // hover text (a calm icon-only chip says what it is here); shows after a short pause under the chip
    property string tipAlign: "center" // center | left | right: which edge of the chip the bubble lines up with (keeps it inside the box)
    property bool tipReady: false
    property bool busy: false         // its work is running: a sweep inside
    signal clicked()
    signal rightClicked()

    implicitHeight: 36
    implicitWidth: content.implicitWidth + padX * 2
    radius: Math.min(height / 2, 10)   // unslop: a control, not a pill
    readonly property bool solid: primary && pal.zen && !danger
    color: danger ? (ma.containsMouse ? Qt.alpha(pal.bad, 0.13) : (ma.pressed ? Qt.alpha(pal.bad, 0.18) : pal.fill))
         : solid ? (ma.containsMouse ? Qt.lighter(pal.primary, 1.08) : pal.primary)
         : pal.zen ? ((on || primary) ? pal.chosenFill : (ma.containsMouse ? pal.fillHover : pal.fill))
         : pal.calm ? ((on || primary) ? Qt.alpha(pal.accent, 0.17) : (ma.pressed ? pal.fillHover : (ma.containsMouse ? pal.fillHover : pal.fill)))
         : (on || primary) ? Qt.alpha(pal.accent, 0.18)
               : (ma.pressed ? pal.surfaceHi : (ma.containsMouse ? Qt.alpha(pal.surfaceHi, 0.9) : Qt.alpha(pal.surface, 0.8)))
    border.width: pal.calm && !danger ? 0 : 1          // calm: a soft fill is enough
    border.color: danger ? (ma.containsMouse ? Qt.alpha(pal.bad, 0.45) : pal.lineSoft) : (on || primary) ? Qt.alpha(pal.accent, 0.40) : pal.lineSoft
    scale: ma.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on border.color { ColorAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on scale { NumberAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: pal.curve } }

    BusySweep { pal: root.pal; active: root.busy; outerRadius: root.radius }
    Row {
        id: content
        anchors.centerIn: parent
        // magnetic: the main action's content leans towards the pointer, 3 px at most
        anchors.horizontalCenterOffset: root.primary && ma.containsMouse ? (ma.mouseX / root.width - 0.5) * 6 : 0
        anchors.verticalCenterOffset: root.primary && ma.containsMouse ? (ma.mouseY / root.height - 0.5) * 4 : 0
        Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 90 } }
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 90 } }
        spacing: root.label !== "" && root.glyph !== "" ? 8 : 0       // an icon-only chip stays centred
        GlyphFade { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.glyph !== ""
            glyph: root.glyph
            color: root.solid ? root.pal.primaryText
                 : root.danger ? (ma.containsMouse ? root.pal.bad : root.pal.muted)
                 : (root.on || root.primary) ? (root.pal.zen ? root.pal.chosenText : root.pal.accent) : root.pal.muted
            font.family: root.pal.font
            font.pixelSize: 15
            anchors.verticalCenter: parent.verticalCenter
            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: root.label !== ""
            text: root.label
            width: Math.min(implicitWidth, root.maxLabel)
            elide: Text.ElideRight
            color: root.solid ? root.pal.primaryText
                 : root.danger && ma.containsMouse ? root.pal.bad
                 : (root.on || root.primary) ? (root.pal.zen ? root.pal.chosenText : root.pal.calm ? root.pal.accent : root.pal.text) : (root.pal.zen ? root.pal.textSoft : root.pal.textSoft)
            font.family: root.pal.uiFont
            font.pixelSize: root.pal.tBody
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
            Behavior on color { ColorAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => m.button === Qt.RightButton ? root.rightClicked() : root.clicked()
    }

    // the hover bubble: the first part of the text (before the first "  ·  ") is the name, the rest a quieter second line; it hangs
    // under the chip, or above it when there is no room below (a chip on the bottom row of a box at the bottom of the screen)
    readonly property var tipParts: String(tip).split("  ·  ")
    readonly property string tipTitle: tipParts[0]
    readonly property string tipMore: tipParts.slice(1).join("  ·  ")
    property bool tipAbove: false
    Timer {
        id: tipT; interval: 380
        onTriggered: {
            var win = root.Window.window
            if (win) {
                var p = root.mapToItem(null, 0, root.height)
                root.tipAbove = p.y + bubble.height + 10 > win.height
            }
            root.tipReady = root.tip !== ""
        }
    }
    Connections {
        target: ma
        function onContainsMouseChanged() {
            if (ma.containsMouse) tipT.restart()
            else { tipT.stop(); root.tipReady = false }
        }
    }
    Rectangle {
        id: bubble
        z: 100
        visible: opacity > 0.01
        opacity: root.tipReady && ma.containsMouse ? 1 : 0
        y: root.tipAbove ? -height - 5 : root.height + 5
        x: root.tipAlign === "left" ? 0 : root.tipAlign === "right" ? root.width - width : (root.width - width) / 2
        width: Math.max(tipHead.implicitWidth, tipSub.visible ? tipSub.width : 0) + 18
        height: tipCol.implicitHeight + 10
        radius: 9
        color: root.pal.bg
        border.width: 1
        border.color: root.pal.line
        Behavior on opacity { NumberAnimation { duration: root.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        Column {
            id: tipCol
            anchors.centerIn: parent
            spacing: 1
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: tipHead
                anchors.horizontalCenter: tipSub.visible ? undefined : parent.horizontalCenter
                text: root.tipTitle
                color: root.pal.text
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tBody - 1
                font.weight: Font.Medium
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                id: tipSub
                visible: root.tipMore !== ""
                width: Math.min(implicitWidth, 190)
                text: root.tipMore
                wrapMode: Text.WordWrap
                color: root.pal.muted
                font.family: root.pal.uiFont
                font.pixelSize: root.pal.tCap
            }
        }
    }
}
