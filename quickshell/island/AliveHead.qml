import QtQuick
import QtQuick.Layouts

// A section row of the Alive wallpaper card (AliveCard.qml): click to open it; what is set shows while it is closed.
Rectangle {
    id: h
    property var pal
    property string text: ""
    property string summary: ""
    property bool open: false
    signal toggled()
    Layout.fillWidth: true
    implicitHeight: 40
    radius: pal.rSm
    color: ma.pressed ? pal.wash3 : (ma.containsMouse ? pal.wash2 : pal.fill)
    Behavior on color { ColorAnimation { duration: pal.dFast } }
    border.width: activeFocus ? pal.focusRing : 0
    border.color: pal.lineFocus
    activeFocusOnTab: true
    Keys.onReturnPressed: toggled()
    Keys.onSpacePressed: toggled()
    Text { id: name; x: 12; anchors.verticalCenter: parent.verticalCenter; text: h.text; color: h.pal.text; font.family: h.pal.uiFont; font.pixelSize: h.pal.tBody }
    Text {
        anchors { left: name.right; leftMargin: 12; right: arrow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
        text: h.open ? "" : h.summary
        color: h.pal.muted; font.family: h.pal.uiFont; font.pixelSize: 12
    }
    Text { id: arrow; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        text: h.open ? "\u25B4" : "\u25BE"; color: h.pal.muted; font.pixelSize: 12 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: h.toggled() }
}
