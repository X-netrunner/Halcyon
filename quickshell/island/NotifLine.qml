import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "NotifOpen.js" as NO

// One notification in the "Timeline" look (Settings > Panels & notifications > Notification style): the time on the left,
// a dot on a thin rail, the text on the right. No card around it.
//   click   run the default action (if any) and remove it
//   ✕       remove it without running anything (shows on hover)
Item {
    id: row
    property var pal
    property var notif
    property real arrived: 0      // ms timestamp, set by Notifs.qml
    property real now: 0
    signal dismissRequested()

    readonly property bool critical: notif ? notif.urgency === NotificationUrgency.Critical : false
    readonly property color tone: critical ? pal.bad : pal.accent
    readonly property var extraActions: {
        var out = []
        var a = notif ? notif.actions : []
        if (a) {
            for (var i = 0; i < a.length; i++)
                if (a[i].identifier !== "default") out.push(a[i])
        }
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
    // click: the app's own default action, then (NotifOpen.js) its window or the file the notification is about
    function runDefault() {
        if (!notif) return
        var p = NO.plan(notif, Quickshell.env("HOME"))
        if (p.def) p.def.invoke()
        Quickshell.execDetached(p.cmd)
    }

    height: content.implicitHeight + 26

    Rectangle {
        anchors { fill: parent; leftMargin: 62; bottomMargin: 8 }
        radius: row.pal.rSm
        color: Qt.alpha(row.pal.surfaceHi, defaultMa.pressed ? 0.9 : hov.hovered ? 0.55 : 0)
        Behavior on color { ColorAnimation { duration: row.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
    }
    HoverHandler { id: hov }
    MouseArea { id: defaultMa; anchors.fill: parent; onClicked: { row.runDefault() } }

    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
        x: 0; y: 4; width: 38
        horizontalAlignment: Text.AlignRight
        text: row.rel()
        color: row.pal.mutedSoft
        font.family: row.pal.uiFont
        font.pixelSize: row.pal.tCap
    }
    // the rail and a small plain dot (no ring, no glow); only an urgent one is coloured
    Rectangle { x: 52; y: 18; width: 1; height: Math.max(0, row.height - 18); color: row.pal.fill }
    Rectangle { x: 52.5 - 4; y: 11 - 4; width: 8; height: 8; radius: 4; color: row.critical ? row.tone : row.pal.textFaint }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 72; rightMargin: 8 }
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                text: row.notif && row.notif.appName ? row.notif.appName : ""
                color: row.critical ? row.tone : row.pal.muted
                font.family: row.pal.uiFont
                font.pixelSize: row.pal.tCap
                elide: Text.ElideRight
            }
            Rectangle {
                implicitWidth: 20; implicitHeight: 20; radius: 10
                color: xMa.containsMouse ? row.pal.wash2 : "transparent"
                opacity: hov.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: row.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "✕"; color: xMa.containsMouse ? row.pal.text : row.pal.muted; font.pixelSize: 12 }
                transform: PressShrink { pal: row.pal; area: xMa }
                MouseArea { id: xMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.dismissRequested() }
            }
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            Layout.fillWidth: true
            visible: text !== ""
            text: row.notif ? row.notif.summary : ""
            color: row.pal.text
            font.family: row.pal.uiFont
            font.pixelSize: row.pal.tBody + 2
            font.weight: Font.Medium
            wrapMode: Text.Wrap
        }
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            id: nbody0
            Layout.fillWidth: true
            visible: text !== ""
            text: row.notif && row.notif.body ? row.notif.body.replace(/\n/g, "<br>") : ""
            textFormat: Text.StyledText
            color: row.pal.textSoft
            font.family: row.pal.uiFont
            font.pixelSize: row.pal.tBody
            lineHeight: 1.18
            wrapMode: Text.Wrap
        }
        RowLayout {
            visible: row.extraActions.length > 0
            Layout.topMargin: 8
            spacing: 6
            Repeater {
                model: row.extraActions
                delegate: Chip {
                    required property var modelData
                    pal: row.pal
                    label: modelData.text
                    maxLabel: 100
                    Layout.preferredHeight: 30
                    onClicked: { modelData.invoke(); if (typeof row !== "undefined" && row) row.dismissRequested() }     // the action can remove the row itself first
                }
            }
        }
    }
}
