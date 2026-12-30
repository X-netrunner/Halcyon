import QtQuick
import "LoginLayouts.js" as LL

// One status chip of the Glance layout: a glyph and a few words in a solid tonal pill (never see-through, so a busy wallpaper cannot read through it).
//   LoginChip { pal: pal; glyph: "\u{F05A9}"; label: "HomeWifi"; tone: "muted" }
// tone: muted | accent | warn | bad.  iconOnly: only the glyph, and the words grow out on hover (the pill springs wider).
// It answers the pointer with a spring: a little bigger under it, a little smaller while pressed, and the width follows the words.
Rectangle {
    id: c
    property var pal
    property string glyph: ""
    property string label: ""
    property string tone: "muted"
    property bool iconOnly: false
    property bool clickable: false
    signal clicked()

    readonly property real mo: pal && pal.motion !== undefined ? pal.motion : 1
    readonly property bool showText: label !== "" && (!iconOnly || ma.containsMouse)
    readonly property color ink: tone === "bad" ? pal.bad : (tone === "warn" ? pal.warn : (tone === "accent" ? pal.accent : pal.muted))
    readonly property real padX: 13

    height: 34
    radius: height / 2
    implicitWidth: padX * 2 + gl.implicitWidth + (showText ? 7 + tx.implicitWidth : 0)
    width: implicitWidth
    color: tone === "bad" ? Qt.alpha(pal.bad, 0.16) : Qt.alpha(pal.surface, 0.92)
    border.width: 1
    border.color: tone === "bad" ? Qt.alpha(pal.bad, 0.5) : pal.line
    scale: ma.pressed ? 0.94 : (ma.containsMouse && c.clickable ? 1.05 : 1)
    clip: true

    Behavior on implicitWidth { NumberAnimation { duration: LL.ms(c.pal, 380); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
    Behavior on scale { NumberAnimation { duration: LL.ms(c.pal, 260); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.spring } }
    Behavior on color { ColorAnimation { duration: LL.ms(c.pal, 200); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.fx } }

    // hover wash
    Rectangle {
        anchors.fill: parent; radius: parent.radius
        color: c.pal.text
        opacity: ma.containsMouse ? 0.07 : 0
        Behavior on opacity { NumberAnimation { duration: LL.ms(c.pal, 160); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.fx } }
    }
    GlyphFade {
        id: gl
        renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
        x: c.padX; anchors.verticalCenter: parent.verticalCenter
        glyph: c.glyph
        color: c.ink
        font.family: c.pal.mono; font.pixelSize: 16
        Behavior on color { ColorAnimation { duration: LL.ms(c.pal, 200) } }
    }
    Text {
        id: tx
        renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting
        x: c.padX + gl.implicitWidth + 7; anchors.verticalCenter: parent.verticalCenter
        text: c.label
        color: c.tone === "bad" ? c.pal.bad : c.pal.text
        font.family: c.pal.uiFont; font.pixelSize: c.pal.tCap + 2
        opacity: c.showText ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: LL.ms(c.pal, 180); easing.type: Easing.BezierSpline; easing.bezierCurve: LL.fx } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: c.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (c.clickable) c.clicked()
    }
}
