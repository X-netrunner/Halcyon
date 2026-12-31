import QtQuick

// A pill button for things that just DO something (repaint the terminals, reload, next wallpaper ...). Same look as Chip, but
// it answers the click: it lights up in the accent and shows a tick (and `doneLabel`, if given) for a moment, then settles
// back. `on` can still light it permanently (e.g. a mode that is active).
Rectangle {
    id: root
    property var pal
    property string glyph: ""
    property string label: ""
    property string doneLabel: ""      // what it says for a moment after the click ("" = the same label, with a tick)
    property bool on: false
    property bool primary: false       // the window's main action (Done ...): solid accent in the new style
    property bool disabled: false      // greyed out: no hover, no click (e.g. a tool that was not installed)
    property bool flashing: false
    property int maxLabel: 1000
    property bool busy: false
    signal clicked()

    // natural (unsqueezed) width of the content; the label only shrinks (elides) when the chip is made narrower than this
    readonly property real glyphW: glyphText.visible ? glyphText.implicitWidth + content.spacing : 0
    readonly property real labelNatural: Math.min(lbl.implicitWidth, maxLabel)
    implicitHeight: 36
    implicitWidth: glyphW + labelNatural + 32
    clip: true
    radius: Math.min(height / 2, 10)   // unslop: a control, not a pill
    readonly property bool solid: primary && pal.zen && !disabled
    readonly property bool dimmed: disabled && !busy
    color: dimmed ? Qt.alpha(pal.surface, 0.35)
         : solid ? (ma.containsMouse || flashing ? Qt.lighter(pal.primary, 1.08) : pal.primary)
         : flashing ? Qt.alpha(pal.accent, 0.30)
         : pal.zen ? ((on || primary) ? pal.chosenFill : (ma.containsMouse || ma.pressed ? pal.fillHover : pal.fill))
         : (on || primary) ? Qt.alpha(pal.accent, pal.calm ? 0.17 : 0.18)
         : pal.calm ? (ma.containsMouse || ma.pressed ? pal.fillHover : pal.fill)
         : (ma.pressed ? pal.surfaceHi : (ma.containsMouse ? Qt.alpha(pal.surfaceHi, 0.9) : Qt.alpha(pal.surface, 0.8)))
    border.width: pal.zen || (pal.calm && !flashing) ? 0 : 1      // calm: no outline at rest (the tick flash still rings); new: never
    border.color: dimmed ? Qt.alpha(pal.lineSoft, 0.5) : flashing ? pal.accent : ((on || primary) ? Qt.alpha(pal.accent, 0.40) : pal.lineSoft)
    scale: ma.pressed && !disabled && !busy ? 0.95 : 1
    Behavior on color { ColorAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on border.color { ColorAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    Behavior on scale { NumberAnimation { duration: pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: pal.curve } }

    Timer { id: doneT; interval: 1700; onTriggered: root.flashing = false }

    BusySweep { pal: root.pal; active: root.busy; outerRadius: root.radius }
    Row {
        id: content
        anchors.centerIn: parent
        spacing: 8
        GlyphFade { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: glyphText
            visible: root.flashing || root.glyph !== ""
            glyph: root.flashing ? "✓" : root.glyph
            color: root.flashing ? "transparent" : root.solid ? root.pal.primaryText : root.on || root.primary ? (root.pal.zen ? root.pal.chosenText : root.pal.accent) : root.pal.muted
            font.family: root.flashing ? root.pal.uiFont : root.pal.font
            font.pixelSize: root.flashing ? 14 : 15
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
            CheckDraw { anchors.centerIn: parent; width: 14; height: 14; visible: root.flashing; pal: root.pal
                        color: root.solid ? root.pal.primaryText : (root.pal.zen ? root.pal.chosenText : root.pal.accent) }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: lbl
            text: root.flashing && root.doneLabel !== "" ? root.doneLabel : root.label
            width: Math.max(0, Math.min(implicitWidth, root.maxLabel, root.width - 32 - root.glyphW))
            elide: Text.ElideRight
            color: root.dimmed ? root.pal.mutedFaint : root.solid ? root.pal.primaryText
                 : (root.flashing || root.on || root.primary ? (root.pal.zen ? root.pal.chosenText : root.pal.text) : (root.pal.zen ? root.pal.textSoft : root.pal.textSoft))
            font.family: root.pal.uiFont
            font.pixelSize: root.pal.tBody
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: !root.disabled && !root.busy
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.flashing = true; doneT.restart(); root.clicked() }
    }
}
