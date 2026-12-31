import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "NotifOpen.js" as NO

// The newest notification, as one larger card at the top of the "Constellation" look (Settings > Panels & notifications >
// Notification style). Everything else sits under it on the star rail (NotifFold.qml).
//   click   run the default action (if any) and remove it
//   ✕       remove it without running anything (shows on hover)
// Buttons are only the notification's own actions (Reply ...): nothing is added.
Rectangle {
    id: hero
    property var pal
    property var notif
    property string avatar: ""
    property string iconMode: "symbol"
    property bool usePfp: false
    property real arrived: 0
    property real now: 0
    signal dismissRequested()

    readonly property bool critical: notif ? notif.urgency === NotificationUrgency.Critical : false
    readonly property color tone: critical ? pal.bad : pal.accent
    readonly property var extraActions: {
        var out = []
        var a = notif ? notif.actions : []
        if (a) for (var i = 0; i < a.length; i++) if (a[i].identifier !== "default") out.push(a[i])
        return out
    }
    function rel() {
        if (arrived <= 0) return ""
        var s = Math.max(0, Math.floor((now - arrived) / 1000))
        if (s < 45) return "now"
        if (s < 3600) return Math.max(1, Math.round(s / 60)) + "m"
        if (s < 86400) return Math.round(s / 3600) + "h"
        return Qt.formatDateTime(new Date(arrived), "d MMM")
    }
    function runDefault() {
        if (!notif) return
        var p = NO.plan(notif, Quickshell.env("HOME"))
        if (p.def) p.def.invoke()
        Quickshell.execDetached(p.cmd)
    }

    height: col.implicitHeight + 40
    radius: pal.rLg
    color: Qt.alpha(pal.surfaceHi, cardMa.pressed ? 0.68 : (hov.hovered ? 0.54 : 0.42))
    // no glow, no colour wash: a quiet glass card (only an urgent one is ringed)
    border.width: critical ? 1 : 0
    border.color: Qt.alpha(pal.bad, 0.45)
    Behavior on color { ColorAnimation { duration: hero.pal.dFast } }

    HoverHandler { id: hov }
    MouseArea { id: cardMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: hero.runDefault() }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 10
            spacing: 14
            NotifIcon {
                pal: hero.pal
                notif: hero.notif
                avatar: hero.avatar
                usePfp: hero.usePfp
                mode: hero.iconMode
                tile: true
                urgent: hero.critical
                size: 42
                tone: hero.tone
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                text: (hero.notif && hero.notif.appName ? hero.notif.appName : "") + (hero.rel() !== "" ? "  ·  " + hero.rel() : "")
                color: hero.critical ? hero.tone : hero.pal.muted
                font.family: hero.pal.uiFont
                font.pixelSize: hero.pal.tCap
                elide: Text.ElideRight
            }
            Rectangle {
                implicitWidth: 24; implicitHeight: 24; radius: 12
                color: xMa.pressed ? hero.pal.wash3 : (xMa.containsMouse ? hero.pal.wash2 : "transparent")
                opacity: hov.hovered ? 1 : 0
                transform: PressShrink { pal: hero.pal; area: xMa }
                Behavior on color { ColorAnimation { duration: hero.pal.dFast } }
                Behavior on opacity { NumberAnimation { duration: hero.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "✕"; color: xMa.containsMouse ? hero.pal.text : hero.pal.muted; font.pixelSize: 12 }
                MouseArea { id: xMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: hero.dismissRequested() }
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            visible: text !== ""
            text: hero.notif ? hero.notif.summary : ""
            color: hero.pal.text
            font.family: hero.pal.uiFont
            font.pixelSize: hero.pal.tTitle
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            visible: text !== ""
            text: hero.notif && hero.notif.body ? hero.notif.body.replace(/\n/g, "<br>") : ""
            textFormat: Text.StyledText
            color: hero.pal.textSoft
            font.family: hero.pal.uiFont
            font.pixelSize: hero.pal.tBody + 1
            lineHeight: 1.18
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        RowLayout {
            visible: hero.extraActions.length > 0
            Layout.topMargin: 10
            spacing: 6
            Repeater {
                model: hero.extraActions
                delegate: Chip {
                    required property var modelData
                    pal: hero.pal
                    label: modelData.text
                    maxLabel: 120
                    Layout.preferredHeight: 32
                    onClicked: { modelData.invoke(); if (typeof hero !== "undefined" && hero) hero.dismissRequested() }
                }
            }
        }
    }
}
