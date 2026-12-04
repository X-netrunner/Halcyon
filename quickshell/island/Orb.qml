import QtQuick
import Quickshell

// A round button with one glyph, for the compact new-note panel (NotesMenu.qml): a soft disc with a hairline ring, an optional
// red dot in its corner (something is waiting), and the name as a tooltip while the pointer rests on it.
//
//   glyph    a Nerd Font code point          tone      "muted" (grey glyph) | "accent" (the glyph in the accent colour)
//   primary  the tinted accent disc (the send button)   badge   show the red dot
//   size     the disc's diameter             enabledBtn   false = dimmed, no clicks
Item {
    id: o
    property var pal
    property int glyph: 0
    property string tip: ""
    property string tone: "muted"
    property bool primary: false
    property bool badge: false
    property bool danger: false
    property bool enabledBtn: true
    property int size: 40
    signal clicked()

    implicitWidth: size
    implicitHeight: size
    opacity: enabledBtn ? 1 : 0.4
    Behavior on opacity { NumberAnimation { duration: o.pal.dFast } }

    Rectangle {
        id: disc
        anchors.fill: parent
        radius: width / 2
        color: o.primary ? Qt.alpha(o.pal.accent, ma.containsMouse && o.enabledBtn ? 0.34 : 0.24)
                         : Qt.alpha(o.pal.text, ma.containsMouse && o.enabledBtn ? 0.11 : 0.06)
        border.width: 1
        border.color: o.primary ? Qt.alpha(o.pal.accent, 0.55) : (o.danger ? Qt.alpha(o.pal.bad, 0.6) : o.pal.lineSoft)
        scale: ma.pressed && o.enabledBtn ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: o.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: o.pal.curveCalm } }
        Behavior on scale { NumberAnimation { duration: o.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: o.pal.curve } }
    }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors.centerIn: parent
        text: String.fromCodePoint(o.glyph)
        color: o.danger ? o.pal.bad : (o.primary || o.tone === "accent") ? o.pal.accent : (ma.containsMouse ? o.pal.text : o.pal.muted)
        font.family: o.pal.font
        font.pixelSize: Math.round(o.size * 0.46)
    }

    Rectangle {
        visible: o.badge
        width: Math.max(8, Math.round(o.size * 0.22))
        height: width
        radius: width / 2
        color: o.pal.bad
        anchors { top: parent.top; right: parent.right; topMargin: 1; rightMargin: 1 }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: o.enabledBtn
        cursorShape: Qt.PointingHandCursor
        onClicked: o.clicked()
    }

    Tip { pal: o.pal; target: o; text: o.tip; shown: ma.containsMouse && o.enabledBtn }
}
