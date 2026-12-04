import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "NotifOpen.js" as NO

// One row in the notification centre (compact version of the popup card).
//   click   run the default action (if any) and remove it
//   ✕       remove it without running anything (shows on hover)
Item {
    id: row
    property var pal
    property var notif
    property string avatar: ""    // profile picture shown as the notification picture ("" = none)
    property string iconMode: "symbol"
    property bool usePfp: true
    property real arrived: 0      // ms timestamp, set by Notifs.qml
    property real now: 0          // ticks while the centre is open, so "5m" stays fresh
    signal dismissRequested()

    // a notification that has just arrived lights up its edge for a moment, then settles
    property real flash: 0
    NumberAnimation { id: flashAnim; target: row; property: "flash"; from: 1; to: 0; duration: 1800; easing.type: Easing.OutCubic }
    Component.onCompleted: if (arrived > 0 && Date.now() - arrived < 4000) flashAnim.start()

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

    height: bg.height

    // ---- swipe to dismiss: drag the row sideways and let go past ~half the width (or fling it)
    property real swipeX: 0
    property bool leaving: false
    readonly property real swipeP: Math.min(1, Math.abs(swipeX) / Math.max(1, width * 0.5))
    function swipeOut(dir) {
        leaving = true
        outAnim.to = dir * width * 1.1
        outAnim.start()
    }
    NumberAnimation { id: outAnim; target: row; property: "swipeX"; duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1]; onFinished: row.dismissRequested() }
    NumberAnimation { id: backAnim; target: row; property: "swipeX"; to: 0; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: row.pal.curve }

    // what shows underneath while you drag: an accent wash + a cross on the side you are pulling towards
    Rectangle {
        anchors.fill: bg
        radius: bg.radius
        color: Qt.alpha(row.pal.accent, 0.10 * row.swipeP)
        border.width: 1
        border.color: Qt.alpha(row.pal.accent, 0.5 * row.swipeP)
        visible: row.swipeP > 0.02
        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
            anchors.verticalCenter: parent.verticalCenter
            x: row.swipeX > 0 ? 16 : parent.width - width - 16
            text: "✕"
            color: row.pal.accent
            opacity: row.swipeP
            font.pixelSize: 14
        }
    }

    Rectangle {
        id: bg
        transform: Translate { x: row.swipeX }
        opacity: 1 - 0.85 * row.swipeP * (row.leaving ? 1.2 : 0.6)
        width: row.width
        height: content.implicitHeight + 28
        radius: row.pal.rMd + 2
        color: row.pal.zen ? (hov.hovered ? row.pal.fillHover : row.pal.fill)
             : hov.hovered ? Qt.alpha(row.pal.surfaceHi, 0.92) : Qt.alpha(row.pal.surface, 0.66)
        // new: no outline, only a critical one is ringed (and the short flash when it arrives)
        border.width: row.pal.zen && !row.critical && row.flash < 0.02 ? 0 : 1
        border.color: row.critical ? Qt.alpha(row.pal.bad, 0.5)
                    : Qt.rgba(row.pal.accent.r, row.pal.accent.g, row.pal.accent.b, 0.06 + 0.45 * row.flash)
        Behavior on color { ColorAnimation { duration: row.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }

        // a soft accent wash fading in from the left edge: stronger on hover and while it is new
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.alpha(row.tone, (row.pal.zen ? 0 : hov.hovered ? 0.10 : 0.05) + 0.12 * row.flash) }
                GradientStop { position: 0.6; color: "transparent" }
            }
        }
        // the accent edge: always there, brighter for urgent ones and for a new arrival
        Rectangle {
            x: 7; y: 14
            width: 3; height: parent.height - 28; radius: 1.5
            color: row.tone
            visible: !row.pal.zen || row.critical || row.flash > 0.02      // new: only an urgent one keeps its edge
            opacity: row.critical ? 0.95 : (row.pal.zen ? 0 : 0.30) + 0.60 * row.flash
        }

        HoverHandler { id: hov }

        DragHandler {
            id: swipe
            target: null
            xAxis.enabled: true
            yAxis.enabled: false
            grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.ApprovesTakeOverByAnything
            onTranslationChanged: if (active && !row.leaving) row.swipeX = translation.x
            onActiveChanged: {
                if (active || row.leaving) return
                if (Math.abs(row.swipeX) > row.width * 0.5) row.swipeOut(row.swipeX > 0 ? 1 : -1)
                else backAnim.start()
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: { row.runDefault() }
        }

        RowLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 20; rightMargin: 12; topMargin: 14 }
            spacing: 12

            NotifIcon {
                Layout.alignment: Qt.AlignTop
                pal: row.pal
                notif: row.notif
                avatar: row.avatar
                usePfp: row.usePfp
                mode: row.iconMode
                size: 40
                tone: row.tone
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                // app name and how long ago, then a round remove button that appears on hover
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        text: row.notif && row.notif.appName ? row.notif.appName : ""
                        color: row.pal.accent
                        font.family: row.pal.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        Layout.maximumWidth: 150
                    }
                    Rectangle { visible: row.rel() !== ""; width: 3; height: 3; radius: 1.5; color: Qt.alpha(row.pal.muted, 0.7) }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        Layout.fillWidth: true
                        text: row.rel()
                        color: Qt.alpha(row.pal.muted, 0.9)
                        font.family: row.pal.uiFont
                        font.pixelSize: row.pal.tCap
                    }
                    // sits above the row's click area, so it only removes
                    Rectangle {
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: 10
                        color: xMa.containsMouse ? Qt.alpha(row.pal.text, 0.12) : "transparent"
                        opacity: hov.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: row.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        Behavior on color { ColorAnimation { duration: row.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            anchors.centerIn: parent
                            text: "✕"
                            color: xMa.containsMouse ? row.pal.text : row.pal.muted
                            font.pixelSize: 10
                        }
                        MouseArea {
                            id: xMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: row.dismissRequested()
                        }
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
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.notif && row.notif.body ? row.notif.body.replace(/\n/g, "<br>") : ""
                    textFormat: Text.StyledText
                    color: Qt.alpha(row.pal.text, 0.72)
                    font.family: row.pal.uiFont
                    font.pixelSize: row.pal.tBody
                    lineHeight: 1.1
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    visible: row.extraActions.length > 0
                    Layout.topMargin: 6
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
    }
}
