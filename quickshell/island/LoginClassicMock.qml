import QtQuick

// A stand-in for the CLASSIC login look, only for the Login builder's preview (the real classic items live inside Lock.qml and greeter/shell.qml):
// the clock, the picture in its ring, the name, the pill, the status row and the power words, in the same places.
Item {
    id: m
    property var host
    readonly property var pal: host.pal
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.16
        spacing: 4
        visible: host.pClock
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  anchors.horizontalCenter: parent.horizontalCenter; font.features: ({ "zero": 1 }); text: host.timeText; color: m.pal.text; font.family: m.pal.uiFont; font.pixelSize: 112; font.weight: Font.Light; font.letterSpacing: 2 }
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  anchors.horizontalCenter: parent.horizontalCenter; text: host.dateText; color: m.pal.muted; font.family: m.pal.uiFont; font.pixelSize: m.pal.tBody + 2 }
    }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.5
        spacing: 14
        Rectangle {
            visible: host.pAvatar
            anchors.horizontalCenter: parent.horizontalCenter
            width: 92; height: 92; radius: 46; color: m.pal.ringFill; border.width: 2; border.color: Qt.alpha(m.pal.accent, 0.6)
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  anchors.centerIn: parent; text: (host.userLabel || "?").charAt(0).toUpperCase(); color: m.pal.accent; font.family: m.pal.uiFont; font.pixelSize: 40; font.weight: Font.Medium }
        }
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  anchors.horizontalCenter: parent.horizontalCenter; text: host.userLabel; color: m.pal.text; font.family: m.pal.uiFont; font.pixelSize: m.pal.tTitle; font.weight: Font.Medium }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 300; height: 46; radius: 23; color: m.host.boxFill; border.width: 1; border.color: m.pal.line
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  anchors.centerIn: parent; text: "Password"; color: m.pal.textFaint; font.family: m.pal.uiFont; font.pixelSize: m.pal.tBody + 1 }
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 32; anchors.top: parent.top; anchors.topMargin: 28
        spacing: 16
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: host.pWifi; text: host.wifiName; color: m.pal.muted; font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap + 1 }
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: host.pBattery; text: host.batText; color: m.pal.muted; font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap + 1 }
    }
    Rectangle {
        visible: host.pSession
        anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 32
        width: sn.width + 28; height: 30; radius: 15; color: Qt.alpha(m.pal.surface, 0.7); border.width: 1; border.color: m.pal.line
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  id: sn; anchors.centerIn: parent; text: host.sessionName; color: m.pal.text; font.family: m.pal.uiFont; font.pixelSize: m.pal.tCap + 1 }
    }
    LoginWords { visible: host.pPower; host: m.host; anchors.right: parent.right; anchors.rightMargin: 32; anchors.bottom: parent.bottom; anchors.bottomMargin: 36; pixelSize: m.pal.tCap + 1 }
}
