import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "BarLayout.js" as BL

// Part of the bar builder window (BarBuilderWindow.qml). `bb` is that window.
Row {
    required property var bb
    id: nb
    property string label: ""
    property int labelW: 0               // a fixed label width, so several boxes line up in a column (0 = as wide as the text)
    property var value: null            // px, or null = automatic
    property int shown: 0               // what automatic comes to, in px
    property int maxV: 80
    property string autoWord: "auto"
    signal commit(var v)
    spacing: 6
    function now() { return value === null ? shown : value }
    onValueChanged: fld.text = value === null ? "" : String(value)
    Component.onCompleted: fld.text = value === null ? "" : String(value)

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; width: nb.labelW > 0 ? nb.labelW : implicitWidth; text: nb.label; color: bb.pal.muted; font.family: bb.pal.uiFont; font.pixelSize: bb.pal.tCap }
    Rectangle {
        width: 26; height: 28; radius: 8
        anchors.verticalCenter: parent.verticalCenter
        color: mma.containsMouse ? Qt.alpha(bb.pal.surfaceHi, 0.9) : Qt.alpha(bb.pal.surface, 0.8)
        transform: PressShrink { pal: bb.pal; area: mma }
        Behavior on color { ColorAnimation { duration: bb.pal.dFast } }
        border.width: bb.pal.calm ? 0 : 1; border.color: bb.pal.lineSoft
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "−"; color: bb.pal.text; font.family: bb.pal.uiFont; font.pixelSize: 14 }
        MouseArea { id: mma; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nb.commit(Math.max(0, nb.now() - 1)) }
    }
    Rectangle {
        width: 76; height: 28; radius: 8
        anchors.verticalCenter: parent.verticalCenter
        color: bb.pal.zen ? bb.pal.field : Qt.alpha(bb.pal.surface, 0.8)
        border.width: bb.pal.zen && !fld.activeFocus ? 0 : 1
        border.color: fld.activeFocus ? bb.pal.accent : Qt.alpha(bb.pal.accent, nb.value === null ? 0.25 : 0.45)
        TextInput { font.hintingPreference: Font.PreferNoHinting;
            id: fld
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            color: bb.pal.text
            selectByMouse: true
            clip: true
            font.family: bb.pal.uiFont
            font.pixelSize: bb.pal.tBody
            font.weight: Font.Medium
            inputMethodHints: Qt.ImhFormattedNumbersOnly
            validator: RegularExpressionValidator { regularExpression: /^\d{0,5}([.,]\d{0,2})?$/ }
            onEditingFinished: { var n = parseFloat(String(text).replace(",", ".")); nb.commit(text === "" ? null : (isNaN(n) ? nb.value : Math.min(nb.maxV, Math.round(n * 100) / 100))); bb.forceActiveFocus() }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            visible: fld.text === "" && !fld.activeFocus
            anchors.centerIn: parent
            text: nb.autoWord + " · " + nb.shown
            color: bb.pal.muted
            font.family: bb.pal.uiFont
            font.pixelSize: bb.pal.tCap
            font.italic: true
        }
    }
    Rectangle {
        width: 26; height: 28; radius: 8
        anchors.verticalCenter: parent.verticalCenter
        color: pma.containsMouse ? Qt.alpha(bb.pal.surfaceHi, 0.9) : Qt.alpha(bb.pal.surface, 0.8)
        transform: PressShrink { pal: bb.pal; area: pma }
        Behavior on color { ColorAnimation { duration: bb.pal.dFast } }
        border.width: bb.pal.calm ? 0 : 1; border.color: bb.pal.lineSoft
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "+"; color: bb.pal.text; font.family: bb.pal.uiFont; font.pixelSize: 14 }
        MouseArea { id: pma; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nb.commit(Math.min(nb.maxV, nb.now() + 1)) }
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.verticalCenter: parent.verticalCenter; text: "px"; color: bb.pal.muted; font.family: bb.pal.uiFont; font.pixelSize: bb.pal.tCap }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        visible: nb.value !== null && nb.autoWord === "auto"
        anchors.verticalCenter: parent.verticalCenter
        text: "↺ auto"
        color: ama.containsMouse ? bb.pal.accent : bb.pal.muted
        transform: PressShrink { pal: bb.pal; area: ama }
        font.family: bb.pal.uiFont
        font.pixelSize: bb.pal.tCap
        MouseArea { id: ama; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nb.commit(null) }
    }
}
