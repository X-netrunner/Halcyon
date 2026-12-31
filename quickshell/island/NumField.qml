import QtQuick

// A number you can click and type into. It shows the value; a click turns it into an input (decimals allowed, up to 2).
// Enter or leaving the field commits, Esc cancels, the arrow keys step by `step`.
Item {
    id: f
    property var pal
    property real value: 0
    property real from: -1e9
    property real to: 1e9
    property real step: 1
    property string unit: ""
    property string zeroText: ""         // shown instead of "0 px" (e.g. "Auto", "Off")
    property bool editing: inp.activeFocus
    signal committed(real v)

    implicitWidth: 84
    implicitHeight: 28

    function r2(v) { return Math.round(v * 100) / 100 }
    function fix(v) { return r2(Math.max(f.from, Math.min(f.to, v))) }
    function fmt(v) { return String(r2(v)) }
    function nudge(dir) { f.committed(f.fix(f.value + dir * f.step)) }
    function take() {
        var n = parseFloat(String(inp.text).replace(",", "."))
        if (!isNaN(n)) f.committed(f.fix(n))
    }

    Rectangle {
        anchors.fill: parent
        radius: Math.min(8, height / 2)
        color: inp.activeFocus ? (f.pal.zen ? f.pal.field : Qt.alpha(f.pal.bg, 0.6)) : (hov.containsMouse ? f.pal.fillHover : "transparent")
        border.width: inp.activeFocus ? 1 : 0
        border.color: f.pal.accent
        Behavior on color { ColorAnimation { duration: f.pal.dFast } }
    }
    Text { font.features: ({ "zero": 1 }); font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors.centerIn: parent
        opacity: inp.activeFocus ? 0 : 1
        text: (f.zeroText !== "" && f.value === 0) ? f.zeroText : f.fmt(f.value) + f.unit
        color: f.pal.text
        font.family: f.pal.uiFont
        font.pixelSize: f.pal.tBody
        font.weight: Font.Medium
    }
    TextInput { font.hintingPreference: Font.PreferNoHinting;
        id: inp
        anchors.fill: parent
        anchors.leftMargin: 6; anchors.rightMargin: 6
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        opacity: activeFocus ? 1 : 0
        color: f.pal.text
        selectionColor: Qt.alpha(f.pal.accent, 0.4)
        selectByMouse: true
        clip: true
        font.family: f.pal.uiFont
        font.pixelSize: f.pal.tBody
        font.weight: Font.Medium
        inputMethodHints: Qt.ImhFormattedNumbersOnly
        validator: RegularExpressionValidator { regularExpression: /^-?\d{0,7}([.,]\d{0,2})?$/ }
        onEditingFinished: { f.take(); focus = false }
        Keys.onEscapePressed: { text = f.fmt(f.value); focus = false }
        Keys.onUpPressed: { f.nudge(1); text = f.fmt(f.fix(f.value + f.step)) }
        Keys.onDownPressed: { f.nudge(-1); text = f.fmt(f.fix(f.value - f.step)) }
    }
    MouseArea {
        PressTint { pal: f.pal; area: parent; hover: false }
        id: hov
        anchors.fill: parent
        enabled: !inp.activeFocus
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
        onClicked: { inp.text = f.fmt(f.value); inp.forceActiveFocus(); inp.selectAll() }
    }
}
