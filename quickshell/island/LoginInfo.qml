import QtQuick

// Small mono facts in one line: the session (click: its list), the keyboard layouts, the Wi-Fi name, the battery. Parts that are off or unknown take no room.
Row {
    id: r
    property var host
    property bool withSession: true
    property int pixelSize: 12
    spacing: 18
    readonly property var pal: host.pal
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
        visible: r.withSession && host.pSession
        text: host.sessionName + (host.canSwitchMenu || host.sessionCount > 1 ? "  ▾" : "")
        color: sma.containsMouse ? r.pal.text : r.pal.accent
        opacity: 1 - 0.8 * host.sspin
        scale: sma.pressed && sma.enabled ? 0.97 : 1
        Behavior on color { ColorAnimation { duration: r.pal.dFast } }
        Behavior on scale { NumberAnimation { duration: r.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
        font.family: r.pal.mono; font.pixelSize: r.pixelSize; font.capitalization: Font.AllUppercase; font.letterSpacing: 1.2
        MouseArea { id: sma; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && host.sessionCount > 1; onClicked: host.menuToggle("session") }
    }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: host.pKeyboard; text: host.kbText; color: r.pal.muted; font.family: r.pal.mono; font.pixelSize: r.pixelSize; font.letterSpacing: 0.6 }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: host.pWifi; text: host.wifiName; color: r.pal.muted; font.family: r.pal.mono; font.pixelSize: r.pixelSize; font.letterSpacing: 0.6 }
    Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: host.pBattery; text: host.batText; color: host.batLow ? r.pal.bad : r.pal.muted; font.family: r.pal.mono; font.pixelSize: r.pixelSize; font.letterSpacing: 0.6 }
}
