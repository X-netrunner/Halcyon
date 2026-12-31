import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "NotifOpen.js" as NO

// One app's notifications in the "Grouped by app" look (Settings > Panels & notifications > Notification style):
// a quiet card with the app's icon and name, and its notifications listed inside (no counts: the list is the count).
//   click on a notification   run its default action (if any) and remove it
//   ✕ in the header           remove all of this app's notifications
Rectangle {
    id: g
    property var pal
    property string iconMode: "symbol"
    property string app: ""
    property var items: []                  // Notification objects, newest first
    property var arrivedMap: ({})
    property real now: 0
    signal dismissItem(var n)
    signal dismissAll()

    readonly property bool critical: {
        for (var i = 0; i < items.length; i++)
            if (items[i].urgency === NotificationUrgency.Critical) return true
        return false
    }
    readonly property color tone: critical ? pal.bad : pal.accent
    function rel(id) {
        var t = arrivedMap[id] || 0
        if (t <= 0) return ""
        var s = Math.max(0, Math.floor((now - t) / 1000))
        if (s < 45) return "now"
        if (s < 3600) return Math.max(1, Math.round(s / 60)) + "m"
        if (s < 86400) return Math.round(s / 3600) + "h"
        return Qt.formatDateTime(new Date(t), "d MMM")
    }

    height: col.implicitHeight + 36
    radius: pal.rMd + 4
    color: pal.zen ? pal.fill : Qt.alpha(pal.surface, 0.50)
    border.width: pal.zen && !critical ? 0 : 1
    border.color: critical ? Qt.alpha(pal.bad, 0.45) : pal.lineSoft

    HoverHandler { id: ghov }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 8
            spacing: 12
            // different senders' pictures: a small fan that opens on hover (one picture or none: the app's icon as before)
            Item {
                id: faces
                readonly property var list: {
                    var seen = {}, out = []
                    for (var i = 0; i < g.items.length && out.length < 3; i++) {
                        var n = g.items[i], src = n ? String(n.image || "") : ""
                        if (src !== "" && !seen[src]) { seen[src] = true; out.push(n) }
                    }
                    return out
                }
                property real step: ghov.hovered ? 24 : 12
                Behavior on step { NumberAnimation { duration: g.pal.dMed; easing.type: Easing.BezierSpline; easing.bezierCurve: g.pal.curve } }
                visible: list.length > 1
                implicitWidth: 30 + step * Math.max(0, list.length - 1)
                implicitHeight: 30
                Repeater {
                    model: faces.visible ? faces.list : []
                    delegate: NotifIcon {
                        required property var modelData
                        required property int index
                        x: index * faces.step
                        z: -index
                        pal: g.pal
                        notif: modelData
                        usePfp: false
                        mode: "app"
                        size: 30
                        tone: g.tone
                    }
                }
            }
            NotifIcon {
                visible: !faces.visible
                pal: g.pal
                notif: g.items.length > 0 ? g.items[0] : null
                usePfp: false
                mode: g.iconMode
                size: 30
                tone: g.tone
            }
            Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                Layout.fillWidth: true
                text: g.app
                color: g.pal.text
                font.family: g.pal.uiFont
                font.pixelSize: g.pal.tBody + 1
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Rectangle {
                implicitWidth: 20; implicitHeight: 20; radius: 10
                color: xAll.pressed ? g.pal.wash3 : (xAll.containsMouse ? g.pal.wash2 : "transparent")
                opacity: ghov.hovered ? 1 : 0
                transform: PressShrink { pal: g.pal; area: xAll }
                Behavior on color { ColorAnimation { duration: g.pal.dFast } }
                Behavior on opacity { NumberAnimation { duration: g.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } }
                Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering; anchors.centerIn: parent; text: "✕"; color: xAll.containsMouse ? g.pal.text : g.pal.muted; font.pixelSize: 12 }
                MouseArea { id: xAll; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: g.dismissAll() }
            }
        }

        Repeater {
            model: g.items
            delegate: Item {
                id: it
                required property var modelData
                readonly property var n: modelData
                readonly property var extra: {
                    var out = []
                    var a = n ? n.actions : []
                    if (a) for (var i = 0; i < a.length; i++) if (a[i].identifier !== "default") out.push(a[i])
                    return out
                }
                Layout.fillWidth: true
                implicitHeight: itc.implicitHeight + 28

                Rectangle { anchors.fill: parent; anchors.topMargin: 2; radius: g.pal.rSm; color: Qt.alpha(g.pal.surfaceHi, itMa.pressed ? 0.85 : (ihov.hovered ? 0.55 : 0)); Behavior on color { ColorAnimation { duration: g.pal.dFast; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1] } } }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 1; color: g.pal.lineSoft }
                HoverHandler { id: ihov }
                MouseArea {
                    id: itMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!it.n) return
                        var p = NO.plan(it.n, Quickshell.env("HOME"))
                        if (p.def) p.def.invoke()
                        Quickshell.execDetached(p.cmd)
                    }
                }
                ColumnLayout {
                    id: itc
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 4; rightMargin: 4; topMargin: 12 }
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            Layout.fillWidth: true
                            text: it.n ? it.n.summary : ""
                            color: g.pal.text
                            font.family: g.pal.uiFont
                            font.pixelSize: g.pal.tBody + 1
                            font.weight: Font.Medium
                            wrapMode: Text.Wrap
                        }
                        Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                            text: g.rel(it.n ? it.n.id : 0)
                            color: g.pal.mutedSoft
                            font.family: g.pal.uiFont
                            font.pixelSize: g.pal.tCap
                        }
                    }
                    Text { font.hintingPreference: Font.PreferNoHinting; renderType: Text.QtRendering;
                        id: nbody0
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: it.n && it.n.body ? it.n.body.replace(/\n/g, "<br>") : ""
                        textFormat: Text.StyledText
                        color: g.pal.textSoft
                        font.family: g.pal.uiFont
                        font.pixelSize: g.pal.tBody
                        lineHeight: 1.18
                        wrapMode: Text.Wrap
                    }
                    RowLayout {
                        visible: it.extra.length > 0
                        Layout.topMargin: 8
                        spacing: 6
                        Repeater {
                            model: it.extra
                            delegate: Chip {
                                required property var modelData
                                pal: g.pal
                                label: modelData.text
                                maxLabel: 100
                                Layout.preferredHeight: 30
                                onClicked: { var n = it.n; modelData.invoke(); if (typeof g !== "undefined" && g) g.dismissItem(n) }     // the action can remove the group first
                            }
                        }
                    }
                }
            }
        }
    }
}
