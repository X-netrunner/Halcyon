import QtQuick

// HEARTH: no card. A huge italic serif clock bottom left with a small mono date above it; one underlined password line bottom right with the
// user's name in small accent mono above it and Sleep / Restart / Shut down as quiet words under it; session, keyboard layout, Wi-Fi and
// battery as small mono text top right. Shared by the lock screen, the login manager and the Login builder (host = a LoginState).
Item {
    id: lay
    property var host
    readonly property var pal: host.pal
    readonly property real m: Math.round(width * 0.042)
    function focusInput() { field.focusInput() }

    // the clock is sized so that "00:00" is about 21% of the screen wide (times the clock-size setting)
    TextMetrics { id: tm; font.family: lay.pal.serifFont; font.italic: true; font.pixelSize: 100; text: "00:00" }
    readonly property int clockPx: Math.max(28, Math.round(100 * (lay.width * 0.21 * host.clockScale) / Math.max(1, tm.advanceWidth)))

    Column {
        id: clockCol
        visible: host.pClock || host.pDate
        anchors.left: parent.left; anchors.leftMargin: lay.m
        anchors.bottom: parent.bottom; anchors.bottomMargin: lay.m * 0.7
        spacing: 2
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
            visible: host.pDate
            text: host.dateText
            color: lay.pal.muted
            font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + 2
            font.capitalization: Font.AllUppercase; font.letterSpacing: 3
            leftPadding: 4
        }
        Item {
            visible: host.pClock
            width: clk.width + (ap.visible ? ap.width + 10 : 0); height: clk.height
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                id: clk
                font.features: ({ "zero": 1 }); text: host.timeText
                color: lay.pal.text
                font.family: lay.pal.serifFont; font.italic: true; font.pixelSize: lay.clockPx
                lineHeight: 0.86
            }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                id: ap
                visible: host.ampm !== ""
                x: clk.width + 10; y: clk.baselineOffset - baselineOffset
                text: host.ampm.toLowerCase()
                color: lay.pal.muted
                font.family: lay.pal.serifFont; font.italic: true; font.pixelSize: Math.round(lay.clockPx * 0.22)
            }
        }
    }

    // the one line to type on
    Column {
        id: form
        width: Math.min(Math.max(300, lay.width * 0.26), 460)
        anchors.right: parent.right; anchors.rightMargin: lay.m
        anchors.bottom: parent.bottom; anchors.bottomMargin: lay.m
        spacing: 12
        Item {
            id: who
            width: parent.width; height: nameTxt.height + 4
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                id: nameTxt
                anchors.right: parent.right
                text: host.userLabel + (host.canSwitchMenu ? "  ▾" : "")
                color: nameMa.containsMouse ? lay.pal.text : lay.pal.accent
                opacity: 1 - 0.8 * host.spin
                scale: nameMa.pressed && nameMa.enabled ? 0.97 : 1
                Behavior on color { ColorAnimation { duration: lay.pal.dFast } }
                Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                transform: Translate { x: host.spinDir * 30 * host.spin }
                font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap + 2
                font.capitalization: Font.AllUppercase; font.letterSpacing: 2.5
                MouseArea { id: nameMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && host.canSwitchMenu; onClicked: host.menuToggle("user") }
            }
        }
        LoginField { id: field; host: lay.host; variant: "line"; width: parent.width; height: 44; family: lay.pal.mono; fontSize: lay.pal.tBody }
        Item {
            width: parent.width; height: 18
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                anchors.right: parent.right
                width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                text: host.line
                color: host.lineColor
                font.family: lay.pal.mono; font.pixelSize: lay.pal.tCap
            }
        }
        Item {
            visible: host.pPower
            width: parent.width; height: words.height
            LoginWords { id: words; host: lay.host; anchors.right: parent.right; pixelSize: lay.pal.tCap + 1; family: lay.pal.mono; spacing: 22 }
        }
    }

    LoginInfo {
        id: info
        host: lay.host
        anchors.right: parent.right; anchors.rightMargin: lay.m
        anchors.top: parent.top; anchors.topMargin: lay.m * 0.8
    }

    LoginMenu { host: lay.host; kind: "user"; anchors.right: form.right; anchors.bottom: form.top; anchors.bottomMargin: 8 }
    LoginMenu { host: lay.host; kind: "session"; anchors.right: info.right; anchors.top: info.bottom; anchors.topMargin: 10 }
}
