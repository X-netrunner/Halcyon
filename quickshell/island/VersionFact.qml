import QtQuick
import QtQuick.Layouts

// One fact on a Version Center card: a quiet label on the left, the value on the right. Hidden when there is no value.
RowLayout {
    id: f
    property var pal
    property string label: ""
    property string value: ""
    property bool mono: false
    property color tone: f.pal.text
    visible: value !== ""
    Layout.fillWidth: true
    spacing: 12
    Text {
        Layout.preferredWidth: 100
        Layout.alignment: Qt.AlignTop
        text: f.label
        color: f.pal.muted
        elide: Text.ElideRight
        font.family: f.pal.uiFont
        font.pixelSize: f.pal.tCap + 1
        renderType: Text.QtRendering
    }
    Text {
        Layout.fillWidth: true
        font.features: ({ "zero": 1 }); text: f.value
        color: f.tone
        // an address stays on one line, shortened in the middle
        readonly property bool link: f.value.indexOf("://") > 0
        wrapMode: link ? Text.NoWrap : Text.WrapAnywhere
        maximumLineCount: link ? 1 : 2
        elide: link ? Text.ElideMiddle : Text.ElideRight
        font.family: f.mono ? f.pal.mono : f.pal.uiFont
        font.pixelSize: f.pal.tCap + 1
        renderType: Text.QtRendering
    }
}
