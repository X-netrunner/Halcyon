import QtQuick

// LEDGER: a plain monospace form on a dimmed sky. Rows "time / user / session / password" with dashed separators, the picked user highlighted, the
// session as "< hyprland >". Key hints along the bottom; a huge outlined (stroke only) clock bottom right. The dimming is the layer's `dim`.
Item {
    id: lay
    property var host
    readonly property var pal: host.pal
    function focusInput() { field.focusInput() }
    readonly property real m: Math.round(width * 0.045)
    readonly property int fs: Math.max(13, Math.round(pal.tBody * 1.15))
    readonly property real formW: Math.min(width * 0.52, 780)
    readonly property real labW: cw * 11
    TextMetrics { id: tmw; font.family: lay.pal.mono; font.pixelSize: lay.fs; text: "0" }
    readonly property real cw: Math.max(6, tmw.advanceWidth)
    readonly property string dashes: Array(Math.max(4, Math.floor(formW / (cw * 2)))).join("- ")
    // up to six names fit; with more, the window follows the picked one
    readonly property var shown: {
        var u = host.users || [], n = u.length, first = Math.max(0, Math.min(host.userIdx - 2, n - 6)), out = []
        for (var i = first; i < Math.min(n, first + 6); i++) out.push({ i: i, label: u[i].label || u[i].name })
        return out
    }

    component Sep: Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  width: lay.formW; height: 22; text: lay.dashes; color: lay.pal.mutedFaint; font.family: lay.pal.mono; font.pixelSize: lay.fs; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter }
    component Lab: Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  width: lay.labW; color: lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs }

    // the form
    Column {
        id: form
        x: lay.m * 1.6
        y: Math.round(lay.height * 0.2)
        width: lay.formW
        spacing: 0

        Row {
            visible: host.pClock || host.pDate
            height: lay.fs * 1.9
            Lab { text: "time"; anchors.verticalCenter: parent.verticalCenter }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                anchors.verticalCenter: parent.verticalCenter
                font.features: ({ "zero": 1 }); text: (host.pClock ? host.timeText + (host.ampm !== "" ? " " + host.ampm.toLowerCase() : "") : "") + (host.pClock && host.pDate ? "   " : "") + (host.pDate ? host.dateText.toLowerCase() : "")
                color: lay.pal.text; font.family: lay.pal.mono; font.pixelSize: lay.fs
            }
        }
        Sep { visible: host.pClock || host.pDate }

        Row {
            height: userCol.height + 8
            Lab { text: "user"; anchors.top: parent.top; anchors.topMargin: 4 }
            Column {
                id: userCol
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Repeater {
                    model: lay.shown
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: modelData.i === host.userIdx
                        width: Math.max(lay.cw * 18, nm.width + lay.cw * 4); height: lay.fs * 1.7
                        color: uma.pressed ? Qt.alpha(lay.pal.accent, 0.3) : (sel ? Qt.alpha(lay.pal.accent, 0.2) : (uma.containsMouse ? lay.pal.wash1 : "transparent"))
                        Behavior on color { ColorAnimation { duration: lay.pal.dFast } }
                        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                            id: nm
                            x: lay.cw; anchors.verticalCenter: parent.verticalCenter
                            text: (sel ? "> " : "  ") + modelData.label
                            color: sel ? lay.pal.accent : lay.pal.text
                            opacity: sel ? 1 - 0.7 * host.spin : 1
                            font.family: lay.pal.mono; font.pixelSize: lay.fs
                        }
                        MouseArea { id: uma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; onClicked: host.userPick(modelData.i) }
                    }
                }
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                    visible: (host.users || []).length <= 1 && host.canSwitchMenu
                    text: "  switch user  ▾"; color: swMa.containsMouse ? lay.pal.text : lay.pal.muted
                    font.family: lay.pal.mono; font.pixelSize: lay.fs - 1
                    transform: PressShrink { pal: lay.pal; area: swMa }
                    MouseArea { id: swMa; anchors.fill: parent; anchors.topMargin: -8; anchors.bottomMargin: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; onClicked: host.menuToggle("user") }
                }
            }
        }
        Sep {}

        Row {
            id: sessRow
            visible: host.pSession
            height: lay.fs * 1.9
            Lab { text: "session"; anchors.verticalCenter: parent.verticalCenter }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  text: "< "; color: pma.containsMouse ? lay.pal.accent : lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs; scale: pma.pressed ? 0.94 : 1; Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    MouseArea { id: pma; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && host.sessionCount > 1; onClicked: host.sessionStep(-1) } }
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  text: host.sessionName.toLowerCase(); color: smma.containsMouse && smma.enabled ? lay.pal.accent : lay.pal.text; opacity: 1 - 0.8 * host.sspin; font.family: lay.pal.mono; font.pixelSize: lay.fs; scale: smma.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    MouseArea { id: smma; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && host.sessionCount > 1; onClicked: host.menuToggle("session") } }
                Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  text: " >"; color: nma.containsMouse ? lay.pal.accent : lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs; scale: nma.pressed ? 0.94 : 1; Behavior on scale { NumberAnimation { duration: lay.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                    MouseArea { id: nma; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive && host.sessionCount > 1; onClicked: host.sessionStep(1) } }
            }
        }
        Sep { visible: host.pSession }

        Row {
            height: 54
            Lab { text: "password"; anchors.verticalCenter: parent.verticalCenter }
            LoginField { id: field; host: lay.host; variant: "line"; width: Math.min(lay.formW - lay.labW, lay.cw * 30); height: 40; anchors.verticalCenter: parent.verticalCenter; family: lay.pal.mono; fontSize: lay.fs; placeholder: "" }
        }
        Row {
            height: lay.fs * 1.7
            Lab { text: "" }
            Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  width: lay.formW - lay.labW; elide: Text.ElideRight; text: host.line; color: host.lineColor; font.family: lay.pal.mono; font.pixelSize: lay.fs - 1; anchors.verticalCenter: parent.verticalCenter }
        }
        Sep { visible: host.pKeyboard || host.pWifi || host.pBattery }
        Row { visible: host.pKeyboard; height: lay.fs * 1.6; Lab { text: "keys" } Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  text: host.kbText; color: lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs } }
        Row { visible: host.pWifi; height: lay.fs * 1.6; Lab { text: "net" } Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  text: host.wifiName; color: lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs } }
        Row { visible: host.pBattery; height: lay.fs * 1.6; Lab { text: "power" } Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  text: host.batText; color: host.batLow ? lay.pal.bad : lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs } }
    }

    // the key hints; the words can be clicked too
    Row {
        id: hints
        anchors.left: parent.left; anchors.leftMargin: lay.m * 1.6
        anchors.bottom: parent.bottom; anchors.bottomMargin: lay.m * 0.8
        spacing: lay.cw * 3
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: (host.users || []).length > 1; text: "←/→ user"; color: lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs - 2 }
        Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting;  visible: host.sessionCount > 1; text: "tab session"; color: lay.pal.muted; font.family: lay.pal.mono; font.pixelSize: lay.fs - 2 }
        Repeater {
            model: host.pPower ? [ { k: "F1", t: "Sleep", w: "sleep" }, { k: "F2", t: "Restart", w: "restart" }, { k: "F3", t: "Shut down", w: "shut down" } ] : []
            delegate: Text { renderType: Text.QtRendering; font.hintingPreference: Font.PreferNoHinting; 
                required property var modelData
                text: host.powerAsk === modelData.t ? (modelData.k + " " + modelData.w + "? again") : (modelData.k + " " + modelData.w)
                color: host.powerAsk === modelData.t ? lay.pal.bad : (hma.containsMouse ? lay.pal.text : lay.pal.muted)
                font.family: lay.pal.mono; font.pixelSize: lay.fs - 2
                transform: PressShrink { pal: lay.pal; area: hma }
                HoldArea { id: hma; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: host.interactive; hold: modelData.t !== "Sleep"; barColor: host.pal.bad; onTapped: host.powerPress(modelData.t); onConfirmed: host.powerHeld(modelData.t) }
            }
        }
    }

    // the huge outlined clock: only the outline of the digits, drawn once a minute (a second with seconds on)
    readonly property int bigPx: Math.max(40, Math.round(100 * (width * 0.33 * host.clockScale) / Math.max(1, tmb.advanceWidth)))
    TextMetrics { id: tmb; font.family: lay.pal.mono; font.pixelSize: 100; text: "00:00" }
    TextMetrics { id: tmr; font.family: lay.pal.mono; font.pixelSize: lay.bigPx; text: host.timeText }
    FontMetrics { id: fmr; font.family: lay.pal.mono; font.pixelSize: lay.bigPx }
    Canvas {
        id: big
        visible: host.pClock
        anchors.right: parent.right; anchors.rightMargin: lay.m * 0.8
        anchors.bottom: parent.bottom; anchors.bottomMargin: lay.m * 0.5
        width: Math.ceil(tmr.advanceWidth) + 16; height: Math.ceil(fmr.height) + 8
        property string t: host.timeText
        property color sc: lay.pal.textDim
        property int px: lay.bigPx
        onTChanged: requestPaint()
        onScChanged: requestPaint()
        onPxChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.font = px + "px \"" + lay.pal.mono + "\""
            ctx.lineWidth = 1.5
            ctx.strokeStyle = sc
            ctx.lineJoin = "round"
            ctx.textAlign = "right"
            ctx.strokeText(t, width - 8, 4 + fmr.ascent)
        }
    }

    // beside the form, level with its top: there is always room there (the form hugs the left edge) and nothing under it is covered
    LoginMenu { host: lay.host; kind: "user"; x: form.x + form.width + 18; y: form.y }
    LoginMenu { host: lay.host; kind: "session"; x: form.x + form.width + 18; y: form.y }
}
