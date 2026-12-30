import QtQuick
import "Greys.js" as Greys

// Part of QuickChat.qml (the AI chatbox).
Rectangle {
    id: fd
    required property var pal
    property alias text: ti.text
    property string placeholder: ""
    property bool secret: false
    signal committed(string value)
    signal escaped()
    implicitHeight: 26
    radius: 8
    color: pal.field
    border.width: 1
    border.color: ti.activeFocus ? pal.lineFocus : pal.lineSoft
    TextInput { font.hintingPreference: Font.PreferNoHinting;
        id: ti
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
        color: Greys.white
        selectionColor: Qt.alpha(fd.pal.accent, 0.45)
        font.family: fd.pal.mono
        font.pixelSize: 12
        clip: true
        echoMode: fd.secret ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        onEditingFinished: fd.committed(text)
        Keys.onEscapePressed: fd.escaped()
    }
    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
        visible: ti.text === ""
        text: fd.placeholder
        color: fd.pal.mutedHi
        font.family: fd.pal.mono
        font.pixelSize: 12
    }
}
