import QtQuick
import QtQuick.Layouts

// Part of StartupWindow.qml. Its own file, not an inline component: inline components of that window fail to resolve on some Qt builds
// ("SwSearch is not a type"). The palette (and the "still" flag, Settings > Motion reduced) come from the window.
// the search field: one per tab that has a list, both always show the same text (the window's `query`, passed in and reported back)
Rectangle {
    id: sb
    property var pal
    property bool still: false
    property alias input: field
    property string placeholder: ""
    property string query: ""
    signal queryEdited(string q)
    implicitWidth: 240
    implicitHeight: 32
    radius: 10
    color: Qt.alpha(sb.pal.text, field.activeFocus || sbHover.hovered ? 0.085 : 0.055)
    Behavior on color { enabled: !sb.still; SwCol { pal: sb.pal } }
    HoverHandler { id: sbHover }
    onQueryChanged: if (field.text !== sb.query) field.text = sb.query
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12; anchors.rightMargin: 8
        spacing: 8
        SwText { pal: sb.pal; text: "\uf002"; font.family: sb.pal.font; font.pixelSize: sb.pal.tCap; color: sb.pal.muted }
        TextInput {
            id: field
            Layout.fillWidth: true
            color: sb.pal.text
            selectionColor: Qt.alpha(sb.pal.accent, 0.4)
            selectedTextColor: sb.pal.text
            font.family: sb.pal.uiFont; font.pixelSize: sb.pal.tBody
            font.hintingPreference: Font.PreferNoHinting
            renderType: TextInput.QtRendering
            clip: true; selectByMouse: true
            onTextChanged: sb.queryEdited(text)
            SwText {
                pal: sb.pal
                visible: field.text === "" && !field.activeFocus
                text: sb.placeholder
                color: sb.pal.muted
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Item {
            visible: field.text !== ""
            Layout.preferredWidth: 18; Layout.preferredHeight: 18
            SwText { pal: sb.pal; anchors.centerIn: parent; text: String.fromCodePoint(0xF0156); font.family: sb.pal.font; font.pixelSize: sb.pal.tCap; color: clearMa.containsMouse ? sb.pal.text : sb.pal.muted }
            MouseArea { id: clearMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: field.text = "" }
        }
    }
}
